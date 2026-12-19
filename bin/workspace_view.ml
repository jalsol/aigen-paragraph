open! Core
open Paragraph_workspace
open Workspace
open Ui_helpers

let urgency_bars = function
  | Urgency.None -> 0, (0., 0., 0.)
  | Urgency.Low -> 1, (0.24, 0.56, 0.80)
  | Urgency.Medium -> 2, (0.90, 0.56, 0.10)
  | Urgency.High -> 3, (0.86, 0.24, 0.24)
;;

let draw_urgency_icon (state : App_state.t) urgency ~packing =
  let area = GMisc.drawing_area ~packing () in
  area#misc#set_size_request ~width:18 ~height:18 ();
  area#misc#set_tooltip_text (Urgency.tooltip urgency);
  let active_count, (ar, ag, ab) = urgency_bars urgency in
  ignore
    (area#misc#connect#draw ~callback:(fun ctx ->
       let alloc = area#misc#allocation in
       let baseline = (Float.of_int alloc.Gtk.height +. 12.) /. 2. in
       let mr, mg, mb = state.theme.Themes.node_muted in
       let bars = [| 2., 5.; 7.25, 8.5; 12.5, 12. |] in
       Array.iteri bars ~f:(fun idx (x, h) ->
         if idx < active_count
         then Cairo.set_source_rgb ctx ar ag ab
         else Cairo.set_source_rgba ctx mr mg mb 0.30;
         Cairo.rectangle ctx x (baseline -. h) ~w:3.5 ~h;
         Cairo.fill ctx);
       true));
  area
;;

let create (state : App_state.t) ~packing =
  let scroll =
    GBin.scrolled_window ~hpolicy:`AUTOMATIC ~vpolicy:`AUTOMATIC ~packing ()
  in
  let container =
    GPack.vbox ~spacing:8 ~border_width:14 ~packing:scroll#add_with_viewport ()
  in
  let render () =
    let vpos = scroll#vadjustment#value in
    clear container;
    let error = label container (App_state.get_error state Workspace_tab) in
    error#set_line_wrap true;
    let columns =
      GPack.hbox
        ~spacing:18
        ~packing:(fun w -> container#pack ~expand:true ~fill:true w)
        ()
    in
    let left =
      GPack.vbox ~spacing:6 ~packing:(fun w -> columns#pack ~expand:true ~fill:true w) ()
    in
    let right =
      GPack.vbox ~spacing:6 ~packing:(fun w -> columns#pack ~expand:true ~fill:true w) ()
    in
    let all_areas = areas state.snapshot.records in
    let all_projects = projects state.snapshot.records in
    let all_tasks = tasks state.snapshot.records in
    let all_resources = resources state.snapshot.records in
    let draw_task_row (section_box : GPack.box) (task : task) =
      let row = GPack.hbox ~spacing:6 ~packing:(fun w -> section_box#pack w) () in
      let cb =
        inline_checkbox
          ~active:task.completed
          ~on_save:(Store.set_task_completed state.db task.id)
          ~on_error:(fun err ->
            let msg = App_state.error_text err in
            App_state.set_error state Workspace_tab msg;
            error#set_text msg)
          ~on_ok:(fun () ->
            App_state.set_error state Workspace_tab "";
            App_state.reload_all state;
            if Option.equal equal_identity state.selection (Some (Task, task.id))
            then App_state.select state (Task, task.id))
      in
      cb#misc#set_tooltip_text
        (if task.completed then "Mark incomplete" else "Mark complete");
      row#pack cb#coerce;
      ignore (draw_urgency_icon state task.urgency ~packing:(fun w -> row#pack w));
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
      ignore
        (open_btn#connect#clicked ~callback:(fun () ->
           App_state.select state (Task, task.id)));
      attach_context_menu
        open_btn
        [ "Open", (fun () -> App_state.select state (Task, task.id))
        ; "Delete", (fun () -> request_delete state ~tab:Workspace_tab (Task, task.id))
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
    let progress = project_progress (App_state.records_of_kind state Project) all_tasks in
    if List.is_empty progress
    then ignore (label right "No active projects.")
    else
      List.iter progress ~f:(fun ((project : project), completed, total) ->
        let entry = GPack.vbox ~spacing:2 ~packing:(fun w -> right#pack w) () in
        button entry project.name (fun () -> App_state.select state (Project, project.id));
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
        ignore
          (btn#connect#clicked ~callback:(fun () ->
             App_state.select state (Area, area.id)));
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
        ignore
          (btn#connect#clicked ~callback:(fun () ->
             App_state.select state (Resource, resource.id)));
        attach_context_menu
          btn
          [ "Open", (fun () -> App_state.select state (Resource, resource.id))
          ; "Open Area", (fun () -> App_state.select state (Area, area.id))
          ];
        ignore (label row area.name));
    scroll#vadjustment#set_value vpos
  in
  state.refresh_workspace <- render;
  render ()
;;
