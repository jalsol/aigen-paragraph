open! Core
open Workspace

type t

exception Error of string

val open_workspace : string -> t
val close : t -> unit
val create : t -> record -> id
val update : t -> record -> unit
val complete_task : t -> id -> unit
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
