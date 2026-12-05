# Paragraph in OCaml

**An AI-generated OCaml rewrite of Paragraph.** This native desktop app organizes tasks and reference material using Jane Street Core, GTK 3, Cairo, and SQLite.

The rewrite is based on Yang Tuan Anh’s original C++ application. [Original Paragraph (C++)](https://github.com/YangTuanAnh/paragraph_cpp)

## How it was built

- **Planning** used the OpenSpec skills with GPT-6.2 Astra (high).
- **Implementation** used GPT-6.2 Sol (light).

## Screenshots

### Task workspace

![Paragraph's Workspace tab showing the Inbox, Next Actions, project progress, and a task inspector](docs/screenshots/workspace.png)

### Relationship graph

![Paragraph's Graph tab showing a shared resource linked to two projects, with the resource inspector open](docs/screenshots/graph.png)

## Getting started

The project is tested with OCaml 5.4.0 and Dune 3.21. The examples use an opam switch named `paragraph-5.4`. If you already have a switch with OCaml 5.4.0, substitute its name in the commands. On Linux, install the GTK 3, Cairo, and SQLite development packages for your distribution. Then install the OCaml dependencies and launch the app from the repository root.

```sh
# Create the switch if you don't already have it.
opam switch create paragraph-5.4 5.4.0

opam install --switch=paragraph-5.4 . --deps-only --with-test
opam exec --switch=paragraph-5.4 -- dune build
opam exec --switch=paragraph-5.4 -- dune exec paragraph
```

## Using the workspace

- Create areas, projects, tasks, and resources from their tabs. Select a record to edit its details in the inspector, then click **Save**.
- Assign projects and resources to an area, and tasks to a project. A resource can also link to multiple projects independently of its area.
- New tasks start in **Inbox**. Clear the Inbox flag to move an incomplete, unarchived task to **Next Actions**. Complete tasks there and see the counts update under **Project progress**.
- In **Graph**, click a node to open its inspector or drag it to reposition it. Connected edges follow the node. Positions last for the current session. **Reset layout** restores the automatic arrangement.

## Workspace data

Paragraph creates a database on first launch and reopens it on subsequent launches. The default path is `$XDG_DATA_HOME/paragraph/workspace.sqlite3`, or `~/.local/share/paragraph/workspace.sqlite3` when `XDG_DATA_HOME` is unset.

To open a separate workspace, set `PARAGRAPH_DB` to a writable file path in an existing directory.

```sh
PARAGRAPH_DB=/tmp/paragraph-demo.sqlite3 opam exec --switch=paragraph-5.4 -- dune exec paragraph
```

This rewrite starts with a new workspace. Importing databases from the original C++ application is outside its scope.

## Testing

```sh
opam exec --switch=paragraph-5.4 -- dune runtest
opam exec --switch=paragraph-5.4 -- dune build @test/e2e/e2e
```

`dune runtest` runs Jane Street expect and inline tests for workspace rules and SQLite behavior, including reopening a database and rolling back a failed save. The desktop suite launches Paragraph under Xvfb with a temporary database and exercises editing, save retry, individual graph-node dragging, and persistence across restarts.

The desktop suite requires `xvfb-run` with `xauth`, `dbus-run-session`, `at-spi2-registryd`, `xwininfo`, X11 and XTest libraries, a C compiler with X11 development headers, and Python 3 with PyGObject and the AT-SPI and GTK 3 introspection bindings. It uses `/usr/bin/python3` by default. Set `PARAGRAPH_TEST_PYTHON` to use another interpreter with those bindings.
