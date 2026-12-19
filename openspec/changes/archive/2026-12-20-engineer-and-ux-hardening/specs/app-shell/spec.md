# Spec Delta

## ADDED Requirements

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
