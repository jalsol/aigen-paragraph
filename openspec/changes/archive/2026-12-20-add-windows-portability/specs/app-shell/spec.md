# Spec Delta

## ADDED Requirements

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

## MODIFIED Requirements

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
