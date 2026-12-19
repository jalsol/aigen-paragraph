# markdown-editor Specification

## Purpose

Users can write, format, preview, and explicitly save theme-aware Markdown notes for the active Area, Project, Task, or Resource from either the Inspector sidebar or a dedicated Editor tab.

## Requirements

### Requirement: Synchronize Markdown notes between Inspector and Editor tab

When a record is selected or newly opened, the Inspector sidebar SHALL embed a compact Markdown notes editor (`Edit | Preview` toggle and `Expand` action switching to the `Editor` tab) and the `Editor` tab SHALL expose the same active record's notes with `Edit | Split | Preview` modes. Editing notes in either view SHALL immediately reflect the same text in the other view without requiring a save.

#### Scenario: Live sync from Inspector to Editor tab

- **GIVEN** a saved task is selected
- **WHEN** the user types `# Plan` in the Inspector's compact notes editor and clicks `Expand`
- **THEN** the `Editor` tab opens showing `# Plan` for that same task

#### Scenario: Empty state when no record is selected

- **GIVEN** no record is selected in the workspace
- **WHEN** the user views the `Editor` tab
- **THEN** the tab displays a placeholder prompting the user to select a record and disables editing and saving

### Requirement: Insert Markdown formatting from the toolbar

The `Editor` tab SHALL provide a formatting toolbar with controls for Bold, Italic, Strikethrough, Code, Heading, Bullet list, Task list, Quote, and Link. Invoking a control SHALL wrap the current selection or insert valid Markdown syntax at the cursor inside the active editor buffer.

#### Scenario: Wrap selected text in bold

- **GIVEN** the user selects `summary` in the `Editor` tab
- **WHEN** the user clicks the `Bold` toolbar button
- **THEN** the selected text becomes `**summary**` and the buffer is marked unsaved

#### Scenario: Insert task list item at cursor

- **GIVEN** the cursor is on an empty line in the `Editor` tab
- **WHEN** the user clicks the `Task list` toolbar button
- **THEN** `- [ ] ` is inserted on that line and the buffer is marked unsaved

### Requirement: Render CommonMark and GFM Markdown preview

In Preview mode (both in the Inspector and the `Editor` tab), the application SHALL render the active buffer's Markdown using CommonMark and GFM syntax: headings (`#` through `######`), bold, italic, strikethrough, inline code, fenced code blocks, blockquotes, unordered and ordered lists, read-only task list checkboxes, horizontal rules, links, and tables rendered as aligned monospace text. Preview content SHALL reflect unsaved edits immediately when shown or updated.

#### Scenario: Preview renders headings, emphasis, code, task list, and table

- **GIVEN** the active notes contain a heading, bold text, inline code, a `- [x]` task item, a `- [ ]` task item, and a two-column GFM table
- **WHEN** the user switches to `Preview` or `Split` mode
- **THEN** the preview renders distinct styled heading, bold, monospace code, checked and unchecked task indicators, and aligned monospace table columns

#### Scenario: Preview updates live in Split mode

- **GIVEN** the `Editor` tab is in `Split` mode
- **WHEN** the user types `## Next` in the source pane
- **THEN** the preview pane updates to show `Next` rendered as a level-2 heading

### Requirement: Open validated URLs from Markdown preview

Links in rendered Preview SHALL be clickable only when their target is a valid `http://`, `https://`, or `mailto:` URL. Activating a valid link SHALL invoke the operating system handler on Linux, macOS, and Windows without invoking an intermediate command shell. Unsupported or malformed schemes SHALL render as non-interactive text and SHALL NOT invoke the system handler.

#### Scenario: Valid HTTPS link is clickable while javascript scheme is ignored

- **GIVEN** notes contain `[Docs](https://example.org)` and `[Bad](javascript:alert(1))`
- **WHEN** the user views the rendered preview
- **THEN** `Docs` is rendered as an interactive link targeting `https://example.org`
- **AND** `Bad` is rendered as plain non-interactive text

#### Scenario: Valid URL with query separators opens directly on Windows

- **GIVEN** notes contain `[Search](https://example.org/search?a=1&b=2)` on Windows
- **WHEN** the user clicks `Search` in Preview mode
- **THEN** the application passes the full URL directly to the Windows shell handler without shell metacharacter interpretation or spawning a console window

### Requirement: Explicitly save notes with dirty indicator and error recovery

Notes SHALL persist only when explicitly saved via the `Save` button or `Ctrl+S`. While the buffer differs from saved text, both views SHALL show `*Unsaved`. Saving from the `Editor` tab on a saved record SHALL persist notes independently of unsaved Inspector metadata. On failure, the error SHALL be shown inline while preserving the draft and `*Unsaved` state for retry.

#### Scenario: Save notes independently from Editor tab and reopen

- **GIVEN** a saved project is selected and its notes are edited to `Launch checklist`
- **WHEN** the user sees `*Unsaved`, presses `Ctrl+S` (or clicks `Save` in the `Editor` tab), then restarts the application and reopens that project
- **THEN** `*Unsaved` clears after saving and `Launch checklist` persists after restart

#### Scenario: Failed notes save preserves draft for retry

- **GIVEN** a saved task is selected with unsaved notes `Keep this draft`
- **WHEN** saving notes fails in the database
- **THEN** the editor reports the error inline, keeps `Keep this draft` in the buffer, and keeps `*Unsaved` visible so the user can retry

### Requirement: Guard record switching when notes have unsaved changes

When the active record's notes have unsaved changes and the user attempts to select another record or open a new record form, the application SHALL display a non-blocking dialog offering `Save`, `Discard`, and `Cancel`. Choosing `Save` SHALL persist the notes and proceed only if saving succeeds; choosing `Discard` SHALL drop the draft and proceed; choosing `Cancel` SHALL keep the current record, selection, and unsaved draft unchanged.

#### Scenario: Cancel switching away from unsaved notes

- **GIVEN** Task A has unsaved notes `Draft A`
- **WHEN** the user clicks Task B and chooses `Cancel` in the unsaved-changes dialog
- **THEN** Task A remains selected with `Draft A` and `*Unsaved` intact

#### Scenario: Save or Discard proceeds to target record

- **GIVEN** Task A has unsaved notes `Draft A`
- **WHEN** the user clicks Task B and chooses `Discard`
- **THEN** Task B opens with its own saved notes and reopening Task A shows Task A's previous saved notes

### Requirement: Mirror saved notes as Markdown files for file-explorer access

On save, delete, or `Open Notes Folder` (`Editor` or `Settings` tab), the application SHALL mirror non-empty record notes to `<data_dir>/notes/{areas,projects,tasks,resources}/<id>-<slug>.md` using OS-native path separators on disk and removing stale managed `.md` files. Path separator differences SHALL NOT cause newly written notes to be deleted as stale. `Open Notes Folder` SHALL sync and open that folder.

#### Scenario: Saved task notes appear as a Markdown file

- **GIVEN** a task named `Write spec` has saved notes `# Quarterly audit`
- **WHEN** the notes are saved or `Open Notes Folder` is clicked
- **THEN** `<data_dir>/notes/tasks/<id>-write-spec.md` exists containing `# Quarterly audit`

#### Scenario: Mirroring preserves newly written note files with native separators

- **GIVEN** notes are mirrored on a platform whose native path separator is `\` (Windows)
- **WHEN** a record with non-empty notes is synced to the notes directory
- **THEN** the written path and stale-file retention check both use native separators so the newly written `<id>-<slug>.md` file is retained rather than deleted
