# Spec Delta

## ADDED Requirements

### Requirement: Persist Markdown notes on all record types

Every area, project, task, and resource SHALL store a `notes` Markdown text field defaulting to empty string on new records. Saving a record from its Inspector (including creating a new record) SHALL persist its `notes` alongside its other fields, and deleting a record SHALL remove its notes with the record.

#### Scenario: Create a new task with notes and reopen workspace

- **GIVEN** the user opens a new task form
- **WHEN** the user enters name `Write spec`, types `- [ ] Outline` in `Notes`, clicks `Save`, and restarts the application
- **THEN** reopening `Write spec` shows `- [ ] Outline` in both the Inspector and the `Editor` tab

### Requirement: Migrate v1-v3 workspaces to v4 with record notes

Opening a schema v1, v2, or v3 workspace SHALL migrate it atomically to schema v4 by adding a `notes TEXT NOT NULL DEFAULT ''` column to `areas`, `projects`, `tasks`, and `resources` without losing existing records, attachments, or `app_settings`. Opening an unsupported future schema version SHALL continue to fail cleanly.

#### Scenario: Migrate v3 workspace to v4 preserving all existing records

- **GIVEN** a schema v3 SQLite database contains an area, project, task, resource, `project_resources` link, and a persisted `theme` setting
- **WHEN** the application opens that database
- **THEN** schema version becomes 4, every existing record and setting is preserved intact, and each record has empty `notes`

## MODIFIED Requirements

### Requirement: Search record tables and reset empty filter states

Each of the four record tabs SHALL provide a text search entry filtering rows by name and notes (plus category on Areas and source on Resources) alongside tri-state status filters. When filters hide all rows, the tab SHALL display an empty-state message with a `Reset filters` button restoring default filters and clearing search.

#### Scenario: Search hides all rows and Reset filters restores them

- **GIVEN** a workspace contains a task named Check references
- **WHEN** the user searches `"nonexistent"` on the Tasks tab
- **THEN** the tab shows no matching rows and offers `Reset filters`
- **AND** clicking `Reset filters` clears the search and shows Check references again

#### Scenario: Search matches text inside record notes

- **GIVEN** a task named `Check references` has saved notes containing `quarterly audit`
- **WHEN** the user searches `"quarterly"` on the Tasks tab
- **THEN** `Check references` remains visible in the filtered results
