open! Core
open Paragraph_workspace
open Workspace

let kind_label = function
  | Area -> "Area"
  | Project -> "Project"
  | Task -> "Task"
  | Resource -> "Resource"
;;

let sections =
  [ Area, "Areas"; Project, "Projects"; Task, "Tasks"; Resource, "Resources" ]
;;

let clear (box : GPack.box) = List.iter ~f:(fun child -> child#destroy ()) box#children

let button (box : GPack.box) label callback =
  let widget = GButton.button ~label ~packing:(fun widget -> box#pack widget) () in
  ignore (widget#connect#clicked ~callback)
;;

let label (box : GPack.box) text =
  GMisc.label ~text ~xalign:0. ~packing:(fun widget -> box#pack widget) ()
;;

let heading (box : GPack.box) text =
  let widget = label box text in
  widget#set_use_markup true;
  widget#set_label ("<b>" ^ Glib.Markup.escape_text text ^ "</b>");
  widget
;;

let text_field (box : GPack.box) title value =
  let caption = label box title in
  let entry = GEdit.entry ~text:value ~packing:(fun widget -> box#pack widget) () in
  caption#set_mnemonic_widget (Some entry#coerce);
  fun () -> entry#text
;;

let parse_date_string title raw =
  match String.strip raw with
  | "" -> None
  | value ->
    let parsed = Date.of_string value in
    if not (String.equal (Date.to_string parsed) value)
    then invalid_arg (title ^ " must use YYYY-MM-DD");
    Some parsed
;;

let open_date_picker ~parent ~title ~initial ~on_pick =
  let dialog =
    GWindow.dialog ~title:("Pick " ^ title) ~parent ~modal:true ~destroy_with_parent:true ()
  in
  let calendar =
    GMisc.calendar
      ~packing:(fun widget -> dialog#vbox#pack ~expand:true ~fill:true ~padding:6 widget)
      ()
  in
  Option.iter initial ~f:(fun d ->
    let month = Month.to_int (Date.month d) - 1 in
    calendar#select_month ~month ~year:(Date.year d);
    calendar#select_day (Date.day d));
  dialog#add_button "Clear" `REJECT;
  dialog#add_button "Cancel" `CANCEL;
  dialog#add_button "OK" `OK;
  ignore
    (dialog#connect#response ~callback:(fun response ->
       (match response with
        | `OK ->
          let year, month0, day = calendar#date in
          let date = Date.create_exn ~y:year ~m:(Month.of_int_exn (month0 + 1)) ~d:day in
          on_pick (Some date)
        | `REJECT -> on_pick None
        | `CANCEL | `DELETE_EVENT -> ());
       dialog#destroy ()));
  dialog#show ()
;;

let date_field ~parent (box : GPack.box) title value =
  let caption = label box (title ^ " (YYYY-MM-DD)") in
  let entry =
    GEdit.entry
      ~text:(Option.value_map value ~default:"" ~f:Date.to_string)
      ~packing:(fun widget -> box#pack widget)
      ()
  in
  caption#set_mnemonic_widget (Some entry#coerce);
  let pick =
    GButton.button
      ~label:("Pick " ^ String.lowercase title)
      ~packing:(fun widget -> box#pack widget)
      ()
  in
  ignore
    (pick#connect#clicked ~callback:(fun () ->
       let initial =
         try parse_date_string title entry#text with
         | _ -> None
       in
       open_date_picker ~parent ~title ~initial ~on_pick:(function
         | None -> entry#set_text ""
         | Some d -> entry#set_text (Date.to_string d))));
  fun () -> parse_date_string title entry#text
;;

let checkbox (box : GPack.box) title active =
  let widget =
    GButton.check_button ~label:title ~active ~packing:(fun widget -> box#pack widget) ()
  in
  fun () -> widget#active
;;

let enum_selector ~all ~label_of ~equal ~current ~packing () =
  let active =
    Option.value_map
      (List.findi all ~f:(fun _ item -> equal item current))
      ~default:0
      ~f:fst
  in
  let selector, _ =
    GEdit.combo_box_text ~strings:(List.map all ~f:label_of) ~active ~packing ()
  in
  selector
;;

let enum_field (box : GPack.box) title ~all ~label_of ~equal current =
  let caption = label box title in
  let selector =
    enum_selector
      ~all
      ~label_of
      ~equal
      ~current
      ~packing:(fun widget -> box#pack widget)
      ()
  in
  caption#set_mnemonic_widget (Some selector#coerce);
  fun () ->
    let idx = max 0 selector#active in
    Option.value (List.nth all idx) ~default:(List.hd_exn all)
;;

let parent_kind = function
  | Project | Resource -> Some Area
  | Task -> Some Project
  | Area -> None
;;

let parent_id = function
  | Project_record project -> project.area_id
  | Task_record task -> task.project_id
  | Resource_record resource -> resource.area_id
  | Area_record _ -> None
;;

let parent_field box kind parents assigned =
  let entries =
    (None, "Unassigned")
    :: List.map ~f:(fun record -> Some (snd (identity record)), name record) parents
  in
  let caption = label box (kind_label kind) in
  let active =
    Option.value_map
      (List.findi entries ~f:(fun _ (id, _) -> Option.equal equal_id id assigned))
      ~default:0
      ~f:fst
  in
  let selector, _ =
    GEdit.combo_box_text
      ~strings:(List.map entries ~f:snd)
      ~active
      ~packing:(fun widget -> box#pack widget)
      ()
  in
  caption#set_mnemonic_widget (Some selector#coerce);
  fun () -> Option.bind (List.nth entries (max 0 selector#active)) ~f:(fun (id, _) -> id)
;;

let attach_context_menu widget items =
  widget#event#add [ `BUTTON_PRESS ];
  ignore
    (widget#event#connect#button_press ~callback:(fun event ->
       if GdkEvent.Button.button event = 3
       then (
         let menu = GMenu.menu () in
         List.iter items ~f:(fun (title, callback) ->
           let item = GMenu.menu_item ~label:title ~packing:menu#append () in
           ignore (item#connect#activate ~callback));
         menu#popup ~button:3 ~time:(GdkEvent.Button.time event);
         true)
       else false))
;;

let rec mkdir path =
  if not (Sys_unix.file_exists_exn path)
  then (
    mkdir (Filename.dirname path);
    try Core_unix.mkdir ~perm:0o700 path with
    | Core_unix.Unix_error (Core_unix.EEXIST, _, _) -> ())
;;

let database_path () =
  match Sys.getenv "PARAGRAPH_DB" with
  | Some path when not (String.is_empty path) -> path
  | _ ->
    let base =
      match Sys.getenv "XDG_DATA_HOME" with
      | Some path when not (Filename.is_relative path) -> path
      | _ -> Filename.concat (Sys.getenv_exn "HOME") ".local/share"
    in
    let directory = Filename.concat base "paragraph" in
    mkdir directory;
    Filename.concat directory "workspace.sqlite3"
;;

let format_date_cell = function
  | None -> "-"
  | Some d -> Date.to_string d
;;

let make_table ~rows ~columns ~packing =
  GPack.table
    ~rows:(max 1 rows)
    ~columns
    ~row_spacings:4
    ~col_spacings:8
    ~border_width:4
    ~packing
    ()
;;

let table_header (table : GPack.table) headers =
  List.iteri headers ~f:(fun col text ->
    let widget = GMisc.label ~xalign:0. () in
    widget#set_use_markup true;
    widget#set_label ("<b>" ^ Glib.Markup.escape_text text ^ "</b>");
    table#attach ~left:col ~top:0 ~expand:`NONE widget#coerce)
;;

let pluralize count singular plural =
  Printf.sprintf "%d %s" count (if count = 1 then singular else plural)
;;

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

let open_data_folder dir =
  mkdir dir;
  let prog =
    match Sys.getenv "OSTYPE" with
    | Some os when String.is_substring (String.lowercase os) ~substring:"darwin" -> "open"
    | _ -> "xdg-open"
  in
  ignore (Core_unix.create_process ~prog ~args:[ dir ])
;;

let run db ~db_path =
  let current_theme = ref Themes.default in
  Themes.apply !current_theme;
  let window = GWindow.window ~title:application_name ~width:1200 ~height:760 () in
  let icon = GdkPixbuf.from_xpm_data app_icon_xpm in
  window#set_icon (Some icon);
  let root = GPack.vbox ~packing:window#add () in
  let menubar = GMenu.menu_bar ~packing:(fun w -> root#pack w) () in
  let split =
    GPack.paned `HORIZONTAL ~packing:(fun w -> root#pack ~expand:true ~fill:true w) ()
  in
  split#set_position 780;
  let tabs = GPack.notebook ~packing:split#add1 () in
  let sidebar = GBin.scrolled_window ~hpolicy:`NEVER ~packing:split#add2 () in
  let inspector =
    GPack.vbox ~spacing:4 ~border_width:14 ~packing:sidebar#add_with_viewport ()
  in
  let selection = ref None in
  let snapshot = ref (Store.snapshot db) in
  (* Persistent tri-state filter state *)
  let area_filter_done = ref Tri_state.All in
  let area_filter_archived = ref Tri_state.No in
  let project_filter_done = ref Tri_state.All in
  let project_filter_archived = ref Tri_state.No in
  let task_filter_done = ref Tri_state.No in
  let task_filter_inbox = ref Tri_state.All in
  let task_filter_archived = ref Tri_state.No in
  let resource_filter_archived = ref Tri_state.No in
  let records_of_kind kind =
    List.filter !snapshot.records ~f:(fun record ->
      equal_kind (fst (identity record)) kind)
  in
  let find_area id =
    List.find (areas !snapshot.records) ~f:(fun (a : area) -> equal_id a.id id)
  in
  let find_project id =
    List.find (projects !snapshot.records) ~f:(fun (p : project) -> equal_id p.id id)
  in
  let page ?(hpolicy = `AUTOMATIC) title =
    let tab_label = (GMisc.label ~text:title ())#coerce in
    let scroll = GBin.scrolled_window ~hpolicy ~vpolicy:`AUTOMATIC () in
    ignore (tabs#append_page ~tab_label scroll#coerce);
    GPack.vbox ~spacing:8 ~border_width:14 ~packing:scroll#add_with_viewport ()
  in
  let overview = page ~hpolicy:`AUTOMATIC "Workspace" in
  let lists = List.map ~f:(fun (kind, title) -> kind, page title) sections in
  let graph_label = (GMisc.label ~text:"Graph" ())#coerce in
  let on_select = ref (fun _ -> ()) in
  let on_refresh = ref (fun () -> ()) in
  let update_graph, redraw_graph =
    Graph_view.create
      ~packing:(fun widget -> ignore (tabs#append_page ~tab_label:graph_label widget))
      ~selected:(fun () -> !selection)
      ~select:(fun key -> !on_select key)
      ~theme:(fun () -> !current_theme)
  in
  let settings_box = page "Settings" in
  let data_dir = Filename.dirname db_path in
  ignore (heading settings_box "Data Folder");
  let path_label = label settings_box ("Database: " ^ db_path) in
  path_label#set_selectable true;
  let dir_label = label settings_box ("Folder: " ^ data_dir) in
  dir_label#set_selectable true;
  let settings_status = label settings_box "" in
  button settings_box "Open Data Folder" (fun () ->
    try open_data_folder data_dir with
    | exn -> settings_status#set_text ("Unable to open folder. " ^ Exn.to_string exn));
  (* Menu bar: File, Window, Theme *)
  let file_item = GMenu.menu_item ~label:"File" ~packing:menubar#append () in
  let file_menu = GMenu.menu ~packing:file_item#set_submenu () in
  let quit_item = GMenu.menu_item ~label:"Quit" ~packing:file_menu#append () in
  ignore (quit_item#connect#activate ~callback:GMain.quit);
  let window_item = GMenu.menu_item ~label:"Window" ~packing:menubar#append () in
  let window_menu = GMenu.menu ~packing:window_item#set_submenu () in
  let inspector_toggle =
    GMenu.check_menu_item ~label:"Inspector" ~active:true ~packing:window_menu#append ()
  in
  ignore
    (inspector_toggle#connect#toggled ~callback:(fun () ->
       if inspector_toggle#active then sidebar#misc#show () else sidebar#misc#hide ()));
  let theme_item = GMenu.menu_item ~label:"Theme" ~packing:menubar#append () in
  let theme_menu = GMenu.menu ~packing:theme_item#set_submenu () in
  let first_group = ref None in
  List.iter Themes.all ~f:(fun palette ->
    let active = String.equal palette.name !current_theme.name in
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
         if item#active
         then (
           current_theme := palette;
           Themes.apply palette;
           redraw_graph ()))));
  let exn_message = function
    | Store.Error msg | Invalid_argument msg | Sqlite3.Error msg | Sqlite3.SqliteError msg
      -> Some msg
    | _ -> None
  in
  let try_store ?on_error error_label work on_ok =
    try
      let value = work () in
      on_ok value
    with
    | exn ->
      (match exn_message exn with
       | Some msg ->
         Option.iter on_error ~f:(fun f -> f ());
         error_label#set_text ("Save failed. " ^ msg)
       | None -> raise exn)
  in
  let inline_checkbox ~active ~error_label ~on_save =
    let cb = GButton.check_button ~active () in
    let reverting = ref false in
    ignore
      (cb#connect#toggled ~callback:(fun () ->
         if not !reverting
         then (
           let next = cb#active in
           try_store
             error_label
             ~on_error:(fun () ->
               reverting := true;
               cb#set_active (not next);
               reverting := false)
             (fun () -> on_save next)
             (fun () -> !on_refresh ()) )));
    cb
  in
  let inline_enum ~all ~label_of ~equal ~current ~packing ~error_label ~on_save =
    let sel = enum_selector ~all ~label_of ~equal ~current ~packing () in
    let prev = ref current in
    let reverting = ref false in
    ignore
      (sel#connect#changed ~callback:(fun () ->
         if not !reverting
         then (
           let next =
             Option.value (List.nth all (max 0 sel#active)) ~default:(List.hd_exn all)
           in
           try_store
             error_label
             ~on_error:(fun () ->
               reverting := true;
               let idx =
                 Option.value_map
                   (List.findi all ~f:(fun _ item -> equal item !prev))
                   ~default:0
                   ~f:fst
               in
               sel#set_active idx;
               reverting := false)
             (fun () -> on_save next)
             (fun () ->
               prev := next;
               !on_refresh ()) )));
    sel
  in
  let rec delete_record ~error_label key =
    try_store
      error_label
      (fun () -> Store.delete db key)
      (fun () ->
        if Option.equal equal_identity !selection (Some key)
        then (
          selection := None;
          clear inspector;
          ignore (label inspector "Select a record to edit it."));
        refresh ())
  and add_filter_button (bar : GPack.box) caption filter_ref =
    let text () = caption ^ ": " ^ Tri_state.to_string !filter_ref in
    let btn =
      GButton.button ~label:(text ()) ~packing:(fun widget -> bar#pack widget) ()
    in
    ignore
      (btn#connect#clicked ~callback:(fun () ->
         filter_ref := Tri_state.next !filter_ref;
         render ()))
  and edit record =
    clear inspector;
    let kind, id = identity record in
    let is_new = Int64.equal id 0L in
    let title =
      if is_new
      then "New " ^ String.lowercase (kind_label kind)
      else "Edit " ^ String.lowercase (kind_label kind)
    in
    ignore (heading inspector title);
    let read_name = text_field inspector "Name" (name record) in
    let read_parent =
      match parent_kind kind with
      | Some parent ->
        parent_field inspector parent (records_of_kind parent) (parent_id record)
      | None -> fun () -> None
    in
    let read_record =
      match record with
      | Area_record area ->
        let category = text_field inspector "Category" area.category in
        let start_date = date_field ~parent:window inspector "Start date" area.start_date in
        let due_date = date_field ~parent:window inspector "Due date" area.due_date in
        let completed_box =
          GPack.hbox ~spacing:10 ~packing:(fun w -> inspector#pack w) ()
        in
        let completed = checkbox completed_box "Completed" area.completed in
        let archived = checkbox completed_box "Archived" area.archived in
        fun name ->
          Area_record
            { area with
              name
            ; category = category ()
            ; start_date = start_date ()
            ; due_date = due_date ()
            ; completed = completed ()
            ; archived = archived ()
            }
      | Project_record project ->
        let start_date =
          date_field ~parent:window inspector "Start date" project.start_date
        in
        let due_date = date_field ~parent:window inspector "Due date" project.due_date in
        let flags_box =
          GPack.hbox ~spacing:10 ~packing:(fun w -> inspector#pack w) ()
        in
        let completed = checkbox flags_box "Completed" project.completed in
        let archived = checkbox flags_box "Archived" project.archived in
        fun name ->
          Project_record
            { project with
              name
            ; area_id = read_parent ()
            ; start_date = start_date ()
            ; due_date = due_date ()
            ; completed = completed ()
            ; archived = archived ()
            }
      | Task_record task ->
        let start_date = date_field ~parent:window inspector "Start date" task.start_date in
        let due_date = date_field ~parent:window inspector "Due date" task.due_date in
        let urgency =
          enum_field
            inspector
            "Urgency"
            ~all:Urgency.all
            ~label_of:Urgency.label
            ~equal:Urgency.equal
            task.urgency
        in
        let energy =
          enum_field
            inspector
            "Energy"
            ~all:Energy.all
            ~label_of:Energy.label
            ~equal:Energy.equal
            task.energy
        in
        let flags_box =
          GPack.hbox ~spacing:10 ~packing:(fun w -> inspector#pack w) ()
        in
        let completed = checkbox flags_box "Completed" task.completed in
        let inbox = checkbox flags_box "Inbox" task.inbox in
        let archived = checkbox flags_box "Archived" task.archived in
        fun name ->
          Task_record
            { task with
              name
            ; project_id = read_parent ()
            ; start_date = start_date ()
            ; due_date = due_date ()
            ; urgency = urgency ()
            ; energy = energy ()
            ; completed = completed ()
            ; inbox = inbox ()
            ; archived = archived ()
            }
      | Resource_record resource ->
        let resource_type =
          enum_field
            inspector
            "Type"
            ~all:Resource_type.all
            ~label_of:Resource_type.label
            ~equal:Resource_type.equal
            resource.resource_type
        in
        let source = text_field inspector "Source" resource.source in
        let archived = checkbox inspector "Archived" resource.archived in
        fun name ->
          Resource_record
            { resource with
              name
            ; area_id = read_parent ()
            ; resource_type = resource_type ()
            ; source = source ()
            ; archived = archived ()
            }
    in
    let read_projects =
      match kind with
      | Resource ->
        let all_projects = records_of_kind Project in
        let attached = !snapshot.attachments in
        ignore (heading inspector "Linked projects");
        let choices =
          List.map
            ~f:(fun project ->
              let project_id = snd (identity project) in
              ( project_id
              , checkbox
                  inspector
                  (name project)
                  (List.exists attached ~f:(fun (project, resource) ->
                     equal_id project project_id && equal_id resource id)) ))
            all_projects
        in
        fun () ->
          List.filter_map
            ~f:(fun (project_id, checked) -> if checked () then Some project_id else None)
            choices
      | _ -> fun () -> []
    in
    let status = label inspector "" in
    status#set_line_wrap true;
    let action_row =
      GPack.hbox ~spacing:8 ~packing:(fun widget -> inspector#pack widget) ()
    in
    let save_btn =
      GButton.button
        ~label:"Save"
        ~packing:(fun widget -> action_row#pack ~expand:true ~fill:true widget)
        ()
    in
    ignore
      (save_btn#connect#clicked ~callback:(fun () ->
         let result =
           try
             let name = String.strip (read_name ()) in
             if String.is_empty name then invalid_arg "Enter a name";
             let updated = read_record name in
             let id =
               match updated with
               | Resource_record resource ->
                 Store.save_resource db resource (read_projects ())
               | _ when is_new -> Store.create db updated
               | _ ->
                 Store.update db updated;
                 id
             in
             Ok (kind, id)
           with
           | exn ->
             (match exn_message exn with
              | Some error -> Error error
              | None -> raise exn)
         in
         match result with
         | Error error -> status#set_text ("Save failed. " ^ error)
         | Ok key ->
           refresh ();
           select key));
    if not is_new
    then (
      let del_btn =
        GButton.button
          ~label:"Delete"
          ~packing:(fun widget -> action_row#pack widget)
          ()
      in
      ignore
        (del_btn#connect#clicked ~callback:(fun () ->
           delete_record ~error_label:status (kind, id)));
      (* Cross-navigation sections *)
      let add_links section_title items =
        ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> inspector#pack w) ());
        ignore (heading inspector section_title);
        match items with
        | [] -> ignore (label inspector "None")
        | _ ->
          List.iter items ~f:(fun (text, target_key) ->
            button inspector text (fun () -> select target_key))
      in
      (match record with
       | Area_record area ->
         let area_resources =
           List.filter (resources !snapshot.records) ~f:(fun (r : resource) ->
             Option.equal equal_id r.area_id (Some area.id))
           |> List.map ~f:(fun (r : resource) -> r.name, (Resource, r.id))
         in
         let area_projects =
           List.filter (projects !snapshot.records) ~f:(fun (p : project) ->
             Option.equal equal_id p.area_id (Some area.id))
         in
         let area_project_ids = List.map area_projects ~f:(fun (p : project) -> p.id) in
         let area_tasks =
           List.filter (tasks !snapshot.records) ~f:(fun (t : task) ->
             match t.project_id with
             | Some pid -> List.mem area_project_ids pid ~equal:equal_id
             | None -> false)
           |> List.map ~f:(fun (t : task) -> t.name, (Task, t.id))
         in
         add_links "Resources" area_resources;
         add_links
           "Projects"
           (List.map area_projects ~f:(fun (p : project) -> p.name, (Project, p.id)));
         add_links "Tasks" area_tasks
       | Project_record project ->
         let project_tasks =
           List.filter (tasks !snapshot.records) ~f:(fun (t : task) ->
             Option.equal equal_id t.project_id (Some project.id))
           |> List.map ~f:(fun (t : task) -> t.name, (Task, t.id))
         in
         add_links "Tasks" project_tasks
       | Task_record task ->
         ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> inspector#pack w) ());
         ignore (heading inspector "Hierarchy");
         (match Option.bind task.project_id ~f:find_project with
          | None -> ignore (label inspector "No project")
          | Some project ->
            button inspector project.name (fun () -> select (Project, project.id));
            Option.iter (Option.bind project.area_id ~f:find_area) ~f:(fun area ->
              let row = GPack.hbox ~packing:(fun w -> inspector#pack w) () in
              let spacer = GMisc.label ~text:"    " () in
              row#pack spacer#coerce;
              let btn =
                GButton.button
                  ~label:area.name
                  ~packing:(fun w -> row#pack ~expand:true ~fill:true w)
                  ()
              in
              ignore (btn#connect#clicked ~callback:(fun () -> select (Area, area.id)))))
       | Resource_record _ -> ());
      (* Record metadata footer *)
      let created_at, updated_at = timestamps record in
      ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> inspector#pack w) ());
      ignore (label inspector (Printf.sprintf "ID: %Ld" id));
      ignore (label inspector ("Created: " ^ created_at));
      ignore (label inspector ("Updated: " ^ updated_at)))
  and select ((kind, _) as key) =
    selection := Some key;
    redraw_graph ();
    Option.iter
      ~f:edit
      (List.find
         ~f:(fun record -> equal_identity (identity record) key)
         (records_of_kind kind))
  and refresh () =
    snapshot := Store.snapshot db;
    render ()
  and render_areas_tab box =
    clear box;
    let bar = GPack.hbox ~spacing:6 ~packing:(fun w -> box#pack w) () in
    button bar "New area" (fun () ->
      selection := None;
      redraw_graph ();
      edit (new_record Area ""));
    add_filter_button bar "Done" area_filter_done;
    add_filter_button bar "Archived" area_filter_archived;
    let error = label box "" in
    let rows =
      List.filter (areas !snapshot.records) ~f:(fun (a : area) ->
        Tri_state.matches !area_filter_done a.completed
        && Tri_state.matches !area_filter_archived a.archived)
    in
    let table =
      make_table
        ~rows:(1 + List.length rows)
        ~columns:4
        ~packing:(fun w -> box#pack w)
    in
    table_header table [ "Area"; "Done"; "Archived"; "Due" ];
    List.iteri rows ~f:(fun i area ->
      let row = i + 1 in
      let open_btn = GButton.button ~label:area.name () in
      ignore (open_btn#connect#clicked ~callback:(fun () -> select (Area, area.id)));
      attach_context_menu
        open_btn
        [ "Open", (fun () -> select (Area, area.id))
        ; "Delete", (fun () -> delete_record ~error_label:error (Area, area.id))
        ];
      table#attach ~left:0 ~top:row ~expand:`X open_btn#coerce;
      let done_cb =
        inline_checkbox
          ~active:area.completed
          ~error_label:error
          ~on_save:(Store.set_area_completed db area.id)
      in
      table#attach ~left:1 ~top:row ~expand:`NONE done_cb#coerce;
      let arch_cb =
        inline_checkbox
          ~active:area.archived
          ~error_label:error
          ~on_save:(Store.set_area_archived db area.id)
      in
      table#attach ~left:2 ~top:row ~expand:`NONE arch_cb#coerce;
      let due = GMisc.label ~text:(format_date_cell area.due_date) ~xalign:0. () in
      table#attach ~left:3 ~top:row ~expand:`NONE due#coerce)
  and render_projects_tab box =
    clear box;
    let bar = GPack.hbox ~spacing:6 ~packing:(fun w -> box#pack w) () in
    button bar "New project" (fun () ->
      selection := None;
      redraw_graph ();
      edit (new_record Project ""));
    add_filter_button bar "Done" project_filter_done;
    add_filter_button bar "Archived" project_filter_archived;
    let error = label box "" in
    let rows =
      List.filter (projects !snapshot.records) ~f:(fun (p : project) ->
        Tri_state.matches !project_filter_done p.completed
        && Tri_state.matches !project_filter_archived p.archived)
    in
    let table =
      make_table
        ~rows:(1 + List.length rows)
        ~columns:5
        ~packing:(fun w -> box#pack w)
    in
    table_header table [ "Name"; "Area"; "Done"; "Archived"; "Due" ];
    List.iteri rows ~f:(fun i project ->
      let row = i + 1 in
      let open_btn = GButton.button ~label:project.name () in
      ignore (open_btn#connect#clicked ~callback:(fun () -> select (Project, project.id)));
      let area_opt = Option.bind project.area_id ~f:find_area in
      let menu_items =
        [ "Open", (fun () -> select (Project, project.id)) ]
        @ Option.value_map area_opt ~default:[] ~f:(fun a ->
          [ "Open Area", (fun () -> select (Area, a.id)) ])
        @ [ "Delete", (fun () -> delete_record ~error_label:error (Project, project.id)) ]
      in
      attach_context_menu open_btn menu_items;
      table#attach ~left:0 ~top:row ~expand:`X open_btn#coerce;
      (match area_opt with
       | None ->
         let none = GMisc.label ~text:"None" ~xalign:0. () in
         table#attach ~left:1 ~top:row ~expand:`NONE none#coerce
       | Some area ->
         let area_btn = GButton.button ~label:area.name () in
         ignore (area_btn#connect#clicked ~callback:(fun () -> select (Area, area.id)));
         table#attach ~left:1 ~top:row ~expand:`NONE area_btn#coerce);
      let done_cb =
        inline_checkbox
          ~active:project.completed
          ~error_label:error
          ~on_save:(Store.set_project_completed db project.id)
      in
      table#attach ~left:2 ~top:row ~expand:`NONE done_cb#coerce;
      let arch_cb =
        inline_checkbox
          ~active:project.archived
          ~error_label:error
          ~on_save:(Store.set_project_archived db project.id)
      in
      table#attach ~left:3 ~top:row ~expand:`NONE arch_cb#coerce;
      let due = GMisc.label ~text:(format_date_cell project.due_date) ~xalign:0. () in
      table#attach ~left:4 ~top:row ~expand:`NONE due#coerce)
  and render_tasks_tab box =
    clear box;
    let bar = GPack.hbox ~spacing:6 ~packing:(fun w -> box#pack w) () in
    button bar "New task" (fun () ->
      selection := None;
      redraw_graph ();
      edit (new_record Task ""));
    add_filter_button bar "Done" task_filter_done;
    add_filter_button bar "Inbox" task_filter_inbox;
    add_filter_button bar "Archived" task_filter_archived;
    let error = label box "" in
    let rows =
      List.filter (tasks !snapshot.records) ~f:(fun (t : task) ->
        Tri_state.matches !task_filter_done t.completed
        && Tri_state.matches !task_filter_inbox t.inbox
        && Tri_state.matches !task_filter_archived t.archived)
    in
    let table =
      make_table
        ~rows:(1 + List.length rows)
        ~columns:7
        ~packing:(fun w -> box#pack w)
    in
    table_header table [ "Task"; "Project"; "Done"; "Inbox"; "Urgency"; "Energy"; "Due" ];
    List.iteri rows ~f:(fun i task ->
      let row = i + 1 in
      let open_btn = GButton.button ~label:task.name () in
      ignore (open_btn#connect#clicked ~callback:(fun () -> select (Task, task.id)));
      let project_opt = Option.bind task.project_id ~f:find_project in
      let menu_items =
        [ "Open", (fun () -> select (Task, task.id)) ]
        @ Option.value_map project_opt ~default:[] ~f:(fun p ->
          [ "Open Project", (fun () -> select (Project, p.id)) ])
        @ [ "Delete", (fun () -> delete_record ~error_label:error (Task, task.id)) ]
      in
      attach_context_menu open_btn menu_items;
      table#attach ~left:0 ~top:row ~expand:`X open_btn#coerce;
      (match project_opt with
       | None ->
         let none = GMisc.label ~text:"None" ~xalign:0. () in
         table#attach ~left:1 ~top:row ~expand:`NONE none#coerce
       | Some project ->
         let proj_btn = GButton.button ~label:project.name () in
         ignore
           (proj_btn#connect#clicked ~callback:(fun () -> select (Project, project.id)));
         table#attach ~left:1 ~top:row ~expand:`NONE proj_btn#coerce);
      let done_cb =
        inline_checkbox
          ~active:task.completed
          ~error_label:error
          ~on_save:(Store.set_task_completed db task.id)
      in
      table#attach ~left:2 ~top:row ~expand:`NONE done_cb#coerce;
      let inbox_cb =
        inline_checkbox
          ~active:task.inbox
          ~error_label:error
          ~on_save:(Store.set_task_inbox db task.id)
      in
      table#attach ~left:3 ~top:row ~expand:`NONE inbox_cb#coerce;
      ignore
        (inline_enum
           ~all:Urgency.all
           ~label_of:Urgency.label
           ~equal:Urgency.equal
           ~current:task.urgency
           ~packing:(fun w -> table#attach ~left:4 ~top:row ~expand:`NONE w)
           ~error_label:error
           ~on_save:(Store.set_task_urgency db task.id));
      ignore
        (inline_enum
           ~all:Energy.all
           ~label_of:Energy.short_label
           ~equal:Energy.equal
           ~current:task.energy
           ~packing:(fun w -> table#attach ~left:5 ~top:row ~expand:`NONE w)
           ~error_label:error
           ~on_save:(Store.set_task_energy db task.id));
      let due = GMisc.label ~text:(format_date_cell task.due_date) ~xalign:0. () in
      table#attach ~left:6 ~top:row ~expand:`NONE due#coerce)
  and render_resources_tab box =
    clear box;
    let bar = GPack.hbox ~spacing:6 ~packing:(fun w -> box#pack w) () in
    button bar "New resource" (fun () ->
      selection := None;
      redraw_graph ();
      edit (new_record Resource ""));
    add_filter_button bar "Archived" resource_filter_archived;
    let error = label box "" in
    let rows =
      List.filter (resources !snapshot.records) ~f:(fun (r : resource) ->
        Tri_state.matches !resource_filter_archived r.archived)
    in
    let table =
      make_table
        ~rows:(1 + List.length rows)
        ~columns:5
        ~packing:(fun w -> box#pack w)
    in
    table_header table [ "Name"; "Area"; "Source"; "Type"; "Archived" ];
    List.iteri rows ~f:(fun i resource ->
      let row = i + 1 in
      let open_btn = GButton.button ~label:resource.name () in
      ignore
        (open_btn#connect#clicked ~callback:(fun () -> select (Resource, resource.id)));
      let area_opt = Option.bind resource.area_id ~f:find_area in
      let menu_items =
        [ "Open", (fun () -> select (Resource, resource.id)) ]
        @ Option.value_map area_opt ~default:[] ~f:(fun a ->
          [ "Open Area", (fun () -> select (Area, a.id)) ])
        @ [ "Delete", (fun () -> delete_record ~error_label:error (Resource, resource.id)) ]
      in
      attach_context_menu open_btn menu_items;
      table#attach ~left:0 ~top:row ~expand:`X open_btn#coerce;
      (match area_opt with
       | None ->
         let none = GMisc.label ~text:"None" ~xalign:0. () in
         table#attach ~left:1 ~top:row ~expand:`NONE none#coerce
       | Some area ->
         let area_btn = GButton.button ~label:area.name () in
         ignore (area_btn#connect#clicked ~callback:(fun () -> select (Area, area.id)));
         table#attach ~left:1 ~top:row ~expand:`NONE area_btn#coerce);
      (match resource.resource_type, openable_url resource.source with
       | Resource_type.Url, Some uri ->
         let link = GButton.link_button uri ~label:resource.source () in
         link#misc#set_tooltip_text resource.source;
         table#attach ~left:2 ~top:row ~expand:`X link#coerce
       | _ ->
         let text = GMisc.label ~text:resource.source ~xalign:0. () in
         if not (String.is_empty resource.source)
         then text#misc#set_tooltip_text resource.source;
         table#attach ~left:2 ~top:row ~expand:`X text#coerce);
      ignore
        (inline_enum
           ~all:Resource_type.all
           ~label_of:Resource_type.label
           ~equal:Resource_type.equal
           ~current:resource.resource_type
           ~packing:(fun w -> table#attach ~left:3 ~top:row ~expand:`NONE w)
           ~error_label:error
           ~on_save:(Store.set_resource_type db resource.id));
      let arch_cb =
        inline_checkbox
          ~active:resource.archived
          ~error_label:error
          ~on_save:(Store.set_resource_archived db resource.id)
      in
      table#attach ~left:4 ~top:row ~expand:`NONE arch_cb#coerce)
  and render_workspace () =
    clear overview;
    let error = label overview "" in
    let columns =
      GPack.hbox ~spacing:18 ~packing:(fun w -> overview#pack ~expand:true ~fill:true w) ()
    in
    let left =
      GPack.vbox ~spacing:6 ~packing:(fun w -> columns#pack ~expand:true ~fill:true w) ()
    in
    let right =
      GPack.vbox ~spacing:6 ~packing:(fun w -> columns#pack ~expand:true ~fill:true w) ()
    in
    let all_areas = areas !snapshot.records in
    let all_projects = projects !snapshot.records in
    let all_tasks = tasks !snapshot.records in
    let all_resources = resources !snapshot.records in
    let draw_task_row (section_box : GPack.box) (task : task) =
      let row = GPack.hbox ~spacing:6 ~packing:(fun w -> section_box#pack w) () in
      let cb = GButton.check_button ~active:task.completed ~packing:(fun w -> row#pack w) () in
      let reverting = ref false in
      cb#misc#set_tooltip_text
        (if task.completed then "Mark incomplete" else "Mark complete");
      ignore
        (cb#connect#toggled ~callback:(fun () ->
           if not !reverting
           then (
             let next = cb#active in
             try_store
               error
               ~on_error:(fun () ->
                 reverting := true;
                 cb#set_active (not next);
                 reverting := false)
               (fun () -> Store.set_task_completed db task.id next)
               (fun () ->
                 refresh ();
                 if Option.equal equal_identity !selection (Some (Task, task.id))
                 then select (Task, task.id)))));
      let urg =
        GMisc.label
          ~text:(Urgency.short_label task.urgency)
          ~width:16
          ~packing:(fun w -> row#pack w)
          ()
      in
      urg#misc#set_tooltip_text (Urgency.tooltip task.urgency);
      let eng =
        GMisc.label
          ~text:(Energy.short_label task.energy)
          ~width:28
          ~packing:(fun w -> row#pack w)
          ()
      in
      eng#misc#set_tooltip_text (Energy.tooltip task.energy);
      let open_btn =
        GButton.button
          ~label:task.name
          ~packing:(fun w -> row#pack ~expand:true ~fill:true w)
          ()
      in
      ignore (open_btn#connect#clicked ~callback:(fun () -> select (Task, task.id)));
      attach_context_menu
        open_btn
        [ "Open", (fun () -> select (Task, task.id))
        ; "Delete", (fun () -> delete_record ~error_label:error (Task, task.id))
        ]
    in
    ignore (heading left "Inbox");
    let inbox_tasks = inbox all_tasks in
    if List.is_empty inbox_tasks
    then ignore (label left "No inbox tasks.")
    else List.iter inbox_tasks ~f:(draw_task_row left);
    ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> left#pack ~padding:4 w) ());
    ignore (heading left "Next Actions");
    let actionable = next_actions all_tasks in
    if List.is_empty actionable
    then ignore (label left "No next actions.")
    else List.iter actionable ~f:(draw_task_row left);
    ignore (heading right "Project progress");
    let progress = project_progress (records_of_kind Project) all_tasks in
    if List.is_empty progress
    then ignore (label right "No active projects.")
    else
      List.iter progress ~f:(fun ((project : project), completed, total) ->
        let entry = GPack.vbox ~spacing:2 ~packing:(fun w -> right#pack w) () in
        button entry project.name (fun () -> select (Project, project.id));
        let bar = GRange.progress_bar ~packing:(fun w -> entry#pack w) () in
        let fraction =
          if total = 0 then 0. else Float.of_int completed /. Float.of_int total
        in
        bar#set_fraction fraction;
        bar#set_show_text true;
        bar#set_text (Printf.sprintf "%d of %d complete" completed total));
    ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> right#pack ~padding:4 w) ());
    ignore (heading right "Areas");
    let summaries = area_summaries all_areas all_projects all_tasks in
    if List.is_empty summaries
    then ignore (label right "No active areas.")
    else
      List.iter summaries ~f:(fun (area, proj_count, task_count) ->
        let row = GPack.hbox ~spacing:8 ~packing:(fun w -> right#pack w) () in
        let btn =
          GButton.button
            ~label:area.name
            ~packing:(fun w -> row#pack ~expand:true ~fill:true w)
            ()
        in
        ignore (btn#connect#clicked ~callback:(fun () -> select (Area, area.id)));
        ignore
          (label
             row
             (Printf.sprintf
                "%s • %s"
                (pluralize proj_count "project" "projects")
                (pluralize task_count "task" "tasks"))));
    ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> right#pack ~padding:4 w) ());
    ignore (heading right "Resources");
    let active_resources = workspace_resources all_areas all_resources in
    if List.is_empty active_resources
    then ignore (label right "No active resources in active areas.")
    else
      List.iter active_resources ~f:(fun (resource, area) ->
        let row = GPack.hbox ~spacing:8 ~packing:(fun w -> right#pack w) () in
        let btn =
          GButton.button
            ~label:resource.name
            ~packing:(fun w -> row#pack ~expand:true ~fill:true w)
            ()
        in
        ignore (btn#connect#clicked ~callback:(fun () -> select (Resource, resource.id)));
        attach_context_menu
          btn
          [ "Open", (fun () -> select (Resource, resource.id))
          ; "Open Area", (fun () -> select (Area, area.id))
          ];
        ignore (label row area.name))
  and render () =
    List.iter lists ~f:(fun (kind, box) ->
      match kind with
      | Area -> render_areas_tab box
      | Project -> render_projects_tab box
      | Task -> render_tasks_tab box
      | Resource -> render_resources_tab box);
    render_workspace ();
    update_graph (graph !snapshot.records !snapshot.attachments)
  in
  on_select := select;
  on_refresh := refresh;
  ignore (label inspector "Select a record to edit it.");
  render ();
  ignore (window#connect#destroy ~callback:GMain.quit);
  window#show ();
  GMain.main ()
;;

let () =
  ignore (GMain.init ());
  try
    let db_path = database_path () in
    let db = Store.open_workspace db_path in
    Exn.protect ~finally:(fun () -> Store.close db) ~f:(fun () -> run db ~db_path)
  with
  | exn ->
    let dialog =
      GWindow.message_dialog
        ~message_type:`ERROR
        ~buttons:GWindow.Buttons.close
        ~message:("Unable to open Paragraph. " ^ Exn.to_string exn)
        ()
    in
    ignore (dialog#run ());
    dialog#destroy ();
    exit 1
;;
