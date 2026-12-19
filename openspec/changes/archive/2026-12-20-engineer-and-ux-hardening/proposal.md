# Proposal

## Why

After completing core parity and visual polish, the repository still carries structural debt that makes changes harder and introduces subtle bugs: a 1,163-line monolithic `bin/paragraph.ml`, full five-tab widget rebuilds on every interaction, an FD/zombie leak in `open_data_folder`, exception-based persistence instead of `Or_error.t`, unbranded `lib/workspace.ml` without an `.mli`, positional SQL column decoding, `O(N^2)` summary helpers, `Hashtbl.Poly`, hardcoded dark-theme graph edge colors, unpersisted themes, instant unconfirmed deletion, and flat Linked Projects checkboxes that scale poorly. Addressing all of these improves reliability, maintainability, and daily UX together.

## What Changes

- **Bug fixes & hygiene**:
  - Fix `open_data_folder` FD and zombie leak with a detached double-fork (no shell, closed stdio) and `Core_unix.uname` OS detection.
  - Prevent `close db` from masking the original error in `Store.open_workspace`.
  - Add theme-aware graph edge colors and distinguish attachment links (dashed) from ownership links (solid); style calendars, dialogs, tooltips, scrollbars, and separators in CSS.
  - Replace `Hashtbl.Poly` in `bin/graph_view.ml` with typed `Hashtbl.create (module Identity)`.
  - Fix `dune-project` / `paragraph.opam` metadata so `opam lint` passes, add GitHub Actions CI (`.github/workflows/ci.yml`), and refresh `README.md`.
- **Core library hardening (`lib/`)**:
  - Add `lib/workspace.mli`, expose `Identity` (`Hashtbl.Key.S`), add `delete_impact` preview helper, and rewrite `area_summaries`/`project_progress` to `O(N)` with `Map`/`Hashtbl`.
  - Switch `Store` API to `Or_error.t` (eliminating brittle exception catch-alls in the UI), adopt column-name-based row decoding, and introduce a step-based migration runner (`v1 -> v2 -> v3`) adding `app_settings` for persisted theme selection.
- **UI decomposition & targeted refresh (`bin/`)**:
  - Split `bin/paragraph.ml` into focused modules: `app_state.ml`, `ui_helpers.ml`, `list_views.ml`, `workspace_view.ml`, `inspector_view.ml`, `settings_view.ml`, and a lean `paragraph.ml` entrypoint.
  - Replace full-tree rebuilds on every filter toggle with targeted tab refreshes that preserve scroll positions and per-tab error banners.
- **UX upgrades**:
  - **Linked Projects picker** on Resource inspector: removable linked project chips (with jump-to-project and `×` unlink), search box, Area-grouped scrollable picker, and count badge (`Linked projects (N)`).
  - **Delete confirmation dialog** (non-blocking) showing what gets unassigned before deleting, with `Cancel` and `Delete`.
  - **Resource inspector quick-open URL button** when `Type = URL` and `Source` is valid.
  - **Per-tab text search** and **empty-state hint with `Reset filters` button** on all four list tabs.
  - **Menu keyboard accelerators** (`Ctrl+Q` quit, `Ctrl+I` toggle inspector) and **persisted theme selection** across restarts.
- **Hardened verification**:
  - Expand unit/expect tests for `Or_error`, schema `v1 -> v2 -> v3` migration, `app_settings` theme persistence, unknown/future schema rejection, column-order-independent decoding, and `delete_impact`.
  - Expand desktop E2E tests for minimap panning, delete confirmation cancel/confirm, UI delete failure rollback, inline toggle error revert, linked-project search/chips, list search/Reset filters, empty-name/bad-date validation, dark-theme link contrast, and theme persistence across restart.

## Capabilities

### New Capabilities

### Modified Capabilities

- `workspace-records`: Adds delete confirmation with impact preview, improved Linked Projects UX (removable chips, search, Area grouping), list text search with empty-state reset, Resource inspector URL quick-open, `Or_error`-backed recovery, and schema v3 (`app_settings`) migration.
- `app-shell`: Adds persisted theme selection across restarts, keyboard accelerators (`Ctrl+Q`, `Ctrl+I`), safe detached folder launching, and expanded theme CSS coverage.
- `relationship-graph`: Adds theme-aware edge colors and dashed styling for project-resource attachments.

## Impact

- `lib/workspace.mli`, `lib/workspace.ml`, `lib/store.mli`, `lib/store.ml`: Clean interface, `Or_error.t` API, `O(N)` summaries, named-column decoding, step migrations `v1 -> v2 -> v3`, `app_settings`.
- `bin/`: Decomposed into `app_state.ml`, `ui_helpers.ml`, `list_views.ml`, `workspace_view.ml`, `inspector_view.ml`, `settings_view.ml`, `graph_view.ml`, `themes.ml`, `paragraph.ml`.
- `dune-project`, `paragraph.opam`, `.github/workflows/ci.yml`, `README.md`, `test/workspace_test.ml`, `test/store_test.ml`, `test/e2e/desktop.py`.
- No new runtime OCaml dependencies required.
