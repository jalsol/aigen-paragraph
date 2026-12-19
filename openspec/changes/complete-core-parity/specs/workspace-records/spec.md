# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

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
