open! Base
open! Stdio
open Paragraph_workspace
open Workspace

let ok_exn = Or_error.ok_exn

let with_workspace test =
  let path = Stdlib.Filename.temp_file "paragraph-test-" ".sqlite3" in
  Exn.protect ~finally:(fun () -> Stdlib.Sys.remove path) ~f:(fun () -> test path)
;;

let connect path use =
  let db = ok_exn (Store.open_workspace path) in
  Exn.protect ~finally:(fun () -> ok_exn (Store.close db)) ~f:(fun () -> use db)
;;

let strip_ts = function
  | Area_record a -> Area_record { a with created_at = ""; updated_at = "" }
  | Project_record p -> Project_record { p with created_at = ""; updated_at = "" }
  | Task_record t -> Task_record { t with created_at = ""; updated_at = "" }
  | Resource_record r -> Resource_record { r with created_at = ""; updated_at = "" }
;;

let strip_all = List.map ~f:strip_ts

let assert_has_timestamps record =
  let created, updated = timestamps record in
  assert (not (String.is_empty created));
  assert (not (String.is_empty updated))
;;

let%test_unit "fresh workspaces enable foreign keys on every connection" =
  with_workspace (fun path ->
    let check_empty db =
      let snapshot = ok_exn (Store.snapshot db) in
      [%test_eq: record list] snapshot.records [];
      [%test_eq: (id * id) list] snapshot.attachments [];
      let invalid =
        Project_record
          { id = 0L
          ; name = "Invalid"
          ; area_id = Some 99L
          ; start_date = None
          ; due_date = None
          ; completed = false
          ; archived = false
          ; notes = ""
          ; created_at = ""
          ; updated_at = ""
          }
      in
      assert (Result.is_error (Store.create db invalid))
    in
    connect path check_empty;
    connect path check_empty)
;;

let%test_unit "unsupported future schema version fails cleanly" =
  with_workspace (fun path ->
    let raw = Sqlite3.db_open path in
    Exn.protect
      ~finally:(fun () -> ignore (Sqlite3.db_close raw))
      ~f:(fun () -> assert (Sqlite3.Rc.is_success (Sqlite3.exec raw "PRAGMA user_version = 99")));
    match Store.open_workspace path with
    | Ok _ -> failwith "Opened unsupported future schema"
    | Error err ->
      assert (String.is_substring (Error.to_string_hum err) ~substring:"99"))
;;

let%test_unit "settings persist across reopen" =
  with_workspace (fun path ->
    connect path (fun db ->
      [%test_eq: string option] (ok_exn (Store.get_setting db ~key:"theme")) None;
      ok_exn (Store.set_setting db ~key:"theme" ~value:"Dracula");
      ok_exn (Store.set_setting db ~key:"theme" ~value:"Gruvbox Hard"));
    connect path (fun db ->
      [%test_eq: string option]
        (ok_exn (Store.get_setting db ~key:"theme"))
        (Some "Gruvbox Hard")))
;;

