open! Base
open Paragraph_workspace
open Workspace
open Ui_helpers

let add_filter_button
      (bar : GPack.box)
      caption
      ~get
      ~set
      ~on_change
  =
  let btn =
    GButton.button
      ~label:(caption ^ ": " ^ Tri_state.to_string (get ()))
      ~packing:(fun w -> bar#pack w)
      ()
  in
  ignore
    (btn#connect#clicked ~callback:(fun () ->
       let next = Tri_state.next (get ()) in
       set next;
       btn#set_label (caption ^ ": " ^ Tri_state.to_string next);
       on_change ()))
;;

let make_list_tab
      (state : App_state.t)
      ~tab
      ~kind
      ~(filters : App_state.list_filters)
      ~filter_controls
      ~headers
      ~rows_of_state
      ~render_row
      ~packing
  =
  let scroll =
    GBin.scrolled_window ~hpolicy:`AUTOMATIC ~vpolicy:`AUTOMATIC ~packing ()
  in
  let root =
    GPack.vbox ~spacing:8 ~border_width:14 ~packing:scroll#add_with_viewport ()
  in
  let bar = GPack.hbox ~spacing:6 ~packing:(fun w -> root#pack w) () in
  button_with_icon bar ("New " ^ String.lowercase (kind_label kind)) "list-add-symbolic" (fun () ->
    App_state.open_new state kind);
  let search_entry =
    GEdit.entry
      ~text:filters.search
      ~placeholder_text:("Search " ^ String.lowercase (kind_label kind) ^ "s...")
      ~packing:(fun w -> root#pack w)
      ()
  in
  let error_label = label root "" in
  error_label#set_line_wrap true;
  let table_host = GPack.vbox ~spacing:6 ~packing:(fun w -> root#pack w) () in
  let sync_error () = error_label#set_text (App_state.get_error state tab) in
  let handle_error err =
    let msg = App_state.error_text err in
    App_state.set_error state tab msg;
    sync_error ()
  in
  let on_inline_ok () =
    App_state.set_error state tab "";
    App_state.reload_all state
  in
  let rec rebuild_rows () =
    let vpos = scroll#vadjustment#value in
    let hpos = scroll#hadjustment#value in
    sync_error ();
    clear table_host;
    let rows = rows_of_state () in
    (match rows with
     | [] ->
       let empty_msg =
         if List.is_empty (App_state.records_of_kind state kind)
         then Printf.sprintf "No %ss yet." (String.lowercase (kind_label kind))
         else Printf.sprintf "No %ss match the current filters." (String.lowercase (kind_label kind))
       in
       ignore (label table_host empty_msg);
       if not (List.is_empty (App_state.records_of_kind state kind))
       then
         button_with_icon table_host "Reset filters" "edit-clear-symbolic" (fun () ->
           App_state.reset_filters state tab;
           search_entry#set_text filters.search;
           rebuild_bar_and_rows ())
     | _ ->
       let table =
         make_table
           ~rows:(1 + List.length rows)
           ~columns:(List.length headers)
           ~packing:(fun w -> table_host#pack w)
       in
       table_header table headers;
       List.iteri rows ~f:(fun i item ->
         render_row ~table ~row:(i + 1) ~on_error:handle_error ~on_ok:on_inline_ok item));
    scroll#vadjustment#set_value vpos;
    scroll#hadjustment#set_value hpos
  and rebuild_bar_and_rows () =
    List.iter bar#children ~f:(fun child -> child#destroy ());
    button bar ("New " ^ String.lowercase (kind_label kind)) (fun () ->
      App_state.open_new state kind);
    filter_controls bar ~on_change:rebuild_rows;
    rebuild_rows ()
  in
  let updating_search = ref false in
  ignore
    (search_entry#connect#changed ~callback:(fun () ->
       if not !updating_search
       then (
         filters.search <- search_entry#text;
         rebuild_rows ())));
  filter_controls bar ~on_change:rebuild_rows;
  let refresh () =
    if not (String.equal search_entry#text filters.search)
    then (
      updating_search := true;
      search_entry#set_text filters.search;
      updating_search := false);
    rebuild_rows ()
  in
  rebuild_rows ();
  refresh
;;

let create_areas (state : App_state.t) ~packing =
  let f = state.area_filters in
  let refresh =
    make_list_tab
      state
      ~tab:Areas_tab
      ~kind:Area
      ~filters:f
      ~filter_controls:(fun bar ~on_change ->
        add_filter_button
          bar
          "Done"
          ~get:(fun () -> f.done_filter)
          ~set:(fun v -> f.done_filter <- v)
          ~on_change;
        add_filter_button
          bar
          "Archived"
          ~get:(fun () -> f.archived_filter)
          ~set:(fun v -> f.archived_filter <- v)
          ~on_change)
      ~headers:[ "Area"; "Done"; "Archived"; "Due" ]
      ~rows_of_state:(fun () ->
        List.filter (areas state.snapshot.records) ~f:(fun (a : area) ->
          Tri_state.matches f.done_filter a.completed
          && Tri_state.matches f.archived_filter a.archived
          && matches_search ~query:f.search [ a.name; a.category; a.notes ]))
      ~render_row:(fun ~table ~row ~on_error ~on_ok (area : area) ->
        let open_btn = GButton.button ~label:area.name () in
        ignore
          (open_btn#connect#clicked ~callback:(fun () ->
             App_state.select state (Area, area.id)));
        attach_context_menu
          open_btn
          [ "Open", (fun () -> App_state.select state (Area, area.id))
          ; "Delete", (fun () -> request_delete state ~tab:Areas_tab (Area, area.id))
          ];
        table#attach ~left:0 ~top:row ~expand:`X open_btn#coerce;
        let done_cb =
          inline_checkbox
            ~active:area.completed
            ~on_save:(Store.set_area_completed state.db area.id)
            ~on_error
            ~on_ok
        in
        table#attach ~left:1 ~top:row ~expand:`NONE done_cb#coerce;
        let arch_cb =
          inline_checkbox
            ~active:area.archived
            ~on_save:(Store.set_area_archived state.db area.id)
            ~on_error
            ~on_ok
        in
        table#attach ~left:2 ~top:row ~expand:`NONE arch_cb#coerce;
        let due = GMisc.label ~text:(format_date_cell area.due_date) ~xalign:0. () in
        table#attach ~left:3 ~top:row ~expand:`NONE due#coerce)
      ~packing
  in
  state.refresh_areas <- refresh
;;

let create_projects (state : App_state.t) ~packing =
  let f = state.project_filters in
  let refresh =
    make_list_tab
      state
      ~tab:Projects_tab
      ~kind:Project
      ~filters:f
      ~filter_controls:(fun bar ~on_change ->
        add_filter_button
          bar
          "Done"
          ~get:(fun () -> f.done_filter)
          ~set:(fun v -> f.done_filter <- v)
          ~on_change;
        add_filter_button
          bar
          "Archived"
          ~get:(fun () -> f.archived_filter)
          ~set:(fun v -> f.archived_filter <- v)
          ~on_change)
      ~headers:[ "Name"; "Area"; "Done"; "Archived"; "Due" ]
      ~rows_of_state:(fun () ->
        List.filter (projects state.snapshot.records) ~f:(fun (p : project) ->
          let area_name =
            Option.bind p.area_id ~f:(App_state.find_area state)
            |> Option.value_map ~default:"" ~f:(fun (a : area) -> a.name)
          in
          Tri_state.matches f.done_filter p.completed
          && Tri_state.matches f.archived_filter p.archived
          && matches_search ~query:f.search [ p.name; area_name; p.notes ]))
      ~render_row:(fun ~table ~row ~on_error ~on_ok (project : project) ->
        let open_btn = GButton.button ~label:project.name () in
        ignore
          (open_btn#connect#clicked ~callback:(fun () ->
             App_state.select state (Project, project.id)));
        let area_opt = Option.bind project.area_id ~f:(App_state.find_area state) in
        let menu_items =
          [ "Open", (fun () -> App_state.select state (Project, project.id)) ]
          @ Option.value_map area_opt ~default:[] ~f:(fun (a : area) ->
            [ "Open Area", (fun () -> App_state.select state (Area, a.id)) ])
          @ [ "Delete", (fun () -> request_delete state ~tab:Projects_tab (Project, project.id)) ]
        in
        attach_context_menu open_btn menu_items;
        table#attach ~left:0 ~top:row ~expand:`X open_btn#coerce;
        (match area_opt with
         | None ->
           let none = GMisc.label ~text:"None" ~xalign:0. () in
           table#attach ~left:1 ~top:row ~expand:`NONE none#coerce
         | Some area ->
           let area_btn = GButton.button ~label:area.name () in
           ignore
             (area_btn#connect#clicked ~callback:(fun () ->
                App_state.select state (Area, area.id)));
           table#attach ~left:1 ~top:row ~expand:`NONE area_btn#coerce);
        let done_cb =
          inline_checkbox
            ~active:project.completed
            ~on_save:(Store.set_project_completed state.db project.id)
            ~on_error
            ~on_ok
        in
        table#attach ~left:2 ~top:row ~expand:`NONE done_cb#coerce;
        let arch_cb =
          inline_checkbox
            ~active:project.archived
            ~on_save:(Store.set_project_archived state.db project.id)
            ~on_error
            ~on_ok
        in
        table#attach ~left:3 ~top:row ~expand:`NONE arch_cb#coerce;
        let due = GMisc.label ~text:(format_date_cell project.due_date) ~xalign:0. () in
        table#attach ~left:4 ~top:row ~expand:`NONE due#coerce)
      ~packing
  in
  state.refresh_projects <- refresh
;;

let create_tasks (state : App_state.t) ~packing =
  let f = state.task_filters in
  let refresh =
    make_list_tab
      state
      ~tab:Tasks_tab
      ~kind:Task
      ~filters:f
      ~filter_controls:(fun bar ~on_change ->
        add_filter_button
          bar
          "Done"
          ~get:(fun () -> f.done_filter)
          ~set:(fun v -> f.done_filter <- v)
          ~on_change;
        add_filter_button
          bar
          "Inbox"
          ~get:(fun () -> f.inbox_filter)
          ~set:(fun v -> f.inbox_filter <- v)
          ~on_change;
        add_filter_button
          bar
          "Archived"
          ~get:(fun () -> f.archived_filter)
          ~set:(fun v -> f.archived_filter <- v)
          ~on_change)
      ~headers:[ "Task"; "Project"; "Done"; "Inbox"; "Urgency"; "Energy"; "Due" ]
      ~rows_of_state:(fun () ->
        List.filter (tasks state.snapshot.records) ~f:(fun (t : task) ->
          let proj_name =
            Option.bind t.project_id ~f:(App_state.find_project state)
            |> Option.value_map ~default:"" ~f:(fun (p : project) -> p.name)
          in
          Tri_state.matches f.done_filter t.completed
          && Tri_state.matches f.inbox_filter t.inbox
          && Tri_state.matches f.archived_filter t.archived
          && matches_search ~query:f.search [ t.name; proj_name; t.notes ]))
      ~render_row:(fun ~table ~row ~on_error ~on_ok (task : task) ->
        let open_btn = GButton.button ~label:task.name () in
        ignore
          (open_btn#connect#clicked ~callback:(fun () ->
             App_state.select state (Task, task.id)));
        let project_opt = Option.bind task.project_id ~f:(App_state.find_project state) in
        let menu_items =
          [ "Open", (fun () -> App_state.select state (Task, task.id)) ]
          @ Option.value_map project_opt ~default:[] ~f:(fun (p : project) ->
            [ "Open Project", (fun () -> App_state.select state (Project, p.id)) ])
          @ [ "Delete", (fun () -> request_delete state ~tab:Tasks_tab (Task, task.id)) ]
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
             (proj_btn#connect#clicked ~callback:(fun () ->
                App_state.select state (Project, project.id)));
           table#attach ~left:1 ~top:row ~expand:`NONE proj_btn#coerce);
        let done_cb =
          inline_checkbox
            ~active:task.completed
            ~on_save:(Store.set_task_completed state.db task.id)
            ~on_error
            ~on_ok
        in
        table#attach ~left:2 ~top:row ~expand:`NONE done_cb#coerce;
        let inbox_cb =
          inline_checkbox
            ~active:task.inbox
            ~on_save:(Store.set_task_inbox state.db task.id)
            ~on_error
            ~on_ok
        in
        table#attach ~left:3 ~top:row ~expand:`NONE inbox_cb#coerce;
        ignore
          (inline_enum
             ~all:Urgency.all
             ~label_of:Urgency.label
             ~equal:Urgency.equal
             ~current:task.urgency
             ~packing:(fun w -> table#attach ~left:4 ~top:row ~expand:`NONE w)
             ~on_save:(Store.set_task_urgency state.db task.id)
             ~on_error
             ~on_ok);
        ignore
          (inline_enum
             ~all:Energy.all
             ~label_of:Energy.short_label
             ~equal:Energy.equal
             ~current:task.energy
             ~packing:(fun w -> table#attach ~left:5 ~top:row ~expand:`NONE w)
             ~on_save:(Store.set_task_energy state.db task.id)
             ~on_error
             ~on_ok);
        let due = GMisc.label ~text:(format_date_cell task.due_date) ~xalign:0. () in
        table#attach ~left:6 ~top:row ~expand:`NONE due#coerce)
      ~packing
  in
  state.refresh_tasks <- refresh
;;

let create_resources (state : App_state.t) ~packing =
  let f = state.resource_filters in
  let refresh =
    make_list_tab
      state
      ~tab:Resources_tab
      ~kind:Resource
      ~filters:f
      ~filter_controls:(fun bar ~on_change ->
        add_filter_button
          bar
          "Archived"
          ~get:(fun () -> f.archived_filter)
          ~set:(fun v -> f.archived_filter <- v)
          ~on_change)
      ~headers:[ "Name"; "Area"; "Source"; "Type"; "Archived" ]
      ~rows_of_state:(fun () ->
        List.filter (resources state.snapshot.records) ~f:(fun (r : resource) ->
          let area_name =
            Option.bind r.area_id ~f:(App_state.find_area state)
            |> Option.value_map ~default:"" ~f:(fun (a : area) -> a.name)
          in
          Tri_state.matches f.archived_filter r.archived
          && matches_search ~query:f.search [ r.name; r.source; area_name; r.notes ]))
      ~render_row:(fun ~table ~row ~on_error ~on_ok (resource : resource) ->
        let open_btn = GButton.button ~label:resource.name () in
        ignore
          (open_btn#connect#clicked ~callback:(fun () ->
             App_state.select state (Resource, resource.id)));
        let area_opt = Option.bind resource.area_id ~f:(App_state.find_area state) in
        let menu_items =
          [ "Open", (fun () -> App_state.select state (Resource, resource.id)) ]
          @ Option.value_map area_opt ~default:[] ~f:(fun (a : area) ->
            [ "Open Area", (fun () -> App_state.select state (Area, a.id)) ])
          @ [ "Delete", (fun () -> request_delete state ~tab:Resources_tab (Resource, resource.id)) ]
        in
        attach_context_menu open_btn menu_items;
        table#attach ~left:0 ~top:row ~expand:`X open_btn#coerce;
        (match area_opt with
         | None ->
           let none = GMisc.label ~text:"None" ~xalign:0. () in
           table#attach ~left:1 ~top:row ~expand:`NONE none#coerce
         | Some area ->
           let area_btn = GButton.button ~label:area.name () in
           ignore
             (area_btn#connect#clicked ~callback:(fun () ->
                App_state.select state (Area, area.id)));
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
             ~on_save:(Store.set_resource_type state.db resource.id)
             ~on_error
             ~on_ok);
        let arch_cb =
          inline_checkbox
            ~active:resource.archived
            ~on_save:(Store.set_resource_archived state.db resource.id)
            ~on_error
            ~on_ok
        in
        table#attach ~left:4 ~top:row ~expand:`NONE arch_cb#coerce)
      ~packing
  in
  state.refresh_resources <- refresh
;;
