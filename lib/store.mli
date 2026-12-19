open! Core
open Workspace

type t

exception Error of string

val open_workspace : string -> t
val close : t -> unit
val create : t -> record -> id
val update : t -> record -> unit
val delete : t -> identity -> unit
val complete_task : t -> id -> unit
val set_task_completed : t -> id -> bool -> unit
val set_task_inbox : t -> id -> bool -> unit
val set_task_archived : t -> id -> bool -> unit
val set_task_urgency : t -> id -> Urgency.t -> unit
val set_task_energy : t -> id -> Energy.t -> unit
val set_area_completed : t -> id -> bool -> unit
val set_area_archived : t -> id -> bool -> unit
val set_project_completed : t -> id -> bool -> unit
val set_project_archived : t -> id -> bool -> unit
val set_resource_archived : t -> id -> bool -> unit
val set_resource_type : t -> id -> Resource_type.t -> unit
val load : t -> kind -> record list
val attach : t -> project_id:id -> resource_id:id -> unit
val detach : t -> project_id:id -> resource_id:id -> unit
val attachments : t -> (id * id) list
val save_resource : t -> resource -> id list -> id

type snapshot =
  { records : record list
  ; attachments : (id * id) list
  }

val snapshot : t -> snapshot