let%test_unit "all record types round-trip and keep their identities after reassignment" =
  with_workspace (fun path ->
    let day = Some (Calendar_date.of_string "2026-12-06") in
    let following = Some (Calendar_date.of_string "2026-12-07") in
    let records =
      connect path (fun db ->
        let area =
          { id = 0L
          ; name = "Work"
          ; category = "Office"
          ; completed = true
          ; archived = true
          ; start_date = day
          ; due_date = following
          ; notes = "# Work\nQuarterly audit"
          ; created_at = ""
          ; updated_at = ""
          }
        in
        let area = { area with id = ok_exn (Store.create db (Area_record area)) } in
        let project =
          { id = 0L
          ; name = "Draft"
          ; area_id = Some area.id
          ; start_date = day
          ; due_date = following
          ; completed = true
          ; archived = true
          ; notes = "Project notes"
          ; created_at = ""
          ; updated_at = ""
          }
        in
        let draft =
          { project with id = ok_exn (Store.create db (Project_record project)) }
        in
        let project = { project with name = "Review"; completed = false } in
        let review =
          { project with id = ok_exn (Store.create db (Project_record project)) }
        in
        let task =
          { id = 0L
          ; name = "Check references"
          ; project_id = Some draft.id
          ; start_date = day
          ; due_date = following
          ; urgency = Urgency.High
          ; energy = Energy.Easy
          ; completed = true
          ; inbox = true
          ; archived = true
          ; notes = "- [x] Verified"
          ; created_at = ""
          ; updated_at = ""
          }
        in
        let task = { task with id = ok_exn (Store.create db (Task_record task)) } in
        let resource =
          { id = 0L
          ; name = "Style guide"
          ; area_id = Some area.id
          ; resource_type = Resource_type.Url
          ; source = "https://example.org"
          ; archived = true
          ; notes = "Reference link"
          ; created_at = ""
          ; updated_at = ""
          }
        in
        let resource =
          { resource with id = ok_exn (Store.create db (Resource_record resource)) }
        in
        area, draft, review, task, resource)
    in
    let area, draft, review, task, resource = records in
    connect path (fun db ->
      let loaded_areas = ok_exn (Store.load db Area) in
      let loaded_projects = ok_exn (Store.load db Project) in
      let loaded_tasks = ok_exn (Store.load db Task) in
      let loaded_resources = ok_exn (Store.load db Resource) in
      List.iter
        (loaded_areas @ loaded_projects @ loaded_tasks @ loaded_resources)
        ~f:assert_has_timestamps;
      [%test_eq: record list] (strip_all loaded_areas) [ Area_record area ];
      [%test_eq: record list]
        (strip_all loaded_projects)
        [ Project_record draft; Project_record review ];
      [%test_eq: record list] (strip_all loaded_tasks) [ Task_record task ];
      [%test_eq: record list] (strip_all loaded_resources) [ Resource_record resource ];
      let moved = Task_record { task with project_id = Some review.id } in
      ok_exn (Store.update db moved);
      [%test_eq: record list] (strip_all (ok_exn (Store.load db Task))) [ moved ];
      ok_exn (Store.update db (Task_record { task with project_id = None }));
      ok_exn (Store.update db (Project_record { draft with area_id = None }));
      ok_exn (Store.update db (Resource_record { resource with area_id = None }));
      ok_exn (Store.update db (Area_record { area with category = "Shared" })));
    connect path (fun db ->
      [%test_eq: record list]
        (strip_all (ok_exn (Store.load db Task)))
        [ Task_record { task with project_id = None } ];
      [%test_eq: record list]
        (strip_all (ok_exn (Store.load db Project)))
        [ Project_record { draft with area_id = None }; Project_record review ];
      [%test_eq: record list]
        (strip_all (ok_exn (Store.load db Resource)))
        [ Resource_record { resource with area_id = None } ];
      [%test_eq: record list]
        (strip_all (ok_exn (Store.load db Area)))
        [ Area_record { area with category = "Shared" } ]))
;;

