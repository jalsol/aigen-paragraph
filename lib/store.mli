open! Core
open Workspace

type t

val open_workspace : string -> t Or_error.t
val close : t -> unit Or_error.t
val create : t -> record -> id Or_error.t
val update : t -> record -> unit Or_error.t
val delete : t -> identity -> unit Or_error.t
val complete_task : t -> id -> unit Or_error.t
val set_task_completed : t -> id -> bool -> unit Or_error.t
val set_task_inbox : t -> id -> bool -> unit Or_error.t
val set_task_archived : t -> id -> bool -> unit Or_error.t
val set_task_urgency : t -> id -> Urgency.t -> unit Or_error.t
val set_task_energy : t -> id -> Energy.t -> unit Or_error.t
val set_area_completed : t -> id -> bool -> unit Or_error.t
val set_area_archived : t -> id -> bool -> unit Or_error.t
val set_project_completed : t -> id -> bool -> unit Or_error.t
val set_project_archived : t -> id -> bool -> unit Or_error.t
val set_resource_archived : t -> id -> bool -> unit Or_error.t
val set_resource_type : t -> id -> Resource_type.t -> unit Or_error.t
val set_notes : t -> kind -> id -> string -> unit Or_error.t
val load : t -> kind -> record list Or_error.t
val attach : t -> project_id:id -> resource_id:id -> unit Or_error.t
val detach : t -> project_id:id -> resource_id:id -> unit Or_error.t
val attachments : t -> (id * id) list Or_error.t
val save_resource : t -> resource -> id list -> id Or_error.t
val get_setting : t -> key:string -> string option Or_error.t
val set_setting : t -> key:string -> value:string -> unit Or_error.t

type snapshot =
  { records : record list
  ; attachments : (id * id) list
  }

val snapshot : t -> snapshot Or_error.t
