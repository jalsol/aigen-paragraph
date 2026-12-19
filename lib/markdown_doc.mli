open! Core

type inline_style =
  | Bold
  | Italic
  | Strike
  | Code
  | Link of string
[@@deriving compare, equal, sexp]

type span =
  { text : string
  ; styles : inline_style list
  }
[@@deriving compare, equal, sexp]

type task_state =
  | Unchecked
  | Checked
  | Cancelled
  | Other
[@@deriving compare, equal, sexp]

type list_marker =
  | Bullet
  | Number of int
  | Task of task_state
[@@deriving compare, equal, sexp]

type block =
  | Heading of int * span list
  | Paragraph of span list
  | Code_block of
      { language : string option
      ; code : string
      }
  | Block_quote of block list
  | List_item of
      { depth : int
      ; marker : list_marker
      ; blocks : block list
      }
  | Table of string
  | Thematic_break
[@@deriving compare, equal, sexp]

val parse : string -> block list

(** Pure toolbar edit helpers operating on Unicode character offsets. *)
type edit_result =
  { text : string
  ; sel_start : int
  ; sel_end : int
  }
[@@deriving compare, equal, sexp]

val wrap_selection
  :  string
  -> sel_start:int
  -> sel_end:int
  -> prefix:string
  -> suffix:string
  -> placeholder:string
  -> edit_result

val toggle_line_prefix
  :  string
  -> sel_start:int
  -> sel_end:int
  -> prefix:string
  -> edit_result

val cycle_heading : string -> sel_start:int -> sel_end:int -> edit_result
val insert_link : string -> sel_start:int -> sel_end:int -> edit_result

(** Pure export mapping from records with non-empty notes to relative
    Markdown file paths (e.g. ["tasks/1-ship-release.md"]) and contents. *)
val export_entries : Workspace.record list -> (string * string) list
