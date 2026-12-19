# workspace-records Specification

## Purpose

Users can maintain areas, projects, tasks, and resources and resume work with their saved records and assignments intact.

## Requirements

### Requirement: Create and reopen a workspace

The application SHALL start with an empty local workspace on first launch and reopen saved records and their assignments on subsequent launches.

#### Scenario: Resume a populated workspace

- **GIVEN** a first launch shows empty record lists
- **WHEN** the user creates an area, a project and resource assigned to that area, and a task assigned to that project, then closes and reopens the application
- **THEN** each list contains exactly its saved record and each inspector shows the saved name and assignment

### Requirement: Edit records from their lists

The application SHALL let users create, select, and edit areas (category, completion, archive, dates), projects (dates, completion, archive), resources (type, source, archive), and tasks (dates, urgency, energy, completion, inbox, archive). Urgency, energy, and resource type SHALL use structured selectors; date fields SHALL support `YYYY-MM-DD` entry and a calendar picker with clear.

#### Scenario: Edit a resource

- **WHEN** the user selects a saved resource, changes its name, type (from the structured selector), source, and archive status, saves it, and reopens it from the list
- **THEN** the same resource displays the new values

#### Scenario: Edit task details

- **WHEN** the user saves start and due dates (via text entry or calendar picker), urgency, energy, and status flags for a task and reopens its inspector
- **THEN** the inspector displays the saved values

#### Scenario: Edit area and project lifecycle fields

- **WHEN** the user edits an area's category, completion, archive status, and start/due dates, or a project's completion flag, saves, and reopens the workspace
- **THEN** the saved values persist and the inspector displays the record's ID and timestamps

### Requirement: Change optional assignments

Users SHALL be able to assign, reassign, and clear the area of a project or resource and the project of a task while preserving the identity of the edited record.

#### Scenario: Clear a task assignment

- **WHEN** the user clears a task's project and saves
- **THEN** the task remains available in its list with an empty project selection and disappears from its former project's grouping

### Requirement: Share a resource across projects

Users SHALL be able to attach a resource to zero or more projects independently of its optional area. Repeating an attachment SHALL yield one link for that pair. Detaching a project SHALL preserve the resource, its area, and every other project link.

#### Scenario: Unlink one project and reopen the workspace

- **GIVEN** the resource Style guide belongs to Work and is attached to Draft and Review
- **WHEN** the user detaches Draft, saves, and reopens the workspace
- **THEN** the resource list contains the same single Style guide and its inspector shows Work as its area and Review as its only linked project

#### Scenario: Attach the same project twice without an area

- **GIVEN** a resource has no area
- **WHEN** the user attaches it to Draft and repeats the attachment
- **THEN** it lists Draft exactly once and still has no area

### Requirement: Recover from a failed edit

When an edit cannot be saved, the application SHALL report the failure in the editor, preserve the last saved state in the workspace views, and allow the user to retry.

#### Scenario: Retry a failed reassignment

- **GIVEN** a task belongs to Draft
- **WHEN** saving a move to Review fails
- **THEN** the editor reports the error and the task remains grouped under Draft
- **AND** a successful retry moves that same task to Review exactly once

### Requirement: Delete records without losing children

Users SHALL be able to delete any saved area, project, task, or resource from the inspector or from a row context menu. Deleting a record SHALL remove it in one transaction while unassigning referencing child records (setting `area_id` or `project_id` to unassigned) and removing its `project_resources` links so child records remain intact.

#### Scenario: Delete an area with linked project and resource

- **GIVEN** Work owns project Draft and resource Style guide
- **WHEN** the user deletes Work and reopens the workspace
- **THEN** Work no longer appears in any list or the graph
- **AND** Draft and Style guide remain saved with no assigned area

#### Scenario: Delete a project with a task and attached resource

- **GIVEN** Draft has task Check references and shared resource Style guide attached
- **WHEN** the user deletes Draft and reopens the workspace
- **THEN** Draft no longer appears in any list or the graph
- **AND** Check references remains saved with no assigned project, and Style guide remains saved without the Draft link

#### Scenario: Delete failure preserves workspace state

- **WHEN** deleting a record fails in the database
- **THEN** the editor reports the failure and the record and all its assignments remain intact

### Requirement: Migrate existing v1 workspaces safely

Opening a schema v1 workspace SHALL migrate it in a single transaction to schema v2 without losing existing records or `project_resources` links. Recognized urgency, energy, and resource type strings SHALL map to their corresponding enum values, and unrecognized strings SHALL default to `None`.

#### Scenario: Reopen a v1 database with existing records

- **GIVEN** a schema v1 SQLite database contains an area, project, task with urgency `"High"`, resource with type `"URL"`, and a `project_resources` link
- **WHEN** the application opens that database
- **THEN** all records and the link are preserved with schema version 2, task urgency `High`, resource type `URL`, default `false` completion/archive flags on added columns, and populated timestamps

### Requirement: Filter, edit inline, and follow links in record tables

The four record tabs SHALL render multi-column tables with tri-state cycle filters (`All` / `No` / `Yes`) hiding archived records by default and hiding completed tasks by default. Users SHALL be able to edit status flags, urgency, energy, and resource type inline, jump to parent records via clickable names, and open `URL` resource sources as links.

#### Scenario: Filter archived and completed records

- **GIVEN** a workspace has an archived project and a completed task
- **WHEN** the user views Projects and Tasks with default filters
- **THEN** the archived project and completed task are hidden
- **AND** cycling `Archived` or `Done` to `Yes` or `All` reveals them

#### Scenario: Toggle task metadata inline and jump to project

- **GIVEN** an incomplete task belongs to Draft
- **WHEN** the user updates its urgency inline in the Tasks table and clicks Draft in the Project column
- **THEN** the updated urgency is persisted and the inspector opens Draft

#### Scenario: Open a URL resource from the Resources table

- **WHEN** a resource has type `URL` and source `https://example.org`
- **THEN** the Resources table renders its source as a clickable link widget

### Requirement: Cross-navigate related records in the inspector

The inspector SHALL show clickable links to related records for saved items: Area inspectors SHALL list assigned resources, projects, and tasks (through its projects); Project inspectors SHALL list assigned tasks; Task inspectors SHALL show its project and the project's area. Saved record inspectors SHALL display the record's ID and created/updated timestamps.

#### Scenario: Navigate from Area to Task and back up hierarchy

- **GIVEN** Work owns Draft and Draft owns task Check references
- **WHEN** the user selects Work in the inspector and clicks Check references under Tasks
- **THEN** the inspector opens Check references and shows Draft and Work under Hierarchy
- **AND** clicking Work returns the inspector to Work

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
