open! Base
open Paragraph_workspace
open Workspace

type tab_id =
  | Workspace_tab
  | Areas_tab
  | Projects_tab
  | Tasks_tab
  | Resources_tab
  | Graph_tab

type list_filters =
  { mutable done_filter : Tri_state.t
  ; mutable inbox_filter : Tri_state.t
  ; mutable archived_filter : Tri_state.t
  ; mutable search : string
  }

type t =
  { db : Store.t
  ; db_path : string
  ; window : GWindow.window
  ; mutable snapshot : Store.snapshot
  ; mutable selection : identity option
  ; mutable theme : Themes.palette
  ; area_filters : list_filters
  ; project_filters : list_filters
  ; task_filters : list_filters
  ; resource_filters : list_filters
  ; errors : (tab_id, string) Hashtbl.t
  ; notes_buffer : GText.buffer
  ; mutable notes_saved_text : string
  ; mutable notes_owner : identity option
  ; mutable notes_active : bool
  ; mutable notes_label : string
  ; mutable notes_dirty : bool
  ; mutable notes_error : string
  ; mutable loading_notes : bool
  ; mutable refresh_workspace : unit -> unit
  ; mutable refresh_areas : unit -> unit
  ; mutable refresh_projects : unit -> unit
  ; mutable refresh_tasks : unit -> unit
  ; mutable refresh_resources : unit -> unit
  ; mutable refresh_graph : unit -> unit
  ; mutable redraw_graph : unit -> unit
  ; mutable show_inspector_record : record -> unit
  ; mutable clear_inspector : unit -> unit
  ; mutable on_notes_state_changed : unit -> unit
  ; mutable refresh_preview : unit -> unit
  ; mutable refresh_editor_theme : unit -> unit
  ; mutable switch_to_editor_tab : unit -> unit
  ; mutable sync_notes_dir : unit -> unit
  ; mutable save_inspector_record : unit -> unit Or_error.t
  ; mutable prompt_unsaved :
      record_label:string -> on_save:(unit -> unit) -> on_discard:(unit -> unit) -> unit
  }

let error_text err = "Save failed. " ^ Error.to_string_hum err

let create ~db ~db_path ~window ~snapshot ~theme =
  let notes_buffer = GText.buffer () in
  let t =
    { db
    ; db_path
    ; window
    ; snapshot
    ; selection = None
    ; theme
    ; area_filters =
        { done_filter = Tri_state.All
        ; inbox_filter = Tri_state.All
        ; archived_filter = Tri_state.No
        ; search = ""
        }
    ; project_filters =
        { done_filter = Tri_state.All
        ; inbox_filter = Tri_state.All
        ; archived_filter = Tri_state.No
        ; search = ""
        }
    ; task_filters =
        { done_filter = Tri_state.No
        ; inbox_filter = Tri_state.All
        ; archived_filter = Tri_state.No
        ; search = ""
        }
    ; resource_filters =
        { done_filter = Tri_state.All
        ; inbox_filter = Tri_state.All
        ; archived_filter = Tri_state.No
        ; search = ""
        }
    ; errors = Hashtbl.Poly.create ()
    ; notes_buffer
    ; notes_saved_text = ""
    ; notes_owner = None
    ; notes_active = false
    ; notes_label = ""
    ; notes_dirty = false
    ; notes_error = ""
    ; loading_notes = false
    ; refresh_workspace = (fun () -> ())
    ; refresh_areas = (fun () -> ())
    ; refresh_projects = (fun () -> ())
    ; refresh_tasks = (fun () -> ())
    ; refresh_resources = (fun () -> ())
    ; refresh_graph = (fun () -> ())
    ; redraw_graph = (fun () -> ())
    ; show_inspector_record = (fun _ -> ())
    ; clear_inspector = (fun () -> ())
    ; on_notes_state_changed = (fun () -> ())
    ; refresh_preview = (fun () -> ())
    ; refresh_editor_theme = (fun () -> ())
    ; switch_to_editor_tab = (fun () -> ())
    ; sync_notes_dir = (fun () -> ())
    ; save_inspector_record = (fun () -> Ok ())
    ; prompt_unsaved = (fun ~record_label:_ ~on_save:_ ~on_discard -> on_discard ())
    }
  in
  ignore
    (notes_buffer#connect#changed ~callback:(fun () ->
       if not t.loading_notes
       then (
         let current = notes_buffer#get_text () in
         let dirty = not (String.equal current t.notes_saved_text) in
         t.notes_dirty <- dirty;
         t.on_notes_state_changed ())));
  t
;;

let notes_text t = t.notes_buffer#get_text ()

let load_notes t ~owner ~label ~text =
  t.loading_notes <- true;
  t.notes_buffer#set_text text;
  t.notes_saved_text <- text;
  t.notes_owner <- owner;
  t.notes_label <- label;
  t.notes_active <- true;
  t.notes_dirty <- false;
  t.notes_error <- "";
  t.loading_notes <- false;
  t.on_notes_state_changed ();
  t.refresh_preview ()
;;

let clear_notes t =
  t.loading_notes <- true;
  t.notes_buffer#set_text "";
  t.notes_saved_text <- "";
  t.notes_owner <- None;
  t.notes_label <- "";
  t.notes_active <- false;
  t.notes_dirty <- false;
  t.notes_error <- "";
  t.loading_notes <- false;
  t.save_inspector_record <- (fun () -> Ok ());
  t.on_notes_state_changed ();
  t.refresh_preview ()
;;

