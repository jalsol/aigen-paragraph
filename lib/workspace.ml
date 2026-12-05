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

type area =
  { id : id
  ; name : string
  ; category : string
  }
[@@deriving compare, sexp]

type project =
  { id : id
  ; name : string
  ; area_id : id option
  ; start_date : Date.t option
  ; due_date : Date.t option
  ; archived : bool
  }
[@@deriving compare, sexp]

type task =
  { id : id
  ; name : string
  ; project_id : id option
  ; start_date : Date.t option
  ; due_date : Date.t option
  ; urgency : string
  ; energy : string
  ; completed : bool
  ; inbox : bool
  ; archived : bool
  }
[@@deriving compare, sexp]

type resource =
  { id : id
  ; name : string
  ; area_id : id option
  ; resource_type : string
  ; source : string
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

let new_record kind name =
  match kind with
  | Area -> Area_record { id = 0L; name; category = "" }
  | Project ->
    Project_record
      { id = 0L
      ; name
      ; area_id = None
      ; start_date = None
      ; due_date = None
      ; archived = false
      }
  | Task ->
    Task_record
      { id = 0L
      ; name
      ; project_id = None
      ; start_date = None
      ; due_date = None
      ; urgency = ""
      ; energy = ""
      ; completed = false
      ; inbox = true
      ; archived = false
      }
  | Resource ->
    Resource_record { id = 0L; name; area_id = None; resource_type = ""; source = "" }
;;

let tasks records =
  List.filter_map records ~f:(function
    | Task_record task -> Some task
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
