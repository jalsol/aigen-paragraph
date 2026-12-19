# Design

## Context

See `proposal.md` for motivation and scope. The current application is an OCaml 5.4 / Dune 3.21 / GTK 3 (`lablgtk3`) / Cairo / SQLite desktop app:

- `lib/` (`paragraph_workspace`): `workspace.ml{,i}` defines `area`, `project`, `task`, and `resource` records; `store.ml{,i}` generates SQL dynamically from `Store.fields` and applies embedded migrations from `lib/migrations/*.sql` via `lib/gen_migrations.ml` (currently at schema v3).
- `bin/`: `app_state.ml` holds the snapshot, selection, active theme, and view refresh callbacks; `inspector_view.ml` rebuilds the sidebar from scratch on every `App_state.select`; `list_views.ml` filters rows via `Workspace.matches_search`; `themes.ml` generates GTK CSS for 13 palettes; `ui_helpers.ml` already contains the double-fork `open_data_folder` launcher and non-blocking confirmation dialogs.
- `test/`: `store_test.ml` and `workspace_test.ml` run Jane Street expect tests; `test/e2e/desktop.py` drives the real GTK window under Xvfb/AT-SPI.

## Goals / Non-Goals

**Goals:**

- Keep Markdown parsing and formatting transformations display-independent and expect-testable inside `lib/`.
- Guarantee Inspector and `Editor` tab never drift out of sync by sharing one `GText.buffer` for the active record.
- Preserve existing explicit-save semantics, inline error reporting, and atomic SQLite migrations without adding heavy native dependencies (no WebKit2GTK, no GtkSourceView).
- Keep all 13 themes visually coherent across source editor and rendered preview at runtime.

**Non-Goals:**

- Interactive click-to-toggle checkboxes inside Preview (rendered read-only in v1).
- Embedded image loading, HTML export, or inline WYSIWYG editing.
- Replacing the Inspector's existing full-record Save button for non-notes metadata.

## Decisions

### 1. Schema v4 migration via `Store.fields` + `Store.set_notes`

Add `lib/migrations/004_record_notes.sql`:

```sql
ALTER TABLE areas ADD COLUMN notes TEXT NOT NULL DEFAULT '';
ALTER TABLE projects ADD COLUMN notes TEXT NOT NULL DEFAULT '';
ALTER TABLE tasks ADD COLUMN notes TEXT NOT NULL DEFAULT '';
ALTER TABLE resources ADD COLUMN notes TEXT NOT NULL DEFAULT '';
```

Add `notes : string` to `area`, `project`, `task`, and `resource` (default `""` in `new_record`), include `notes` in `Store.fields` and `Store.load_raw`, and expose `Store.set_notes : t -> kind -> id -> string -> unit Or_error.t` reusing the existing `set_field` helper.

- *Why:* `Store.fields` already drives `INSERT`, `UPDATE`, and `SELECT`, and `Store.open_workspace` runs pending migrations atomically inside a single transaction. Using `set_notes` from the `Editor` tab updates only `notes` and `updated_at`, so saving notes never fails on an unrelated invalid date or overwrites an unsaved Inspector field.
- *Alternative considered:* Storing notes in a separate `record_notes` table. Rejected because every record type needs a single notes column and `ALTER TABLE ... DEFAULT ''` is simpler and faster for `snapshot` and `matches_search`.

### 2. Pure-OCaml `cmarkit` dependency + `lib/markdown_doc.ml{,i}` lowering layer

Add `cmarkit` (`>= 0.4.0`, zero runtime dependencies) to `dune-project`, regenerate `paragraph.opam`, and link it in `lib/dune`. Create `lib/markdown_doc.mli`/`.ml` to:

1. Parse Markdown with `Cmarkit.Doc.of_string ~strict:false` (enabling GFM strikethrough, task lists, autolinks, and tables).
2. Lower the `Cmarkit` AST into a compact, display-independent representation (`span_style` list + block layout items: headings `1..6`, paragraphs, code blocks with optional language label, blockquotes, list items with bullets/numbers/read-only checkbox state, horizontal rules, aligned monospace table strings, and link ranges validated by `Workspace.openable_url`).
3. Provide pure buffer-edit helpers for toolbar actions (`wrap_selection`, `toggle_line_prefix`) returning `(new_text, new_sel_start, new_sel_end)` or `(prefix_applied, updated_range)` so toolbar behavior is unit-testable without GTK.

