# Paragraph in OCaml

**An AI-generated OCaml rewrite of Paragraph.** This native desktop app organizes tasks and reference material using Jane Street Core, GTK 3, Cairo, and SQLite.

The rewrite is based on Yang Tuan Anh’s original C++ application. [Original Paragraph (C++)](https://github.com/YangTuanAnh/paragraph_cpp)

## How it was built

- **Planning** used the OpenSpec skills with **GPT-6.2 Astra (high)**.
- **Implementation** used **GPT-6.2 Sol (light)**.
- **Refinement & polish** (tab theming, hierarchy indicator, spec archiving, and screenshots) used **Gemini 4 Helium (high)**.

## Screenshots

### Task workspace

![Paragraph's Workspace tab showing the Inbox, Next Actions, project progress, and a task inspector](docs/screenshots/workspace.png)

### Markdown editor

![Paragraph's Editor tab in split mode with the icon-only formatting toolbar, rendered Markdown preview, and synced task inspector](docs/screenshots/editor.png)

### Relationship graph

![Paragraph's Graph tab showing a shared resource linked to two projects, with the resource inspector open](docs/screenshots/graph.png)

## Features

- **Workspace overview**: Two-column layout with **Inbox** and **Next Actions** (two-way completion toggles, urgency/energy indicators with tooltips, right-click delete), **Project progress** bars, active **Areas** summaries (`projects • tasks`), and active **Resources**.
- **Areas, Projects, Tasks, and Resources tables**: Multi-column tables with live text search (matching `name`, `notes`, and record-specific fields), tri-state filters (`Done`, `Inbox`, `Archived`), empty-state **Reset filters**, inline status and enum updates with rollback on failure, clickable parent jump links, right-click context menus, and clickable hyperlinks for `URL` resources.
- **Inspector & Linked Projects**: Structured selectors for Urgency, Energy, and Resource Type; `YYYY-MM-DD` date entries paired with a calendar picker; **Linked projects** with count badge, removable project chips, live search, and area-grouped picker; cross-navigation (Area -> Resources/Projects/Tasks; Project -> Tasks; Task -> Hierarchy); quick-open URL links; record ID and timestamps; and **Delete** confirmation with impact preview.
- **Relationship graph**: Type color-coded node cards (Area, Project, Task, Resource), theme-aware edges (solid ownership links, dashed project-resource attachment links), drag repositioning with **Reset layout**, and a pannable minimap.
- **Markdown editor & notes**: All four record types (`Area`, `Project`, `Task`, `Resource`) support persisted Markdown `notes` (schema v4, parsed via `cmarkit` with CommonMark + GFM tables, strikethrough, task lists, and autolinks). A compact `Edit | Preview` editor with **Expand** lives inside the Inspector sidebar, sharing a live buffer with the dedicated **Editor** tab (`Edit | Split | Preview`, icon-only formatting toolbar, clickable validated `http(s)`/`mailto:` links, explicit `Save` / `Ctrl+S`, `*Unsaved` indicator, inline error recovery, and `Save | Discard | Cancel` guards on record switch and window close). Saved non-empty notes are mirrored as `.md` files under `<data_dir>/notes/{areas,projects,tasks,resources}/` and can be opened directly in the file manager via **Open Notes Folder** (`Settings` or `Editor` tab).
- **Menu bar, themes & Settings**: `File -> Save Notes` (`Ctrl+S`), `File -> Quit` (`Ctrl+Q`), `Window -> Inspector` (`Ctrl+I`), 13 persisted color themes (`Light`, `Dark`, `Classic`, `Spectrum`, `Forest Green`, `Amethyst`, `Sapphire`, `Amber Yellow`, `Crimson Vesuvius`, `Rose Quartz`, `Dracula`, `Catppuccin Mocha`, `Gruvbox Hard`) applied across widgets, editor/preview tags, and the graph canvas, startup window icon, and a **Settings** tab showing the database path and Markdown notes folder with **Open Data Folder** and **Open Notes Folder**.

## Getting started

The project is tested with OCaml 5.4.0 and Dune 3.21.

### Linux

Install the GTK 3, Cairo, and SQLite development packages for your distribution, then activate an OCaml 5.4.0 opam switch and run from the repository root:

```sh
opam switch create 5.4.0   # skip if you already have one
eval $(opam env)

opam install . --deps-only --with-test
dune build
dune exec paragraph
```

### Windows (MSYS2 MINGW64 + opam)

Install the native GTK 3, Cairo, SQLite, `pkg-config`, icon theme, and `windres` packages in an MSYS2 `MINGW64` shell, then build with opam:

```sh
pacman -S --needed \
  mingw-w64-x86_64-gtk3 \
  mingw-w64-x86_64-cairo \
  mingw-w64-x86_64-sqlite3 \
  mingw-w64-x86_64-pkg-config \
  mingw-w64-x86_64-adwaita-icon-theme \
  mingw-w64-x86_64-binutils

opam switch create 5.4.0   # skip if you already have one
eval $(opam env)

opam install . --deps-only --with-test
opam exec -- dune build
opam exec -- dune exec paragraph
```

When running the built `paragraph.exe` outside the MSYS2 `MINGW64` shell, add `C:\msys64\mingw64\bin` to `PATH` so Windows can locate the GTK 3, Cairo, and SQLite DLLs, or run `bash scripts/bundle_windows.sh` in the MSYS2 `MINGW64` shell to stage a self-contained folder under `dist/paragraph-windows-x86_64`. Keep `mingw-w64-x86_64-adwaita-icon-theme` and `mingw-w64-x86_64-librsvg` installed so toolbar and folder symbolic icons render.

### Prebuilt CI artifacts

Each GitHub Actions workflow run uploads `paragraph-linux-x86_64` (a `.tar.gz` containing the `paragraph` binary, `paragraph.png`, and `paragraph.desktop` with executable bits preserved) and `paragraph-windows-x86_64` (a self-contained folder containing `paragraph.exe`, the required MSYS2 MINGW64 runtime DLLs, and GTK/icon/schema/font data) under the run's **Artifacts** section.

## Architecture

- `lib/` (`paragraph_workspace`): Display-independent domain model (`workspace.mli`, `workspace.ml`) with `O(N)` summaries and delete impact analysis, Markdown lowering and toolbar edit helpers (`markdown_doc.mli`, `markdown_doc.ml`, backed by `cmarkit`), pure cross-platform path resolution and separator normalization (`platform_paths.mli`, `platform_paths.ml`), SQLite persistence (`store.mli`, `store.ml`) returning `Or_error.t` with column-name row decoding, and build-time embedded SQL migrations (`lib/migrations/*.sql` + `lib/gen_migrations.ml`).
- `bin/`: Modular GTK 3 / Cairo desktop UI (`app_icon.ml`, `app_state.ml`, `ui_helpers.ml`, `list_views.ml`, `workspace_view.ml`, `markdown_view.ml`, `inspector_view.ml`, `settings_view.ml`, `themes.ml`, `graph_view.ml`, `paragraph.ml`), plus a Win32 `ShellExecuteW` stub (`platform_stubs.c`) and Windows resource file (`paragraph.rc` referencing `assets/paragraph.ico`).

## Workspace data & migrations

Paragraph creates a database on first launch and migrates older schemas atomically via numbered SQL files in `lib/migrations/` (embedded at build time and tracked in `schema_migrations` alongside `PRAGMA user_version`). To add a schema migration, add the next `NNN_description.sql` file in `lib/migrations/`.

The default path is:
- **Linux / macOS**: `$XDG_DATA_HOME/paragraph/workspace.sqlite3`, or `~/.local/share/paragraph/workspace.sqlite3` when `XDG_DATA_HOME` is unset or relative.
- **Windows**: `%LOCALAPPDATA%\paragraph\workspace.sqlite3`, falling back to `%APPDATA%`, `%USERPROFILE%\AppData\Local`, or `$HOME/.local/share` when unset or relative.

To open a separate workspace, set `PARAGRAPH_DB` to a writable file path in an existing directory.

```sh
PARAGRAPH_DB=/tmp/paragraph-demo.sqlite3 dune exec paragraph
```

Importing databases from the original C++ application is outside scope.

## Testing

```sh
dune runtest
dune build @test/e2e/e2e
```

`dune runtest` runs Jane Street expect and inline tests covering workspace rules, typed enums, delete impact, search (including `notes`), Markdown lowering and toolbar helpers, `Or_error` persistence, `v1 -> v2 -> v3 -> v4` migrations, settings persistence, rollback on failed edits/notes updates/deletes, and unsupported schema rejection. The desktop suite launches Paragraph under Xvfb with a temporary database and exercises record editing, save/delete/inline failure rollback, calendar picking, Linked Projects search and chips, list search and Reset filters, Markdown notes sync/toolbar/preview/explicit save/unsaved guards, graph dragging/colors/minimap, theme persistence, and restarts.

The desktop suite (`@test/e2e/e2e`) is **Linux/X11-only** and requires `xvfb-run` with `xauth`, `dbus-run-session`, `at-spi2-registryd`, `xwininfo`, X11 and XTest libraries, a C compiler with X11 development headers, and Python 3 with PyGObject and the AT-SPI and GTK 3 introspection bindings. It uses `/usr/bin/python3` by default. Set `PARAGRAPH_TEST_PYTHON` to use another interpreter with those bindings.
