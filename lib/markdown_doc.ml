open! Base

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

let utf8_length s =
  let len = String.length s in
  let rec loop i count =
    if i >= len
    then count
    else (
      let d = Stdlib.String.get_utf_8_uchar s i in
      loop (i + Stdlib.Uchar.utf_decode_length d) (count + 1))
  in
  loop 0 0
;;

let rec utf8_byte_offset_at s i count target =
  let len = String.length s in
  if i >= len || count >= target
  then i
  else (
    let d = Stdlib.String.get_utf_8_uchar s i in
    utf8_byte_offset_at s (i + Stdlib.Uchar.utf_decode_length d) (count + 1) target)
;;

let char_to_byte s pos = utf8_byte_offset_at s 0 0 (Int.max 0 pos)

let push_span acc text styles =
  if String.is_empty text then acc else { text; styles } :: acc
;;

let link_dest defs link =
  match Cmarkit.Inline.Link.reference_definition defs link with
  | Some (Cmarkit.Link_definition.Def (ld, _)) ->
    Option.map (Cmarkit.Link_definition.dest ld) ~f:fst
  | _ -> None
;;

let mk_link uri = Link uri

let rec lower_inline defs styles acc inline =
  let open Cmarkit.Inline in
  match inline with
  | Text (s, _) -> push_span acc s styles
  | Break (b, _) ->
    let ch =
      match Break.type' b with
      | `Hard | `Soft -> "\n"
    in
    push_span acc ch styles
  | Code_span (cs, _) -> push_span acc (Code_span.code cs) (Code :: styles)
  | Emphasis (em, _) -> lower_inline defs (Italic :: styles) acc (Emphasis.inline em)
  | Strong_emphasis (em, _) ->
    lower_inline defs (Bold :: styles) acc (Emphasis.inline em)
  | Ext_strikethrough (st, _) ->
    lower_inline defs (Strike :: styles) acc (Strikethrough.inline st)
  | Autolink (al, _) ->
    let raw, _ = Autolink.link al in
    let candidate = if Autolink.is_email al then "mailto:" ^ raw else raw in
    let styles' =
      match Workspace.openable_url candidate with
      | Some uri -> mk_link uri :: styles
      | None -> styles
    in
    push_span acc raw styles'
  | Link (l, _) ->
    let styles' =
      match Option.bind (link_dest defs l) ~f:Workspace.openable_url with
      | Some uri -> mk_link uri :: styles
      | None -> styles
    in
    lower_inline defs styles' acc (Link.text l)
  | Image (l, _) ->
    let acc = push_span acc "[image: " styles in
    let acc = lower_inline defs styles acc (Link.text l) in
    push_span acc "]" styles
  | Inlines (items, _) -> List.fold items ~init:acc ~f:(lower_inline defs styles)
  | Raw_html (lines, _) ->
    let text = List.map lines ~f:fst |> String.concat ~sep:"" in
    push_span acc text styles
  | Ext_math_span (ms, _) -> push_span acc (Math_span.tex ms) (Code :: styles)
  | _ -> acc
;;

let spans_of_inline defs inline =
  lower_inline defs [] [] inline |> List.rev
;;

let plain_text_of_spans spans =
  List.map spans ~f:(fun s -> s.text) |> String.concat ~sep:""
;;

let pad_cell text width align =
  let len = utf8_length text in
  let extra = Int.max 0 (width - len) in
  match align with
  | `Right -> String.make extra ' ' ^ text
  | `Center ->
    let left = extra / 2 in
    let right = extra - left in
    String.make left ' ' ^ text ^ String.make right ' '
  | `Left -> text ^ String.make extra ' '
;;

let format_table defs table =
  let open Cmarkit.Block.Table in
  let col_count = Int.max 1 (col_count table) in
  let aligns = ref (Array.create ~len:col_count `Left) in
  let row_cells = ref [] in
  List.iter (rows table) ~f:(fun ((row, _), _) ->
    match row with
    | `Sep seps ->
      List.iteri seps ~f:(fun idx (sep, _) ->
        if idx < col_count
        then (
          let align =
            match fst sep with
            | Some a -> a
            | None -> `Left
          in
          !aligns.(idx) <- align))
    | `Header cells ->
      let texts =
        Array.init col_count ~f:(fun idx ->
          match List.nth cells idx with
          | None -> ""
          | Some (inline, _) -> String.strip (plain_text_of_spans (spans_of_inline defs inline)))
      in
      row_cells := (`Header, texts) :: !row_cells
    | `Data cells ->
      let texts =
        Array.init col_count ~f:(fun idx ->
          match List.nth cells idx with
          | None -> ""
          | Some (inline, _) -> String.strip (plain_text_of_spans (spans_of_inline defs inline)))
      in
      row_cells := (`Data, texts) :: !row_cells);
  let ordered = List.rev !row_cells in
  let widths = Array.create ~len:col_count 3 in
  List.iter ordered ~f:(fun (_, cells) ->
    Array.iteri cells ~f:(fun idx s ->
      widths.(idx) <- Int.max widths.(idx) (utf8_length s)));
  let format_row cells =
    Array.init col_count ~f:(fun idx ->
      pad_cell cells.(idx) widths.(idx) !aligns.(idx))
    |> Array.to_list
    |> String.concat ~sep:" | "
    |> fun s -> "| " ^ s ^ " |"
  in
  let sep_line =
    Array.init col_count ~f:(fun idx -> String.make widths.(idx) '-')
    |> Array.to_list
    |> String.concat ~sep:"-+-"
    |> fun s -> "+-" ^ s ^ "-+"
  in
  let lines =
    List.concat_map ordered ~f:(fun (kind, cells) ->
      match kind with
      | `Header -> [ format_row cells; sep_line ]
      | `Data -> [ format_row cells ])
  in
  String.concat ~sep:"\n" lines
