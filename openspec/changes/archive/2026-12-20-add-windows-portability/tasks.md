# Tasks

## 1. Remove `core_unix` and align packaging metadata

- [x] 1.1 Remove `core_unix` from `dune-project`, replace `core_unix` / `core_unix.sys_unix` in `bin/dune` with `unix`, remove `core_unix` / `core_unix.filename_unix` from `test/dune`, and regenerate `paragraph.opam` via Dune; verify `paragraph.opam` has no `core_unix` entry and `opam lint --warn=-68 paragraph.opam` passes.
- [x] 1.2 Replace `Filename_unix.temp_file` and `Core_unix.unlink` in `test/store_test.ml` with `Stdlib.Filename.temp_file` and `Stdlib.Sys.remove`; verify `dune runtest` executes `store_test.ml` without `core_unix`.

## 2. Add pure cross-platform path helpers and unit tests

- [x] 2.1 Add `lib/platform_paths.mli` and `lib/platform_paths.ml` (registered in `lib/dune`) implementing `resolve_database_path` (`PARAGRAPH_DB` override, Windows `LOCALAPPDATA` → `APPDATA` → `USERPROFILE\AppData\Local` → `HOME\.local\share`, POSIX `XDG_DATA_HOME` → `HOME/.local/share`, ignoring relative values) and `join_relative_path` (normalizing `/` and `\` segments with the provided `concat`); verify `dune build lib/` succeeds with zero warnings and zero `Unix`/GTK dependencies in `lib/`.
- [x] 2.2 Add `test/platform_paths_test.ml` covering Windows `LOCALAPPDATA`, relative-path fallback to `APPDATA`, `USERPROFILE` fallback, `HOME` fallback, `PARAGRAPH_DB` override on both Windows and POSIX, POSIX `XDG_DATA_HOME`/`HOME` defaults, and `join_relative_path` with both `/` and `\` separators; verify `dune runtest` passes all new expect tests.

## 3. Replace POSIX-only filesystem and launcher code in `bin/`

- [x] 3.1 Add `bin/platform_stubs.c` implementing `paragraph_shell_open` (under `#ifdef _WIN32`, UTF-8 → UTF-16 via `MultiByteToWideChar` + `ShellExecuteW` returning status code; non-Windows fallback stub) and add a minimal Dune rule/flags setup in `bin/dune` to compile the stub and conditionally pass `-lshell32` and `-mwindows` only on `Win32`; verify `dune build bin/paragraph.exe` succeeds cleanly on the current host.
- [x] 3.2 Update `bin/ui_helpers.ml` to:
  - replace `Sys_unix.file_exists_exn` / `Core_unix.mkdir` with `Stdlib.Sys.file_exists` / `Stdlib.Sys.mkdir` and a root-equality recursion guard (`Filename.dirname path = path`), handling race-condition `Sys_error` when the directory already exists;
  - delegate `database_path ()` to `Platform_paths.resolve_database_path` using native `Stdlib.Filename.is_relative`, `Stdlib.Filename.concat`, and `Sys.getenv`;
  - update `sync_notes_folder` to use `Platform_paths.join_relative_path`, `Stdlib.Sys.readdir`, and `Stdlib.Sys.remove` so written paths and stale-file checks always match native separators;
  - replace `Core_unix.uname` + double-`fork` in `open_target` with `paragraph_shell_open` on `Stdlib.Sys.win32` (raising `Failure` when `ShellExecuteW` returns `<= 32` so `Settings` displays inline errors) and `Unix.create_process` with `/dev/null` redirection + non-blocking `GMain.Timeout` `waitpid [WNOHANG]` reaping on POSIX;
  verify `rg "Core_unix|Sys_unix|Filename_unix|core_unix" bin/ lib/ test/ dune-project paragraph.opam` returns no matches and `dune build` succeeds.

## 4. Add Windows CI and update documentation

- [x] 4.1 Add a `windows-build-and-test` job to `.github/workflows/ci.yml` targeting `windows-latest` with MSYS2 `MINGW64` GTK 3, Cairo, SQLite, `pkg-config`, and Adwaita icon theme packages, running `opam install . --deps-only --with-test --yes`, `opam exec -- dune build`, and `opam exec -- dune runtest` (leaving `@test/e2e/e2e` on `ubuntu-latest` only); verify the workflow YAML parses cleanly and check the CI run on Windows if available.
- [x] 4.2 Update `README.md` with native Windows (MSYS2 `MINGW64` + opam) build/run instructions, `%LOCALAPPDATA%\paragraph\workspace.sqlite3` default database path, DLL `PATH` and `adwaita-icon-theme` notes, and a clear note that `@test/e2e/e2e` is Linux/X11-only; verify documented commands and paths match `.github/workflows/ci.yml` and `lib/platform_paths.ml`.

## 5. Integration verification

- [x] 5.1 Run `dune build`, `dune runtest`, `opam lint --warn=-68 paragraph.opam`, and (on Linux) `dune build @test/e2e/e2e`; verify every command exits 0 and confirm no regression in Settings folder opening, preview link opening, or note-folder mirroring.

## Workflow follow-up

- Validate the `windows-build-and-test` GitHub Actions job on a real `windows-latest` runner and adjust MSYS2/opam environment setup in `.github/workflows/ci.yml` if `conf-gtk3` or `lablgtk3` requires explicit `MSYSTEM=MINGW64` / `PKG_CONFIG_PATH`.
- Archive `add-windows-portability` once CI and review requirements are satisfied.
