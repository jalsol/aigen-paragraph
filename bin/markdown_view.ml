open! Base
open Paragraph_workspace
open Ui_helpers

type preview =
  { widget : GObj.widget
  ; render : string -> unit
  ; apply_theme : Themes.palette -> unit
  }

let marker_of_item = function
  | Markdown_doc.Bullet -> "• "
  | Markdown_doc.Number n -> Printf.sprintf "%d. " n
  | Markdown_doc.Task Markdown_doc.Checked -> "☑ "
  | Markdown_doc.Task Markdown_doc.Unchecked -> "☐ "
  | Markdown_doc.Task Markdown_doc.Cancelled -> "☒ "
  | Markdown_doc.Task Markdown_doc.Other -> "☐ "
;;

let heading_tag_name = function
  | 1 -> "h1"
  | 2 -> "h2"
  | 3 -> "h3"
  | 4 -> "h4"
  | 5 -> "h5"
  | _ -> "h6"
;;

let create_preview ?height (palette : Themes.palette) ~packing =
  let scroll =
    GBin.scrolled_window ?height ~hpolicy:`AUTOMATIC ~vpolicy:`AUTOMATIC ~packing ()
  in
  let buffer = GText.buffer () in
  let view =
    GText.view
      ~buffer
      ~editable:false
      ~cursor_visible:false
      ~wrap_mode:`WORD_CHAR
      ~packing:scroll#add
      ()
  in
  view#set_left_margin 10;
  view#set_right_margin 10;
  view#set_pixels_above_lines 2;
  view#set_pixels_below_lines 2;
  view#misc#set_name "Markdown preview";
  let make name props = buffer#create_tag ~name props in
  let t_h1 = make "h1" [ `WEIGHT `BOLD; `SIZE_POINTS 17.5; `PIXELS_ABOVE_LINES 6; `PIXELS_BELOW_LINES 4 ] in
  let t_h2 = make "h2" [ `WEIGHT `BOLD; `SIZE_POINTS 15.0; `PIXELS_ABOVE_LINES 5; `PIXELS_BELOW_LINES 3 ] in
  let t_h3 = make "h3" [ `WEIGHT `BOLD; `SIZE_POINTS 13.0; `PIXELS_ABOVE_LINES 4; `PIXELS_BELOW_LINES 2 ] in
  let t_h4 = make "h4" [ `WEIGHT `BOLD; `SIZE_POINTS 12.0; `PIXELS_ABOVE_LINES 3; `PIXELS_BELOW_LINES 2 ] in
  let t_h5 = make "h5" [ `WEIGHT `BOLD; `SIZE_POINTS 11.0; `PIXELS_ABOVE_LINES 2; `PIXELS_BELOW_LINES 1 ] in
  let t_h6 = make "h6" [ `WEIGHT `BOLD; `SIZE_POINTS 10.5; `PIXELS_ABOVE_LINES 2; `PIXELS_BELOW_LINES 1 ] in
  let t_bold = make "bold" [ `WEIGHT `BOLD ] in
  let t_italic = make "italic" [ `STYLE `ITALIC ] in
  let t_strike = make "strike" [ `STRIKETHROUGH true ] in
  let t_code_inline = make "code_inline" [ `FAMILY "monospace" ] in
  let t_code_block =
    make
      "code_block"
      [ `FAMILY "monospace"
      ; `LEFT_MARGIN 16
      ; `RIGHT_MARGIN 10
      ; `WRAP_MODE `NONE
      ; `PIXELS_ABOVE_LINES 2
      ; `PIXELS_BELOW_LINES 2
      ]
  in
  let t_quote = make "quote" [ `LEFT_MARGIN 18; `STYLE `ITALIC ] in
  let t_list_marker = make "list_marker" [ `WEIGHT `BOLD ] in
  let t_task_checked = make "task_checked" [ `WEIGHT `BOLD ] in
  let t_task_unchecked = make "task_unchecked" [ `WEIGHT `BOLD ] in
  let t_table = make "table" [ `FAMILY "monospace"; `WRAP_MODE `NONE ] in
  let t_hr = make "hr" [ `FAMILY "monospace" ] in
  let t_link = make "link" [ `UNDERLINE `SINGLE ] in
  let t_muted = make "muted" [ `STYLE `ITALIC ] in
  let heading_tag level =
    match heading_tag_name level with
    | "h1" -> t_h1
    | "h2" -> t_h2
    | "h3" -> t_h3
    | "h4" -> t_h4
    | "h5" -> t_h5
    | _ -> t_h6
  in
  let apply_theme (p : Themes.palette) =
    List.iter [ t_h1; t_h2; t_h3; t_h4; t_h5; t_h6 ] ~f:(fun t ->
      t#set_property (`FOREGROUND p.accent));
    t_code_inline#set_property (`BACKGROUND p.surface_alt);
    t_code_inline#set_property (`FOREGROUND p.fg);
    t_code_block#set_property (`PARAGRAPH_BACKGROUND p.surface_alt);
    t_code_block#set_property (`BACKGROUND p.surface_alt);
    t_code_block#set_property (`FOREGROUND p.fg);
    t_quote#set_property (`FOREGROUND p.fg_muted);
    t_list_marker#set_property (`FOREGROUND p.accent);
    t_task_checked#set_property (`FOREGROUND p.accent);
    t_task_unchecked#set_property (`FOREGROUND p.fg_muted);
    t_table#set_property (`PARAGRAPH_BACKGROUND p.surface_alt);
    t_table#set_property (`FOREGROUND p.fg);
    t_hr#set_property (`FOREGROUND p.border);
    t_link#set_property (`FOREGROUND p.accent);
    t_muted#set_property (`FOREGROUND p.fg_muted)
  in
  apply_theme palette;
  let link_ranges : (int * int * string) list ref = ref [] in
  let insert_tagged text tags =
    let start_off = buffer#end_iter#offset in
    buffer#insert text;
    let stop_off = buffer#end_iter#offset in
    let start = buffer#get_iter (`OFFSET start_off) in
    let stop = buffer#get_iter (`OFFSET stop_off) in
    List.iter tags ~f:(fun tag -> buffer#apply_tag tag ~start ~stop);
    start_off, stop_off
  in
  let insert_spans ?(extra_tags = []) spans =
    List.iter spans ~f:(fun (sp : Markdown_doc.span) ->
      let tags = ref extra_tags in
      let link_uri = ref None in
      List.iter sp.styles ~f:(function
        | Markdown_doc.Bold -> tags := t_bold :: !tags
        | Markdown_doc.Italic -> tags := t_italic :: !tags
        | Markdown_doc.Strike -> tags := t_strike :: !tags
        | Markdown_doc.Code -> tags := t_code_inline :: !tags
        | Markdown_doc.Link uri ->
          tags := t_link :: !tags;
          link_uri := Some uri);
      let s, e = insert_tagged sp.text !tags in
      Option.iter !link_uri ~f:(fun uri -> link_ranges := (s, e, uri) :: !link_ranges))
  in
  let rec insert_block ?(extra_tags = []) ?(prefix = "") block =
    let open Markdown_doc in
    match block with
    | Heading (level, spans) ->
      if not (String.is_empty prefix) then buffer#insert prefix;
      insert_spans ~extra_tags:(heading_tag level :: extra_tags) spans;
      buffer#insert "\n\n"
    | Paragraph spans ->
      if not (String.is_empty prefix) then buffer#insert prefix;
      insert_spans ~extra_tags spans;
      buffer#insert "\n\n"
    | Code_block { language; code } ->
      Option.iter language ~f:(fun lang ->
        ignore (insert_tagged (lang ^ "\n") [ t_muted; t_code_block ]));
      let content = if String.is_empty code then " " else code in
      ignore (insert_tagged (content ^ "\n") [ t_code_block ]);
      buffer#insert "\n"
    | Block_quote inner ->
      List.iter inner ~f:(insert_block ~extra_tags:(t_quote :: extra_tags) ~prefix:"│ ")
    | List_item { depth; marker; blocks } ->
      let indent = String.make (depth * 2) ' ' in
      let marker_tag =
        match marker with
        | Task Checked -> t_task_checked
        | Task _ -> t_task_unchecked
        | Bullet | Number _ -> t_list_marker
      in
      let marker_text = indent ^ marker_of_item marker in
      (match blocks with
       | [] ->
         ignore (insert_tagged marker_text [ marker_tag ]);
         buffer#insert "\n"
       | first :: rest ->
         (match first with
          | Paragraph spans ->
            ignore (insert_tagged marker_text [ marker_tag ]);
            insert_spans ~extra_tags spans;
            buffer#insert "\n"
          | other ->
            ignore (insert_tagged marker_text [ marker_tag ]);
            insert_block ~extra_tags other);
         List.iter rest ~f:(insert_block ~extra_tags ~prefix:(indent ^ "  ")))
    | Table formatted ->
      ignore (insert_tagged (formatted ^ "\n") [ t_table ]);
      buffer#insert "\n"
    | Thematic_break ->
      ignore (insert_tagged "────────────────────────────────\n" [ t_hr ]);
      buffer#insert "\n"
  in
  let render raw =
    link_ranges := [];
    buffer#set_text "";
    if String.is_empty (String.strip raw)
    then ignore (insert_tagged "No notes yet." [ t_muted ])
    else (
      let blocks = Markdown_doc.parse raw in
      List.iter blocks ~f:(insert_block ?extra_tags:None ?prefix:None);
      let len = buffer#char_count in
      if len > 0
      then (
        let tail_start = buffer#get_iter (`OFFSET (Int.max 0 (len - 2))) in
        let tail = buffer#get_text ~start:tail_start ~stop:buffer#end_iter () in
        if String.equal tail "\n\n"
        then buffer#delete ~start:(buffer#get_iter (`OFFSET (len - 2))) ~stop:buffer#end_iter
        else if String.is_suffix tail ~suffix:"\n"
        then buffer#delete ~start:(buffer#get_iter (`OFFSET (len - 1))) ~stop:buffer#end_iter))
  in
  let link_at_coords ~x ~y =
    let bx, by = view#window_to_buffer_coords ~tag:`TEXT ~x ~y in
    let iter = view#get_iter_at_location ~x:bx ~y:by in
    let off = iter#offset in
    List.find_map !link_ranges ~f:(fun (s, e, uri) ->
      if off >= s && off < e then Some uri else None)
  in
  let set_cursor cursor_type =
    Option.iter (view#get_window `TEXT) ~f:(fun win ->
      let cursor = Gdk.Cursor.create cursor_type in
      Gdk.Window.set_cursor win cursor)
  in
  ignore
    (view#event#connect#motion_notify ~callback:(fun ev ->
       let x = Int.of_float (GdkEvent.Motion.x ev) in
       let y = Int.of_float (GdkEvent.Motion.y ev) in
       (match link_at_coords ~x ~y with
        | Some _ -> set_cursor `HAND2
        | None -> set_cursor `XTERM);
       false));
  ignore
    (view#event#connect#button_release ~callback:(fun ev ->
       if GdkEvent.Button.button ev = 1
       then (
         let s, e = buffer#selection_bounds in
         if s#offset = e#offset
         then (
           let x = Int.of_float (GdkEvent.Button.x ev) in
           let y = Int.of_float (GdkEvent.Button.y ev) in
           Option.iter (link_at_coords ~x ~y) ~f:(fun uri ->
             try open_uri uri with
             | _ -> ())));
       false));
  { widget = scroll#coerce; render; apply_theme }
;;

let apply_edit (state : App_state.t) (source_view : GText.view) transform =
  if state.notes_active
  then (
    let text = App_state.notes_text state in
    let s, e = state.notes_buffer#selection_bounds in
    let res : Markdown_doc.edit_result =
      transform text ~sel_start:s#offset ~sel_end:e#offset
    in
    state.notes_buffer#set_text res.text;
    let start_it = state.notes_buffer#get_iter (`OFFSET res.sel_start) in
    let stop_it = state.notes_buffer#get_iter (`OFFSET res.sel_end) in
    state.notes_buffer#select_range start_it stop_it;
    source_view#misc#grab_focus ())
;;

type editor_mode =
  | Edit_only
  | Split_view
  | Preview_only

type controller =
  { attach_inspector : GPack.box -> unit
  ; clear_inspector_hook : unit -> unit
  }

let create (state : App_state.t) ~packing =
  let root = GPack.vbox ~spacing:6 ~border_width:10 ~packing () in
  let header = GPack.hbox ~spacing:8 ~packing:(fun w -> root#pack w) () in
  let title_label =
    GMisc.label ~text:"Select a record to edit its notes." ~xalign:0.0 ()
  in
  title_label#set_use_markup true;
  header#pack ~expand:true ~fill:true title_label#coerce;
  let dirty_label = GMisc.label ~text:"" ~xalign:0.0 () in
  dirty_label#misc#set_name "Editor dirty indicator";
  header#pack dirty_label#coerce;
  let mode = ref Split_view in
  let edit_btn =
    icon_toggle_button "document-edit-symbolic" ~tooltip:"Edit only" ~active:false
  in
  let split_btn =
    icon_toggle_button "view-dual-symbolic" ~tooltip:"Split view" ~active:true
  in
  let prev_btn =
    icon_toggle_button "view-reveal-symbolic" ~tooltip:"Preview only" ~active:false
  in
  header#pack edit_btn#coerce;
  header#pack split_btn#coerce;
  header#pack prev_btn#coerce;
  let save_btn = GButton.button ~label:"Save" () in
  set_button_icon save_btn "document-save-symbolic";
  save_btn#misc#set_tooltip_text "Save notes (Ctrl+S)";
  header#pack save_btn#coerce;
  let open_notes_btn =
    icon_button
      "folder-open-symbolic"
      ~tooltip:"Open notes folder"
      (fun () ->
         let data_dir = Stdlib.Filename.dirname state.db_path in
         try open_notes_folder ~data_dir state.snapshot.records with
         | exn ->
           state.notes_error <- "Unable to open notes folder. " ^ Exn.to_string exn;
           state.on_notes_state_changed ())
  in
  header#pack open_notes_btn#coerce;
  let error_label = GMisc.label ~text:"" ~xalign:0.0 () in
  error_label#set_line_wrap true;
  root#pack error_label#coerce;
  let toolbar = GPack.hbox ~spacing:4 ~packing:(fun w -> root#pack w) () in
  let body = GPack.vbox ~packing:(fun w -> root#pack ~expand:true ~fill:true w) () in
  let empty_label =
    GMisc.label ~text:"Select a record in any tab to write and preview Markdown notes." ()
  in
  body#pack ~expand:true ~fill:true empty_label#coerce;
  let paned =
    GPack.paned `HORIZONTAL ~packing:(fun w -> body#pack ~expand:true ~fill:true w) ()
  in
  paned#set_position 380;
  let src_scroll =
    GBin.scrolled_window ~hpolicy:`AUTOMATIC ~vpolicy:`AUTOMATIC ~packing:paned#add1 ()
  in
  let source_view =
    GText.view
      ~buffer:state.notes_buffer
      ~wrap_mode:`WORD_CHAR
      ~packing:src_scroll#add
      ()
  in
  source_view#set_left_margin 10;
  source_view#set_right_margin 10;
  source_view#set_pixels_above_lines 2;
  source_view#set_pixels_below_lines 2;
  source_view#misc#set_name "Markdown editor source";
  let tab_preview = create_preview state.theme ~packing:paned#add2 in
  let add_icon_tool icon_name tooltip f =
    ignore
      (icon_button
         ~packing:(fun w -> toolbar#pack w)
         icon_name
         ~tooltip
         (fun () -> apply_edit state source_view f))
  in
  let add_text_tool btn_label tooltip f =
    let btn = GButton.button ~label:btn_label ~packing:(fun w -> toolbar#pack w) () in
    btn#misc#set_tooltip_text tooltip;
    ignore (btn#connect#clicked ~callback:(fun () -> apply_edit state source_view f))
  in
  add_icon_tool "format-text-bold-symbolic" "Bold" (fun text ~sel_start ~sel_end ->
    Markdown_doc.wrap_selection
      text
      ~sel_start
      ~sel_end
      ~prefix:"**"
      ~suffix:"**"
      ~placeholder:"bold");
  add_icon_tool "format-text-italic-symbolic" "Italic" (fun text ~sel_start ~sel_end ->
    Markdown_doc.wrap_selection
      text
      ~sel_start
      ~sel_end
      ~prefix:"*"
      ~suffix:"*"
      ~placeholder:"italic");
  add_icon_tool
    "format-text-strikethrough-symbolic"
    "Strikethrough"
    (fun text ~sel_start ~sel_end ->
       Markdown_doc.wrap_selection
         text
         ~sel_start
         ~sel_end
         ~prefix:"~~"
         ~suffix:"~~"
         ~placeholder:"text");
  add_icon_tool "utilities-terminal-symbolic" "Inline code" (fun text ~sel_start ~sel_end ->
    Markdown_doc.wrap_selection
      text
      ~sel_start
      ~sel_end
      ~prefix:"`"
      ~suffix:"`"
      ~placeholder:"code");
  add_text_tool "H" "Cycle heading level" Markdown_doc.cycle_heading;
  add_icon_tool "view-list-bullet-symbolic" "Bullet list" (fun text ~sel_start ~sel_end ->
    Markdown_doc.toggle_line_prefix text ~sel_start ~sel_end ~prefix:"- ");
  add_icon_tool "checkbox-checked-symbolic" "Task list" (fun text ~sel_start ~sel_end ->
    Markdown_doc.toggle_line_prefix text ~sel_start ~sel_end ~prefix:"- [ ] ");
  add_icon_tool "format-indent-more-symbolic" "Blockquote" (fun text ~sel_start ~sel_end ->
    Markdown_doc.toggle_line_prefix text ~sel_start ~sel_end ~prefix:"> ");
  add_icon_tool "insert-link-symbolic" "Insert link" Markdown_doc.insert_link;
  (* Optional active Inspector preview + status hooks *)
  let insp_sync : (unit -> unit) option ref = ref None in
  let insp_preview : preview option ref = ref None in
  let insp_preview_visible : (unit -> bool) ref = ref (fun () -> false) in
  let refresh_all_previews () =
    let text = App_state.notes_text state in
    if not (Poly.equal !mode Edit_only) then tab_preview.render text;
    if !insp_preview_visible ()
    then Option.iter !insp_preview ~f:(fun p -> p.render text)
  in
  let pending_timer : GMain.Timeout.id option ref = ref None in
  let schedule_preview_refresh () =
    Option.iter !pending_timer ~f:GMain.Timeout.remove;
    pending_timer := None;
    let id =
      GMain.Timeout.add ~ms:120 ~callback:(fun () ->
        pending_timer := None;
        refresh_all_previews ();
        false)
    in
    pending_timer := Some id
  in
  let updating_mode = ref false in
  let apply_mode next =
    if not !updating_mode
    then (
      updating_mode := true;
      mode := next;
      edit_btn#set_active (Poly.equal next Edit_only);
      split_btn#set_active (Poly.equal next Split_view);
      prev_btn#set_active (Poly.equal next Preview_only);
      (match next with
       | Edit_only ->
         src_scroll#misc#show ();
         tab_preview.widget#misc#hide ()
       | Split_view ->
         src_scroll#misc#show ();
         tab_preview.widget#misc#show ();
         refresh_all_previews ()
       | Preview_only ->
         src_scroll#misc#hide ();
         tab_preview.widget#misc#show ();
         refresh_all_previews ());
      updating_mode := false)
  in
  ignore (edit_btn#connect#toggled ~callback:(fun () -> if edit_btn#active then apply_mode Edit_only));
  ignore (split_btn#connect#toggled ~callback:(fun () -> if split_btn#active then apply_mode Split_view));
  ignore (prev_btn#connect#toggled ~callback:(fun () -> if prev_btn#active then apply_mode Preview_only));
  ignore
    (save_btn#connect#clicked ~callback:(fun () ->
       ignore (App_state.save_active_notes state)));
  let sync_ui () =
    if state.notes_active
    then (
      title_label#set_label
        (Printf.sprintf "<b>%s</b>" (Glib.Markup.escape_text state.notes_label));
      empty_label#misc#hide ();
      paned#misc#show ();
      toolbar#misc#set_sensitive true;
      source_view#set_editable true;
      save_btn#misc#set_sensitive (state.notes_dirty || Option.is_none state.notes_owner))
    else (
      title_label#set_label "<b>Notes Editor</b>";
      empty_label#misc#show ();
      paned#misc#hide ();
      toolbar#misc#set_sensitive false;
      source_view#set_editable false;
      save_btn#misc#set_sensitive false);
    dirty_label#set_text (if state.notes_dirty then "*Unsaved" else "");
    error_label#set_text state.notes_error;
    if String.is_empty state.notes_error
    then error_label#misc#hide ()
    else error_label#misc#show ();
    Option.iter !insp_sync ~f:(fun f -> f ())
  in
  state.on_notes_state_changed <- sync_ui;
  state.refresh_preview <- refresh_all_previews;
  state.refresh_editor_theme <-
    (fun () ->
      tab_preview.apply_theme state.theme;
      Option.iter !insp_preview ~f:(fun p -> p.apply_theme state.theme);
      refresh_all_previews ());
  ignore
    (state.notes_buffer#connect#changed ~callback:(fun () ->
       if not state.loading_notes && state.notes_active
       then schedule_preview_refresh ()));
  apply_mode Split_view;
  sync_ui ();
  let clear_inspector_hook () =
    insp_sync := None;
    insp_preview := None;
    insp_preview_visible := (fun () -> false)
  in
  let attach_inspector (container : GPack.box) =
    clear_inspector_hook ();
    ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> container#pack ~padding:4 w) ());
    let row = GPack.hbox ~spacing:4 ~packing:(fun w -> container#pack w) () in
    ignore (heading row "Notes");
    let insp_dirty = GMisc.label ~text:"" ~xalign:0.0 () in
    insp_dirty#misc#set_name "Inspector notes dirty";
    row#pack ~expand:true ~fill:true insp_dirty#coerce;
    let insp_mode = ref `Edit in
    let i_edit =
      icon_toggle_button "document-edit-symbolic" ~tooltip:"Edit notes" ~active:true
    in
    let i_prev =
      icon_toggle_button "view-reveal-symbolic" ~tooltip:"Preview notes" ~active:false
    in
    let expand_btn =
      icon_button
        "view-fullscreen-symbolic"
        ~tooltip:"Open in Editor tab"
        (fun () -> state.switch_to_editor_tab ())
    in
    row#pack i_edit#coerce;
    row#pack i_prev#coerce;
    row#pack expand_btn#coerce;
    let i_src_scroll =
      GBin.scrolled_window
        ~height:110
        ~hpolicy:`AUTOMATIC
        ~vpolicy:`AUTOMATIC
        ~packing:(fun w -> container#pack w)
        ()
    in
    let i_source =
      GText.view
        ~buffer:state.notes_buffer
        ~wrap_mode:`WORD_CHAR
        ~packing:i_src_scroll#add
        ()
    in
    i_source#set_left_margin 6;
    i_source#set_right_margin 6;
    i_source#misc#set_name "Inspector notes editor";
    let i_preview =
      create_preview ~height:110 state.theme ~packing:(fun w -> container#pack w)
    in
    i_preview.widget#misc#hide ();
    let i_err = GMisc.label ~text:"" ~xalign:0.0 () in
    i_err#set_line_wrap true;
    container#pack i_err#coerce;
    let sync_insp () =
      insp_dirty#set_text (if state.notes_dirty then "*Unsaved" else "");
      i_err#set_text state.notes_error;
      if String.is_empty state.notes_error
      then i_err#misc#hide ()
      else i_err#misc#show ()
    in
    let toggling = ref false in
    let set_insp_mode m =
      if not !toggling
      then (
        toggling := true;
        insp_mode := m;
        i_edit#set_active (Poly.equal m `Edit);
        i_prev#set_active (Poly.equal m `Preview);
        (match m with
         | `Edit ->
           i_src_scroll#misc#show ();
           i_preview.widget#misc#hide ()
         | `Preview ->
           i_src_scroll#misc#hide ();
           i_preview.render (App_state.notes_text state);
           i_preview.widget#misc#show ());
        toggling := false)
    in
    ignore (i_edit#connect#toggled ~callback:(fun () -> if i_edit#active then set_insp_mode `Edit));
    ignore (i_prev#connect#toggled ~callback:(fun () -> if i_prev#active then set_insp_mode `Preview));
    insp_sync := Some sync_insp;
    insp_preview := Some i_preview;
    insp_preview_visible := (fun () -> Poly.equal !insp_mode `Preview);
    sync_insp ()
  in
  { attach_inspector; clear_inspector_hook }
;;