let%test_unit "v1 database migrates atomically through v2 and v3 to v4 preserving rows and links" =
  with_workspace (fun path ->
    let raw = Sqlite3.db_open path in
    Exn.protect
      ~finally:(fun () -> ignore (Sqlite3.db_close raw))
      ~f:(fun () ->
        let sql =
          {|
CREATE TABLE areas (
  id INTEGER PRIMARY KEY, name TEXT NOT NULL, category TEXT NOT NULL
);
CREATE TABLE projects (
  id INTEGER PRIMARY KEY, name TEXT NOT NULL,
  area_id INTEGER REFERENCES areas(id), start_date TEXT, due_date TEXT,
  archived INTEGER NOT NULL
);
CREATE TABLE tasks (
  id INTEGER PRIMARY KEY, name TEXT NOT NULL,
  project_id INTEGER REFERENCES projects(id), start_date TEXT, due_date TEXT,
  urgency TEXT NOT NULL, energy TEXT NOT NULL, completed INTEGER NOT NULL,
  inbox INTEGER NOT NULL, archived INTEGER NOT NULL
);
CREATE TABLE resources (
  id INTEGER PRIMARY KEY, name TEXT NOT NULL,
  area_id INTEGER REFERENCES areas(id), resource_type TEXT NOT NULL, source TEXT NOT NULL
);
CREATE TABLE project_resources (
  project_id INTEGER NOT NULL REFERENCES projects(id),
  resource_id INTEGER NOT NULL REFERENCES resources(id),
  PRIMARY KEY (project_id, resource_id)
);
INSERT INTO areas VALUES (1, 'Work', 'Core');
INSERT INTO projects VALUES (1, 'Draft', 1, NULL, NULL, 0);
INSERT INTO tasks VALUES (1, 'Check', 1, NULL, NULL, 'High', 'unknown', 0, 1, 0);
INSERT INTO resources VALUES (1, 'Docs', 1, 'URL', 'https://example.org');
INSERT INTO project_resources VALUES (1, 1);
PRAGMA user_version = 1;
|}
        in
        assert (Sqlite3.Rc.is_success (Sqlite3.exec raw sql)));
    connect path (fun db ->
      let snap = ok_exn (Store.snapshot db) in
      List.iter snap.records ~f:assert_has_timestamps;
      [%test_eq: (id * id) list] snap.attachments [ 1L, 1L ];
      ok_exn (Store.set_setting db ~key:"theme" ~value:"Dracula");
      [%test_eq: string option]
        (ok_exn (Store.get_setting db ~key:"theme"))
        (Some "Dracula");
      (match ok_exn (Store.load db Area) with
       | [ Area_record a ] ->
         [%test_eq: string] a.name "Work";
         [%test_eq: bool] a.completed false;
         [%test_eq: bool] a.archived false;
         [%test_eq: string] a.notes ""
       | _ -> failwith "Expected migrated area");
      (match ok_exn (Store.load db Project) with
       | [ Project_record p ] ->
         [%test_eq: string] p.name "Draft";
         [%test_eq: bool] p.completed false;
         [%test_eq: string] p.notes ""
       | _ -> failwith "Expected migrated project");
      (match ok_exn (Store.load db Task) with
       | [ Task_record t ] ->
         [%test_eq: Urgency.t] t.urgency Urgency.High;
         [%test_eq: Energy.t] t.energy Energy.None;
         [%test_eq: string] t.notes ""
       | _ -> failwith "Expected migrated task");
      match ok_exn (Store.load db Resource) with
      | [ Resource_record r ] ->
        [%test_eq: Resource_type.t] r.resource_type Resource_type.Url;
        [%test_eq: bool] r.archived false;
        [%test_eq: string] r.notes ""
      | _ -> failwith "Expected migrated resource");
    let raw = Sqlite3.db_open path in
    Exn.protect
      ~finally:(fun () -> ignore (Sqlite3.db_close raw))
      ~f:(fun () ->
        let stmt = Sqlite3.prepare raw "PRAGMA user_version" in
        assert (Poly.equal (Sqlite3.step stmt) Sqlite3.Rc.ROW);
        [%test_eq: int] (Sqlite3.column_int stmt 0) 4;
        ignore (Sqlite3.finalize stmt)))
;;

let%test_unit "deleting records unassigns children and drops links transactionally" =
  with_workspace (fun path ->
    connect path (fun db ->
      let work = ok_exn (Store.create db (new_record Area "Work")) in
      let draft =
        match new_record Project "Draft" with
        | Project_record p ->
          ok_exn (Store.create db (Project_record { p with area_id = Some work }))
        | _ -> assert false
      in
      let style =
        match new_record Resource "Style guide" with
        | Resource_record r ->
          ok_exn (Store.save_resource db { r with area_id = Some work } [ draft ])
        | _ -> assert false
      in
      let task =
        match new_record Task "Check" with
        | Task_record t ->
          ok_exn (Store.create db (Task_record { t with project_id = Some draft }))
        | _ -> assert false
      in
      ok_exn (Store.delete db (Area, work));
      [%test_eq: record list] (ok_exn (Store.load db Area)) [];
      (match ok_exn (Store.load db Project) with
       | [ Project_record p ] -> [%test_eq: id option] p.area_id None
       | _ -> failwith "Expected Draft preserved");
      (match ok_exn (Store.load db Resource) with
       | [ Resource_record r ] -> [%test_eq: id option] r.area_id None
       | _ -> failwith "Expected Style guide preserved");
      ok_exn (Store.delete db (Project, draft));
      [%test_eq: record list] (ok_exn (Store.load db Project)) [];
      [%test_eq: (id * id) list] (ok_exn (Store.attachments db)) [];
      (match ok_exn (Store.load db Task) with
       | [ Task_record t ] -> [%test_eq: id option] t.project_id None
       | _ -> failwith "Expected task preserved");
      [%test_eq: int] (List.length (ok_exn (Store.load db Resource))) 1;
      assert (Result.is_error (Store.delete db (Task, 999L)));
      ok_exn (Store.delete db (Resource, style));
      ok_exn (Store.delete db (Task, task));
      [%test_eq: record list] (ok_exn (Store.snapshot db)).records []))
