open! Core

let application_name = String.capitalize "paragraph"

type id = int64 [@@deriving compare, equal, hash, sexp]

type kind =
  | Area
  | Project
  | Task
  | Resource
[@@deriving compare, equal, hash, sexp]

type identity = kind * id [@@deriving compare, equal, hash, sexp]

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
  ; start_date : Date.t option
  ; due_date : Date.t option
  ; created_at : string
  ; updated_at : string
  }
[@@deriving compare, sexp]

type project =
  { id : id
  ; name : string
  ; area_id : id option
  ; start_date : Date.t option
  ; due_date : Date.t option
  ; completed : bool
  ; archived : bool
  ; created_at : string
  ; updated_at : string
  }
[@@deriving compare, sexp]

type task =
  { id : id
  ; name : string
  ; project_id : id option
  ; start_date : Date.t option
  ; due_date : Date.t option
  ; urgency : Urgency.t
  ; energy : Energy.t
  ; completed : bool
  ; inbox : bool
  ; archived : bool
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

let project_progress records (tasks : task list) =
  List.filter_map records ~f:(function
    | Project_record project when not project.archived ->
      let assigned =
        List.filter tasks ~f:(fun task ->
          Option.equal equal_id task.project_id (Some project.id))
      in
      let completed = List.count assigned ~f:(fun task -> task.completed) in
      Some (project, completed, List.length assigned)
    | _ -> None)
;;

let area_summaries (all_areas : area list) (all_projects : project list) (all_tasks : task list) =
  List.filter_map all_areas ~f:(fun area ->
    if area.archived
    then None
    else (
      let active_projects =
        List.filter all_projects ~f:(fun project ->
          (not project.archived) && Option.equal equal_id project.area_id (Some area.id))
      in
      let active_project_ids =
        List.map active_projects ~f:(fun project -> project.id)
      in
      let active_task_count =
        List.count all_tasks ~f:(fun task ->
          (not task.archived)
          &&
          match task.project_id with
          | Some project_id -> List.mem active_project_ids project_id ~equal:equal_id
          | None -> false)
      in
      Some (area, List.length active_projects, active_task_count)))
;;

let workspace_resources (all_areas : area list) (all_resources : resource list) =
  List.filter_map all_resources ~f:(fun resource ->
    if resource.archived
    then None
    else (
      match resource.area_id with
      | None -> None
      | Some area_id ->
        List.find_map all_areas ~f:(fun area ->
          if equal_id area.id area_id && not area.archived
          then Some (resource, area)
          else None)))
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

type graph =
  { nodes : (identity * string) list
  ; links : (identity * identity) list
  }

let graph records attachments =
  let nodes = List.map records ~f:(fun record -> identity record, name record) in
  let parent_links =
    List.filter_map records ~f:(fun record ->
      let parent =
        match record with
        | Area_record _ -> None
        | Project_record project -> Option.map ~f:(fun id -> Area, id) project.area_id
        | Task_record task -> Option.map ~f:(fun id -> Project, id) task.project_id
        | Resource_record resource -> Option.map ~f:(fun id -> Area, id) resource.area_id
      in
      Option.map ~f:(fun parent -> parent, identity record) parent)
  in
  let attachment_links =
    List.map attachments ~f:(fun (project, resource) ->
      (Project, project), (Resource, resource))
  in
  { nodes; links = parent_links @ attachment_links }
;;
