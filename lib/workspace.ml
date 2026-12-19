open! Base

let application_name = String.capitalize "paragraph"

type id = int64 [@@deriving compare, equal, hash, sexp]

type kind =
  | Area
  | Project
  | Task
  | Resource
[@@deriving compare, equal, hash, sexp]

type identity = kind * id [@@deriving compare, equal, hash, sexp]

module Identity = struct
  type t = identity [@@deriving compare, equal, hash, sexp]
end

let kind_label = function
  | Area -> "Area"
  | Project -> "Project"
  | Task -> "Task"
  | Resource -> "Resource"
;;

module Urgency = struct
  type t =
    | None
    | Low
    | Medium
    | High
  [@@deriving compare, equal, enumerate, sexp]

  let to_string = function
    | None -> "None"
    | Low -> "Low"
    | Medium -> "Medium"
    | High -> "High"
  ;;

  let label = to_string

  let short_label = function
    | None -> "-"
    | Low -> "v"
    | Medium -> "="
    | High -> "^"
  ;;

  let tooltip t = "Urgency: " ^ label t

  let of_string value =
    match String.lowercase (String.strip value) with
    | "low" -> Low
    | "medium" -> Medium
    | "high" -> High
    | _ -> None
  ;;
end

module Energy = struct
  type t =
    | None
    | Trivial
    | Easy
    | Medium
    | Hard
    | Challenging
    | Breakdown
    | Appointment
  [@@deriving compare, equal, enumerate, sexp]

  let to_string = function
    | None -> "None"
    | Trivial -> "Trivial"
    | Easy -> "Easy"
    | Medium -> "Medium"
    | Hard -> "Hard"
    | Challenging -> "Challenging"
    | Breakdown -> "Breakdown"
    | Appointment -> "Appointment"
  ;;

  let label = function
    | None -> "None"
    | Trivial -> "Trivial - 3m"
    | Easy -> "Easy - 1h"
    | Medium -> "Medium - 3h"
    | Hard -> "Hard - 1d"
    | Challenging -> "Challenging - 3d"
    | Breakdown -> "Breakdown - 1w"
    | Appointment -> "Appointment"
  ;;

  let short_label = function
    | None -> "-"
    | Trivial -> "3m"
    | Easy -> "1h"
    | Medium -> "3h"
    | Hard -> "1d"
    | Challenging -> "3d"
    | Breakdown -> "1w"
    | Appointment -> "Appt"
  ;;

  let tooltip t = "Energy: " ^ label t

  let of_string value =
    match String.lowercase (String.strip value) with
    | "trivial" | "trivial - 3m" -> Trivial
    | "easy" | "easy - 1h" -> Easy
    | "medium" | "medium - 3h" -> Medium
    | "hard" | "hard - 1d" -> Hard
    | "challenging" | "challenging - 3d" -> Challenging
    | "breakdown" | "breakdown - 1w" -> Breakdown
    | "appointment" -> Appointment
    | _ -> None
  ;;
end

module Resource_type = struct
  type t =
    | None
    | File
    | Folder
    | Url
    | Article
    | Video
    | Book
    | Document
    | Other
  [@@deriving compare, equal, enumerate, sexp]

  let to_string = function
    | None -> "None"
    | File -> "File"
    | Folder -> "Folder"
    | Url -> "URL"
    | Article -> "Article"
    | Video -> "Video"
    | Book -> "Book"
    | Document -> "Document"
    | Other -> "Other"
  ;;

  let label = to_string

  let of_string value =
    match String.lowercase (String.strip value) with
    | "file" -> File
    | "folder" -> Folder
    | "url" -> Url
    | "article" -> Article
    | "video" -> Video
    | "book" -> Book
    | "document" -> Document
    | "other" -> Other
    | _ -> None
  ;;
end

module Tri_state = struct
  type t =
    | All
    | No
    | Yes
  [@@deriving compare, equal, sexp]

  let next = function
    | All -> No
    | No -> Yes
    | Yes -> All
  ;;

  let to_string = function
    | All -> "All"
    | No -> "No"
    | Yes -> "Yes"
  ;;

  let matches filter value =
    match filter with
    | All -> true
    | No -> not value
    | Yes -> value
  ;;
end

type area =
  { id : id
  ; name : string
  ; category : string
  ; completed : bool
  ; archived : bool
  ; start_date : Calendar_date.t option
  ; due_date : Calendar_date.t option
  ; notes : string
  ; created_at : string
  ; updated_at : string
  }
[@@deriving compare, sexp]

type project =
  { id : id
  ; name : string
  ; area_id : id option
  ; start_date : Calendar_date.t option
  ; due_date : Calendar_date.t option
  ; completed : bool
  ; archived : bool
  ; notes : string
  ; created_at : string
  ; updated_at : string
  }
[@@deriving compare, sexp]

