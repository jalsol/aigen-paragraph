open! Core
open Paragraph_workspace
open Workspace

let app_icon_xpm =
  [| "16 16 3 1"
   ; ". c None"
   ; "# c #2f6697"
   ; "+ c #ffffff"
   ; "................"
   ; "..############.."
   ; ".##############."
   ; ".##++++++++++##."
   ; ".##++######++##."
   ; ".##++######++##."
   ; ".##++######++##."
   ; ".##++++++++++##."
   ; ".##++##++++++++."
   ; ".##++##++####..."
   ; ".##++##++#++++.."
   ; ".##++##++#++++.."
   ; ".##++##++####..."
   ; ".##############."
   ; "..############.."
   ; "................"
  |]
;;

let run db ~db_path =
  let snapshot =
    match Store.snapshot db with
    | Ok snap -> snap
    | Error err -> failwith (Error.to_string_hum err)
  in
  let initial_theme =
    match Store.get_setting db ~key:"theme" with
    | Ok (Some name) -> Themes.find name
    | Ok None | Error _ -> Themes.default
  in
  Themes.apply initial_theme;
  let window = GWindow.window ~title:application_name ~width:1200 ~height:760 () in
  window#set_icon (Some (GdkPixbuf.from_xpm_data app_icon_xpm));
  let accel_group = GtkData.AccelGroup.create () in
  window#add_accel_group accel_group;
  let state = App_state.create ~db ~db_path ~window ~snapshot ~theme:initial_theme in
  let root = GPack.vbox ~packing:window#add () in
  let menubar = GMenu.menu_bar ~packing:(fun w -> root#pack w) () in
  let split =
    GPack.paned `HORIZONTAL ~packing:(fun w -> root#pack ~expand:true ~fill:true w) ()
  in
  split#set_position 780;
  let tabs = GPack.notebook ~packing:split#add1 () in
  let add_tab title build =
    let tab_label = (GMisc.label ~text:title ())#coerce in
    build ~packing:(fun widget -> ignore (tabs#append_page ~tab_label widget))
  in
  add_tab "Workspace" (Workspace_view.create state);
  add_tab "Areas" (List_views.create_areas state);
  add_tab "Projects" (List_views.create_projects state);
  add_tab "Tasks" (List_views.create_tasks state);
  add_tab "Resources" (List_views.create_resources state);
  let editor_label = (GMisc.label ~text:"Editor" ())#coerce in
  let editor_page = ref 0 in
  let editor_controller =
    Markdown_view.create state ~packing:(fun widget ->
      editor_page := tabs#append_page ~tab_label:editor_label widget)
  in
  state.switch_to_editor_tab <- (fun () -> tabs#goto_page !editor_page);
  state.sync_notes_dir <-
    (fun () ->
      let data_dir = Filename.dirname db_path in
      try ignore (Ui_helpers.sync_notes_folder ~data_dir state.snapshot.records) with
      | _ -> ());
  state.prompt_unsaved <-
    (fun ~record_label ~on_save ~on_discard ->
      Ui_helpers.confirm_unsaved_notes
        ~parent:window
        ~record_label
        ~on_save
        ~on_discard);
  let update_graph, redraw_graph =
    let graph_label = (GMisc.label ~text:"Graph" ())#coerce in
    Graph_view.create
      ~packing:(fun widget -> ignore (tabs#append_page ~tab_label:graph_label widget))
      ~selected:(fun () -> state.selection)
      ~select:(App_state.select state)
      ~theme:(fun () -> state.theme)
  in
  state.refresh_graph <-
    (fun () -> update_graph (graph state.snapshot.records state.snapshot.attachments));
  state.redraw_graph <- redraw_graph;
  add_tab "Settings" (Settings_view.create state);
  let sidebar = Inspector_view.create state ~editor:editor_controller ~packing:split#add2 in
  (* Menu bar: File (Ctrl+S, Ctrl+Q), Window (Ctrl+I), Theme (persisted) *)
  let request_quit () =
    App_state.confirm_leave_notes state ~continue:GMain.quit
  in
  let file_item = GMenu.menu_item ~label:"File" ~packing:menubar#append () in
  let file_menu = GMenu.menu ~packing:file_item#set_submenu () in
  let save_notes_item =
    GMenu.menu_item ~label:"Save Notes" ~packing:file_menu#append ()
  in
  save_notes_item#add_accelerator
    ~group:accel_group
    ~modi:[ `CONTROL ]
    ~flags:[ `VISIBLE ]
    GdkKeysyms._s;
  ignore
    (save_notes_item#connect#activate ~callback:(fun () ->
       ignore (App_state.save_active_notes state)));
  let quit_item = GMenu.menu_item ~label:"Quit" ~packing:file_menu#append () in
  quit_item#add_accelerator
    ~group:accel_group
    ~modi:[ `CONTROL ]
    ~flags:[ `VISIBLE ]
    GdkKeysyms._q;
  ignore (quit_item#connect#activate ~callback:request_quit);
  let window_item = GMenu.menu_item ~label:"Window" ~packing:menubar#append () in
  let window_menu = GMenu.menu ~packing:window_item#set_submenu () in
  let inspector_toggle =
    GMenu.check_menu_item ~label:"Inspector" ~active:true ~packing:window_menu#append ()
  in
  inspector_toggle#add_accelerator
    ~group:accel_group
    ~modi:[ `CONTROL ]
    ~flags:[ `VISIBLE ]
    GdkKeysyms._i;
  ignore
    (inspector_toggle#connect#toggled ~callback:(fun () ->
       if inspector_toggle#active then sidebar#misc#show () else sidebar#misc#hide ()));
  let theme_item = GMenu.menu_item ~label:"Theme" ~packing:menubar#append () in
  let theme_menu = GMenu.menu ~packing:theme_item#set_submenu () in
  let first_group = ref None in
  List.iter Themes.all ~f:(fun palette ->
    let active = String.equal palette.name state.theme.name in
    let item =
      GMenu.radio_menu_item
        ?group:!first_group
        ~label:palette.name
        ~active
        ~packing:theme_menu#append
        ()
    in
    if Option.is_none !first_group then first_group := Some item#group;
    ignore
      (item#connect#toggled ~callback:(fun () ->
         if item#active then App_state.set_theme state palette)));
  state.refresh_graph ();
  ignore
    (window#event#connect#delete ~callback:(fun _ ->
       if state.notes_dirty
       then (
         request_quit ();
         true)
       else false));
  ignore (window#connect#destroy ~callback:GMain.quit);
  window#show ();
  GMain.main ()
;;

let () =
  ignore (GMain.init ());
  let db_path = Ui_helpers.database_path () in
  match Store.open_workspace db_path with
  | Error err ->
    let dialog =
      GWindow.message_dialog
        ~message_type:`ERROR
        ~buttons:GWindow.Buttons.close
        ~message:("Unable to open Paragraph. " ^ Error.to_string_hum err)
        ()
    in
    ignore (dialog#run ());
    dialog#destroy ();
    exit 1
  | Ok db ->
    Exn.protect
      ~finally:(fun () -> ignore (Store.close db))
      ~f:(fun () -> run db ~db_path)
;;
