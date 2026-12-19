# Proposal

## Why

Paragraph currently stores structured metadata for Areas, Projects, Tasks, and Resources (names, dates, statuses, relationships, and resource sources), but provides no place to write or read long-form notes, checklists, or reference prose inside the app. Adding an integrated Markdown editor with rendered preview turns each record into a self-contained working document without leaving the desktop workspace.

## What Changes

- Add a `notes` Markdown text field to all four record types (`Area`, `Project`, `Task`, `Resource`), persisted in SQLite via a new atomic schema v4 migration (`lib/migrations/004_record_notes.sql`) and exposed through `Store.set_notes` alongside existing record CRUD operations.
- Add `cmarkit` (`>= 0.4.0`, pure OCaml with zero runtime dependencies) to `dune-project` and `paragraph.opam` to parse CommonMark and GFM extensions (headings, emphasis, strikethrough, inline/fenced code, blockquotes, lists, task lists, horizontal rules, links, and tables).
- Add a display-independent Markdown formatting/lowering layer in `lib/` (`markdown_doc`) and a GTK 3 / Pango `TextTag` renderer in `bin/` (`markdown_view`) that honors all 13 persisted themes (including live tag refresh on theme switch).
- Embed a compact Markdown editor (`Edit | Preview` toggle + `Expand` button) inside the Inspector sidebar and add a dedicated `Editor` tab (`Edit | Split | Preview` modes + formatting toolbar: Bold, Italic, Strikethrough, Code, Heading, Bullet list, Task list, Quote, Link) sharing a single active `GText.buffer` for the currently selected record.
- Use explicit save (`Save` button and `Ctrl+S`) with a visible `*Unsaved` dirty indicator, inline error reporting on save failure (retaining the draft in the buffer for retry), and a non-blocking `Save | Discard | Cancel` prompt before switching records or closing the window with unsaved changes.
- Render validated links (`http://`, `https://`, `mailto:` via `Workspace.openable_url`) as clickable links in Preview, opening them with the system handler.
- Extend record-table text search (`matches_search`) on all four tabs to match `notes` text in addition to existing searchable columns.
- Update `bin/themes.ml` CSS to cover `textview text` and `textview:focus` so editor and preview surfaces match every theme consistently.

## Capabilities

### New Capabilities

- `markdown-editor`: Editing, formatting, previewing (CommonMark + GFM), theme-aware rendering, clickable URL links, explicit saving with dirty-state guards, and synchronized Inspector / `Editor` tab editing for the active record's Markdown notes.

### Modified Capabilities

- `workspace-records`: Extend all four record types with a persisted `notes` field, migrate v1–v3 databases atomically to schema v4, and include `notes` in record table text search.
- `app-shell`: Add the `Editor` tab to the main notebook, bind `Ctrl+S` to save active notes, guard window close when notes have unsaved changes, and refresh editor/preview styling when switching themes.

## Impact

- **Dependencies**: Adds `cmarkit` (`>= 0.4.0`) to `dune-project`, generated `paragraph.opam`, and `lib/dune`.
- **Database & domain (`lib/`)**: New `lib/migrations/004_record_notes.sql`; updates to `workspace.mli`/`.ml`, `store.mli`/`.ml`; new `markdown_doc.mli`/`.ml`.
- **Desktop UI (`bin/`)**: New `markdown_view.ml` (toolbar, editor/preview widgets, `cmarkit` → GTK `TextTag` renderer); updates to `app_state.ml`, `inspector_view.ml`, `list_views.ml`, `themes.ml`, `ui_helpers.ml`, `paragraph.ml`, `bin/dune`.
- **Tests (`test/`)**: Extend `test/store_test.ml` and `test/workspace_test.ml` for schema v4 migration, `notes` CRUD/`set_notes`, rollback, search, and Markdown document lowering; extend `test/e2e/desktop.py` for Inspector ↔ `Editor` tab sync, formatting/preview, explicit save, unsaved guard, theme switch, and restart persistence.
- **Out of scope (deferred)**: Interactive click-to-toggle task checkboxes inside Preview, embedded images, HTML export, and inline WYSIWYG editing.
