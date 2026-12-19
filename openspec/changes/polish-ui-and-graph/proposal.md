# Proposal

## Why

Once core workspace functionality matches the original C++ Paragraph app, the remaining gaps are visual and shell features that improve daily usability: color-coded graph nodes with a minimap, a menu bar with an Inspector toggle, selectable themes, a Settings tab with data-folder access, and a window icon.

## What Changes

- **Graph visual parity**: Color node header accents by record type (Area=blue, Project=green, Task=orange, Resource=cyan), keep selected nodes clearly highlighted, and add an interactive minimap overlay showing node positions and the visible viewport.
- **Menu bar**: Add `File -> Quit`, `Window -> Inspector` (toggle right inspector pane visibility), and `Theme` (radio submenu switching between 13 themes inspired by upstream Paragraph).
- **Theming**: Add `bin/themes.ml` applying GTK 3 CSS stylesheets (`GtkCssProvider`) and syncing the graph canvas palette for `Light`, `Dark`, `Classic`, `Spectrum`, `Forest Green`, `Amethyst`, `Sapphire`, `Amber Yellow`, `Crimson Vesuvius`, `Rose Quartz`, `Dracula`, `Catppuccin Mocha`, and `Gruvbox Hard`.
- **Settings tab**: Show the resolved database file path and containing directory, plus an **Open Data Folder** button using the platform opener (`xdg-open` on Linux, `open` on macOS).
- **Window icon**: Generate a small crisp Paragraph icon at startup via Cairo/GdkPixbuf and attach it to the main window so it works from any working directory without external asset path failures.

## Capabilities

### New Capabilities

- `app-shell`: Menu bar commands (`Quit`, `Inspector` visibility toggle, `Theme` switching), Settings data-folder display and opener, and window icon.

### Modified Capabilities

- `relationship-graph`: Adds node-type color coding and an interactive minimap overlay while preserving existing node selection, dragging, and link rendering guarantees.

## Impact

- `bin/themes.ml`: New module defining the 13 theme palettes, CSS generation, and GTK CSS provider application.
- `bin/graph_view.ml`: Per-type node header color bars, theme-aware background/text/node fills, and interactive minimap overlay.
- `bin/paragraph.ml`: Menu bar, toggleable Inspector pane, Settings tab with `Open Data Folder`, theme wiring, and startup window icon.
- `test/e2e/desktop.py`: Extended checks verifying menu bar Inspector toggle, Theme switching, Settings path display, and graph node colors/minimap.
- No schema changes and no new external dependencies.
