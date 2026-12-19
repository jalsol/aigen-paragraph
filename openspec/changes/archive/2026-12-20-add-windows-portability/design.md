# Design

## Context

See [proposal.md](proposal.md) for motivation. The codebase is small and already largely cross-platform:

- `lib/paragraph_workspace` (`workspace.ml`, `store.ml`, `markdown_doc.ml`, `gen_migrations.ml`) uses only `core`, `sqlite3`, `cmarkit`, and OCaml `Stdlib`. `sqlite3` handles UTF-8 paths on Windows natively, and `export_entries` prefixes note filenames with `<id>-`, avoiding Windows reserved device names (`CON`, `NUL`, etc.).
- `bin/` uses `lablgtk3` + `cairo2` with cross-platform Pango font families (`"Sans"`, `"monospace"`), inline XPM window icon data, and standard `` `CONTROL `` accelerators.
- All Unix-only blockers live in:
  1. `dune-project`, `bin/dune`, `test/dune` (declaring `core_unix`, which has `os != "win32"` in opam; also out of sync with `paragraph.opam`).
  2. `bin/ui_helpers.ml` (`Sys_unix.file_exists_exn`, `Sys_unix.ls_dir`, `Core_unix.mkdir`, `Core_unix.unlink`, `Core_unix.uname`, `Core_unix.fork`/`dup2`/`exec`/`/dev/null`, XDG/`HOME`-only `database_path`, and unnormalized `Filename.concat root rel` in `sync_notes_folder`).
  3. `test/store_test.ml` (`Filename_unix.temp_file`, `Core_unix.unlink`).
  4. `.github/workflows/ci.yml` (Ubuntu-only job) and `README.md` (Linux-only instructions).

Observed toolchain facts:
- OCaml is `>= 5.4.0`, so `Stdlib.Sys.mkdir`, `Stdlib.Sys.readdir`, `Stdlib.Sys.file_exists`, `Stdlib.Sys.remove`, and `Stdlib.Filename.temp_file` are all available without `core_unix`.
- Opam metadata confirms `core`, `ppx_jane`, `lablgtk3`, `cairo2`, `sqlite3`, and `cmarkit` have no `os != "win32"` constraint, whereas `core_unix` explicitly excludes `win32`.

## Goals / Non-Goals

**Goals:**
- Build and pass `dune runtest` cleanly on native Windows (MSYS2 `MINGW64` + opam) as well as Linux and macOS.
- Zero `core_unix` dependency anywhere in the repository, with `paragraph.opam` kept in sync with `dune-project`.
- Safe, Unicode-capable, shell-free folder and URL launching on Windows with real error reporting.
- Correct note-folder mirroring across both `/` and `\` path separators.
- Pure, unit-tested path logic exercisable on Linux CI without needing a Windows runner for every assertion.

**Non-Goals:**
- Prebuilt Windows installers or standalone DLL-bundled release zip artifacts.
- Porting the Xvfb + AT-SPI + X11/XTest E2E suite (`test/e2e/`) to Windows.
- Changing `Markdown_doc.export_entries`'s logical `/` relative path output (tested in `test/markdown_doc_test.ml`).
- Changing the database schema or SQLite journaling mode.

## Decisions

### 1. Drop `core_unix` in favor of OCaml `Stdlib` + `unix`
- **Choice**: Remove `core_unix` from `dune-project`, `bin/dune`, and `test/dune`; regenerate `paragraph.opam`. Replace:
  - `Sys_unix.file_exists_exn` → `Stdlib.Sys.file_exists`
  - `Sys_unix.ls_dir` → `Stdlib.Sys.readdir dir |> Array.to_list`
  - `Core_unix.mkdir ~perm:0o700` → `Stdlib.Sys.mkdir path 0o700` (guarded against `Sys_error` when `Sys.file_exists path` becomes true, and stopping recursion when `String.equal (Filename.dirname path) path` for Windows drive roots like `C:\`)
  - `Core_unix.unlink` → `Stdlib.Sys.remove`
  - `Filename_unix.temp_file` → `Stdlib.Filename.temp_file`
  - Add `unix` (bundled with OCaml, supported on Windows and POSIX) only to `bin/dune` for POSIX process launching and `Unix.openfile` / `Unix.create_process` (no `fork`).
- **Alternatives considered**:
  - Keeping `core_unix` behind a Dune `(select ...)` shim: still fails `opam install . --deps-only` on Windows because `core_unix` is unavailable there.
  - Using `Core` only without `unix`: on POSIX we still want to spawn `xdg-open`/`open` cleanly without shell parsing (`Sys.command` invokes `/bin/sh`).

### 2. Pure `lib/platform_paths.ml` module for testable path logic
- **Choice**: Add a tiny pure module `Platform_paths` (zero I/O, zero `Unix`, zero GTK) to `paragraph_workspace` exposing:
  - `resolve_database_path : is_win32:bool -> is_relative:(string -> bool) -> concat:(string -> string -> string) -> getenv:(string -> string option) -> string`
    - Precedence when `PARAGRAPH_DB` is unset/empty:
      - Windows (`is_win32 = true`): `LOCALAPPDATA` (if non-relative) → `APPDATA` (if non-relative) → `concat USERPROFILE "AppData\\Local"` (if `USERPROFILE` non-relative) → `concat HOME ".local\\share"` (if `HOME` non-relative); raise `Failure` with a clear message if none is set.
      - POSIX (`is_win32 = false`): `XDG_DATA_HOME` (if non-relative) → `concat HOME ".local/share"`.
    - Returns `concat (concat base "paragraph") "workspace.sqlite3"`.
  - `join_relative_path : concat:(string -> string -> string) -> base:string -> rel:string -> string`
    - Splits `rel` on `'/'`, skips empty segments (and handles optional `'\\'`), and folds with `concat` so `areas/1-foo.md` joins to `<base>\areas\1-foo.md` on Windows and `<base>/areas/1-foo.md` on POSIX.
- **Why in `lib/`**: Dune inline/expect tests run inside libraries, not executables. Keeping `Platform_paths` pure preserves `lib/paragraph_workspace`'s display- and OS-independent architecture while letting Linux CI directly verify Windows path resolution and separator normalization.
- **Alternatives considered**:
  - Calling `Glib.get_user_data_dir ()` inside `bin/ui_helpers.ml`: ties path resolution to GLib initialization and cannot be unit-tested cleanly on Linux for Windows behavior.
  - Leaving helpers inline in `bin/ui_helpers.ml`: untestable via `ppx_expect`.

### 3. Cross-platform `open_target` with Win32 `ShellExecuteW` stub
- **Choice**: Add `bin/platform_stubs.c` compiled into `paragraph.exe` via `(foreign_stubs (language c) (names platform_stubs))` in `bin/dune`:
  - Under `#ifdef _WIN32`: implement `paragraph_shell_open(value v_target)` that converts the UTF-8 OCaml string to UTF-16 via `MultiByteToWideChar(CP_UTF8, ...)`, invokes `ShellExecuteW(NULL, L"open", wide_target, NULL, NULL, SW_SHOWNORMAL)`, frees the buffer, and returns an `int` result code (or error code when `(INT_PTR)res <= 32`). Link `-lshell32` conditionally on Windows (e.g., via Dune `configurator` or `(c_library_flags (:include ...))` or `(:standard)` with Dune's `os_type` selector / `discover.ml`).
    - Actually check: using `dune` `discover.ml` or `os_type`? Note `dune`'s built-in `(enabled_if ...)` or a small `bin/config/discover.ml`? Wait — simplest reliable approach in Dune 3.x: `bin/platform_stubs.c` compiles as an almost-empty stub on non-Windows (`#ifdef _WIN32 ... #else ... #endif`) and a 15-line `bin/dune` `(rule ...)` checks `%{os_type}` (or `configurator`) to emit `(-lshell32)` on `Win32` and `()` elsewhere, avoiding any extra package dependency (`dune-configurator` is already transitive via `cairo2`/`sqlite3`, or plain `ocaml` script inspecting `Sys.win32` needs zero extra deps!).
  - On POSIX (`Sys.win32 = false`): detect macOS (`open`) vs Linux/other (`xdg-open`) using `Sys.os_type` / checking `uname` via `Unix.open_process_in` (or `Sys.getenv_opt` / `Sys.file_exists "/usr/bin/open"`? Better: read a single line from `Unix.open_process_in "uname -s"`, falling back to `"xdg-open"` on error), then spawn `[| prog; target |]` with `Unix.create_process` with stdin/stdout/stderr redirected to `/dev/null` and close our copy of `/dev/null` immediately. Avoid `Unix.fork` / double-fork completely. Wait: on POSIX, should we reap the child PID to avoid zombies? On Linux/macOS, `xdg-open`/`open` typically exits quickly, or a background `Thread` / `GMain.Timeout` polling `Unix.waitpid [ WNOHANG ] pid`? Better yet: register a one-shot/periodic `GMain.Timeout.add` reaper for spawned PIDs (or simply `ignore (Unix.waitpid [ Unix.WNOHANG ] pid)` on a short timer until reaped), so zero zombies leak and zero `fork` calls exist!
  - Note: on Windows, `open_target` calls `paragraph_shell_open` and raises `Failure` with the Windows error code if it returns an error (`<= 32`). Both `Settings_view` and `Markdown_view` already wrap `open_data_folder` / `open_notes_folder` / `open_uri` in `try ... with`.
