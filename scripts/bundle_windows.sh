#!/usr/bin/env bash
set -euo pipefail

# Stage a self-contained Windows bundle for paragraph.exe from MSYS2 MINGW64.
# Usage: scripts/bundle_windows.sh [EXE_PATH] [OUT_DIR]

EXE_PATH="${1:-_build/default/bin/paragraph.exe}"
OUT_DIR="${2:-dist/paragraph-windows-x86_64}"
PREFIX="${MINGW_PREFIX:-/mingw64}"
PREFIX="${PREFIX%/}"
BIN_DIR="$PREFIX/bin"

if [[ ! -f "$EXE_PATH" ]]; then
  echo "error: executable not found: $EXE_PATH" >&2
  exit 1
fi
if [[ ! -d "$BIN_DIR" ]]; then
  echo "error: MSYS2 bin directory not found: $BIN_DIR" >&2
  exit 1
fi

if ! command -v objdump >/dev/null 2>&1; then
  echo "error: objdump not found on PATH (install mingw-w64-x86_64-binutils)" >&2
  exit 1
fi

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"
cp "$EXE_PATH" "$OUT_DIR/paragraph.exe"

# Copy GLib spawn helpers if present (used by g_spawn_* on Windows).
pe_roots=("$OUT_DIR/paragraph.exe")
for helper in gspawn-win64-helper.exe gspawn-win64-helper-console.exe; do
  if [[ -f "$BIN_DIR/$helper" ]]; then
    cp "$BIN_DIR/$helper" "$OUT_DIR/$helper"
    pe_roots+=("$OUT_DIR/$helper")
  fi
done

# Normalize a loaders.cache file so any MSYS2 prefix becomes relative to the bundle root.
normalize_loaders_cache() {
  local src="$1"
  local dst="$2"
  local pf pw pw_esc pm
  pf="$(cygpath -m "$PREFIX" | sed 's:/*$::')/"
  pw="$(cygpath -w "$PREFIX" | sed 's:\\*$::')\\"
  pw_esc="${pw//\\/\\\\}"
  pm="$PREFIX/"

  # Pass prefixes via environment so awk does not interpret backslash escapes.
  PF="$pf" PW="$pw" PW_ESC="$pw_esc" PM="$pm" awk '
    function strip_prefix(s, p,    lp, ls, i) {
      lp = tolower(p)
      if (length(lp) == 0) return s
      ls = tolower(s)
      while ((i = index(ls, lp)) > 0) {
        s = substr(s, 1, i - 1) substr(s, i + length(p))
        ls = tolower(s)
      }
      return s
    }
    {
      sub(/\r$/, "")
      line = $0
      line = strip_prefix(line, ENVIRON["PW_ESC"])
      line = strip_prefix(line, ENVIRON["PW"])
      line = strip_prefix(line, ENVIRON["PF"])
      line = strip_prefix(line, ENVIRON["PM"])
      print line
    }
  ' "$src" > "$dst"
}

# Stage gdk-pixbuf loaders (needed for PNG/SVG/etc. including Adwaita symbolic icons)
# and include them as roots for the transitive DLL dependency closure.
pixbuf_base="$PREFIX/lib/gdk-pixbuf-2.0"
if [[ -d "$pixbuf_base" ]]; then
  for ver_dir in "$pixbuf_base"/*; do
    [[ -d "$ver_dir" ]] || continue
    ver="$(basename "$ver_dir")"
    loaders_src="$ver_dir/loaders"
    ver_dst="$OUT_DIR/lib/gdk-pixbuf-2.0/$ver"
    loaders_dst="$ver_dst/loaders"
    if [[ -d "$loaders_src" ]]; then
      mkdir -p "$loaders_dst"
      for loader in "$loaders_src"/*.dll; do
        [[ -f "$loader" ]] || continue
        dst="$loaders_dst/$(basename "$loader")"
        cp "$loader" "$dst"
        pe_roots+=("$dst")
      done
    fi
    if [[ -f "$ver_dir/loaders.cache" ]]; then
      mkdir -p "$ver_dst"
      normalize_loaders_cache "$ver_dir/loaders.cache" "$ver_dst/loaders.cache"
    elif [[ -x "$BIN_DIR/gdk-pixbuf-query-loaders.exe" && -d "$loaders_dst" ]]; then
      mkdir -p "$ver_dst"
      raw_cache="$(mktemp)"
      (
        cd "$OUT_DIR"
        "$BIN_DIR/gdk-pixbuf-query-loaders.exe" "lib/gdk-pixbuf-2.0/$ver/loaders"/*.dll > "$raw_cache"
      )
      normalize_loaders_cache "$raw_cache" "$ver_dst/loaders.cache"
      rm -f "$raw_cache"
    fi
  done
fi

# Stage GTK 3 runtime modules if any exist (immodules, printbackends, etc.).
gtk_mod_base="$PREFIX/lib/gtk-3.0"
if [[ -d "$gtk_mod_base" ]]; then
  while IFS= read -r -d '' mod_dll; do
    rel="${mod_dll#"$PREFIX"/}"
    dst="$OUT_DIR/$rel"
    mkdir -p "$(dirname "$dst")"
    cp "$mod_dll" "$dst"
    pe_roots+=("$dst")
  done < <(find "$gtk_mod_base" -type f -name '*.dll' -print0)
fi

# Build a case-insensitive lookup table of DLLs in $BIN_DIR.
declare -A mingw_dlls=()
for dll in "$BIN_DIR"/*.dll; do
  [[ -f "$dll" ]] || continue
  base="$(basename "$dll")"
  mingw_dlls["${base,,}"]="$dll"
done

# Build a case-insensitive set of Windows system DLLs/drivers for missing-DLL verification.
declare -A sys_dlls=()
sys32="$(cygpath -u "${SYSTEMROOT:-C:\\Windows}\\System32")"
for sysdir in "$sys32" "$sys32/downlevel"; do
  [[ -d "$sysdir" ]] || continue
  for entry in "$sysdir"/*.dll "$sysdir"/*.DLL "$sysdir"/*.drv "$sysdir"/*.DRV; do
    [[ -e "$entry" ]] || continue
    base="$(basename "$entry")"
    sys_dlls["${base,,}"]=1
  done
done

# BFS over PE import tables to copy all transitive MSYS2 DLL dependencies.
declare -A copied=()
declare -A missing=()
queue=("${pe_roots[@]}")
qi=0

while (( qi < ${#queue[@]} )); do
  pe="${queue[$qi]}"
  qi=$((qi + 1))

  while IFS= read -r dep; do
    [[ -n "$dep" ]] || continue
    dep_lc="${dep,,}"

    if [[ -n "${mingw_dlls[$dep_lc]+x}" ]]; then
      if [[ -z "${copied[$dep_lc]+x}" ]]; then
        src="${mingw_dlls[$dep_lc]}"
        dst="$OUT_DIR/$(basename "$src")"
        cp "$src" "$dst"
        copied["$dep_lc"]=1
        queue+=("$dst")
      fi
    elif [[ "$dep_lc" == api-ms-win-* || "$dep_lc" == ext-ms-win-* ]]; then
      continue
    elif [[ -n "${sys_dlls[$dep_lc]+x}" ]]; then
      continue
    else
      missing["$dep"]=1
    fi
  done < <(objdump -p "$pe" | tr -d '\r' | sed -n 's/^[[:space:]]*DLL Name:[[:space:]]*//p')
