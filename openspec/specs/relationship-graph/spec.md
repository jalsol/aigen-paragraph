# relationship-graph Specification

## Purpose

Users can follow the links between workspace records and open an individual record from its position in the graph.

## Requirements

### Requirement: Display saved relationships

The graph SHALL show exactly one node per record. It SHALL connect an area to each assigned project or resource, and a project to each assigned task or directly attached resource. Each saved link SHALL appear once. Unassigned records SHALL remain visible as nodes.

#### Scenario: View a mixture of assigned and unassigned records

- **GIVEN** an area owns one project and one resource, the project has one task, and a second task is unassigned
- **WHEN** the user opens the graph
- **THEN** it shows five nodes and three links reflecting those assignments
- **AND** the unassigned task is visible without a project link

#### Scenario: Reassign a task and resume the workspace

- **WHEN** the user saves a move from Draft to Review and views the graph
- **THEN** the same task node has exactly one project link, from Review
- **AND** reopening the workspace shows that same relationship

#### Scenario: Inspect a resource shared by two projects

- **GIVEN** Style guide belongs to Work and is attached to Draft and Review
- **WHEN** the user opens the graph
- **THEN** Work, Draft, and Review each have one edge to the same Style guide node
- **AND** after the user detaches Draft, saves, and reopens the workspace, that resource node has exactly two incoming edges, from Work and Review

### Requirement: Inspect a selected graph node

Selecting a node SHALL open the inspector for the record it represents, including after a rename or a change in layout.

#### Scenario: Select one of two tasks with the same name

- **GIVEN** two tasks named Check references belong to different projects
- **WHEN** the user selects the task node linked to Review
- **THEN** the inspector opens the task assigned to Review
- **AND** renaming it updates that node's label while the other task keeps its name