- **Alternatives considered**:
  - `cmd.exe /c start "" <url>`: vulnerable to `&`, `|`, `^`, `%` parsing bugs in URLs and query strings, and risks flashing a console window.
  - `explorer.exe <path>`: works for folders, not for `https://` / `mailto:` URIs.
  - `gtk_show_uri_on_window` via a new C stub: would also work, but changes Linux behavior away from `xdg-open` and requires `gtk3` headers/flags in `bin/dune` plus converting paths to `file://` URIs. `ShellExecuteW` handles both paths and URIs directly on Windows with only `-lshell32` (a standard Windows system library).

### 4. Windows `is_relative` nuance in `Platform_paths`
- On Linux, `Stdlib.Filename.is_relative "C:\\Users\\Alex"` returns `true` (because Linux `Filename` uses POSIX rules). In `Platform_paths.resolve_database_path`, the production caller passes `Stdlib.Filename.is_relative` and `Stdlib.Filename.concat`, while Windows unit tests pass a Windows-aware `is_relative` / `concat` helper matching OCaml's `Filename.Win32` semantics (checking drive letter `X:\`, `X:/`, or UNC `\\`). Wait: OCaml's `Stdlib.Filename` does not publicly expose `Filename.Win32`, so tests pass simple test doubles — and runtime always uses native `Stdlib.Filename.is_relative` / `Stdlib.Filename.concat` for the host OS!