done

# Stage GLib GSettings schemas.
schemas_src="$PREFIX/share/glib-2.0/schemas"
schemas_dst="$OUT_DIR/share/glib-2.0/schemas"
if [[ -f "$schemas_src/gschemas.compiled" ]]; then
  mkdir -p "$schemas_dst"
  cp "$schemas_src/gschemas.compiled" "$schemas_dst/gschemas.compiled"
elif [[ -d "$schemas_src" && -x "$BIN_DIR/glib-compile-schemas.exe" ]]; then
  mkdir -p "$schemas_dst"
  cp "$schemas_src"/*.xml "$schemas_dst/"
  "$BIN_DIR/glib-compile-schemas.exe" "$schemas_dst"
fi

# Stage icon themes (Adwaita provides toolbar/folder symbolic icons).
if [[ -d "$PREFIX/share/icons/Adwaita" ]]; then
  mkdir -p "$OUT_DIR/share/icons"
  cp -a "$PREFIX/share/icons/Adwaita" "$OUT_DIR/share/icons/Adwaita"
fi
if [[ -f "$PREFIX/share/icons/hicolor/index.theme" ]]; then
  mkdir -p "$OUT_DIR/share/icons/hicolor"
  cp "$PREFIX/share/icons/hicolor/index.theme" "$OUT_DIR/share/icons/hicolor/index.theme"
fi

# Stage Fontconfig and GTK 3 configuration files.
if [[ -d "$PREFIX/etc/fonts" ]]; then
  mkdir -p "$OUT_DIR/etc"
  cp -a "$PREFIX/etc/fonts" "$OUT_DIR/etc/fonts"
fi
if [[ -d "$PREFIX/etc/gtk-3.0" ]]; then
  mkdir -p "$OUT_DIR/etc"
  cp -a "$PREFIX/etc/gtk-3.0" "$OUT_DIR/etc/gtk-3.0"
fi

# Verification checks.
fail=0

if (( ${#missing[@]} > 0 )); then
  echo "error: unresolved non-system DLL dependencies:" >&2
  for dep in "${!missing[@]}"; do
    echo "  - $dep" >&2
  done | sort >&2
  fail=1
fi

required_globs=(
  "paragraph.exe"
  "libcairo-*.dll"
  "libfreetype-*.dll"
  "libfontconfig-*.dll"
  "libgdk-3-*.dll"
  "libgtk-3-*.dll"
  "libsqlite3-*.dll"
  "libglib-2.0-*.dll"
  "libgobject-2.0-*.dll"
  "libpango-1.0-*.dll"
  "libpangocairo-1.0-*.dll"
  "libgdk_pixbuf-2.0-*.dll"
  "share/glib-2.0/schemas/gschemas.compiled"
  "share/icons/Adwaita/index.theme"
  "etc/fonts/fonts.conf"
  "lib/gdk-pixbuf-2.0/*/loaders.cache"
)

for pattern in "${required_globs[@]}"; do
  matches=( "$OUT_DIR"/$pattern )
  if [[ ! -e "${matches[0]}" ]]; then
    echo "error: required bundle entry missing: $pattern" >&2
    fail=1
  fi
done

for cache in "$OUT_DIR"/lib/gdk-pixbuf-2.0/*/loaders.cache; do
  [[ -f "$cache" ]] || continue
  if grep -qiE 'msys64|mingw64' "$cache"; then
    echo "error: hardcoded MSYS2 prefix left in $cache" >&2
    fail=1
  fi
  echo "Staged $cache sample:"
  awk '!/^[[:space:]]*($|#)/ { print "  " $0; if (++n == 5) exit }' "$cache"
done

if (( fail != 0 )); then
  exit 1
fi

echo "Bundled ${#copied[@]} DLL(s) into $OUT_DIR"
