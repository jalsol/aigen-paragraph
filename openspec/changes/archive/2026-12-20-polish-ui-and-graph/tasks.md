# Implementation tasks

## 1. Themes & Window Icon

- [x] 1.1 Create `bin/themes.ml` with the 13 color palettes, GTK 3 CSS generation, and runtime screen CSS provider switcher.
- [x] 1.2 Add a startup window icon (embedded XPM or generated pixbuf) in `bin/paragraph.ml` with no external asset path dependency.

## 2. Graph Colors & Minimap

- [x] 2.1 Update `bin/graph_view.ml` to accept a theme palette getter, draw per-type accent bars on nodes (Area=blue, Project=green, Task=orange, Resource=cyan), and adapt canvas/card colors to the active theme.
- [x] 2.2 Add a fixed corner minimap overlay in `bin/graph_view.ml` showing scaled nodes and viewport rectangle, with click/drag panning.

## 3. Menu Bar & Settings Tab

- [x] 3.1 Add the menu bar (`File -> Quit`, `Window -> Inspector` toggle, `Theme` radio submenu) in `bin/paragraph.ml`.
- [x] 3.2 Add the `Settings` tab showing the resolved database path and folder with an `Open Data Folder` button using safe process invocation (`xdg-open` / `open`).

## 4. Verification

- [x] 4.1 Verify `dune build` and `dune runtest` pass in switch `paragraph-5.4`.
- [x] 4.2 Extend `test/e2e/desktop.py` to verify the menu bar Inspector toggle, Theme switching, Settings path display, graph node type accent colors, and minimap rendering; run `dune build @test/e2e/e2e`.
