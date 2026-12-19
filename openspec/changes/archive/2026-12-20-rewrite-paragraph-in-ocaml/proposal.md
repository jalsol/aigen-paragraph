# Proposal

## Why

Paragraph lets users organize tasks and reference material around projects and areas of responsibility. Rewriting its working desktop features in OCaml lets the user build and maintain the application with their existing toolchain. [Upstream Paragraph](https://github.com/YangTuanAnh/paragraph_cpp)

## What Changes

- Initialize a Dune project that builds and launches a native OCaml desktop executable. Use Jane Street Core for the application logic and target the existing `raven` opam switch with OCaml 5.4.0, Dune 3.21.0, and Core v0.17.1.
- Provide list and detail views for areas, projects, tasks, and resources. Users can associate projects and resources with an area, assign tasks to a project, and edit task dates, urgency, energy, completion, inbox, and archive status.
- Let users attach one resource to any number of projects, independently of its optional area. Detaching it from a project preserves the resource and its other links. [Author’s schema diagram](https://www.yangtuananh.dev/images/posts/alpha_release/schema.png)
- Bring the Inbox, Next Actions, and project progress into the workspace. Completing a task from Next Actions should remove it from that list and update its project's progress.
- Show the relationships between records in a navigable graph. Selecting a node should open the corresponding record in the inspector.
- Store records and their relationships in local SQLite so users can close the app and resume their work on the next launch.

## Capabilities

### New Capabilities

- `workspace-records` covers creating, editing, organizing, and reopening the four kinds of records in a local workspace.
- `task-workspace` covers inbox triage, next actions, task completion, and project progress.
- `relationship-graph` covers viewing the connections between records and selecting a record for inspection.

### Modified Capabilities

## Impact

The rewrite introduces a Dune project, an OCaml desktop executable, and dependencies on Core, a native GUI toolkit, and SQLite bindings. The design phase will select bindings compatible with the installed switch and decide whether to support opening databases created by the C++ application. Upstream lists a Markdown notes editor as future work. [Upstream README](https://github.com/YangTuanAnh/paragraph_cpp/blob/main/README.md)
