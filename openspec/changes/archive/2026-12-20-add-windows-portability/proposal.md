# Proposal

## Why

Paragraph currently depends on `core_unix` (which is marked `os != "win32"` in opam and cannot be installed on native Windows), POSIX-only process spawning (`fork`, `dup2`, `exec`, `/dev/null`, `uname`), XDG/`HOME`-only database path lookup, and forward-slash path comparisons when mirroring Markdown notes. Making Paragraph portable to native Windows (MSYS2/MinGW64 + opam) lets Windows users build, test, and run the desktop app with full feature parity alongside Linux and macOS.

## What Changes

- Remove the `core_unix` dependency (and `core_unix.sys_unix`, `core_unix.filename_unix`) from `dune-project`, `bin/dune`, `test/dune`, and regenerate `paragraph.opam` (which currently also omits `core_unix` out of sync with `dune-project`).
- Replace `Core_unix` / `Sys_unix` / `Filename_unix` calls in `bin/ui_helpers.ml` and `test/store_test.ml` with cross-platform OCaml 5.4 `Stdlib` (`Sys`, `Filename`) and `unix` / minimal platform-specific helpers.
- Add Windows-aware default workspace data directory resolution (`%LOCALAPPDATA%\paragraph\workspace.sqlite3`, falling back to `%APPDATA%`, `%USERPROFILE%\AppData\Local`, or `HOME` when unset) while preserving `PARAGRAPH_DB` overrides and existing XDG/`HOME` behavior on POSIX systems.
- Guard recursive directory creation (`mkdir`) against drive-root fixed points where `Filename.dirname path = path` (such as `C:\`).
- Replace POSIX-only `open_target` (`uname` + double-`fork` + `/dev/null` + `xdg-open`/`open`) with a cross-platform launcher: Win32 `ShellExecuteW` via a tiny `#ifdef _WIN32` C stub on Windows (handling Unicode paths, URLs safely without shell escaping, and returning errors on failure) and `xdg-open`/`open` via `Unix.create_process` on POSIX systems.
- Normalize exported note relative paths (converting logical `/` separators to OS-native separators) in `sync_notes_folder` so Windows does not treat newly written `.md` files as stale and immediately delete them.
- Keep `lib/paragraph_workspace` display-independent and add small pure, unit-tested helpers for path resolution and relative-path normalization, covered by `ppx_expect` tests in `test/`.
- Add a Windows build and unit-test CI job in `.github/workflows/ci.yml` (MSYS2 `MINGW64` with GTK 3, Cairo, SQLite, pkg-config, and Adwaita icons) while keeping the existing Xvfb/AT-SPI desktop E2E suite scoped to Linux/X11.
- Document native Windows build and runtime prerequisites (including DLL `PATH` and icon theme notes) in `README.md`.

## Capabilities

### New Capabilities

(None — existing capabilities cover data location, folder launching, note mirroring, and link opening.)

### Modified Capabilities

- `app-shell`: Extend workspace data directory resolution and system file-manager launching requirements to cover Windows defaults (`%LOCALAPPDATA%` with fallbacks) and native Windows error-reporting launches without requiring POSIX-only APIs.
- `markdown-editor`: Extend note-folder mirroring and preview URL-opening requirements to behave consistently across Windows and POSIX path separators and OS URL handlers.

## Impact

- **Dependencies & packaging**: `dune-project`, `paragraph.opam`, `bin/dune`, `test/dune` (drop `core_unix`; add `unix` and conditional Windows link flag/stub config for `bin/platform_stubs.c`).
- **Source code**: `lib/platform_paths.ml` / `.mli` (or pure helper module in `lib/`), `lib/dune`, `bin/ui_helpers.ml`, `bin/platform_stubs.c`, `test/store_test.ml`, and new unit tests in `test/`.
- **CI & docs**: `.github/workflows/ci.yml`, `README.md`.
- **Non-goals**: Prebuilt Windows installers (MSI/InnoSetup), bundled DLL distribution archives, and porting the Linux Xvfb/AT-SPI E2E suite to Windows. Existing `export_entries` logical `/` output remains unchanged for compatibility.
