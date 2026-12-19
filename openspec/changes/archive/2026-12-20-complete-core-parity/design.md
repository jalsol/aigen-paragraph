# Design

## Context

The baseline OCaml rewrite uses `core`, `lablgtk3`, `cairo2`, and `sqlite3` with explicit transactional saves, foreign-key enforcement, and display-independent workspace rules in `lib/workspace.ml`. This design extends that foundation for core feature parity with `YangTuanAnh/paragraph_cpp` while avoiding unnecessary churn.

## Goals / Non-Goals

- **Goals**: Complete schema v2 with safe v1 -> v2 migration, non-destructive transactional deletion, typed metadata enums, calendar date picking, table views with tri-state filters and inline edits, Workspace summary parity, clickable URLs, and inspector cross-navigation.
- **Non-Goals**: Visual themes, menu bar, Settings tab, graph minimap/coloring, and window icon (deferred to the follow-up polish change). Markdown notes editor, dedicated Archived tab, and local file opening remain out of scope because they are stubs/TODOs upstream.

## Decisions

### Schema v2 with lossless v1 -> v2 migration

Bump `PRAGMA user_version` to `2` in `lib/store.ml`:
- `areas`: add `done INTEGER NOT NULL DEFAULT 0`, `archived INTEGER NOT NULL DEFAULT 0`, `start_date TEXT`, `due_date TEXT`, `created_at TEXT NOT NULL DEFAULT (datetime('now'))`, `updated_at TEXT NOT NULL DEFAULT (datetime('now'))`.
- `projects`: add `done INTEGER NOT NULL DEFAULT 0`, `created_at TEXT NOT NULL DEFAULT (datetime('now'))`, `updated_at TEXT NOT NULL DEFAULT (datetime('now'))`.
- `tasks`: add `created_at TEXT NOT NULL DEFAULT (datetime('now'))`, `updated_at TEXT NOT NULL DEFAULT (datetime('now'))`.
- `resources`: add `archived INTEGER NOT NULL DEFAULT 0`, `created_at TEXT NOT NULL DEFAULT (datetime('now'))`, `updated_at TEXT NOT NULL DEFAULT (datetime('now'))`.
- Note: SQLite's `ALTER TABLE ... ADD COLUMN` does not allow non-constant defaults like `datetime('now')` on older SQLite versions; use `DEFAULT ''` during `ALTER TABLE` followed by `UPDATE <table> SET created_at = datetime('now'), updated_at = datetime('now') WHERE created_at = ''` inside the single migration transaction! Fresh v2 tables use `DEFAULT (datetime('now'))` directly.
- Every `UPDATE` sets `updated_at = datetime('now')`.
- Store `urgency`, `energy`, and `resource_type` as canonical `TEXT` labels (e.g. `"None"`, `"Low"`, `"Medium"`, `"High"`). Parsing in `Workspace` normalizes legacy/case variants (`""` -> `None`, `"url"` -> `Url`, `"Low"` -> `Low`, etc.) and defaults unknown strings to `None`. That keeps v1 databases readable without rewriting existing values destructively.

### Non-destructive transactional deletion

`Store.delete db (kind, id)` executes inside `transaction db`:
- `Area`: nullify `projects.area_id` and `resources.area_id` where equal to `id`, then delete from `areas`.
- `Project`: nullify `tasks.project_id` where equal to `id`, delete matching rows from `project_resources`, then delete from `projects`.
- `Resource`: delete matching rows from `project_resources`, then delete from `resources`.
- `Task`: delete from `tasks`.
Verify `Sql.changes db = 1` on the primary `DELETE`; otherwise raise `Store.Error "Record no longer exists"` so the transaction rolls back.

### Typed enums and pure Workspace helpers

In `lib/workspace.ml`:
- Add variants `urgency`, `energy`, `resource_type` with `all`, `to_string`, `label`, `short_label`, `tooltip`, and `of_string` helpers.
- Add `tri_state = All | No | Yes` with `next_tri_state`, `tri_state_label`, and `matches_tri_state`.
- Add `area_summary` (unarchived area, count of unarchived projects in it, count of unarchived tasks in those projects).
- Add `workspace_resources` (unarchived resources assigned to an unarchived area, paired with that area).
- Keep all filtering, progress, summary, and enum parsing pure and expect-tested in `test/workspace_test.ml`.

### Targeted inline updates preserve concurrent edits

In addition to `Store.update` (full record save from the inspector), keep `Store.complete_task` and add `Store.set_task_completed db task_id completed` and small field-update helpers (`set_area_flag`, `set_project_flag`, `set_task_flag`, `set_task_urgency`, `set_task_energy`, `set_resource_flag`, `set_resource_type`) so clicking a checkbox or inline dropdown doesn't overwrite concurrent inspector edits.

### GTK tables, calendar picker, and context menus

- Use `GPack.table` / `GPack.grid` for the four list tabs with labeled header rows and real GTK widgets per cell (buttons, check buttons, combo boxes, `GButton.link_button` for valid URL resources). Right-click menus use `GMenu.menu` triggered on button press event `button = 3`.
- For date fields, keep the `YYYY-MM-DD` `GEdit.entry` and place a `"Pick..."` button beside it that opens a modal `GWindow.dialog` containing `GMisc.calendar` with **OK**, **Clear**, and **Cancel** buttons, writing the chosen date back to the entry.
- Note on AT-SPI / desktop E2E stability: keep explicit `Save` button behavior, label combo boxes and date entries cleanly with mnemonic labels, and give Workspace task checkboxes clear names like `"Done <task>"` so automated tests and screen readers can target them unambiguously.

## Risks / Trade-offs

- **SQLite version compatibility on `ALTER TABLE`**: mitigated by adding timestamp columns with `DEFAULT ''` and backfilling inside the migration transaction.
- **Wide Tasks table in 1100px window**: put each tab inside `GBin.scrolled_window ~hpolicy:\`AUTOMATIC ~vpolicy:\`AUTOMATIC` so columns remain usable on narrower panes.
- **URL link activation in headless tests**: `GButton.link_button` renders cleanly and is clickable on desktop without breaking headless AT-SPI; only use `link_button` when `resource_type = Url` and `source` starts with `http://` or `https://` (or `mailto:`), falling back to a plain label otherwise so malformed strings don't emit GTK warnings.
