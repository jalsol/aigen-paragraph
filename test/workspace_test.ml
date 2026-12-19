open! Core
open Paragraph_workspace.Workspace

let%expect_test "same-named records have distinct identities" =
  let task =
    match new_record Task "Check references" with
    | Task_record task -> task
    | _ -> assert false
  in
  let first = Task_record { task with id = 1L } in
  let second = Task_record { task with id = 2L } in
  let project =
    Project_record
      { id = 1L
      ; name = task.name
      ; area_id = None
      ; start_date = None
      ; due_date = None
      ; completed = false
      ; archived = false
      ; created_at = ""
      ; updated_at = ""
      }
  in
  print_s [%sexp ([ first; second; project ] |> List.map ~f:identity : identity list)];
  print_s [%sexp (task.project_id : id option)];
  [%expect
    {|
    ((Task 1) (Task 2) (Project 1))
    ()
    |}]
;;

let%expect_test "task filters and project progress account for archived records" =
  let task =
    match new_record Task "Inbox" with
    | Task_record task -> task
    | _ -> assert false
  in
  let project =
    match new_record Project "Draft" with
    | Project_record project -> project
    | _ -> assert false
  in
  let draft = { project with id = 1L } in
  let review = { project with id = 2L; name = "Review" } in
  let archived_project = { project with id = 3L; archived = true } in
  let projects =
    List.map [ draft; review; archived_project ] ~f:(fun p -> Project_record p)
  in
  let completed_inbox = { task with id = 1L; completed = true } in
  let archived = { task with id = 2L; archived = true; project_id = Some draft.id } in
  let actionable = { task with id = 3L; inbox = false } in
  let moved =
    { task with id = 4L; project_id = Some draft.id; inbox = false; completed = true }
  in
  let tasks = [ completed_inbox; archived; actionable; moved ] in
  let print_ids tasks =
    print_s [%sexp (List.map tasks ~f:(fun (t : task) -> t.id) : id list)]
  in
  let print_progress tasks =
    let counts =
      List.map
        (project_progress projects tasks)
        ~f:(fun ((p : project), completed, total) -> p.name, completed, total)
    in
    print_s [%sexp (counts : (string * int * int) list)]
  in
  print_ids (inbox tasks);
  print_ids (next_actions tasks);
  print_progress tasks;
  print_progress
    [ completed_inbox; archived; actionable; { moved with project_id = Some review.id } ];
  [%expect
    {|
    (1)
    (3)
    ((Draft 1 2) (Review 0 0))
    ((Draft 0 1) (Review 1 1))
    |}]
;;

let%expect_test "enum parsing normalizes legacy strings and falls back to None" =
  let urgencies =
    List.map [ ""; "low"; "HIGH"; "unknown" ] ~f:(fun s ->
      Urgency.to_string (Urgency.of_string s))
  in
  let energies =
    List.map [ ""; "Trivial - 3m"; "EASY"; "appointment"; "bogus" ] ~f:(fun s ->
      Energy.label (Energy.of_string s))
  in
  let rtypes =
    List.map [ ""; "url"; "Book"; "weird" ] ~f:(fun s ->
      Resource_type.label (Resource_type.of_string s))
  in
  print_s [%sexp (urgencies : string list)];
  print_s [%sexp (energies : string list)];
  print_s [%sexp (rtypes : string list)];
  [%expect
    {|
    (None Low High None)
    (None "Trivial - 3m" "Easy - 1h" Appointment None)
    (None URL Book None)
    |}]
;;

let%expect_test "area summaries, workspace resources, and tri-state filters" =
  let mk_area id name archived =
    match new_record Area name with
    | Area_record a -> { a with id; archived }
    | _ -> assert false
  in
  let mk_project id name area_id archived =
    match new_record Project name with
    | Project_record p -> { p with id; area_id; archived }
    | _ -> assert false
  in
  let mk_task id name project_id archived =
    match new_record Task name with
    | Task_record t -> { t with id; project_id; archived }
    | _ -> assert false
  in
  let mk_resource id name area_id archived =
    match new_record Resource name with
    | Resource_record r -> { r with id; area_id; archived }
    | _ -> assert false
  in
  let all_areas = [ mk_area 1L "Work" false; mk_area 2L "Old" true ] in
  let all_projects =
    [ mk_project 1L "Draft" (Some 1L) false
    ; mk_project 2L "DoneProj" (Some 1L) true
    ; mk_project 3L "OldProj" (Some 2L) false
    ]
  in
  let all_tasks =
    [ mk_task 1L "A" (Some 1L) false
    ; mk_task 2L "B" (Some 1L) false
    ; mk_task 3L "Arch" (Some 1L) true
    ; mk_task 4L "InArchProj" (Some 2L) false
    ; mk_task 5L "InOldArea" (Some 3L) false
    ]
  in
  let all_resources =
    [ mk_resource 1L "Guide" (Some 1L) false
    ; mk_resource 2L "ArchRes" (Some 1L) true
    ; mk_resource 3L "OldRes" (Some 2L) false
    ; mk_resource 4L "Loose" None false
    ]
  in
  let summaries =
    List.map (area_summaries all_areas all_projects all_tasks) ~f:(fun (a, p, t) ->
      a.name, p, t)
  in
  let visible_res =
    List.map (workspace_resources all_areas all_resources) ~f:(fun (r, a) -> r.name, a.name)
  in
  let states =
    [ Tri_state.All
    ; Tri_state.next Tri_state.All
    ; Tri_state.next Tri_state.No
    ; Tri_state.next Tri_state.Yes
    ]
    |> List.map ~f:Tri_state.to_string
  in
  print_s [%sexp (summaries : (string * int * int) list)];
  print_s [%sexp (visible_res : (string * string) list)];
  print_s [%sexp (states : string list)];
  print_s
    [%sexp
      (openable_url "https://example.org", openable_url "not a url"
       : string option * string option)];
  [%expect
    {|
    ((Work 1 2))
    ((Guide Work))
    (All No Yes All)
    ((https://example.org) ())
    |}]
;;
