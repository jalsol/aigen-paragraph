# Design

## Context

The app uses OCaml 5.4.0, Dune 3.21, Jane Street `core` / `core_unix`, `lablgtk3`, `cairo2`, and `sqlite3`. Features match the original C++ Paragraph app, and this change focuses on engineering quality, modularity, error safety, CI/packaging hygiene, and Linked Projects / delete / filtering UX.

## Decisions

### `Or_error.t` persistence API & named-column decoding

- Return `Or_error.t` from all fallible `Store` functions (`open_workspace`, `close`, `create`, `update`, `delete`, `save_resource`, `set_*`, `attach`, `detach`, `snapshot`, `load`, `attachments`, `get_setting`, `set_setting`).
- Build a `string -> int` column-index map once per query via `Sqlite3.column_name` so decoding reads by column name rather than brittle magic positions.
- Discover SQL migrations dynamically from `lib/migrations/NNN_*.sql` via `lib/gen_migrations.ml` (a Dune build rule generating `migrations.ml` at compile time, validating contiguous numbering from `1`). Adding a new migration requires only dropping a new `.sql` file with zero OCaml edits or runtime cwd dependencies.
- Execute pending migrations (`version > current`) sequentially inside one `BEGIN IMMEDIATE` transaction, recording each in `schema_migrations (version, name, applied_at)` and keeping `PRAGMA user_version` in sync. Schema v3 creates `app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)`.
- In `Store.open_workspace`, wrap error-path `Sql.db_close` in `try ignore (Sql.db_close db) with _ -> ()` so cleanup never masks the real open/migration error.

### Linear-time Workspace helpers & `lib/workspace.mli`

- Expose a crisp `lib/workspace.mli` with `Identity : Hashtbl.Key.S` so `bin/graph_view.ml` replaces `Hashtbl.Poly` with typed `Hashtbl.create (module Identity)`.
- Index projects by `area_id` and tasks by `project_id` with `Int64.Table` in `project_progress` and `area_summaries` for `O(N)` runtime.
- Add `delete_impact` returning human-readable counts of child/link rows affected by deleting a record, shared by the delete confirmation dialog and tests.

### Modular UI decomposition (`bin/`)

Break `bin/paragraph.ml` into small cohesive modules sharing one `App_state.t` value (no mutable `on_select` / `on_refresh` knots!):
- `app_state.ml`: DB handle, path, snapshot, selection, per-tab filters & search text, per-tab error strings, active theme, and targeted refresh registry (`mark_dirty` / `flush` per view).
- `ui_helpers.ml`: common GTK helpers, non-blocking calendar date picker, non-blocking delete confirmation dialog, enum selectors, tri-state filter button, search entry, context menu, and `open_data_folder` (detached double-fork closing stdio + `Core_unix.uname` OS detection).
- `list_views.ml`: shared table shell (header row, filter bar, search entry, error banner, empty-state with `Reset filters`, scroll-position preservation) parameterized across Areas, Projects, Tasks, and Resources.
- `workspace_view.ml`: Inbox, Next Actions, Project progress bars, Areas summary, Resources summary.
- `inspector_view.ml`: Record form, **Linked Projects** UX (count header, removable chip list with click-to-open and `×` unlink, live search input, Area-grouped scrollable checkbox list), Resource quick-open URL link, cross-navigation, ID/timestamps.
- `settings_view.ml`: Resolved DB path/folder and `Open Data Folder`.
- `paragraph.ml`: Tiny main entrypoint wiring window, XPM icon, menu bar with `Ctrl+Q`/`Ctrl+I` accelerators, persisted theme loading/saving, and tabs.

### Theme-aware graph & CSS

- Extend `Themes.palette` with `area_link : rgb` and `project_link : rgb` tuned for contrast on both light and dark themes.
- Draw parent ownership links solid and `project_resources` attachment links dashed (`Cairo.set_dash context [| 6.; 4. |]`).
- Extend CSS rules to cover `calendar`, `tooltip`, `dialog`, `scrollbar`, and `entry:focus`.

### Packaging & CI

- Fill `dune-project` metadata (`maintainers`, `authors`, `homepage`, `bug_reports`, `license "MIT"`? — wait, only set `license` if we keep it standard or omit license? Actually `opam lint` warns on missing `license`; add standard metadata matching git author `jalsol <nqtruong.1002@gmail.com>` and repo `https://github.com/jalsol/aigen-paragraph`, leaving `license` clear only if a LICENSE exists or using `"UNLICENSED"`? Wait: `opam lint` accepts `license` as SPDX; better let's check — don't invent a legal license without asking! Just set `maintainers`, `authors`, `homepage`, `bug_reports`, and note `warning 68: Missing field 'license'` if no `LICENSE` file exists, so we don't misattribute licensing!).
- Add `.github/workflows/ci.yml` running `dune build`, `dune runtest`, and `@test/e2e/e2e` on Ubuntu.