;;

let task_state_of_marker marker =
  match Cmarkit.Block.List_item.task_status_of_task_marker marker with
  | `Checked -> Checked
  | `Unchecked -> Unchecked
  | `Cancelled -> Cancelled
  | `Other _ -> Other
;;

let mk_heading level spans = Heading (level, spans)
let mk_paragraph spans = Paragraph spans
let mk_code_block ~language ~code = Code_block { language; code }
let mk_block_quote inner = Block_quote inner
let mk_table s = Table s
let mk_thematic_break = Thematic_break

let rec lower_block label_defs ~depth acc block =
  let open Cmarkit.Block in
  match block with
  | Blank_line _ | Link_reference_definition _ -> acc
  | Blocks (bs, _) -> List.fold bs ~init:acc ~f:(lower_block label_defs ~depth)
  | Heading (h, _) ->
    let level = Int.clamp_exn (Heading.level h) ~min:1 ~max:6 in
    mk_heading level (spans_of_inline label_defs (Heading.inline h)) :: acc
  | Paragraph (p, _) ->
    mk_paragraph (spans_of_inline label_defs (Paragraph.inline p)) :: acc
  | Code_block (cb, _) ->
    let language =
      Option.bind (Code_block.info_string cb) ~f:(fun (info, _) ->
        Option.map (Code_block.language_of_info_string info) ~f:fst)
    in
    let code =
      Code_block.code cb |> List.map ~f:fst |> String.concat ~sep:"\n"
    in
    mk_code_block ~language ~code :: acc
  | Block_quote (bq, _) ->
    let inner = lower_block label_defs ~depth [] (Block_quote.block bq) |> List.rev in
    mk_block_quote inner :: acc
  | List (lst, _) ->
    let list_type = List'.type' lst in
    let items = List'.items lst in
    List.foldi items ~init:acc ~f:(fun idx acc (item, _) ->
      let marker =
        match List_item.ext_task_marker item with
        | Some (ch, _) -> Task (task_state_of_marker ch)
        | None ->
          (match list_type with
           | `Unordered _ -> Bullet
           | `Ordered (start, _) -> Number (start + idx))
      in
      let blocks =
        lower_block label_defs ~depth:(depth + 1) [] (List_item.block item) |> List.rev
      in
      List_item { depth; marker; blocks } :: acc)
  | Thematic_break _ -> mk_thematic_break :: acc
  | Html_block (lines, _) ->
    let text = List.map lines ~f:fst |> String.concat ~sep:"\n" in
    mk_paragraph [ { text; styles = [ Code ] } ] :: acc
  | Ext_table (t, _) -> mk_table (format_table label_defs t) :: acc
  | Ext_math_block (cb, _) ->
    let code = Code_block.code cb |> List.map ~f:fst |> String.concat ~sep:"\n" in
    mk_code_block ~language:(Some "math") ~code :: acc
  | Ext_footnote_definition (fn, _) ->
    let inner = lower_block label_defs ~depth [] (Footnote.block fn) |> List.rev in
    mk_block_quote inner :: acc
  | _ -> acc
;;

let parse input =
  let doc = Cmarkit.Doc.of_string ~strict:false input in
  let defs = Cmarkit.Doc.defs doc in
  lower_block defs ~depth:0 [] (Cmarkit.Doc.block doc) |> List.rev
;;

type edit_result =
  { text : string
  ; sel_start : int
  ; sel_end : int
  }
[@@deriving compare, equal, sexp]

let normalize_sel text ~sel_start ~sel_end =
  let total = utf8_length text in
  let a = Int.clamp_exn sel_start ~min:0 ~max:total in
  let b = Int.clamp_exn sel_end ~min:0 ~max:total in
  Int.min a b, Int.max a b
;;

