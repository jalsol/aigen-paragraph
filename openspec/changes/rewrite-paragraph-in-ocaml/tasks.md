# Implementation tasks

## 1. Native Dune project

- [x] 1.1 Initialize the project in the repository root with a Core-based library and a native Paragraph executable. Declare Core, Lablgtk3, cairo2, and sqlite3 dependencies and verify that `opam exec --switch=raven -- dune build` succeeds with OCaml 5.4.0.
- [x] 1.2 Wire the executable to the GTK main loop. Verify that `dune exec paragraph` opens a desktop window and exits cleanly when the user closes it.

## 2. Records and persistence

- [x] 2.1 Model the four record kinds, their editable fields, optional parents, and stable identities. Exercise same-named records and unassigned tasks in a display-independent Dune test.
- [x] 2.2 Initialize the application database and schema version in one transaction, enabling foreign keys on every connection. Verify that opening a new temporary database twice yields one empty workspace and that invalid parent IDs are rejected.
- [x] 2.3 Implement prepared statements to create, load, and edit all four record kinds. Round-trip task dates and flags, area category, project dates, and resource type and source through a close and reopen. Test changing and clearing assignments without duplicating records.
- [x] 2.4 Persist project–resource attachments in a join table with a unique project/resource pair. Test duplicate attachment, linking without an area, and detaching one of two projects. Reopen the database and verify the same resource retains its other assignments.

## 3. Desktop record editing

- [x] 3.1 Build lists, creation controls, and a shared inspector for all four record kinds. From the desktop, create and rename one of each, edit its fields, and verify the saved values by reopening its inspector.
- [x] 3.2 Add optional parent selectors and refresh views after commit. Reassign and clear a parent in the inspector, then verify both the displayed grouping and saved value. Force a save failure in a temporary workspace and verify the editor reports it, preserves the saved grouping, and accepts a retry.
- [x] 3.3 Add a project selector supporting multiple selections in the resource inspector. Save attachments to Draft and Review, remove Draft, and verify that Review and the independently selected area remain visible.

## 4. Task workspace

- [x] 4.1 Implement Inbox, Next Actions, and project progress calculations in the Core library. Test completed inbox tasks, archived tasks, unassigned actions, empty projects, and both projects' counts after a move.
- [x] 4.2 Connect the workspace sections and task completion controls to those calculations and the store. Complete a project's only task in Next Actions and verify it disappears there, progress shows 1 of 1, and completion survives reopening.

## 5. Relationship graph

- [x] 5.1 Derive graph nodes and links from saved assignments. Verify the mixed five-record example in the graph spec and test that changing a task's project replaces its old link while clearing the project leaves an isolated node.
- [x] 5.2 Render nodes and links with Cairo in a navigable GTK drawing area. Map selections to the shared inspector by kind and ID. Select one of two same-named tasks, rename it, and verify only its label changes and selection still works after relayout.
- [x] 5.3 Render project–resource links from the join table. Verify the shared resource has one node with edges from Work, Draft, and Review. Detach Draft and check that only its edge disappears.

## 6. End-to-end verification

- [x] 6.1 Run `dune build` and `dune runtest` in the target switch. In a fresh workspace, run the Draft-to-Review scenario in [the design](./design.md#verification-scenario). Verify the grouping, graph edge, and inspector agree before and after restarting the application.
- [x] 6.2 Run the shared Style guide steps in the design's verification scenario through the desktop UI. After reopening, confirm the inspector and graph agree on Work and Review, and only one resource exists.
