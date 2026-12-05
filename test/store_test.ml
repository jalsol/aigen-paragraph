open! Core
open Paragraph_workspace
open Workspace

let with_workspace test =
  let path = Filename_unix.temp_file "paragraph-test-" ".sqlite3" in
  Exn.protect ~finally:(fun () -> Core_unix.unlink path) ~f:(fun () -> test path)
;;

let connect path use =
  let db = Store.open_workspace path in
  Exn.protect ~finally:(fun () -> Store.close db) ~f:(fun () -> use db)
;;

let%test_unit "fresh workspaces enable foreign keys on every connection" =
  with_workspace (fun path ->
    let check_empty db =
      let snapshot = Store.snapshot db in
      [%test_eq: record list] snapshot.records [];
      [%test_eq: (id * id) list] snapshot.attachments [];
      let invalid =
        Project_record
          { id = 0L
          ; name = "Invalid"
          ; area_id = Some 99L
          ; start_date = None
          ; due_date = None
          ; archived = false
          }
      in
      match Store.create db invalid with
      | _ -> failwith "Accepted a missing parent"
      | exception Store.Error _ -> ()
    in
    connect path check_empty;
    connect path check_empty)
;;

let%test_unit "all record types round-trip and keep their identities after reassignment" =
  with_workspace (fun path ->
    let day = Some (Date.of_string "2026-12-06") in
    let following = Some (Date.of_string "2026-12-07") in
    let records =
      connect path (fun db ->
        let area = { id = 0L; name = "Work"; category = "Office" } in
        let area = { area with id = Store.create db (Area_record area) } in
        let project =
          { id = 0L
          ; name = "Draft"
          ; area_id = Some area.id
          ; start_date = day
          ; due_date = following
          ; archived = true
          }
        in
        let draft = { project with id = Store.create db (Project_record project) } in
        let project = { project with name = "Review" } in
        let review = { project with id = Store.create db (Project_record project) } in
        let task =
          { id = 0L
          ; name = "Check references"
          ; project_id = Some draft.id
          ; start_date = day
          ; due_date = following
          ; urgency = "High"
          ; energy = "Low"
          ; completed = true
          ; inbox = true
          ; archived = true
          }
        in
        let task = { task with id = Store.create db (Task_record task) } in
        let resource =
          { id = 0L
          ; name = "Style guide"
          ; area_id = Some area.id
          ; resource_type = "URL"
          ; source = "https://example.org"
          }
        in
        let resource =
          { resource with id = Store.create db (Resource_record resource) }
        in
        area, draft, review, task, resource)
    in
    let area, draft, review, task, resource = records in
    connect path (fun db ->
      [%test_eq: record list] (Store.load db Area) [ Area_record area ];
      [%test_eq: record list]
        (Store.load db Project)
        [ Project_record draft; Project_record review ];
      [%test_eq: record list] (Store.load db Task) [ Task_record task ];
      [%test_eq: record list] (Store.load db Resource) [ Resource_record resource ];
      let moved = Task_record { task with project_id = Some review.id } in
      Store.update db moved;
      [%test_eq: record list] (Store.load db Task) [ moved ];
      Store.update db (Task_record { task with project_id = None });
      Store.update db (Project_record { draft with area_id = None });
      Store.update db (Resource_record { resource with area_id = None });
      Store.update db (Area_record { area with category = "Shared" }));
    connect path (fun db ->
      [%test_eq: record list]
        (Store.load db Task)
        [ Task_record { task with project_id = None } ];
      [%test_eq: record list]
        (Store.load db Project)
        [ Project_record { draft with area_id = None }; Project_record review ];
      [%test_eq: record list]
        (Store.load db Resource)
        [ Resource_record { resource with area_id = None } ];
      [%test_eq: record list]
        (Store.load db Area)
        [ Area_record { area with category = "Shared" } ]))
;;

let%test_unit "duplicate attachments collapse and detaching preserves the remaining link" =
  with_workspace (fun path ->
    let draft, review, resource_id =
      connect path (fun db ->
        let draft = Store.create db (new_record Project "Draft") in
        let review = Store.create db (new_record Project "Review") in
        let resource_id = Store.create db (new_record Resource "Style guide") in
        Store.attach db ~project_id:draft ~resource_id;
        Store.attach db ~project_id:draft ~resource_id;
        Store.attach db ~project_id:review ~resource_id;
        [%test_eq: (id * id) list]
          (Store.attachments db)
          [ draft, resource_id; review, resource_id ];
        draft, review, resource_id)
    in
    connect path (fun db -> Store.detach db ~project_id:draft ~resource_id);
    connect path (fun db ->
      [%test_eq: (id * id) list] (Store.attachments db) [ review, resource_id ];
      match Store.load db Resource with
      | [ Resource_record resource ] ->
        [%test_eq: id] resource.id resource_id;
        [%test_eq: id option] resource.area_id None
      | _ -> failwith "Expected one unassigned resource"))
