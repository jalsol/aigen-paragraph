open! Base

val application_name : string

type id = int64 [@@deriving compare, equal, hash, sexp]

type kind =
  | Area
  | Project
  | Task
  | Resource
[@@deriving compare, equal, hash, sexp]

type identity = kind * id [@@deriving compare, equal, hash, sexp]

module Identity : sig
  type t = identity [@@deriving compare, equal, hash, sexp]
end

module Urgency : sig
  type t =
    | None
    | Low
    | Medium
    | High
  [@@deriving compare, equal, enumerate, sexp]

  val to_string : t -> string
  val label : t -> string
  val short_label : t -> string
  val tooltip : t -> string
  val of_string : string -> t
end

module Energy : sig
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

  val to_string : t -> string
  val label : t -> string
  val short_label : t -> string
  val tooltip : t -> string
  val of_string : string -> t
end

module Resource_type : sig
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

  val to_string : t -> string
  val label : t -> string
  val of_string : string -> t
end

module Tri_state : sig
  type t =
    | All
    | No
    | Yes
  [@@deriving compare, equal, sexp]

  val next : t -> t
  val to_string : t -> string
  val matches : t -> bool -> bool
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

val kind_label : kind -> string
val identity : record -> identity
val name : record -> string
val notes : record -> string
val timestamps : record -> string * string
val new_record : kind -> string -> record
val areas : record list -> area list
val projects : record list -> project list
val tasks : record list -> task list
val resources : record list -> resource list
val inbox : task list -> task list
val next_actions : task list -> task list
val project_progress : record list -> task list -> (project * int * int) list
val area_summaries : area list -> project list -> task list -> (area * int * int) list
val workspace_resources : area list -> resource list -> (resource * area) list
val matches_search : query:string -> string list -> bool
val openable_url : string -> string option

type delete_impact =
  { projects_unassigned : int
  ; resources_unassigned : int
  ; tasks_unassigned : int
  ; links_removed : int
  }
[@@deriving compare, equal, sexp]

val delete_impact : record list -> (id * id) list -> identity -> delete_impact
val format_delete_impact : delete_impact -> string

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

val graph : record list -> (id * id) list -> graph
