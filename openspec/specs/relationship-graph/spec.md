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

### Requirement: Color-code nodes by kind and display a minimap

The graph SHALL visually distinguish Area, Project, Task, and Resource nodes with distinct type accent colors and render a minimap showing scaled node positions and the visible viewport rectangle. Clicking or dragging in the minimap SHALL pan the graph viewport.

#### Scenario: Render mixed node types with distinct colors and minimap

- **GIVEN** the workspace contains at least one Area, Project, Task, and Resource
- **WHEN** the user opens the Graph tab
- **THEN** each node renders with its type's accent color bar and remains distinguishable when selected
- **AND** the minimap overlay renders in the corner reflecting those nodes and the viewport bounds

### Requirement: Adapt graph edge colors to theme and link kind

The graph SHALL render edges using theme-appropriate high-contrast colors for both light and dark palettes, and SHALL visually distinguish direct project-resource attachment links (dashed) from parent ownership links (solid).

#### Scenario: Switch to Dracula theme and inspect graph edges

- **GIVEN** a workspace has an area-to-project link and a project-to-resource attachment link
- **WHEN** the user switches to `Dracula`
- **THEN** edges render with bright palette-adapted colors readable against the dark canvas and attachment links render dashed