let wrap_selection text ~sel_start ~sel_end ~prefix ~suffix ~placeholder =
  let s, e = normalize_sel text ~sel_start ~sel_end in
  let sb = char_to_byte text s in
  let eb = char_to_byte text e in
  let before = String.prefix text sb in
  let selected = String.sub text ~pos:sb ~len:(eb - sb) in
  let after = String.drop_prefix text eb in
  let inner = if String.is_empty selected then placeholder else selected in
  let prefix_len = utf8_length prefix in
  let inner_len = utf8_length inner in
  { text = before ^ prefix ^ inner ^ suffix ^ after
  ; sel_start = s + prefix_len
  ; sel_end = s + prefix_len + inner_len
  }
;;

let line_bounds text ~sel_start ~sel_end =
  let s, e = normalize_sel text ~sel_start ~sel_end in
  let sb = char_to_byte text s in
  let eb = char_to_byte text e in
  let line_start_byte =
    match String.rindex_from text (sb - 1) '\n' with
    | None -> 0
    | Some idx -> idx + 1
  in
  let line_end_byte =
    if eb <= String.length text
    then (
      match String.index_from text eb '\n' with
      | None -> String.length text
      | Some idx -> idx)
    else String.length text
  in
  line_start_byte, line_end_byte
;;

let toggle_line_prefix text ~sel_start ~sel_end ~prefix =
  let start_b, end_b = line_bounds text ~sel_start ~sel_end in
  let before = String.prefix text start_b in
  let block = String.sub text ~pos:start_b ~len:(end_b - start_b) in
  let after = String.drop_prefix text end_b in
  let lines = String.split block ~on:'\n' in
  let all_prefixed =
    List.for_all lines ~f:(fun line -> String.is_prefix line ~prefix)
  in
  let updated =
    List.map lines ~f:(fun line ->
      if all_prefixed
      then String.chop_prefix_if_exists line ~prefix
      else prefix ^ line)
  in
  let new_block = String.concat ~sep:"\n" updated in
  let new_start = utf8_length before in
  { text = before ^ new_block ^ after
  ; sel_start = new_start
  ; sel_end = new_start + utf8_length new_block
  }
;;

let cycle_heading text ~sel_start ~sel_end =
  let start_b, end_b = line_bounds text ~sel_start ~sel_end in
  let before = String.prefix text start_b in
  let block = String.sub text ~pos:start_b ~len:(end_b - start_b) in
  let after = String.drop_prefix text end_b in
  let updated =
    if String.is_prefix block ~prefix:"### "
    then String.chop_prefix_exn block ~prefix:"### "
    else if String.is_prefix block ~prefix:"## "
    then "### " ^ String.chop_prefix_exn block ~prefix:"## "
    else if String.is_prefix block ~prefix:"# "
    then "## " ^ String.chop_prefix_exn block ~prefix:"# "
    else "# " ^ block
  in
  let pos = utf8_length before + utf8_length updated in
  { text = before ^ updated ^ after; sel_start = pos; sel_end = pos }
;;

let insert_link text ~sel_start ~sel_end =
  let s, e = normalize_sel text ~sel_start ~sel_end in
  let sb = char_to_byte text s in
  let eb = char_to_byte text e in
  let before = String.prefix text sb in
  let selected = String.sub text ~pos:sb ~len:(eb - sb) in
  let after = String.drop_prefix text eb in
  if String.is_empty selected
  then (
    let inserted = "[text](https://)" in
    { text = before ^ inserted ^ after; sel_start = s + 1; sel_end = s + 5 })
  else (
    let prefix = "[" ^ selected ^ "](" in
    let url = "https://" in
    let url_start = s + utf8_length prefix in
    { text = before ^ prefix ^ url ^ ")" ^ after
    ; sel_start = url_start
    ; sel_end = url_start + utf8_length url
    })
;;

let slugify raw =
  let buf = Buffer.create (String.length raw) in
  let last_dash = ref true in
  String.iter raw ~f:(fun ch ->
    let c = Char.lowercase ch in
    if Char.is_alphanum c
    then (
      Buffer.add_char buf c;
      last_dash := false)
    else if not !last_dash
    then (
      Buffer.add_char buf '-';
      last_dash := true));
  let s = String.rstrip (Buffer.contents buf) ~drop:(Char.equal '-') in
  if String.is_empty s then "note" else String.prefix s 60
;;

let kind_dir = function
  | Workspace.Area -> "areas"
  | Workspace.Project -> "projects"
  | Workspace.Task -> "tasks"
  | Workspace.Resource -> "resources"
;;

let export_entries records =
  List.filter_map records ~f:(fun record ->
    let content = Workspace.notes record in
    if String.is_empty (String.strip content)
    then None
    else (
      let kind, id = Workspace.identity record in
      let slug = slugify (Workspace.name record) in
      let path = Printf.sprintf "%s/%Ld-%s.md" (kind_dir kind) id slug in
      Some (path, content)))
;;
