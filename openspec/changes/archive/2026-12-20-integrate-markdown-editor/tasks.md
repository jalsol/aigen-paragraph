# Tasks

## 1. Dependencies and Schema v4

- [x] 1.1 Add `(cmarkit (>= 0.4.0))` to `dune-project` and `cmarkit` to `lib/dune`, install the dependency (`opam install cmarkit`), and regenerate `paragraph.opam` via `dune build`. Verify `dune build` succeeds with `cmarkit` available.
- [x] 1.2 Add `lib/migrations/004_record_notes.sql` adding `notes TEXT NOT NULL DEFAULT ''` to `areas`, `projects`, `tasks`, and `resources`. Verify `lib/gen_migrations.exe` embeds version 4 when running `dune build`.
- [x] 1.3 Add `notes : string` to `area`, `project`, `task`, and `resource` in `lib/workspace.mli`/`.ml` (default `""` in `new_record`), wire `notes` into `Store.fields` and `Store.load_raw`, and expose `Store.set_notes : t -> kind -> id -> string -> unit Or_error.t` in `lib/store.mli`/`.ml`. Verify existing and new expect tests in `test/store_test.ml` and `test/workspace_test.ml` pass covering v1/v2/v3 → v4 migration (preserving records, links, and `app_settings`), `notes` persistence on create/update/delete, `Store.set_notes` (including failure rollback), and `matches_search` with `notes`.

## 2. Markdown Lowering and Toolbar Helpers

- [x] 2.1 Implement `lib/markdown_doc.mli`/`.ml` using `Cmarkit.Doc.of_string ~strict:false` to lower CommonMark + GFM (headings 1–6, paragraphs, bold, italic, strikethrough, inline code, fenced code blocks, blockquotes, ordered/unordered lists, read-only task list checkboxes, horizontal rules, aligned monospace tables, and links validated with `Workspace.openable_url`) plus pure toolbar edit helpers (`wrap_selection`, `toggle_line_prefix`, `cycle_heading`, `insert_link`). Register `markdown_doc` in `lib/dune`.
- [x] 2.2 Add expect tests in `test/workspace_test.ml` (or a new `test/markdown_doc_test.ml`) covering headings, nested emphasis/strikethrough, fenced code blocks, blockquotes, task lists, aligned tables, valid vs rejected link schemes (`https://`, `mailto:` vs `javascript:`), and toolbar selection/cursor transforms. Verify `dune runtest` passes.

## 3. Shared Editor State, Save Guard, and Theme Plumbing

- [x] 3.1 Extend `bin/themes.ml` CSS to cover `textview text` (explicit background and foreground) and `textview:focus` border color so source and preview widgets match every palette. Verify `dune build` succeeds.
- [x] 3.2 Factor a reusable `open_uri : string -> unit` helper alongside `open_data_folder` in `bin/ui_helpers.ml` (using the same double-fork `open`/`xdg-open` launcher) and add a non-blocking `confirm_unsaved_notes` dialog offering `Cancel`, `Discard`, and `Save`. Verify `dune build` succeeds.
- [x] 3.3 Add shared notes editor state (`notes_buffer : GText.buffer`, `notes_saved_text`, `notes_owner`, `notes_dirty`, `notes_error`, `loading_notes` guard) and callbacks (`on_notes_state_changed`, `refresh_preview`, `refresh_editor_theme`, `switch_to_editor_tab`, `save_active_notes`) to `bin/app_state.ml`, and gate `select` and `open_new` behind `confirm_leave_notes` (supporting a bypass flag for post-save reload). Also clear dirty notes cleanly after confirmed deletion in `bin/ui_helpers.ml`. Verify `dune build` succeeds.

## 4. Markdown View, Inspector Integration, and App Shell

- [x] 4.1 Create `bin/markdown_view.ml` (registering it in `bin/dune`) providing:
  - A reusable theme-aware preview renderer translating `Markdown_doc` output into GTK `TextTag`s (with `apply_theme` updating colors across all 13 palettes) and clickable link hit-testing/hover cursor invoking `Ui_helpers.open_uri` only for validated URLs.
  - The full `Editor` tab showing active record title, `*Unsaved` indicator, `Edit | Split | Preview` mode toggle, `Save` button, inline error label, formatting toolbar (`B`, `I`, `S`, `Code`, `H`, `List`, `Task`, `Quote`, `Link`), horizontal paned source/preview views (debounced live preview in `Split` mode), and empty-state placeholder when no record is selected.
  - A compact Inspector editor helper sharing `state.notes_buffer` with `Edit | Preview` toggle, `*Unsaved` indicator, and `Expand` button switching to the `Editor` tab.
- [x] 4.2 Embed the compact notes editor into `bin/inspector_view.ml`, include `notes` from the shared buffer when saving any record (new or existing) via the Inspector `Save` button, update `notes_saved_text` on successful save before reloading/reselecting, and route Inspector `Save` callback so `Ctrl+S` on a new record works cleanly. Verify `dune build` succeeds.
- [x] 4.3 Wire the `Editor` tab into the main notebook (after `Resources`) in `bin/paragraph.ml`, add `File -> Save Notes` with `Ctrl+S` accelerator, route `File -> Quit` (`Ctrl+Q`) and `window#event#connect#delete` through the dirty-notes close guard, and trigger `refresh_editor_theme` from `App_state.set_theme`. Verify `dune build` succeeds.
- [x] 4.4 Update `bin/list_views.ml` so `matches_search` on Areas, Projects, Tasks, and Resources includes `notes`. Verify `dune build` succeeds.

## 5. Verification and Documentation

- [x] 5.1 Extend `test/e2e/desktop.py` to exercise creating a task with notes, live sync between Inspector and `Editor` tab via `Expand`, toolbar formatting, `Split`/`Preview` rendering, explicit save (`Save` / `Ctrl+S`) with `*Unsaved` clearing, `Cancel` / `Discard` unsaved guard on record switch and window close, searching by notes text, theme switch refreshing editor/preview styling, and persistence across restart. Verify `dune runtest && dune build @test/e2e/e2e` passes.
- [x] 5.2 Update `README.md` (features, architecture, `cmarkit` dependency/schema v4 note, `Ctrl+S` shortcut) and confirm `dune build` and `dune runtest` stay green.
