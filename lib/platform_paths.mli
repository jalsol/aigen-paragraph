val resolve_database_path
  :  is_win32:bool
  -> is_relative:(string -> bool)
  -> concat:(string -> string -> string)
  -> getenv:(string -> string option)
  -> string

val join_relative_path
  :  concat:(string -> string -> string)
  -> base:string
  -> rel:string
  -> string