;;

let%test_unit "failed delete rolls back unassignments" =
  with_workspace (fun path ->
    let work, draft =
      connect path (fun db ->
        let work = ok_exn (Store.create db (new_record Area "Work")) in
        let draft =
          match new_record Project "Draft" with
          | Project_record p ->
            ok_exn (Store.create db (Project_record { p with area_id = Some work }))
          | _ -> assert false
        in
        work, draft)
    in
    let raw = Sqlite3.db_open path in
    Exn.protect
      ~finally:(fun () -> ignore (Sqlite3.db_close raw))
      ~f:(fun () ->
        assert (
          Sqlite3.Rc.is_success
            (Sqlite3.exec
               raw
               "CREATE TRIGGER fail_area_del BEFORE DELETE ON areas BEGIN SELECT \
                RAISE(ABORT, 'blocked'); END")));
    connect path (fun db ->
      assert (Result.is_error (Store.delete db (Area, work)));
      [%test_eq: int] (List.length (ok_exn (Store.load db Area))) 1;
      match ok_exn (Store.load db Project) with
      | [ Project_record p ] ->
        [%test_eq: id] p.id draft;
        [%test_eq: id option] p.area_id (Some work)
      | _ -> failwith "Expected Draft link preserved"))
;;

let%test_unit "duplicate attachments collapse and detaching preserves the remaining link" =
  with_workspace (fun path ->
    let draft, review, resource_id =
      connect path (fun db ->
        let draft = ok_exn (Store.create db (new_record Project "Draft")) in
        let review = ok_exn (Store.create db (new_record Project "Review")) in
        let resource_id = ok_exn (Store.create db (new_record Resource "Style guide")) in
        ok_exn (Store.attach db ~project_id:draft ~resource_id);
        ok_exn (Store.attach db ~project_id:draft ~resource_id);
        ok_exn (Store.attach db ~project_id:review ~resource_id);
        [%test_eq: (id * id) list]
          (ok_exn (Store.attachments db))
          [ draft, resource_id; review, resource_id ];
        draft, review, resource_id)
    in
    connect path (fun db -> ok_exn (Store.detach db ~project_id:draft ~resource_id));
    connect path (fun db ->
      [%test_eq: (id * id) list] (ok_exn (Store.attachments db)) [ review, resource_id ];
      match ok_exn (Store.load db Resource) with
      | [ Resource_record resource ] ->
        [%test_eq: id] resource.id resource_id;
        [%test_eq: id option] resource.area_id None
      | _ -> failwith "Expected one unassigned resource"))
;;

let%test_unit "saved assignments drive graph edges after moving and clearing a task" =
  with_workspace (fun path ->
    connect path (fun db ->
      let work = ok_exn (Store.create db (new_record Area "Work")) in
      let project name =
        Project_record
          { id = 0L
          ; name
          ; area_id = Some work
          ; start_date = None
          ; due_date = None
          ; completed = false
          ; archived = false
          ; notes = ""
          ; created_at = ""
          ; updated_at = ""
          }
      in
      let draft = ok_exn (Store.create db (project "Draft")) in
      let resource =
        Resource_record
          { id = 0L
          ; name = "Style guide"
          ; area_id = Some work
          ; resource_type = Resource_type.None
          ; source = ""
          ; archived = false
          ; notes = ""
          ; created_at = ""
          ; updated_at = ""
          }
      in
      let style = ok_exn (Store.create db resource) in
      let task =
        match new_record Task "Check references" with
        | Task_record task -> task
        | _ -> assert false
      in
      let assigned = { task with project_id = Some draft } in
      let task_id = ok_exn (Store.create db (Task_record assigned)) in
      let alone = ok_exn (Store.create db (Task_record task)) in
      let read_graph () =
        let snapshot = ok_exn (Store.snapshot db) in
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
      let review = ok_exn (Store.create db (project "Review")) in
      let task_links graph =
        List.filter graph.links ~f:(fun (_, target) ->
          equal_identity target (Task, task_id))
      in
      ok_exn
        (Store.update
           db
           (Task_record { assigned with id = task_id; project_id = Some review }));
      [%test_eq: (identity * identity) list]
        (task_links (read_graph ()))
        [ (Project, review), (Task, task_id) ];
      ok_exn (Store.update db (Task_record { task with id = task_id }));
      [%test_eq: (identity * identity) list] (task_links (read_graph ())) [];
      [%test_eq: string option]
        (List.Assoc.find (read_graph ()).nodes (Task, task_id) ~equal:equal_identity)
        (Some task.name)))