### 5. Optional Windows GUI subsystem flag (`-mwindows`)
- In `bin/dune`, conditionally pass `-cclib -mwindows` on `Win32` (via the same small Dune rule checking `Sys.win32` / `%{os_type}`), so launching `paragraph.exe` from Windows Explorer does not open a stray black console window. Fatal DB startup errors are already presented via `GWindow.message_dialog` (`bin/paragraph.ml`).
- Trade-off: stdout/stderr are detached when launched from a shell on Windows unless redirected. Acceptable for a desktop GUI app (and easy to adjust if ever needed).

### 6. CI matrix in `.github/workflows/ci.yml`
- Keep `build-and-test` on `ubuntu-latest` unchanged (build, `dune runtest`, `opam lint`, `@test/e2e/e2e`).
- Add a separate `windows-build-and-test` job on `windows-latest` using `ocaml/setup-ocaml@v3` (or `msys2/setup-msys2@v2` `MINGW64` installing `mingw-w64-x86_64-gtk3`, `mingw-w64-x86_64-cairo`, `mingw-w64-x86_64-sqlite3`, `mingw-w64-x86_64-pkg-config`, `mingw-w64-x86_64-adwaita-icon-theme`), running `opam install . --deps-only --with-test --yes`, `opam exec -- dune build`, and `opam exec -- dune runtest`.
- Do NOT run `@test/e2e/e2e` on Windows.

## Risks / Trade-offs

- **[Risk] `lablgtk3` / `cairo2` build friction on Windows CI (`pkg-config`, MSYS2 DLLs, or OCaml 5.4.0 mingw64 switch setup)** → Mitigation: verify exact `opam` + MSYS2 package names during apply on a Windows runner (or flag if `ocaml/setup-ocaml@v3` needs `msys2/setup-msys2@v2` before `opam install`).
- **[Risk] `paragraph.opam` drift or `dune-project` `(lang dune 3.21)` mismatch** → Mitigation: regenerate `paragraph.opam` via Dune and run `opam lint --warn=-68 paragraph.opam`. Do not bump/downgrade `(lang dune 3.21)` unless required.
- **[Risk] Missing GTK DLLs or icons when running `paragraph.exe` outside MSYS2 shell on Windows** → Mitigation: document adding `C:\msys64\mingw64\bin` to `PATH` and installing `mingw-w64-x86_64-adwaita-icon-theme` in `README.md`.
- **[Risk] Non-UTF-8 / long paths on Windows** → Mitigation: `ShellExecuteW` uses UTF-16 (`CP_UTF8` conversion) rather than ANSI `ShellExecuteA`; `Stdlib.Sys.mkdir` and `Sqlite3.db_open` work on Windows paths with spaces and Unicode.
- **[Risk] POSIX child PID reaping when opening folders/URLs** → Mitigation: reap spawned PIDs non-blockingly via `Unix.waitpid [ Unix.WNOHANG ]` on a `GMain.Timeout` callback in `bin/ui_helpers.ml`, removing the timeout once the PID exits (and ignoring `ECHILD`).
- **[Risk] `test/store_test.ml` cleanup on Windows** → Mitigation: `Store.close` runs before `Stdlib.Sys.remove` inside `Exn.protect`; if Windows antivirus briefly holds a lock, note it stays safe and deterministic in normal runs since WAL mode is not enabled.

## Open Questions

- Exact `windows-latest` GitHub Actions wiring for `ocaml/setup-ocaml@v3` + `msys2/setup-msys2@v2` + `lablgtk3` (`conf-gtk3` depext mapping on OCaml 5.4.0): validate against a real Windows CI run during implementation; adjust only the CI YAML if `conf-gtk3` needs explicit `MSYSTEM=MINGW64` / `PKG_CONFIG_PATH`.
