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

The application SHALL let users create, select, and edit records of all four kinds, including the category of an area, dates of a project, type and source of a resource, and dates, urgency, energy, completion, inbox, and archive status of a task.

#### Scenario: Edit a resource

- **WHEN** the user selects a saved resource, changes its name, type, and source, saves it, and reopens it from the list
- **THEN** the same resource displays the new values

#### Scenario: Edit task details

- **WHEN** the user saves start and due dates, urgency, energy, and status flags for a task and reopens its inspector
- **THEN** the inspector displays the saved values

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
