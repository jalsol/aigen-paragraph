# Implementation tasks

## 1. Core library hardening (`lib/`)

- [x] 1.1 Add `lib/workspace.mli`, `Identity` module (`Hashtbl.Key.S`), `delete_impact`, `matches_search`, and `O(N)` `project_progress` / `area_summaries` in `lib/workspace.ml`.
- [x] 1.2 Refactor `lib/store.mli` and `lib/store.ml` to return `Or_error.t`, decode rows by column name, guard error-path `db_close`, add file-driven build-time embedded SQL migrations (`lib/migrations/*.sql` + `lib/gen_migrations.ml`) with `schema_migrations` and `app_settings`, and add `get_setting` / `set_setting`.
- [x] 1.3 Update and expand `test/workspace_test.ml` and `test/store_test.ml` for `Or_error` API, `v1 -> v2 -> v3` migration, `app_settings`, future schema rejection, `delete_impact`, search matching, and column-order independence.

## 2. Themes, Graph & Packaging

- [x] 2.1 Add theme-aware `area_link` / `project_link` colors and broader GTK CSS rules (calendar, dialog, tooltip, scrollbar, focus) in `bin/themes.ml`.
- [x] 2.2 Update `bin/graph_view.ml` to replace `Hashtbl.Poly` with `Hashtbl.create (module Identity)`, draw theme-aware links, and render `project_resources` attachments dashed.
- [x] 2.3 Fix `dune-project` metadata (`opam lint` error 23), regenerate `paragraph.opam`, add `.github/workflows/ci.yml`, and refresh `README.md`.

## 3. UI decomposition & UX upgrades (`bin/`)

- [x] 3.1 Create `bin/app_state.ml` with explicit state, per-tab filters/search/errors, theme persistence via `Store`, and targeted refresh callbacks.
- [x] 3.2 Create `bin/ui_helpers.ml` with detached double-fork `open_data_folder` (`Core_unix.uname` OS detection), non-blocking date picker, non-blocking delete confirmation dialog with impact preview, and shared controls.
- [x] 3.3 Create `bin/list_views.ml` unifying the four record tables with search entries, tri-state filters, empty-state `Reset filters`, preserved scroll positions, and inline `Or_error` handling/revert.
- [x] 3.4 Create `bin/workspace_view.ml`, `bin/inspector_view.ml` (upgraded **Linked Projects** chips + search + Area-grouped scrollable picker + Resource URL quick-open), and `bin/settings_view.ml`.
- [x] 3.5 Slim `bin/paragraph.ml` to a clean entrypoint with `Ctrl+Q` / `Ctrl+I` accelerators and persisted theme restore on startup.

## 4. Verification

- [x] 4.1 Verify `dune build`, `dune runtest`, and `opam lint` pass cleanly in switch `paragraph-5.4`.
- [x] 4.2 Extend `test/e2e/desktop.py` to cover minimap click-to-pan, delete confirmation cancel & confirm, UI delete failure rollback, inline toggle error revert, Linked Projects search/chips, list search & `Reset filters`, empty-name/bad-date validation, dark-theme link contrast, and theme persistence across restart; run `dune build @test/e2e/e2e`.
