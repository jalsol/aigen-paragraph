# Design

## Context

The target is a native Dune application built with OCaml 5.4.0 and Jane Street Core. Upstream Paragraph supplies the behavioral reference. The OCaml application starts with its own empty SQLite workspace. See the [proposal](./proposal.md) for the user workflows.

## Goals / Non-Goals

Keep workspace rules testable without a display. Make the task list, project progress, graph, and inspector agree after each saved edit and after reopening the workspace. Importing databases from the C++ application is outside the first release.

## Decisions

### Use GTK widgets for editing and Cairo for the graph

Use Lablgtk3 for lists, forms, keyboard navigation, and the inspector. Draw graph nodes and edges in a GTK drawing area with Cairo. Keep each node's bounds and record identity together so a click opens the same inspector as a list selection. GTK 4 through ocgtk was considered, but gaps in the preview binding's callback support would add integration work. The published Qt Quick binding requires an older OCaml compiler. [Lablgtk3](https://opam.ocaml.org/packages/lablgtk3/) · [GTK drawing areas](https://docs.gtk.org/gtk3/class.DrawingArea.html) · [ocgtk](https://github.com/chris-armstrong/ocgtk) · [lablqml](https://opam.ocaml.org/packages/lablqml/)

### Give the workspace rules one owner

Place the record types, Inbox and Next Actions filters, project progress calculation, and graph construction in a Dune library using Core. The executable wires that library to GTK and the SQLite store. Both list and graph selections identify a record by its kind and stable database ID, so renaming a task or sorting a list preserves its identity. Keeping filtering logic in each widget would let the list and progress counts drift apart.

### Store relationships once

Use the direct OCaml `sqlite3` binding with prepared statements. The four record tables are `areas`, `projects`, `tasks`, and `resources`. Projects and resources have a nullable `area_id`. Tasks have a nullable `project_id`. Enable foreign key enforcement on each connection. An unassigned task has a SQL `NULL` project ID and still appears as a graph node. Build edges from populated parent IDs. Moving a task changes one field, which determines both its project grouping and its graph edge.

Store direct resource attachments in `project_resources`, with foreign keys to both records and a composite primary key on `(project_id, resource_id)`. The resource inspector edits a set of linked projects independently of the area selector. Saving the selection applies additions and removals in one transaction. Detaching a project deletes only its link row. Build one graph node per resource ID and add an edge for each saved pair. [Author’s schema diagram](https://www.yangtuananh.dev/images/posts/alpha_release/schema.png)

Caqti offers typed request parameters and result decoding. With four local record types and a single SQLite backend, keeping SQL and row decoding together in the store gives the application a small persistence interface. [SQLite OCaml bindings](https://ocaml.org/p/sqlite3/) · [Caqti](https://ocaml.org/p/caqti/)

## Risks / Trade-offs

- **A failed save could leave views disagreeing.** Commit the edit before refreshing the shared workspace state. On failure, retain the last saved grouping and show the error in the editor so the user can retry.
- **A custom graph requires its own selection handling.** Use stable identities for click targets and retain list access to every inspectable record. Exercise node selection after relayout in the verification scenario.

## Migration Plan

On first launch, create the four record tables, the project–resource link table, and the initial schema version in one transaction in a new application database. On subsequent launches, open that same workspace. The fresh start removes the need for a C++ data conversion step.

## Verification scenario

1. Start with an empty workspace. Create an area named Work and two projects, Draft and Review, in that area.
2. Create a task named Check references in Draft. Confirm the graph connects Draft to the task and that selecting it opens the task inspector.
3. Use the inspector to move the task to Review. Confirm it appears under Review, disappears from Draft, and has exactly one project edge, from Review.
4. Close and reopen the application. Select Check references in the graph and confirm the inspector still shows Review. The workspace should contain one task with that name and both original projects.
5. Create a resource named Style guide in Work. Attach it to Draft and Review. Verify that all three records link to one resource node.
6. Detach Draft from Style guide and reopen the workspace. Confirm the resource inspector lists Work and Review, and the graph shows exactly those two incoming edges on the same resource.
