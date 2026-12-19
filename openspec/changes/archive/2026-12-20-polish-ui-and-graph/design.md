# Design

## Context

Core workspace parity is implemented in `complete-core-parity`. This change adds the shell and visual polish features from `YangTuanAnh/paragraph_cpp` using existing `lablgtk3`, `cairo2`, and `core` dependencies.

## Decisions

### Theme system (`bin/themes.ml`)

Define a compact `palette` record (`name`, `bg`, `surface`, `surface_alt`, `fg`, `fg_muted`, `border`, `accent`, `button_bg`, `graph_bg`, `node_bg`, `node_selected_bg`, `node_text`, `node_muted`). Provide the 13 palettes matching upstream names (`Light`, `Dark`, `Classic`, `Spectrum`, `Forest Green`, `Amethyst`, `Sapphire`, `Amber Yellow`, `Crimson Vesuvius`, `Rose Quartz`, `Dracula`, `Catppuccin Mocha`, `Gruvbox Hard`).

Generate a minimal, clean GTK 3 CSS stylesheet from the active palette and install it at screen level using `GtkCssProvider` (`GMain` / `GDraw` / Lablgtk3 `GObj` — or check exact `lablgtk3` binding API once installed!). Keep the graph view reading a `unit -> Themes.palette` callback so switching themes immediately redraws both GTK chrome and the Cairo graph canvas without rebuilding state.

### Graph node accent bars and interactive minimap (`bin/graph_view.ml`)

- Keep the existing `Area` (blue `#4285F4`), `Project` (green `#4CAF50`), `Task` (orange `#FFA726`), and `Resource` (cyan `#00BCD4`) colors as a crisp 6px colored bar across the top of each node card (preserving existing node bounds so `desktop.py` node click coordinates remain valid!).
- Render the minimap in a fixed `GPack.overlay` corner drawing area (e.g. `140x96` in the bottom-right corner of the graph panel) so it stays pinned regardless of scroll position. Clicking or dragging in the minimap computes the target canvas coordinate and updates `scroller#hadjustment` / `scroller#vadjustment`.

### Menu bar, Settings tab, and window icon (`bin/paragraph.ml`)

- Wrap the main `paned` inside a vertical box with `GMenu.menu_bar` at top (`File -> Quit`, `Window -> Inspector`, `Theme -> <13 radio items>`).
- Toggle inspector visibility using `sidebar#misc#hide ()` / `sidebar#misc#show ()` (keeping its child widgets and selection intact).
- Add a `Settings` tab displaying the resolved `db_path` and `Filename.dirname db_path` plus `"Open Data Folder"` (running `xdg-open` on Linux / `open` on macOS with `Core_unix.create_process` — no shell injection!).
- Render a small 32x32 Paragraph icon onto a Cairo image surface at startup and convert it via `GdkPixbuf` (if `lablgtk3` exposes the conversion cleanly; otherwise use a tiny inline XPM via `GdkPixbuf.from_xpm_data`).

## Risks / Trade-offs

- **Theme CSS overriding readability**: keep explicit foreground/background contrast rules on `window`, `entry`, `button`, `notebook`, `label`, and `treeview`/`menu` and stick to clean hex colors.
- **Minimap overlay obstructing nodes**: keep it compact (`140x96`) with a semi-transparent backdrop and a margin in the bottom-right corner; clicking on the minimap itself never triggers node drag/select.
