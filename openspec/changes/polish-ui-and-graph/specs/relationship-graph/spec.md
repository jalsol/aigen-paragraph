# Spec Delta

## ADDED Requirements

### Requirement: Color-code nodes by kind and display a minimap

The graph SHALL visually distinguish Area, Project, Task, and Resource nodes with distinct type accent colors and render a minimap showing scaled node positions and the visible viewport rectangle. Clicking or dragging in the minimap SHALL pan the graph viewport.

#### Scenario: Render mixed node types with distinct colors and minimap

- **GIVEN** the workspace contains at least one Area, Project, Task, and Resource
- **WHEN** the user opens the Graph tab
- **THEN** each node renders with its type's accent color bar and remains distinguishable when selected
- **AND** the minimap overlay renders in the corner reflecting those nodes and the viewport bounds
