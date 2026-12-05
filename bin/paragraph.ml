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

let text_field (box : GPack.box) title value =
  let caption = label box title in
  let entry = GEdit.entry ~text:value ~packing:(fun widget -> box#pack widget) () in
  caption#set_mnemonic_widget (Some entry#coerce);
  fun () -> entry#text
;;

let date_field (box : GPack.box) title value =
  let text =
    text_field
      box
      (title ^ " (YYYY-MM-DD)")
      (Option.value_map value ~default:"" ~f:Date.to_string)
  in
  fun () ->
    match String.strip (text ()) with
    | "" -> None
    | value ->
      let parsed = Date.of_string value in
      if not (String.equal (Date.to_string parsed) value)
      then invalid_arg (title ^ " must use YYYY-MM-DD");
      Some parsed
;;

let checkbox (box : GPack.box) title active =
  let widget =
    GButton.check_button ~label:title ~active ~packing:(fun widget -> box#pack widget) ()
  in
  fun () -> widget#active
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

let run db =
  let window = GWindow.window ~title:application_name ~width:1100 ~height:720 () in
  let split = GPack.paned `HORIZONTAL ~packing:window#add () in
  split#set_position 640;
  let tabs = GPack.notebook ~packing:split#add1 () in
  let sidebar = GBin.scrolled_window ~hpolicy:`NEVER ~packing:split#add2 () in
  let inspector =
    GPack.vbox ~spacing:8 ~border_width:20 ~packing:sidebar#add_with_viewport ()
  in
  let selection = ref None in
  let snapshot = ref (Store.snapshot db) in
  let records_of_kind kind =
    List.filter !snapshot.records ~f:(fun record ->
      equal_kind (fst (identity record)) kind)
  in
  let page title =
    let tab_label = (GMisc.label ~text:title ())#coerce in
    let scroll = GBin.scrolled_window ~hpolicy:`NEVER () in
    ignore (tabs#append_page ~tab_label scroll#coerce);
    GPack.vbox ~spacing:6 ~border_width:16 ~packing:scroll#add_with_viewport ()
  in
  let overview = page "Workspace" in
  let lists = List.map ~f:(fun (kind, title) -> kind, page title) sections in
  let graph_label = (GMisc.label ~text:"Graph" ())#coerce in
  let on_select = ref (fun _ -> ()) in
  let update_graph, redraw_graph =
    Graph_view.create
      ~packing:(fun widget -> ignore (tabs#append_page ~tab_label:graph_label widget))
      ~selected:(fun () -> !selection)
      ~select:(fun key -> !on_select key)
  in
  let rec edit record =
    clear inspector;
    let kind, id = identity record in
    let title =
      if Int64.equal id 0L
      then "New " ^ String.lowercase (kind_label kind)
      else "Edit " ^ String.lowercase (kind_label kind)
    in
    ignore (label inspector title);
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
        fun name -> Area_record { area with name; category = category () }
      | Project_record project ->
        let start_date = date_field inspector "Start date" project.start_date in
        let due_date = date_field inspector "Due date" project.due_date in
        let archived = checkbox inspector "Archived" project.archived in
        fun name ->
          Project_record
            { project with
              name
            ; area_id = read_parent ()
            ; start_date = start_date ()
            ; due_date = due_date ()
            ; archived = archived ()
            }
      | Task_record task ->
        let start_date = date_field inspector "Start date" task.start_date in
        let due_date = date_field inspector "Due date" task.due_date in
        let urgency = text_field inspector "Urgency" task.urgency in
        let energy = text_field inspector "Energy" task.energy in
        let completed = checkbox inspector "Completed" task.completed in
        let inbox = checkbox inspector "Inbox" task.inbox in
        let archived = checkbox inspector "Archived" task.archived in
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
        let resource_type = text_field inspector "Type" resource.resource_type in
        let source = text_field inspector "Source" resource.source in
        fun name ->
          Resource_record
            { resource with
              name
            ; area_id = read_parent ()
            ; resource_type = resource_type ()
            ; source = source ()
            }
    in
    let read_projects =
      match kind with
      | Resource ->
        let projects = records_of_kind Project in
        let attached = !snapshot.attachments in
        ignore (label inspector "Linked projects");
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
            projects
        in
        fun () ->
          List.filter_map
            ~f:(fun (project_id, checked) -> if checked () then Some project_id else None)
            choices
      | _ -> fun () -> []
    in
    let status = label inspector "" in
    status#set_line_wrap true;
    button inspector "Save" (fun () ->
      let result =
        try
          let name = String.strip (read_name ()) in
          if String.is_empty name then invalid_arg "Enter a name";
          let updated = read_record name in
          let id =
            match updated with
            | Resource_record resource ->
              Store.save_resource db resource (read_projects ())
            | _ when Int64.equal id 0L -> Store.create db updated
            | _ ->
              Store.update db updated;
              id
          in
          Ok (kind, id)
        with
        | Store.Error error | Invalid_argument error -> Error error
        | Sqlite3.Error error | Sqlite3.SqliteError error -> Error error
      in
      match result with
      | Error error -> status#set_text ("Save failed. " ^ error)
      | Ok key ->
        refresh ();
        select key)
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
  and render () =
    List.iter
      ~f:(fun (kind, box) ->
        clear box;
        button
          box
          ("New " ^ String.lowercase (kind_label kind))
          (fun () ->
             selection := None;
             redraw_graph ();
             edit (new_record kind ""));
        let records = records_of_kind kind in
        let add_record record =
          button box (name record) (fun () -> select (identity record))
        in
        match parent_kind kind with
        | None -> List.iter records ~f:add_record
        | Some parent ->
          let groups =
            List.map
              ~f:(fun record -> Some (snd (identity record)), name record)
              (records_of_kind parent)
            @ [ None, "Unassigned" ]
          in
          List.iter
            ~f:(fun (id, title) ->
              match
                List.filter
                  ~f:(fun record -> Option.equal equal_id (parent_id record) id)
                  records
              with
              | [] -> ()
              | members ->
                let caption = label box title in
                caption#misc#set_name "record-group";
                List.iter members ~f:add_record)
            groups)
      lists;
    clear overview;
    let tasks = tasks (records_of_kind Task) in
    ignore (label overview "Inbox");
    List.iter
      ~f:(fun (task : task) ->
        let title = if task.completed then "✓ " ^ task.name else task.name in
        button overview title (fun () -> select (Task, task.id)))
      (inbox tasks);
    ignore (label overview "Next Actions");
    List.iter
      ~f:(fun (task : task) ->
        let row =
          GPack.hbox ~spacing:8 ~packing:(fun widget -> overview#pack widget) ()
        in
        let open_task =
          GButton.button
            ~label:task.name
            ~packing:(fun widget -> row#pack ~expand:true ~fill:true widget)
            ()
        in
        ignore (open_task#connect#clicked ~callback:(fun () -> select (Task, task.id)));
        let error = label overview "" in
        button row ("Complete " ^ task.name) (fun () ->
          match Store.complete_task db task.id with
          | () ->
            refresh ();
            if Option.equal equal_identity !selection (Some (Task, task.id))
            then select (Task, task.id)
          | exception
              (Store.Error message | Sqlite3.Error message | Sqlite3.SqliteError message)
            -> error#set_text ("Save failed. " ^ message)))
      (next_actions tasks);
    ignore (label overview "Project progress");
    List.iter
      ~f:(fun ((project : project), completed, total) ->
        button
          overview
          (Printf.sprintf "%s · %d of %d complete" project.name completed total)
          (fun () -> select (Project, project.id)))
      (project_progress (records_of_kind Project) tasks);
    update_graph (graph !snapshot.records !snapshot.attachments)
  in
  on_select := select;
  ignore (label inspector "Select a record to edit it.");
  render ();
  ignore (window#connect#destroy ~callback:GMain.quit);
  window#show ();
  GMain.main ()
;;

let () =
  ignore (GMain.init ());
  try
    let db = Store.open_workspace (database_path ()) in
    Exn.protect ~finally:(fun () -> Store.close db) ~f:(fun () -> run db)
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
