# Spec Delta

## ADDED Requirements

### Requirement: Confirm deletion with impact preview

Before deleting a saved record from the inspector or context menu, the application SHALL show a non-blocking confirmation dialog naming the record and summarizing how many referencing records or links will be unassigned or removed. Canceling SHALL leave the workspace unchanged.

#### Scenario: Cancel and confirm deleting a project

- **GIVEN** Draft has one assigned task and one attached resource
- **WHEN** the user triggers Delete on Draft and chooses Cancel
- **THEN** Draft and its links remain unchanged
- **AND** when the user triggers Delete again and confirms Delete, Draft is removed while the task remains unassigned and the resource loses only the Draft link

### Requirement: Search and manage linked projects in the Resource inspector

The Resource inspector SHALL display the count of linked projects, list currently linked projects as removable entries (with click-to-open and unlink controls), and provide a search box filtering available projects grouped by area inside a bounded scrollable picker.

#### Scenario: Search, attach, and remove a linked project

- **GIVEN** a workspace contains projects Draft and Review under Work
- **WHEN** the user edits a resource, filters linked projects for `"Rev"`, attaches Review, removes Draft via its unlink button, and saves
- **THEN** the inspector shows `Linked projects (1)` with Review
- **AND** reopening the workspace preserves only Review

### Requirement: Search record tables and reset empty filter states

Each of the four record tabs SHALL provide a text search entry filtering rows by name (plus category on Areas and source on Resources) alongside tri-state status filters. When filters hide all rows, the tab SHALL display an empty-state message with a `Reset filters` button restoring default filters and clearing search.

#### Scenario: Search hides all rows and Reset filters restores them

- **GIVEN** a workspace contains a task named Check references
- **WHEN** the user searches `"nonexistent"` on the Tasks tab
- **THEN** the tab shows no matching rows and offers `Reset filters`
- **AND** clicking `Reset filters` clears the search and shows Check references again

### Requirement: Quick-open valid URLs from the Resource inspector

When a saved resource has type `URL` and a valid `http://`, `https://`, or `mailto:` source, the Resource inspector SHALL display a clickable link control to open that URL.

#### Scenario: Open URL link shown for URL resource

- **WHEN** the user opens a saved resource with type `URL` and source `https://example.org`
- **THEN** the inspector displays a clickable link control for `https://example.org`

### Requirement: Migrate v2 workspaces to v3 with settings storage

Opening a schema v2 workspace (or migrating from v1 through v2) SHALL add the `app_settings` key-value table atomically in schema v3 without altering existing records or `project_resources` links. Opening an unsupported future schema version SHALL fail cleanly without masking the error.

#### Scenario: Migrate v1 workspace directly to v3

- **GIVEN** a schema v1 SQLite database contains existing records and a `project_resources` link
- **WHEN** the application opens the database
- **THEN** schema version becomes 3, `app_settings` exists, and all records and links are preserved
