open! Core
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
  ; mutable refresh_workspace : unit -> unit
  ; mutable refresh_areas : unit -> unit
  ; mutable refresh_projects : unit -> unit
  ; mutable refresh_tasks : unit -> unit
  ; mutable refresh_resources : unit -> unit
  ; mutable refresh_graph : unit -> unit
  ; mutable redraw_graph : unit -> unit
  ; mutable show_inspector_record : record -> unit
  ; mutable clear_inspector : unit -> unit
  }

let create ~db ~db_path ~window ~snapshot ~theme =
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
  ; refresh_workspace = (fun () -> ())
  ; refresh_areas = (fun () -> ())
  ; refresh_projects = (fun () -> ())
  ; refresh_tasks = (fun () -> ())
  ; refresh_resources = (fun () -> ())
  ; refresh_graph = (fun () -> ())
  ; redraw_graph = (fun () -> ())
  ; show_inspector_record = (fun _ -> ())
  ; clear_inspector = (fun () -> ())
  }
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

let select t key =
  t.selection <- Some key;
  t.redraw_graph ();
  Option.iter (find_record t key) ~f:t.show_inspector_record
;;

let open_new t kind =
  t.selection <- None;
  t.redraw_graph ();
  t.show_inspector_record (new_record kind "")
;;

let set_theme t (palette : Themes.palette) =
  t.theme <- palette;
  Themes.apply palette;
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

let error_text err = "Save failed. " ^ Error.to_string_hum err
