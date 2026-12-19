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

The application SHALL include a `Settings` tab displaying the resolved workspace database path and directory, with an `Open Data Folder` button that launches the system file manager for that directory.

#### Scenario: View resolved database path in Settings

- **GIVEN** the application is launched with `PARAGRAPH_DB` pointing to a temporary SQLite file
- **WHEN** the user opens the `Settings` tab
- **THEN** the tab displays that database path and its parent directory alongside the `Open Data Folder` button

### Requirement: Persist selected theme across restarts

The application SHALL save the selected theme in the workspace database and restore it automatically on the next launch.

#### Scenario: Reopen workspace with persisted dark theme

- **GIVEN** the user selects `Dracula` from the `Theme` menu
- **WHEN** the user closes and reopens the application on the same workspace
- **THEN** the application launches with `Dracula` active on both GTK widgets and the graph canvas

### Requirement: Provide menu keyboard accelerators

The menu bar SHALL bind `Ctrl+Q` to `File -> Quit` and `Ctrl+I` to `Window -> Inspector`.

#### Scenario: Menu items advertise keyboard shortcuts

- **WHEN** the application launches
- **THEN** the `File -> Quit` and `Window -> Inspector` menu items register standard `Ctrl+Q` and `Ctrl+I` accelerators