;;

let%test_unit "saved assignments drive graph edges after moving and clearing a task" =
  with_workspace (fun path ->
    connect path (fun db ->
      let work = Store.create db (new_record Area "Work") in
      let project name =
        Project_record
          { id = 0L
          ; name
          ; area_id = Some work
          ; start_date = None
          ; due_date = None
          ; archived = false
          }
      in
      let draft = Store.create db (project "Draft") in
      let resource =
        Resource_record
          { id = 0L
          ; name = "Style guide"
          ; area_id = Some work
          ; resource_type = ""
          ; source = ""
          }
      in
      let style = Store.create db resource in
      let task =
        match new_record Task "Check references" with
        | Task_record task -> task
        | _ -> assert false
      in
      let assigned = { task with project_id = Some draft } in
      let task_id = Store.create db (Task_record assigned) in
      let alone = Store.create db (Task_record task) in
      let read_graph () =
        let snapshot = Store.snapshot db in
        graph snapshot.records snapshot.attachments
      in
      let initial = read_graph () in
      [%test_eq: int] (List.length initial.nodes) 5;
      [%test_eq: string option]
        (List.Assoc.find initial.nodes (Task, alone) ~equal:equal_identity)
        (Some task.name);
      [%test_eq: (identity * identity) list]
        initial.links
        [ (Area, work), (Project, draft)
        ; (Project, draft), (Task, task_id)
        ; (Area, work), (Resource, style)
        ];
      let review = Store.create db (project "Review") in
      let task_links graph =
        List.filter graph.links ~f:(fun (_, target) ->
          equal_identity target (Task, task_id))
      in
      Store.update
        db
        (Task_record { assigned with id = task_id; project_id = Some review });
      [%test_eq: (identity * identity) list]
        (task_links (read_graph ()))
        [ (Project, review), (Task, task_id) ];
      Store.update db (Task_record { task with id = task_id });
      [%test_eq: (identity * identity) list] (task_links (read_graph ())) [];
      [%test_eq: string option]
        (List.Assoc.find (read_graph ()).nodes (Task, task_id) ~equal:equal_identity)
        (Some task.name)))
;;

let%test_unit "a failed attachment save rolls back edits and links before retry" =
  with_workspace (fun path ->
    let draft, review, original, edited =
      connect path (fun db ->
        let draft = Store.create db (new_record Project "Draft") in
        let review = Store.create db (new_record Project "Review") in
        let resource =
          match new_record Resource "Style guide" with
          | Resource_record resource -> resource
          | _ -> assert false
        in
        let id = Store.save_resource db resource [ draft ] in
        let original = { resource with id } in
        let edited = { original with source = "https://example.org/style" } in
        (match Store.save_resource db edited [ review; 999L ] with
         | _ -> failwith "Accepted a missing project"
         | exception Store.Error _ -> ());
        draft, review, original, edited)
    in
    connect path (fun db ->
      [%test_eq: record list] (Store.load db Resource) [ Resource_record original ];
      [%test_eq: (id * id) list] (Store.attachments db) [ draft, original.id ];
      [%test_eq: id] (Store.save_resource db edited [ review ]) original.id);
    connect path (fun db ->
      [%test_eq: record list] (Store.load db Resource) [ Resource_record edited ];
      [%test_eq: (id * id) list] (Store.attachments db) [ review, original.id ]))
;;

let%test_unit "completing a task from a stale view preserves a newer edit" =
  with_workspace (fun path ->
    connect path (fun view ->
      let task =
        match new_record Task "Draft title" with
        | Task_record task -> task
        | _ -> assert false
      in
      let id = Store.create view (Task_record task) in
      let original = { task with id } in
      let snapshot = Store.snapshot view in
      let edited = { original with name = "Updated elsewhere"; urgency = "High" } in
      connect path (fun editor -> Store.update editor (Task_record edited));
      [%test_eq: record list] snapshot.records [ Task_record original ];
      Store.complete_task view id;
      let snapshot = Store.snapshot view in
      [%test_eq: record list]
        snapshot.records
        [ Task_record { edited with completed = true } ]))
;;