;;

let%test_unit "a failed attachment save rolls back edits and links before retry" =
  with_workspace (fun path ->
    let draft, review, original, edited =
      connect path (fun db ->
        let draft = ok_exn (Store.create db (new_record Project "Draft")) in
        let review = ok_exn (Store.create db (new_record Project "Review")) in
        let resource =
          match new_record Resource "Style guide" with
          | Resource_record resource -> resource
          | _ -> assert false
        in
        let id = ok_exn (Store.save_resource db resource [ draft ]) in
        let original = { resource with id } in
        let edited = { original with source = "https://example.org/style" } in
        assert (Result.is_error (Store.save_resource db edited [ review; 999L ]));
        draft, review, original, edited)
    in
    connect path (fun db ->
      [%test_eq: record list]
        (strip_all (ok_exn (Store.load db Resource)))
        [ Resource_record original ];
      [%test_eq: (id * id) list] (ok_exn (Store.attachments db)) [ draft, original.id ];
      [%test_eq: id] (ok_exn (Store.save_resource db edited [ review ])) original.id);
    connect path (fun db ->
      [%test_eq: record list]
        (strip_all (ok_exn (Store.load db Resource)))
        [ Resource_record edited ];
      [%test_eq: (id * id) list] (ok_exn (Store.attachments db)) [ review, original.id ]))
;;

let%test_unit "completing and inline updates preserve newer concurrent edits" =
  with_workspace (fun path ->
    connect path (fun view ->
      let task =
        match new_record Task "Draft title" with
        | Task_record task -> task
        | _ -> assert false
      in
      let id = ok_exn (Store.create view (Task_record task)) in
      let original = { task with id } in
      let snapshot = ok_exn (Store.snapshot view) in
      let edited = { original with name = "Updated elsewhere"; urgency = Urgency.High } in
      connect path (fun editor -> ok_exn (Store.update editor (Task_record edited)));
      [%test_eq: record list] (strip_all snapshot.records) [ Task_record original ];
      ok_exn (Store.complete_task view id);
      ok_exn (Store.set_task_energy view id Energy.Hard);
      let snapshot = ok_exn (Store.snapshot view) in
      [%test_eq: record list]
        (strip_all snapshot.records)
        [ Task_record { edited with completed = true; energy = Energy.Hard } ];
      ok_exn (Store.set_task_completed view id false);
      let snapshot = ok_exn (Store.snapshot view) in
      [%test_eq: record list]
        (strip_all snapshot.records)
        [ Task_record { edited with completed = false; energy = Energy.Hard } ]))
;;

