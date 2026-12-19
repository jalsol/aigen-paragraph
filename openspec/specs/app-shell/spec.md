# app-shell Specification

## Purpose

The desktop shell provides menu actions, inspector visibility toggling, selectable color themes, data-folder access, and a window icon.

## Requirements

### Requirement: Menu bar provides application commands

The application SHALL display a menu bar containing `File -> Quit`, `Window -> Inspector` (toggling inspector pane visibility), and `Theme` (switching between available color themes).

#### Scenario: Hide and restore the Inspector

- **WHEN** the user toggles `Window -> Inspector` off and back on
- **THEN** the inspector pane hides and then becomes visible again with its current selection intact

#### Scenario: Switch themes at runtime

- **WHEN** the user selects `Dracula` or `Light` from the `Theme` menu
- **THEN** the GTK interface and graph canvas update immediately to reflect the chosen palette

### Requirement: Settings tab exposes workspace data location

The application SHALL include a `Settings` tab displaying the resolved database path, directory, and Markdown notes folder (`<data_dir>/notes` with OS separators), with `Open Data Folder` and `Open Notes Folder` buttons launching the system file manager on Linux, macOS, and Windows. Synchronous launch failures (including on Windows) SHALL be shown inline instead of failing silently or crashing.

#### Scenario: View resolved database path in Settings

- **GIVEN** the application is launched with `PARAGRAPH_DB` pointing to a temporary SQLite file
- **WHEN** the user opens the `Settings` tab
- **THEN** the tab displays that database path, its parent directory, and its `notes` subdirectory alongside `Open Data Folder` and `Open Notes Folder` buttons

#### Scenario: Report file-manager launch failure inline on Windows

- **GIVEN** the application runs on Windows and the OS shell fails to open the requested data or notes directory
- **WHEN** the user clicks `Open Data Folder` or `Open Notes Folder`
- **THEN** the `Settings` tab displays an inline error message describing the failure and the application remains open

### Requirement: Resolve default workspace data directory per operating system

When `PARAGRAPH_DB` is unset or empty, the application SHALL resolve the workspace database to `<base>/paragraph/workspace.sqlite3` using the first absolute per-user data path (`$XDG_DATA_HOME` or `$HOME/.local/share` on POSIX; `%LOCALAPPDATA%`, `%APPDATA%`, `%USERPROFILE%\AppData\Local`, or `$HOME/.local/share` on Windows). Missing parent directories SHALL be created safely without recursing past filesystem or drive roots. Non-empty `PARAGRAPH_DB` overrides the OS default on all platforms.

#### Scenario: Resolve default Windows database path from LOCALAPPDATA

- **GIVEN** the application runs on Windows with `PARAGRAPH_DB` unset and `LOCALAPPDATA` set to an absolute path such as `C:\Users\Alex\AppData\Local`
- **WHEN** the default database path is resolved
- **THEN** the resolved path is `C:\Users\Alex\AppData\Local\paragraph\workspace.sqlite3`

#### Scenario: Ignore relative directory variables and fall back on Windows

- **GIVEN** the application runs on Windows with `PARAGRAPH_DB` unset, `LOCALAPPDATA` set to a relative path, and `APPDATA` set to `C:\Users\Alex\AppData\Roaming`
- **WHEN** the default database path is resolved
- **THEN** the relative `LOCALAPPDATA` value is ignored and the path resolves to `C:\Users\Alex\AppData\Roaming\paragraph\workspace.sqlite3`

#### Scenario: Fall back to USERPROFILE when LOCALAPPDATA and APPDATA are unset on Windows

- **GIVEN** the application runs on Windows with `PARAGRAPH_DB`, `LOCALAPPDATA`, and `APPDATA` unset and `USERPROFILE` set to `C:\Users\Alex`
- **WHEN** the default database path is resolved
- **THEN** the resolved path is `C:\Users\Alex\AppData\Local\paragraph\workspace.sqlite3`

#### Scenario: Preserve PARAGRAPH_DB override across platforms

- **GIVEN** `PARAGRAPH_DB` is set to a non-empty writable file path
- **WHEN** the database path is resolved on Linux, macOS, or Windows
- **THEN** that exact `PARAGRAPH_DB` path is used instead of the OS default

### Requirement: Persist selected theme across restarts

The application SHALL save the selected theme in the workspace database and restore it automatically on the next launch.

#### Scenario: Reopen workspace with persisted dark theme

- **GIVEN** the user selects `Dracula` from the `Theme` menu
- **WHEN** the user closes and reopens the application on the same workspace
- **THEN** the application launches with `Dracula` active on both GTK widgets and the graph canvas

### Requirement: Provide menu keyboard accelerators

The menu bar SHALL bind `Ctrl+Q` to `File -> Quit`, `Ctrl+I` to `Window -> Inspector`, and `Ctrl+S` to `File -> Save Notes` (saving the active record's notes).

#### Scenario: Menu items advertise keyboard shortcuts

- **WHEN** the application launches
- **THEN** the `File -> Quit`, `File -> Save Notes`, and `Window -> Inspector` menu items register standard `Ctrl+Q`, `Ctrl+S`, and `Ctrl+I` accelerators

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
