# Spec Delta

## ADDED Requirements

### Requirement: Expose dedicated Editor tab in the main notebook

The main notebook SHALL include an `Editor` tab hosting the full Markdown editor for the currently selected record, reachable both directly from the tab bar and via the Inspector's `Expand` button.

#### Scenario: Switch to Editor tab from Inspector Expand action

- **GIVEN** a record is selected on the `Tasks` tab
- **WHEN** the user clicks `Expand` in the Inspector's notes section
- **THEN** the main notebook switches to the `Editor` tab displaying that record's notes

### Requirement: Refresh editor and preview styling on theme change

When the user switches color themes at runtime, the Markdown source editor, preview surface, focus border, and rendered Markdown styling (headings, code blocks, blockquotes, links, muted indicators) SHALL update immediately to match the active palette.

#### Scenario: Switch theme while viewing Markdown preview

- **GIVEN** the `Editor` tab displays rendered headings, code, and links in `Light` theme
- **WHEN** the user selects `Dracula` from the `Theme` menu
- **THEN** the editor background, text, focus border, and preview formatting tags update immediately to the `Dracula` palette

### Requirement: Guard window close when notes have unsaved changes

When the user requests to close the application (`File -> Quit`, `Ctrl+Q`, or the window close button) while the active record's notes have unsaved changes, the application SHALL show a non-blocking `Save | Discard | Cancel` dialog. Choosing `Save` SHALL persist notes and quit only if saving succeeds; choosing `Discard` SHALL quit without saving; choosing `Cancel` SHALL keep the window open with the draft intact.

#### Scenario: Cancel quitting with unsaved notes

- **GIVEN** the active record has unsaved notes
- **WHEN** the user triggers `File -> Quit` and selects `Cancel`
- **THEN** the application remains open with the unsaved notes intact

## MODIFIED Requirements

### Requirement: Provide menu keyboard accelerators

The menu bar SHALL bind `Ctrl+Q` to `File -> Quit`, `Ctrl+I` to `Window -> Inspector`, and `Ctrl+S` to `File -> Save Notes` (saving the active record's notes).

#### Scenario: Menu items advertise keyboard shortcuts

- **WHEN** the application launches
- **THEN** the `File -> Quit`, `File -> Save Notes`, and `Window -> Inspector` menu items register standard `Ctrl+Q`, `Ctrl+S`, and `Ctrl+I` accelerators
