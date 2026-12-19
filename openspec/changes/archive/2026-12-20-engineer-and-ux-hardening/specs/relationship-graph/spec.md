# Spec Delta

## ADDED Requirements

### Requirement: Adapt graph edge colors to theme and link kind

The graph SHALL render edges using theme-appropriate high-contrast colors for both light and dark palettes, and SHALL visually distinguish direct project-resource attachment links (dashed) from parent ownership links (solid).

#### Scenario: Switch to Dracula theme and inspect graph edges

- **GIVEN** a workspace has an area-to-project link and a project-to-resource attachment link
- **WHEN** the user switches to `Dracula`
- **THEN** edges render with bright palette-adapted colors readable against the dark canvas and attachment links render dashed
