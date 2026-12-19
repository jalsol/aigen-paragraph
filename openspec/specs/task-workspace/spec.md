# task-workspace Specification

## Purpose

The workspace helps users triage incoming tasks, choose their next action, and track completed work within each project.

## Requirements

### Requirement: Triage tasks in the Inbox

The Inbox SHALL display every task marked as inbox and unarchived, including completed inbox tasks.

#### Scenario: Complete an inbox task

- **WHEN** the user marks an inbox task complete and leaves its inbox flag set
- **THEN** it remains visible in the Inbox with its completion indicator set

#### Scenario: Archive an inbox task

- **WHEN** the user archives an inbox task
- **THEN** it disappears from the Inbox and Next Actions

### Requirement: Show actionable tasks

Next Actions SHALL display every incomplete, unarchived task outside the Inbox, including tasks without a project. Users SHALL be able to complete a task directly in that view.

#### Scenario: Triage and finish an unassigned task

- **GIVEN** an incomplete, unarchived inbox task has no project
- **WHEN** the user clears its inbox flag
- **THEN** the task leaves the Inbox and appears in Next Actions
- **AND** marking it complete in Next Actions removes it from that view

### Requirement: Reflect task changes in project progress

The workspace SHALL display completed and total assigned task counts for each unarchived project. Counts SHALL include archived assigned tasks and refresh after a successful completion or reassignment.

#### Scenario: Finish and move a project's only task

- **GIVEN** Draft has one incomplete task in Next Actions and Review has zero tasks
- **WHEN** the user completes the task in Next Actions
- **THEN** Draft shows 1 of 1 complete and Review shows 0 of 0
- **AND** after the user moves that task to Review, Draft shows 0 of 0 and Review shows 1 of 1
