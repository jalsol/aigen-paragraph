# Proposal

## Why

The initial OCaml rewrite covers basic record creation, editing, multi-project resource links, Inbox/Next Actions triage, and the relationship graph, but omits core working features present in the original C++ Paragraph app: deleting records, completion/archive/date fields on areas, projects, and resources, typed task/resource metadata, list filtering and inline edits, calendar date picking, Workspace overview sections for areas and resources, clickable URLs, and cross-navigation between related records in the inspector. Adding these closes the functional gap while preserving our transactional Save model, foreign-key integrity, and `Inbox = true` default.

## What Changes

- **Record deletion (non-destructive)**: Add transactional deletion for Areas, Projects, Tasks, and Resources via the inspector and row context menus. Deleting an Area or Project sets child `area_id`/`project_id` references to `NULL` and removes `project_resources` join rows so child records remain intact.
- **Complete record schema (v1 -> v2 migration)**:
  - Areas gain `completed`, `archived`, `start_date`, and `due_date`.
  - Projects gain `completed`.
  - Resources gain `archived`.
  - All four record tables track `created_at` and `updated_at` timestamps managed by SQLite.
- **Typed metadata enums and dropdowns**: Replace free-text `urgency`, `energy`, and `resource_type` strings with structured enums matching upstream Paragraph (`Urgency`: None/Low/Medium/High; `Energy`: None/Trivial-3m/Easy-1h/Medium-3h/Hard-1d/Challenging-3d/Breakdown-1w/Appointment; `ResourceType`: None/File/Folder/URL/Article/Video/Book/Document/Other). Existing v1 free-text values migrate losslessly when recognized and default to `None` otherwise.
- **Calendar date picker**: Add a GTK calendar date picker (with Clear) beside each `YYYY-MM-DD` date field while keeping the text entry synchronized for keyboard input.
- **List tab tables, filters, inline editing, and links**: Upgrade Areas, Projects, Tasks, and Resources tabs to multi-column tables with tri-state cycle filters (`All`/`No`/`Yes`), inline completion/inbox/archive toggles, inline enum pickers, clickable parent jump links, right-click Delete menus, and clickable hyperlinks for `URL` resources.
- **Workspace overview parity**: Add two-way completion checkboxes and urgency/energy indicators with tooltips to both Inbox and Next Actions, right-click Delete on task rows, visual progress bars for unarchived projects, an `Areas` summary section (`X projects · Y tasks`), and a `Resources` section (unarchived resources in unarchived areas).
- **Inspector cross-navigation**: Show clickable related records in the inspector (Area -> Resources, Projects, Tasks; Project -> Tasks; Task -> Project -> Area) plus read-only record ID and timestamps.
- Keep the explicit **Save** button (preserving transactional rollback and retry) and default new tasks to `inbox = true`.

## Capabilities

### New Capabilities

### Modified Capabilities

- `workspace-records`: Adds non-destructive record deletion, missing record fields (area status/dates, project completion, resource archive, timestamps), typed metadata enums, calendar date picking, list filters/tables/inline edits/parent links/URL opening, and inspector cross-navigation.
- `task-workspace`: Adds two-way completion toggles and metadata indicators across both Inbox and Next Actions, visual project progress bars, and Workspace summary sections for unarchived Areas and Resources.

## Impact

- `lib/workspace.ml`: Expanded record types, typed enums (`urgency`, `energy`, `resource_type`) with label/indicator/SQL conversion helpers, Workspace `area_summary` and `workspace_resources` helpers, and tri-state filter helpers.
- `lib/store.mli` / `lib/store.ml`: Schema v2 creation and v1 -> v2 migration transaction, timestamp columns, `delete`, and `set_task_completed` (plus safe single-field inline update helpers).
- `bin/paragraph.ml`: Table-based list tabs with filters and inline controls, two-column Workspace overview, calendar date picker helper, enum combo boxes, Delete controls with context menus, clickable URL links, and inspector cross-navigation.
- `test/workspace_test.ml`, `test/store_test.ml`, `test/e2e/desktop.py`: Updated expectations and new tests covering v1 -> v2 migration, deletion unassign behavior, typed enums, filters, inline updates, and cross-navigation.
- No new external dependencies required; all features use existing `core`, `lablgtk3`, and `sqlite3`.
