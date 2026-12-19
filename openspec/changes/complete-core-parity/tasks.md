# Implementation tasks

## 1. Domain model & Workspace logic

- [x] 1.1 Add `urgency`, `energy`, and `resource_type` variants with parsing, canonical string, display label, short indicator, and tooltip helpers in `lib/workspace.ml`.
- [x] 1.2 Extend `area` (`completed`, `archived`, `start_date`, `due_date`, timestamps), `project` (`completed`, timestamps), `task` (typed `urgency`/`energy`, timestamps), and `resource` (`archived`, typed `resource_type`, timestamps) in `lib/workspace.ml`.
- [x] 1.3 Add `tri_state` filter helpers, `area_summary`, and `workspace_resources` in `lib/workspace.ml`. Update and expand `test/workspace_test.ml` to cover enums, tri-state filters, area summaries, and workspace resources.

## 2. Store schema v2, migration & deletion

- [x] 2.1 Upgrade `lib/store.ml` to schema v2 with `created_at`/`updated_at` timestamps, new columns on `areas`/`projects`/`resources`, and an atomic v1 -> v2 migration transaction that preserves existing rows and `project_resources` links.
- [x] 2.2 Implement `Store.delete` (non-destructive unassign of children and removal of join links in one transaction) and inline field update helpers (`set_task_completed`, flag/enum updaters) in `lib/store.mli` and `lib/store.ml`.
- [x] 2.3 Update and expand `test/store_test.ml` to test v2 round-tripping, v1 -> v2 migration (including legacy free-text metadata), non-destructive deletion for all four kinds, delete rollback on failure, and inline update preservation of concurrent edits.

## 3. Desktop UI: Inspector, date picker & delete

- [x] 3.1 Update inspector forms in `bin/paragraph.ml` with new Area/Project/Resource fields, enum combo boxes for Urgency/Energy/ResourceType, a calendar date picker dialog (with Clear) paired with `YYYY-MM-DD` entries, and a **Delete** button for saved records with inline error reporting.
- [x] 3.2 Add inspector cross-navigation sections (Area -> Resources/Projects/Tasks; Project -> Tasks; Task -> Project -> Area) and read-only ID and Created/Updated timestamp labels.

## 4. Desktop UI: List tables & Workspace overview

- [x] 4.1 Upgrade Areas, Projects, Tasks, and Resources tabs to scrollable multi-column tables with tri-state cycle filters (matching upstream defaults plus `Archived` on Tasks), inline status/enum edits, clickable parent links, right-click Open/Delete context menus, and clickable `URL` links on Resources.
- [x] 4.2 Upgrade the Workspace tab to a two-column layout: Inbox and Next Actions (two-way Done checkboxes, urgency/energy indicators with tooltips, right-click Delete), visual `GtkProgressBar` widgets for Projects, and summary sections for unarchived Areas (`X projects • Y tasks`) and Resources (with Open / Open Area context menu).

## 5. Verification

- [x] 5.1 Run `dune build` and `dune runtest` in switch `paragraph-5.4` and verify all unit/expect tests pass.
- [x] 5.2 Update `test/e2e/desktop.py` for the new controls and add end-to-end coverage for typed selectors, calendar/new fields, list filters & inline edits, Workspace Areas/Resources/progress bars/two-way checkboxes, inspector cross-navigation, and non-destructive deletion; run `dune build @test/e2e/e2e`.
