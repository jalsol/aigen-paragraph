open! Base
open! Stdio
open Paragraph_workspace
open Markdown_doc

let%expect_test "parse lowers CommonMark and GFM blocks and validates links" =
  let input =
    String.concat
      ~sep:"\n"
      [ "# Heading"
      ; ""
      ; "A **bold** and *italic* ~~gone~~ `code` [ok](https://example.org) \
         [mail](mailto:a@b.co) [bad](javascript:alert(1))."
      ; ""
      ; "```ocaml"
      ; "let x = 1"
      ; "```"
      ; ""
      ; "> Quote"
      ; ""
      ; "- [x] Done"
      ; "- [ ] Open"
      ; ""
      ; "---"
      ; ""
      ; "| Col A | B |"
      ; "| :--- | ---: |"
      ; "| one | 2 |"
      ]
  in
  let blocks = parse input in
  List.iter blocks ~f:(fun b -> print_s [%sexp (b : block)]);
  [%expect
    {|
    (Heading 1 (((text Heading) (styles ()))))
    (Paragraph
     (((text "A ") (styles ())) ((text bold) (styles (Bold)))
      ((text " and ") (styles ())) ((text italic) (styles (Italic)))
      ((text " ") (styles ())) ((text gone) (styles (Strike)))
      ((text " ") (styles ())) ((text code) (styles (Code)))
      ((text " ") (styles ())) ((text ok) (styles ((Link https://example.org))))
      ((text " ") (styles ())) ((text mail) (styles ((Link mailto:a@b.co))))
      ((text " ") (styles ())) ((text bad) (styles ())) ((text .) (styles ()))))
    (Code_block (language (ocaml)) (code "let x = 1"))
    (Block_quote ((Paragraph (((text Quote) (styles ()))))))
    (List_item (depth 0) (marker (Task Checked))
     (blocks ((Paragraph (((text Done) (styles ())))))))
    (List_item (depth 0) (marker (Task Unchecked))
     (blocks ((Paragraph (((text Open) (styles ())))))))
    Thematic_break
    (Table  "| Col A |   B |\
           \n+-------+-----+\
           \n| one   |   2 |")
    |}]
;;

let%expect_test "toolbar edit helpers handle selections, lines, headings, and links" =
  let print_res r = print_s [%sexp (r : edit_result)] in
  print_res
    (wrap_selection
       "read summary now"
       ~sel_start:5
       ~sel_end:12
       ~prefix:"**"
       ~suffix:"**"
       ~placeholder:"bold");
  print_res
    (wrap_selection
       "hi "
       ~sel_start:3
       ~sel_end:3
       ~prefix:"`"
       ~suffix:"`"
       ~placeholder:"code");
  print_res (toggle_line_prefix "one\ntwo" ~sel_start:0 ~sel_end:7 ~prefix:"- [ ] ");
  print_res (toggle_line_prefix "- [ ] one\n- [ ] two" ~sel_start:0 ~sel_end:19 ~prefix:"- [ ] ");
  let h1 = cycle_heading "Title" ~sel_start:0 ~sel_end:0 in
  let h2 = cycle_heading h1.text ~sel_start:h1.sel_start ~sel_end:h1.sel_end in
  let h3 = cycle_heading h2.text ~sel_start:h2.sel_start ~sel_end:h2.sel_end in
  let h0 = cycle_heading h3.text ~sel_start:h3.sel_start ~sel_end:h3.sel_end in
  print_s [%sexp ([ h1.text; h2.text; h3.text; h0.text ] : string list)];
  print_res (insert_link "open docs" ~sel_start:5 ~sel_end:9);
  print_res (insert_link "" ~sel_start:0 ~sel_end:0);
  [%expect
    {|
    ((text "read **summary** now") (sel_start 7) (sel_end 14))
    ((text "hi `code`") (sel_start 4) (sel_end 8))
    ((text  "- [ ] one\
           \n- [ ] two") (sel_start 0) (sel_end 19))
    ((text  "one\
           \ntwo") (sel_start 0) (sel_end 7))
    ("# Title" "## Title" "### Title" Title)
    ((text "open [docs](https://)") (sel_start 12) (sel_end 20))
    ((text "[text](https://)") (sel_start 1) (sel_end 5))
    |}]
;;

let%expect_test "export_entries maps non-empty record notes to relative md paths" =
  let mk kind id name notes =
    match Workspace.new_record kind name with
    | Workspace.Area_record a -> Workspace.Area_record { a with id; notes }
    | Workspace.Project_record p -> Workspace.Project_record { p with id; notes }
    | Workspace.Task_record t -> Workspace.Task_record { t with id; notes }
    | Workspace.Resource_record r -> Workspace.Resource_record { r with id; notes }
  in
  let records =
    [ mk Workspace.Area 1L "Engineering / Core" "Area notes"
    ; mk Workspace.Project 2L "Empty" "   "
    ; mk Workspace.Task 3L "Ship v4!" "# Checklist"
    ; mk Workspace.Resource 4L "***" "Ref"
    ]
  in
  print_s [%sexp (export_entries records : (string * string) list)];
  [%expect
    {|
    ((areas/1-engineering-core.md "Area notes")
     (tasks/3-ship-v4.md "# Checklist") (resources/4-note.md Ref))
    |}]
;;