- *Why:* Keeps GTK code thin (`bin/markdown_view.ml` only translates lowered spans/blocks into `GtkTextBuffer` inserts and `GtkTextTag` applications) and allows full expect-test coverage of GFM parsing, link safety, table alignment, and toolbar math.
- *Alternative considered:* Zero-dep hand-written Markdown parser. Rejected because the user approved adding a dependency and `cmarkit` handles CommonMark/GFM edge cases cleanly with zero C dependencies.
- *Alternative considered:* WebKit2GTK HTML preview. Rejected due to heavy native library requirements and poor alignment with the existing lightweight GTK 3 + Cairo app.

### 3. Single shared `GText.buffer` managed in `App_state`

Store active editor state inside `App_state.t` (or a small `notes_state` record held by `App_state.t`):

- `notes_buffer : GText.buffer` — shared by both the Inspector's compact `GText.view` and the `Editor` tab's full `GText.view`.
- `notes_saved_text : string` — baseline text of the currently loaded record (initialized from `record.notes` on load, updated on successful save).
- `notes_dirty : bool` (derived or cached by comparing `notes_buffer` text against `notes_saved_text` on `changed` signal; guarded by a `loading_notes` flag so programmatic loads don't trigger dirty state).
- `notes_owner : identity option` — `(kind, id)` for the currently loaded record (`None` when a new unsaved record `id = 0L` is open or when nothing is selected).
- `notes_error : string` — inline save error shown in both views until cleared by a successful save or record switch.
- Callbacks: `on_notes_state_changed` (updates `*Unsaved` labels, error labels, and Save button sensitivity in both views), `refresh_preview` (debounced on buffer `changed` while in `Split` mode or on switching to `Preview`), `refresh_editor_theme`, and `switch_to_editor_tab`.

Note on **new records (`id = 0L`)**: `notes_buffer` is active and writable, `*Unsaved` tracks whether it's non-empty (or changed), and saving happens through the Inspector's `Save` button (which creates the record with `notes = read_notes ()`). Pressing `Ctrl+S` or clicking `Save` in the `Editor` tab while on a new record triggers the Inspector save callback or displays `"Save the new record in the Inspector first"` — recommending delegating directly to the Inspector's save callback so `Ctrl+S` always works consistently.

- *Why:* Sharing one `GText.buffer` eliminates dual-buffer sync bugs while letting the two `GText.view` widgets maintain independent scroll positions, wrap widths, and cursors.
- *Alternative considered:* Mirroring strings between two buffers on `changed`. Rejected because it introduces re-entrancy loops, cursor jumps, and undo-stack divergence.

### 4. Explicit save + non-blocking `Save | Discard | Cancel` guard

Wrap `App_state.select` and `App_state.open_new` through a guard helper `App_state.confirm_leave_notes state ~continue`:

- If `not notes_dirty`, run `continue ()` immediately.
- If `notes_dirty`, open a non-blocking modal `GWindow.dialog` (matching `request_delete` in `bin/ui_helpers.ml`) with buttons `Cancel` (`CANCEL`), `Discard` (`REJECT`), and `Save` (`OK`).
  - `Save`: attempt to save notes (via `Store.set_notes` for saved records, or the Inspector's full save for new records). On `Ok ()`, update `notes_saved_text`, clear dirty state, patch `state.snapshot` in place (updating `notes` and `updated_at` without rebuilding the Inspector), and run `continue ()`. On `Error err`, keep the current record selected, show the error inline, and do **not** run `continue ()`.
  - `Discard`: clear dirty state and run `continue ()`.
  - `Cancel`: do nothing (selection, Graph highlight, Inspector, and buffer remain unchanged).

Handle **window close** (`File -> Quit`, `Ctrl+Q`, and `window#event#connect#delete`) with the same guard (`delete` returns `true` to veto GTK's default close when dirty and opens the dialog; `Discard` or successful `Save` calls `GMain.quit ()`).

Handle **Inspector full-record `Save`**: when the user clicks `Save` in the Inspector, read `notes` from the shared buffer and include it in `Store.create`/`Store.update`/`Store.save_resource`. On success, update `notes_saved_text` before `App_state.select` runs so the post-save reload does not trigger an unsaved-changes dialog!

### 5. Theme-aware GTK `TextTag` preview + CSS updates

In `bin/themes.ml`:

- Extend CSS rule for `entry, textview, combobox button` to also style `textview text` (ensuring inner text background/foreground match dark themes under all GTK 3 engines) and add `textview:focus { border-color: <accent>; }`.

In `bin/markdown_view.ml`:

- Create a reusable set of named `GtkTextTag`s on the preview buffer (`h1`..`h6`, `bold`, `italic`, `strike`, `code_inline`, `code_block`, `quote`, `list_marker`, `task_checked`, `task_unchecked`, `table`, `hr`, `link`, `muted`).
- Store a `apply_theme : Themes.palette -> unit` function that updates tag colors/backgrounds (`p.accent`, `p.fg`, `p.fg_muted`, `p.surface_alt`, `p.border`) and refreshes immediately when `App_state.set_theme` runs.
- Track link ranges `(start_offset, end_offset, validated_uri)` on each preview render; on mouse click (`button_release` with no selection drag) inside the preview `TextView`, look up the clicked character offset and call `Ui_helpers.open_uri` (factored from `open_data_folder`). Change cursor to hand (`pointer`) on hover over a valid link range.

### 6. Layout & toolbar ergonomics

- **Inspector (`bin/inspector_view.ml`):** Add a compact `Notes` section with header (`Notes` + `*Unsaved` badge), `Edit | Preview` toggle buttons, `Expand` button (switches notebook to `Editor` tab), and a bounded scrolled `GText.view` (e.g., ~140px height) sharing `state.notes_buffer` (or showing the Inspector's preview buffer).
- **`Editor` tab (`bin/markdown_view.ml`):** Placed in the notebook right after `Resources` (before `Graph` and `Settings`), showing the active record's kind + name, `*Unsaved` indicator, `Edit | Split | Preview` mode buttons, `Save` button, inline error banner, formatting toolbar (`B`, `I`, `S`, `Code`, `H`, `List`, `Task`, `Quote`, `Link`), and a horizontal `GPack.paned` containing source and preview scrolled `GText.view`s. Mode toggle hides/shows either pane cleanly.
- **Formatting `H` button:** Cycles or inserts `# ` heading prefix (using `Markdown_doc` helper; keeping one simple button that bumps `# ` → `## ` → `### ` → plain keeps the toolbar compact).
- **Formatting `Link` button:** Wraps selected text as `[selection](https://)` (or inserts `[text](https://)`) and leaves the cursor ready to type the URL.

## Risks / Trade-offs

- **Risk:** `window#connect#destroy` fires after a `delete_event` is accepted, while `File -> Quit` bypasses `delete_event` → **Mitigation:** Route `File -> Quit` (`Ctrl+Q`) and `delete_event` through the exact same `request_quit` helper; keep `destroy` calling `GMain.quit` only as fallback.
- **Risk:** Preview re-render on every keystroke in `Split` mode could lag on very large notes → **Mitigation:** Debounce preview re-rendering by ~120ms via `GMain.Timeout` when in `Split` mode (immediate on mode switch to `Preview` or record load), and only re-render when the preview pane is visible.
- **Risk:** In `App_state.select`, saving a record from Inspector triggers `reload_all` followed by `select` → **Mitigation:** Update `notes_saved_text` (or pass `~force:true` after a confirmed save) so the post-save reselection never falsely trips the dirty guard.
- **Risk:** Deleting the currently selected record while its notes are dirty → **Mitigation:** After `request_delete` confirms deletion in `bin/ui_helpers.ml`, clear `notes_buffer` and `notes_saved_text` cleanly before selecting/clearing inspector so a deleted record never prompts to save.
- **Risk:** `textview` background/foreground mismatch on Linux GTK themes when switching palettes → **Mitigation:** Explicitly target `textview text` in `themes.ml` CSS and refresh preview `TextTag`s inside `App_state.set_theme`.
- **Risk:** `cmarkit` version mismatch or missing package in CI/dev switch → **Mitigation:** Pin `(cmarkit (>= 0.4.0))` in `dune-project`, regenerate `paragraph.opam` with `dune build`, and note `opam install . --deps-only --with-test` in `README.md` if needed.

## Migration Plan

1. Opening an existing v1, v2, or v3 SQLite database automatically executes pending migrations including `004_record_notes.sql` inside a single `BEGIN IMMEDIATE` transaction and bumps `PRAGMA user_version` to `4`.
2. Existing records receive empty string `''` for `notes`. No data transformation or user intervention is required.
3. Rollback: if the migration fails, SQLite rolls back the transaction and `Store.open_workspace` returns `Error`, leaving the database at its prior version.