let%test_unit "v3 database migrates atomically to v4 and preserves app_settings" =
  with_workspace (fun path ->
    let raw = Sqlite3.db_open path in
    Exn.protect
      ~finally:(fun () -> ignore (Sqlite3.db_close raw))
      ~f:(fun () ->
        let sql =
          {|
CREATE TABLE areas (
  id INTEGER PRIMARY KEY, name TEXT NOT NULL, category TEXT NOT NULL,
  done INTEGER NOT NULL DEFAULT 0, archived INTEGER NOT NULL DEFAULT 0,
  start_date TEXT, due_date TEXT,
  created_at TEXT NOT NULL DEFAULT '2026-01-01', updated_at TEXT NOT NULL DEFAULT '2026-01-01'
);
CREATE TABLE projects (
  id INTEGER PRIMARY KEY, name TEXT NOT NULL,
  area_id INTEGER REFERENCES areas(id), start_date TEXT, due_date TEXT,
  done INTEGER NOT NULL DEFAULT 0, archived INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT '2026-01-01', updated_at TEXT NOT NULL DEFAULT '2026-01-01'
);
CREATE TABLE tasks (
  id INTEGER PRIMARY KEY, name TEXT NOT NULL,
  project_id INTEGER REFERENCES projects(id), start_date TEXT, due_date TEXT,
  urgency TEXT NOT NULL, energy TEXT NOT NULL, completed INTEGER NOT NULL,
  inbox INTEGER NOT NULL, archived INTEGER NOT NULL,
  created_at TEXT NOT NULL DEFAULT '2026-01-01', updated_at TEXT NOT NULL DEFAULT '2026-01-01'
);
CREATE TABLE resources (
  id INTEGER PRIMARY KEY, name TEXT NOT NULL,
  area_id INTEGER REFERENCES areas(id), resource_type TEXT NOT NULL, source TEXT NOT NULL,
  archived INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT '2026-01-01', updated_at TEXT NOT NULL DEFAULT '2026-01-01'
);
CREATE TABLE project_resources (
  project_id INTEGER NOT NULL REFERENCES projects(id),
  resource_id INTEGER NOT NULL REFERENCES resources(id),
  PRIMARY KEY (project_id, resource_id)
);
CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
INSERT INTO areas VALUES (1, 'Work', 'Core', 0, 0, NULL, NULL, '2026-01-01', '2026-01-01');
INSERT INTO projects VALUES (1, 'Draft', 1, NULL, NULL, 0, 0, '2026-01-01', '2026-01-01');
INSERT INTO tasks VALUES (1, 'Check', 1, NULL, NULL, 'High', 'Easy', 0, 0, 0, '2026-01-01', '2026-01-01');
INSERT INTO resources VALUES (1, 'Docs', 1, 'URL', 'https://example.org', 0, '2026-01-01', '2026-01-01');
INSERT INTO project_resources VALUES (1, 1);
INSERT INTO app_settings VALUES ('theme', 'Dracula');
PRAGMA user_version = 3;
|}
        in
        assert (Sqlite3.Rc.is_success (Sqlite3.exec raw sql)));
    connect path (fun db ->
      [%test_eq: string option]
        (ok_exn (Store.get_setting db ~key:"theme"))
        (Some "Dracula");
      [%test_eq: (id * id) list] (ok_exn (Store.attachments db)) [ 1L, 1L ];
      ok_exn (Store.set_notes db Task 1L "# Hello\nBody");
      match ok_exn (Store.load db Task) with
      | [ Task_record t ] ->
        [%test_eq: string] t.notes "# Hello\nBody";
        [%test_eq: Urgency.t] t.urgency Urgency.High
      | _ -> failwith "Expected task with saved notes"))
;;

let%test_unit "set_notes updates only notes and preserves prior text on failure" =
  with_workspace (fun path ->
    let task_id =
      connect path (fun db ->
        let id = ok_exn (Store.create db (new_record Task "Notes target")) in
        ok_exn (Store.set_notes db Task id "Initial draft");
        id)
    in
    let raw = Sqlite3.db_open path in
    Exn.protect
      ~finally:(fun () -> ignore (Sqlite3.db_close raw))
      ~f:(fun () ->
        assert (
          Sqlite3.Rc.is_success
            (Sqlite3.exec
               raw
               "CREATE TRIGGER fail_notes_update BEFORE UPDATE OF notes ON tasks BEGIN \
                SELECT RAISE(ABORT, 'notes blocked'); END")));
    connect path (fun db ->
      assert (Result.is_error (Store.set_notes db Task task_id "Should not stick"));
      assert (Result.is_error (Store.set_notes db Task 999L "Missing"));
      match ok_exn (Store.load db Task) with
      | [ Task_record t ] -> [%test_eq: string] t.notes "Initial draft"
      | _ -> failwith "Expected preserved notes"))
;;