type task =
  { id : id
  ; name : string
  ; project_id : id option
  ; start_date : Calendar_date.t option
  ; due_date : Calendar_date.t option
  ; urgency : Urgency.t
  ; energy : Energy.t
  ; completed : bool
  ; inbox : bool
  ; archived : bool
  ; notes : string
  ; created_at : string
  ; updated_at : string
  }
[@@deriving compare, sexp]

type resource =
  { id : id
  ; name : string
  ; area_id : id option
  ; resource_type : Resource_type.t
  ; source : string
  ; archived : bool
  ; notes : string
  ; created_at : string
  ; updated_at : string
  }
[@@deriving compare, sexp]

type record =
  | Area_record of area
  | Project_record of project
  | Task_record of task
  | Resource_record of resource
[@@deriving compare, sexp]

let identity = function
  | Area_record area -> Area, area.id
  | Project_record project -> Project, project.id
  | Task_record task -> Task, task.id
  | Resource_record resource -> Resource, resource.id
;;

let name = function
  | Area_record area -> area.name
  | Project_record project -> project.name
  | Task_record task -> task.name
  | Resource_record resource -> resource.name
;;

let notes = function
  | Area_record area -> area.notes
  | Project_record project -> project.notes
  | Task_record task -> task.notes
  | Resource_record resource -> resource.notes
;;

let timestamps = function
  | Area_record area -> area.created_at, area.updated_at
  | Project_record project -> project.created_at, project.updated_at
  | Task_record task -> task.created_at, task.updated_at
  | Resource_record resource -> resource.created_at, resource.updated_at
;;

let new_record kind name =
  match kind with
  | Area ->
    Area_record
      { id = 0L
      ; name
      ; category = ""
      ; completed = false
      ; archived = false
      ; start_date = None
      ; due_date = None
      ; notes = ""
      ; created_at = ""
      ; updated_at = ""
      }
  | Project ->
    Project_record
      { id = 0L
      ; name
      ; area_id = None
      ; start_date = None
      ; due_date = None
      ; completed = false
      ; archived = false
      ; notes = ""
      ; created_at = ""
      ; updated_at = ""
      }
  | Task ->
    Task_record
      { id = 0L
      ; name
      ; project_id = None
      ; start_date = None
      ; due_date = None
      ; urgency = Urgency.None
      ; energy = Energy.None
      ; completed = false
      ; inbox = true
      ; archived = false
      ; notes = ""
      ; created_at = ""
      ; updated_at = ""
      }
  | Resource ->
    Resource_record
      { id = 0L
      ; name
      ; area_id = None
      ; resource_type = Resource_type.None
      ; source = ""
      ; archived = false
      ; notes = ""
      ; created_at = ""
      ; updated_at = ""
      }
;;

let areas records =
  List.filter_map records ~f:(function
    | Area_record area -> Some area
    | _ -> None)
;;

let projects records =
  List.filter_map records ~f:(function
    | Project_record project -> Some project
    | _ -> None)
;;

let tasks records =
  List.filter_map records ~f:(function
    | Task_record task -> Some task
    | _ -> None)
;;

let resources records =
  List.filter_map records ~f:(function
    | Resource_record resource -> Some resource
    | _ -> None)
;;

let inbox (tasks : task list) =
  List.filter tasks ~f:(fun task -> task.inbox && not task.archived)
;;

let next_actions (tasks : task list) =
  List.filter tasks ~f:(fun task -> not (task.completed || task.inbox || task.archived))
;;

let project_progress records (all_tasks : task list) =
  let counts = Hashtbl.create (module Int64) in
  List.iter all_tasks ~f:(fun task ->
    Option.iter task.project_id ~f:(fun pid ->
      Hashtbl.update counts pid ~f:(function
        | None -> (if task.completed then 1 else 0), 1
        | Some (done_n, total_n) ->
          done_n + (if task.completed then 1 else 0), total_n + 1)));
  List.filter_map records ~f:(function
    | Project_record project when not project.archived ->
      let completed, total = Option.value (Hashtbl.find counts project.id) ~default:(0, 0) in
      Some (project, completed, total)
    | _ -> None)
;;

let area_summaries (all_areas : area list) (all_projects : project list) (all_tasks : task list) =
  let active_project_area = Hashtbl.create (module Int64) in
  let project_counts = Hashtbl.create (module Int64) in
  List.iter all_projects ~f:(fun project ->
    if not project.archived
    then
      Option.iter project.area_id ~f:(fun area_id ->
        Hashtbl.set active_project_area ~key:project.id ~data:area_id;
        Hashtbl.incr project_counts area_id));
  let task_counts = Hashtbl.create (module Int64) in
  List.iter all_tasks ~f:(fun task ->
    if not task.archived
    then
      Option.iter task.project_id ~f:(fun pid ->
        Option.iter (Hashtbl.find active_project_area pid) ~f:(fun area_id ->
          Hashtbl.incr task_counts area_id)));
  List.filter_map all_areas ~f:(fun area ->
    if area.archived
    then None
    else
      Some
        ( area
        , Option.value (Hashtbl.find project_counts area.id) ~default:0
        , Option.value (Hashtbl.find task_counts area.id) ~default:0 ))
