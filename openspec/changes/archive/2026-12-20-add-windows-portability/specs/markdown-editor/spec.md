# Spec Delta

## MODIFIED Requirements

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
