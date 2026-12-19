open! Base
open Paragraph_workspace
open Workspace
open Ui_helpers

let tab_for_kind : kind -> App_state.tab_id = function
  | Area -> Areas_tab
  | Project -> Projects_tab
  | Task -> Tasks_tab
  | Resource -> Resources_tab
;;

let build_linked_projects_picker (state : App_state.t) inspector resource_id =
  let all_projects = projects state.snapshot.records in
  let selected_ids = Hash_set.create (module Int64) in
  List.iter state.snapshot.attachments ~f:(fun (pid, rid) ->
    if equal_id rid resource_id then Hash_set.add selected_ids pid);
  let header = heading inspector "" in
  let chips_box = GPack.vbox ~spacing:4 ~packing:(fun w -> inspector#pack w) () in
  let search_entry =
    GEdit.entry
      ~placeholder_text:"Filter projects..."
      ~packing:(fun w -> inspector#pack w)
      ()
  in
  let picker_scroll =
    GBin.scrolled_window
      ~hpolicy:`NEVER
      ~vpolicy:`AUTOMATIC
      ~height:150
      ~packing:(fun w -> inspector#pack w)
      ()
  in
  let picker_box =
    GPack.vbox ~spacing:3 ~border_width:4 ~packing:picker_scroll#add_with_viewport ()
  in
  let rec render_picker () =
    let count = Hash_set.length selected_ids in
    header#set_use_markup true;
    header#set_label
      (Printf.sprintf "<b>Linked projects (%d)</b>" count);
    clear chips_box;
    let linked =
      List.filter all_projects ~f:(fun (p : project) -> Hash_set.mem selected_ids p.id)
    in
    if List.is_empty linked
    then ignore (label chips_box "No projects linked yet.")
    else
      List.iter linked ~f:(fun (p : project) ->
        let row = GPack.hbox ~spacing:4 ~packing:(fun w -> chips_box#pack w) () in
        let open_btn =
          GButton.button
            ~label:p.name
            ~packing:(fun w -> row#pack ~expand:true ~fill:true w)
            ()
        in
        ignore
          (open_btn#connect#clicked ~callback:(fun () ->
             App_state.select state (Project, p.id)));
        let unlink_btn =
          GButton.button ~label:"×" ~packing:(fun w -> row#pack w) ()
        in
        unlink_btn#misc#set_tooltip_text ("Remove " ^ p.name);
        ignore
          (unlink_btn#connect#clicked ~callback:(fun () ->
             Hash_set.remove selected_ids p.id;
             render_picker ())));
    clear picker_box;
    let query = search_entry#text in
    let matching =
      List.filter all_projects ~f:(fun (p : project) ->
        let area_name =
          Option.bind p.area_id ~f:(App_state.find_area state)
          |> Option.value_map ~default:"" ~f:(fun (a : area) -> a.name)
        in
        matches_search ~query [ p.name; area_name ])
    in
    if List.is_empty all_projects
    then ignore (label picker_box "No projects exist yet.")
    else if List.is_empty matching
    then ignore (label picker_box "No projects match your filter.")
    else (
      let groups =
        List.map (areas state.snapshot.records) ~f:(fun (a : area) -> Some a.id, a.name)
        @ [ None, "Unassigned" ]
      in
      List.iter groups ~f:(fun (aid, group_title) ->
        let members =
          List.filter matching ~f:(fun (p : project) ->
            Option.equal equal_id p.area_id aid)
        in
        if not (List.is_empty members)
        then (
          ignore (label picker_box group_title);
          List.iter members ~f:(fun (p : project) ->
            let cb =
              GButton.check_button
                ~label:p.name
                ~active:(Hash_set.mem selected_ids p.id)
                ~packing:(fun w -> picker_box#pack w)
                ()
            in
            ignore
              (cb#connect#toggled ~callback:(fun () ->
                 if cb#active
                 then Hash_set.add selected_ids p.id
                 else Hash_set.remove selected_ids p.id;
                 render_picker ()))))))
  in
  ignore (search_entry#connect#changed ~callback:render_picker);
  render_picker ();
  fun () -> Hash_set.to_list selected_ids
;;

let create (state : App_state.t) ~(editor : Markdown_view.controller) ~packing =
  let root = GPack.vbox ~spacing:4 ~packing () in
  let sidebar =
    GBin.scrolled_window
      ~hpolicy:`NEVER
      ~packing:(fun w -> root#pack ~expand:true ~fill:true w)
      ()
  in
  let inspector =
    GPack.vbox ~spacing:4 ~border_width:14 ~packing:sidebar#add_with_viewport ()
  in
  let footer = GPack.vbox ~spacing:4 ~border_width:10 ~packing:(fun w -> root#pack w) () in
  let clear_to_placeholder () =
    editor.clear_inspector_hook ();
    clear inspector;
    clear footer;
    ignore (label inspector "Select a record to edit it.")
  in
  let edit record =
    editor.clear_inspector_hook ();
    clear inspector;
    clear footer;
    let kind, id = identity record in
    let is_new = Int64.equal id 0L in
    let tab = tab_for_kind kind in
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
        parent_field inspector parent (App_state.records_of_kind state parent) (parent_id record)
      | None -> fun () -> None
    in
    let read_record =
      match record with
      | Area_record area ->
        let category = text_field inspector "Category" area.category in
        let start_date =
          date_field ~parent:state.window inspector "Start date" area.start_date
        in
        let due_date =
          date_field ~parent:state.window inspector "Due date" area.due_date
        in
        let flags_box = GPack.hbox ~spacing:10 ~packing:(fun w -> inspector#pack w) () in
        let completed = checkbox flags_box "Completed" area.completed in
        let archived = checkbox flags_box "Archived" area.archived in
        fun name ->
          Or_error.bind (start_date ()) ~f:(fun start_date ->
            Or_error.bind (due_date ()) ~f:(fun due_date ->
              Ok
                (Area_record
                   { area with
                     name
                   ; category = category ()
                   ; start_date
                   ; due_date
                   ; completed = completed ()
                   ; archived = archived ()
                   ; notes = App_state.notes_text state
                   })))
      | Project_record project ->
        let start_date =
          date_field ~parent:state.window inspector "Start date" project.start_date
        in
        let due_date =
          date_field ~parent:state.window inspector "Due date" project.due_date
        in
        let flags_box = GPack.hbox ~spacing:10 ~packing:(fun w -> inspector#pack w) () in
        let completed = checkbox flags_box "Completed" project.completed in
        let archived = checkbox flags_box "Archived" project.archived in
        fun name ->
          Or_error.bind (start_date ()) ~f:(fun start_date ->
            Or_error.bind (due_date ()) ~f:(fun due_date ->
              Ok
                (Project_record
                   { project with
                     name
                   ; area_id = read_parent ()
                   ; start_date
                   ; due_date
                   ; completed = completed ()
                   ; archived = archived ()
                   ; notes = App_state.notes_text state
                   })))
      | Task_record task ->
        let start_date =
          date_field ~parent:state.window inspector "Start date" task.start_date
        in
        let due_date =
          date_field ~parent:state.window inspector "Due date" task.due_date
        in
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
        let flags_box = GPack.hbox ~spacing:10 ~packing:(fun w -> inspector#pack w) () in
        let completed = checkbox flags_box "Completed" task.completed in
        let inbox = checkbox flags_box "Inbox" task.inbox in
        let archived = checkbox flags_box "Archived" task.archived in
        fun name ->
          Or_error.bind (start_date ()) ~f:(fun start_date ->
            Or_error.bind (due_date ()) ~f:(fun due_date ->
              Ok
                (Task_record
                   { task with
                     name
                   ; project_id = read_parent ()
                   ; start_date
                   ; due_date
                   ; urgency = urgency ()
                   ; energy = energy ()
                   ; completed = completed ()
                   ; inbox = inbox ()
                   ; archived = archived ()
                   ; notes = App_state.notes_text state
                   })))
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
        (match resource.resource_type, openable_url resource.source with
         | Resource_type.Url, Some uri ->
           let link = GButton.link_button uri ~label:("Open " ^ uri) () in
           inspector#pack link#coerce
         | _ -> ());
        let archived = checkbox inspector "Archived" resource.archived in
        fun name ->
          Ok
            (Resource_record
               { resource with
                 name
               ; area_id = read_parent ()
               ; resource_type = resource_type ()
               ; source = source ()
               ; archived = archived ()
               ; notes = App_state.notes_text state
               })
    in
    let read_projects =
      match kind with
      | Resource ->
        ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> inspector#pack ~padding:4 w) ());
        build_linked_projects_picker state inspector id
      | _ -> fun () -> []
    in
    editor.attach_inspector inspector;
    let status = label footer (if is_new then "" else App_state.get_error state tab) in
    status#set_line_wrap true;
    let action_row =
      GPack.hbox ~spacing:8 ~packing:(fun widget -> footer#pack widget) ()
    in
    let save_btn =
      GButton.button
        ~label:"Save"
        ~packing:(fun widget -> action_row#pack ~expand:true ~fill:true widget)
        ()
    in
    set_button_icon save_btn "document-save-symbolic";
    let perform_save () =
      let saved_notes = App_state.notes_text state in
      let result =
        let name = String.strip (read_name ()) in
        Or_error.bind
          (if String.is_empty name then Or_error.error_string "Enter a name" else Ok ())
          ~f:(fun () ->
            Or_error.bind (read_record name) ~f:(fun updated ->
              let saved =
                match updated with
                | Resource_record resource ->
                  Store.save_resource state.db resource (read_projects ())
                | _ when is_new -> Store.create state.db updated
                | _ -> Or_error.map (Store.update state.db updated) ~f:(fun () -> id)
              in
              Or_error.map saved ~f:(fun saved_id -> kind, saved_id)))
      in
      match result with
      | Error err ->
        let msg = App_state.error_text err in
        App_state.set_error state tab msg;
        status#set_text msg;
        Error err
      | Ok key ->
        App_state.set_error state tab "";
        App_state.mark_notes_saved state saved_notes;
        App_state.reload_all state;
        state.sync_notes_dir ();
        App_state.select ~force:true state key;
        Ok ()
    in
    state.save_inspector_record <- perform_save;
    ignore (save_btn#connect#clicked ~callback:(fun () -> ignore (perform_save ())));
    if not is_new
    then (
      let del_btn =
        GButton.button ~label:"Delete" ~packing:(fun w -> action_row#pack w) ()
      in
      set_button_icon del_btn "edit-delete-symbolic";
      ignore
        (del_btn#connect#clicked ~callback:(fun () ->
           request_delete state ~tab (kind, id)));
      let add_links section_title items =
        ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> inspector#pack w) ());
        ignore (heading inspector section_title);
        match items with
        | [] -> ignore (label inspector "None")
        | _ ->
          List.iter items ~f:(fun (text, target_key) ->
            button inspector text (fun () -> App_state.select state target_key))
      in
      (match record with
       | Area_record area ->
         let area_resources =
           List.filter (resources state.snapshot.records) ~f:(fun (r : resource) ->
             Option.equal equal_id r.area_id (Some area.id))
           |> List.map ~f:(fun (r : resource) -> r.name, (Resource, r.id))
         in
         let area_projects =
           List.filter (projects state.snapshot.records) ~f:(fun (p : project) ->
             Option.equal equal_id p.area_id (Some area.id))
         in
         let area_project_ids = List.map area_projects ~f:(fun (p : project) -> p.id) in
         let area_tasks =
           List.filter (tasks state.snapshot.records) ~f:(fun (t : task) ->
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
           List.filter (tasks state.snapshot.records) ~f:(fun (t : task) ->
             Option.equal equal_id t.project_id (Some project.id))
           |> List.map ~f:(fun (t : task) -> t.name, (Task, t.id))
         in
         add_links "Tasks" project_tasks
       | Task_record task ->
         ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> inspector#pack w) ());
         ignore (heading inspector "Hierarchy");
         (match Option.bind task.project_id ~f:(App_state.find_project state) with
          | None -> ignore (label inspector "No project")
          | Some project ->
            (match Option.bind project.area_id ~f:(App_state.find_area state) with
             | None ->
               button inspector project.name (fun () ->
                 App_state.select state (Project, project.id))
             | Some area ->
               button inspector area.name (fun () ->
                 App_state.select state (Area, area.id));
               let row =
                 GPack.hbox ~spacing:6 ~packing:(fun w -> inspector#pack w) ()
               in
               let branch = GMisc.label ~text:"└" ~xalign:0.5 ~xpad:6 () in
               row#pack branch#coerce;
               let btn =
                 GButton.button
                   ~label:project.name
                   ~packing:(fun w -> row#pack ~expand:true ~fill:true w)
                   ()
               in
               ignore
                 (btn#connect#clicked ~callback:(fun () ->
                    App_state.select state (Project, project.id)))))
       | Resource_record _ -> ());
      let created_at, updated_at = timestamps record in
      ignore (GMisc.separator `HORIZONTAL ~packing:(fun w -> inspector#pack w) ());
      ignore (label inspector (Printf.sprintf "ID: %Ld" id));
      ignore (label inspector ("Created: " ^ created_at));
      ignore (label inspector ("Updated: " ^ updated_at)))
  in
  state.show_inspector_record <- edit;
  state.clear_inspector <- clear_to_placeholder;
  clear_to_placeholder ();
  root
;;
