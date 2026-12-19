# task-workspace Specification

## Purpose

The workspace helps users triage incoming tasks, choose their next action, and track completed work within each project.

## Requirements

### Requirement: Triage tasks in the Inbox

The Inbox SHALL display every task marked as inbox and unarchived, including completed inbox tasks. Each task row in the Inbox SHALL provide a two-way completion toggle, urgency and energy indicators with tooltips, a button to open the task in the inspector, and a context menu to delete the task.

#### Scenario: Complete an inbox task

- **WHEN** the user marks an inbox task complete and leaves its inbox flag set
- **THEN** it remains visible in the Inbox with its completion indicator set

#### Scenario: Complete and reopen an inbox task

- **WHEN** the user toggles an inbox task complete from the Inbox and leaves its inbox flag set
- **THEN** it remains visible in the Inbox with its completion checkbox checked
- **AND** unchecking it clears completion and persists the change

#### Scenario: Archive an inbox task

- **WHEN** the user archives an inbox task
- **THEN** it disappears from the Inbox and Next Actions

### Requirement: Show actionable tasks

Next Actions SHALL display every incomplete, unarchived task outside the Inbox, including tasks without a project. Each task row SHALL provide a completion checkbox, urgency and energy indicators with tooltips, a button to open the task in the inspector, and a context menu to delete the task.

#### Scenario: Triage and finish an unassigned task

- **GIVEN** an incomplete, unarchived inbox task has no project
- **WHEN** the user clears its inbox flag
- **THEN** the task leaves the Inbox and appears in Next Actions
- **AND** checking its completion box in Next Actions removes it from that view

### Requirement: Reflect task changes in project progress

The workspace SHALL display a visual progress bar with completed and total assigned task counts for each unarchived project. Counts SHALL include archived assigned tasks and refresh after a successful completion or reassignment.

#### Scenario: Finish and move a project's only task

- **GIVEN** Draft has one incomplete task in Next Actions and Review has zero tasks
- **WHEN** the user completes the task in Next Actions
- **THEN** Draft shows 1 of 1 complete (100% progress bar) and Review shows 0 of 0 (0% progress bar)
- **AND** after the user moves that task to Review, Draft shows 0 of 0 and Review shows 1 of 1

### Requirement: Summarize active Areas and Resources in the Workspace

The Workspace tab SHALL include an Areas section listing every unarchived area with counts of its unarchived projects and unarchived tasks belonging to those projects, and a Resources section listing every unarchived resource whose assigned area exists and is unarchived, with context menu actions to open the resource or its area.

#### Scenario: Area and resource summaries exclude archived records

- **GIVEN** Work (unarchived) has one unarchived project with two unarchived tasks, one archived task, and one unarchived resource, while Old (archived) has one project and one resource
- **WHEN** the user opens the Workspace tab
- **THEN** Areas shows Work with `1 project • 2 tasks` and omits Old
- **AND** Resources shows Work's resource with label Work and omits Old's resource