let patch_snapshot_notes t key new_notes =
  let records =
    List.map t.snapshot.records ~f:(fun record ->
      if not (equal_identity (identity record) key)
      then record
      else (
        match record with
        | Area_record a -> Area_record { a with notes = new_notes }
        | Project_record p -> Project_record { p with notes = new_notes }
        | Task_record task -> Task_record { task with notes = new_notes }
        | Resource_record r -> Resource_record { r with notes = new_notes }))
  in
  t.snapshot <- { t.snapshot with records }
;;

let mark_notes_saved t text =
  t.notes_saved_text <- text;
  t.notes_dirty <- false;
  t.notes_error <- "";
  Option.iter t.notes_owner ~f:(fun key -> patch_snapshot_notes t key text);
  t.on_notes_state_changed ()
;;

let records_of_kind t kind =
  List.filter t.snapshot.records ~f:(fun record -> equal_kind (fst (identity record)) kind)
;;

let find_record t ((kind, _) as key) =
  List.find (records_of_kind t kind) ~f:(fun record ->
    equal_identity (identity record) key)
;;

let find_area t id =
  List.find (areas t.snapshot.records) ~f:(fun (a : area) -> equal_id a.id id)
;;

let find_project t id =
  List.find (projects t.snapshot.records) ~f:(fun (p : project) -> equal_id p.id id)
;;

let set_error t tab msg =
  if String.is_empty msg
  then Hashtbl.remove t.errors tab
  else Hashtbl.set t.errors ~key:tab ~data:msg
;;

let get_error t tab = Option.value (Hashtbl.find t.errors tab) ~default:""

let refresh_tab t = function
  | Workspace_tab -> t.refresh_workspace ()
  | Areas_tab -> t.refresh_areas ()
  | Projects_tab -> t.refresh_projects ()
  | Tasks_tab -> t.refresh_tasks ()
  | Resources_tab -> t.refresh_resources ()
  | Graph_tab -> t.refresh_graph ()
;;

let reload_all t =
  match Store.snapshot t.db with
  | Error err -> set_error t Workspace_tab ("Reload failed. " ^ Error.to_string_hum err)
  | Ok snap ->
    t.snapshot <- snap;
    t.refresh_areas ();
    t.refresh_projects ();
    t.refresh_tasks ();
    t.refresh_resources ();
    t.refresh_workspace ();
    t.refresh_graph ()
;;

let save_active_notes t =
  if not t.notes_active
  then Ok ()
  else (
    match t.notes_owner with
    | None -> t.save_inspector_record ()
    | Some (kind, id) ->
      let text = notes_text t in
      (match Store.set_notes t.db kind id text with
       | Error err ->
         t.notes_error <- error_text err;
         t.on_notes_state_changed ();
         Error err
       | Ok () ->
         mark_notes_saved t text;
         t.sync_notes_dir ();
         (match kind with
          | Area -> t.refresh_areas ()
          | Project -> t.refresh_projects ()
          | Task -> t.refresh_tasks ()
          | Resource -> t.refresh_resources ());
         Ok ()))
;;

let confirm_leave_notes t ~continue =
  if not t.notes_dirty
  then continue ()
  else (
    let record_label =
      if String.is_empty t.notes_label then "the current record" else t.notes_label
    in
    t.prompt_unsaved
      ~record_label
      ~on_save:(fun () ->
        match save_active_notes t with
        | Ok () -> continue ()
        | Error _ -> ())
      ~on_discard:(fun () ->
        t.notes_dirty <- false;
        t.notes_error <- "";
        t.on_notes_state_changed ();
        continue ()))
;;

let record_label record =
  let kind, id = identity record in
  if Int64.equal id 0L
  then "New " ^ String.lowercase (kind_label kind)
  else kind_label kind ^ ": " ^ name record
;;

let select ?(force = false) t key =
  let apply () =
    t.selection <- Some key;
    t.redraw_graph ();
    Option.iter (find_record t key) ~f:(fun record ->
      load_notes
        t
        ~owner:(Some key)
        ~label:(record_label record)
        ~text:(notes record);
      t.show_inspector_record record)
  in
  if force
  then apply ()
  else if Option.equal equal_identity t.selection (Some key) && t.notes_dirty
  then t.redraw_graph ()
  else confirm_leave_notes t ~continue:apply
;;

let open_new t kind =
  let apply () =
    let record = new_record kind "" in
    t.selection <- None;
    t.redraw_graph ();
    load_notes t ~owner:None ~label:(record_label record) ~text:"";
    t.show_inspector_record record
  in
  confirm_leave_notes t ~continue:apply
;;

let set_theme t (palette : Themes.palette) =
  t.theme <- palette;
  Themes.apply palette;
  t.refresh_editor_theme ();
  t.redraw_graph ();
  t.window#misc#queue_draw ();
  ignore (Store.set_setting t.db ~key:"theme" ~value:palette.name)
;;

let reset_filters t tab =
  (match tab with
   | Areas_tab ->
     t.area_filters.done_filter <- Tri_state.All;
     t.area_filters.archived_filter <- Tri_state.No;
     t.area_filters.search <- ""
   | Projects_tab ->
     t.project_filters.done_filter <- Tri_state.All;
     t.project_filters.archived_filter <- Tri_state.No;
     t.project_filters.search <- ""
   | Tasks_tab ->
     t.task_filters.done_filter <- Tri_state.No;
     t.task_filters.inbox_filter <- Tri_state.All;
     t.task_filters.archived_filter <- Tri_state.No;
     t.task_filters.search <- ""
   | Resources_tab ->
     t.resource_filters.archived_filter <- Tri_state.No;
     t.resource_filters.search <- ""
   | Workspace_tab | Graph_tab -> ());
  refresh_tab t tab
;;
