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
      ; archived = false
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