;;

let workspace_resources (all_areas : area list) (all_resources : resource list) =
  let active_areas = Hashtbl.create (module Int64) in
  List.iter all_areas ~f:(fun area ->
    if not area.archived then Hashtbl.set active_areas ~key:area.id ~data:area);
  List.filter_map all_resources ~f:(fun resource ->
    if resource.archived
    then None
    else Option.bind resource.area_id ~f:(fun aid ->
      Option.map (Hashtbl.find active_areas aid) ~f:(fun area -> resource, area)))
;;

let matches_search ~query fields =
  let needle = String.lowercase (String.strip query) in
  String.is_empty needle
  || List.exists fields ~f:(fun field ->
    String.is_substring (String.lowercase field) ~substring:needle)
;;

let openable_url source =
  let trimmed = String.strip source in
  let lower = String.lowercase trimmed in
  if
    String.is_prefix lower ~prefix:"http://"
    || String.is_prefix lower ~prefix:"https://"
    || String.is_prefix lower ~prefix:"mailto:"
  then Some trimmed
  else None
;;

type delete_impact =
  { projects_unassigned : int
  ; resources_unassigned : int
  ; tasks_unassigned : int
  ; links_removed : int
  }
[@@deriving compare, equal, sexp]

let delete_impact records attachments (target_kind, target_id) =
  let empty =
    { projects_unassigned = 0
    ; resources_unassigned = 0
    ; tasks_unassigned = 0
    ; links_removed = 0
    }
  in
  match target_kind with
  | Area ->
    let projects_unassigned =
      List.count (projects records) ~f:(fun (p : project) ->
        Option.equal equal_id p.area_id (Some target_id))
    in
    let resources_unassigned =
      List.count (resources records) ~f:(fun (r : resource) ->
        Option.equal equal_id r.area_id (Some target_id))
    in
    { empty with projects_unassigned; resources_unassigned }
  | Project ->
    let tasks_unassigned =
      List.count (tasks records) ~f:(fun (t : task) ->
        Option.equal equal_id t.project_id (Some target_id))
    in
    let links_removed =
      List.count attachments ~f:(fun (pid, _) -> equal_id pid target_id)
    in
    { empty with tasks_unassigned; links_removed }
  | Resource ->
    let links_removed =
      List.count attachments ~f:(fun (_, rid) -> equal_id rid target_id)
    in
    { empty with links_removed }
  | Task -> empty
;;

let format_delete_impact impact =
  let plural count singular plural =
    Printf.sprintf "%d %s" count (if count = 1 then singular else plural)
  in
  let parts =
    List.filter_opt
      [ Option.some_if
          (impact.projects_unassigned > 0)
          (plural impact.projects_unassigned "project will be unassigned" "projects will be unassigned")
      ; Option.some_if
          (impact.resources_unassigned > 0)
          (plural impact.resources_unassigned "resource will be unassigned" "resources will be unassigned")
      ; Option.some_if
          (impact.tasks_unassigned > 0)
          (plural impact.tasks_unassigned "task will be unassigned" "tasks will be unassigned")
      ; Option.some_if
          (impact.links_removed > 0)
          (plural impact.links_removed "project-resource link will be removed" "project-resource links will be removed")
      ]
  in
  match parts with
  | [] -> "No other records reference this item."
  | items -> String.concat ~sep:"; " items ^ ". Child records will be kept."
;;

type link_kind =
  | Ownership
  | Attachment
[@@deriving compare, equal, sexp]

type graph_edge =
  { source : identity
  ; target : identity
  ; kind : link_kind
  }
[@@deriving compare, equal, sexp]

type graph =
  { nodes : (identity * string) list
  ; links : (identity * identity) list
  ; edges : graph_edge list
  }

let graph records attachments =
  let nodes = List.map records ~f:(fun record -> identity record, name record) in
  let parent_edges =
    List.filter_map records ~f:(fun record ->
      let parent =
        match record with
        | Area_record _ -> None
        | Project_record project -> Option.map ~f:(fun id -> Area, id) project.area_id
        | Task_record task -> Option.map ~f:(fun id -> Project, id) task.project_id
        | Resource_record resource -> Option.map ~f:(fun id -> Area, id) resource.area_id
      in
      Option.map ~f:(fun source -> { source; target = identity record; kind = Ownership }) parent)
  in
  let attachment_edges =
    List.map attachments ~f:(fun (project, resource) ->
      { source = Project, project; target = Resource, resource; kind = Attachment })
  in
  let edges = parent_edges @ attachment_edges in
  let links = List.map edges ~f:(fun e -> e.source, e.target) in
  { nodes; links; edges }
;;
