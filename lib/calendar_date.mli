open! Base

type t [@@deriving compare, equal]

val year : t -> int
val month : t -> int
val day : t -> int
val create_exn : year:int -> month:int -> day:int -> t
val of_string : string -> t
val to_string : t -> string
val sexp_of_t : t -> Sexp.t
val t_of_sexp : Sexp.t -> t
