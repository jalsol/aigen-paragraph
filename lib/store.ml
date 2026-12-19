open! Core
module Sql = Sqlite3

type t = Sql.db

exception Error of string

let fail db rc = raise (Error (Sql.Rc.to_string rc ^ ": " ^ Sql.errmsg db))
let check db rc = if not (Sql.Rc.is_success rc) then fail db rc
let exec db sql = check db (Sql.exec db sql)

let with_statement db sql values use =
  let statement = Sql.prepare db sql in
  Exn.protect
    ~finally:(fun () -> ignore (Sql.finalize statement))
    ~f:(fun () ->
      check db (Sql.bind_values statement values);
      use statement)
;;

let query db sql values decode =
  with_statement db sql values (fun statement ->
    let rec read rows =
      match Sql.step statement with
      | Sql.Rc.ROW -> read (decode statement :: rows)
      | Sql.Rc.DONE -> List.rev rows
      | rc -> fail db rc
    in
    read [])
;;

let execute db sql values =
  with_statement db sql values (fun statement ->
    match Sql.step statement with
    | Sql.Rc.DONE -> ()
    | rc -> fail db rc)
;;

let transaction ?(write = true) db work =
  exec db (if write then "BEGIN IMMEDIATE" else "BEGIN");
  try
    let value = work () in
    exec db "COMMIT";
    value
  with
  | exn ->
    ignore (Sql.exec db "ROLLBACK");
    raise exn
;;

let schema_v2 =
  {|
CREATE TABLE areas (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  done INTEGER NOT NULL DEFAULT 0,
  archived INTEGER NOT NULL DEFAULT 0,
  start_date TEXT,
  due_date TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE TABLE projects (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  area_id INTEGER REFERENCES areas(id),
  start_date TEXT,
  due_date TEXT,
  done INTEGER NOT NULL DEFAULT 0,
  archived INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE TABLE tasks (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  project_id INTEGER REFERENCES projects(id),
  start_date TEXT,
  due_date TEXT,
  urgency TEXT NOT NULL,
  energy TEXT NOT NULL,
  completed INTEGER NOT NULL,
  inbox INTEGER NOT NULL,
  archived INTEGER NOT NULL,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE TABLE resources (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  area_id INTEGER REFERENCES areas(id),
  resource_type TEXT NOT NULL,
  source TEXT NOT NULL,
  archived INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE TABLE project_resources (
  project_id INTEGER NOT NULL REFERENCES projects(id),
  resource_id INTEGER NOT NULL REFERENCES resources(id),
  PRIMARY KEY (project_id, resource_id)
);
PRAGMA user_version = 2;
|}
;;

let migrate_v1_to_v2 =
  {|
ALTER TABLE areas ADD COLUMN done INTEGER NOT NULL DEFAULT 0;
ALTER TABLE areas ADD COLUMN archived INTEGER NOT NULL DEFAULT 0;
ALTER TABLE areas ADD COLUMN start_date TEXT;
ALTER TABLE areas ADD COLUMN due_date TEXT;
ALTER TABLE areas ADD COLUMN created_at TEXT NOT NULL DEFAULT '';
ALTER TABLE areas ADD COLUMN updated_at TEXT NOT NULL DEFAULT '';
UPDATE areas SET created_at = datetime('now'), updated_at = datetime('now');

ALTER TABLE projects ADD COLUMN done INTEGER NOT NULL DEFAULT 0;
ALTER TABLE projects ADD COLUMN created_at TEXT NOT NULL DEFAULT '';
ALTER TABLE projects ADD COLUMN updated_at TEXT NOT NULL DEFAULT '';
UPDATE projects SET created_at = datetime('now'), updated_at = datetime('now');

ALTER TABLE tasks ADD COLUMN created_at TEXT NOT NULL DEFAULT '';
ALTER TABLE tasks ADD COLUMN updated_at TEXT NOT NULL DEFAULT '';
UPDATE tasks SET created_at = datetime('now'), updated_at = datetime('now');

ALTER TABLE resources ADD COLUMN archived INTEGER NOT NULL DEFAULT 0;
ALTER TABLE resources ADD COLUMN created_at TEXT NOT NULL DEFAULT '';
ALTER TABLE resources ADD COLUMN updated_at TEXT NOT NULL DEFAULT '';
UPDATE resources SET created_at = datetime('now'), updated_at = datetime('now');

PRAGMA user_version = 2;
|}
;;

let close db = if not (Sql.db_close db) then raise (Error "Database is busy")

let open_workspace path =
  let db = Sql.db_open path in
  try
    Sql.busy_timeout db 1000;
    exec db "PRAGMA foreign_keys = ON";
    transaction db (fun () ->
      match query db "PRAGMA user_version" [] (fun row -> Sql.column_int row 0) with
      | [ 0 ] -> exec db schema_v2
      | [ 1 ] -> exec db migrate_v1_to_v2
      | [ 2 ] -> ()
      | _ -> raise (Error "Unsupported workspace schema version"));
    db
  with
  | exn ->
    close db;
    raise exn
;;

open Workspace

let text value = Sql.Data.TEXT value
let id value = Sql.Data.INT value
let flag value = id (if value then 1L else 0L)

let optional encode = function
  | None -> Sql.Data.NULL
  | Some value -> encode value
;;

let date = optional (fun value -> text (Date.to_string value))

let table_name = function
  | Area -> "areas"
  | Project -> "projects"
  | Task -> "tasks"
  | Resource -> "resources"
;;

let fields = function
  | Area_record a ->
    ( "areas"
    , "name,category,done,archived,start_date,due_date"
    , [ text a.name
      ; text a.category
      ; flag a.completed
      ; flag a.archived
      ; date a.start_date
      ; date a.due_date
      ] )
  | Project_record p ->
    ( "projects"
    , "name,area_id,start_date,due_date,done,archived"
    , [ text p.name
      ; optional id p.area_id
      ; date p.start_date
      ; date p.due_date
      ; flag p.completed
      ; flag p.archived
      ] )
  | Task_record t ->
    ( "tasks"
    , "name,project_id,start_date,due_date,urgency,energy,completed,inbox,archived"
    , [ text t.name
      ; optional id t.project_id
      ; date t.start_date
      ; date t.due_date
      ; text (Urgency.to_string t.urgency)
      ; text (Energy.to_string t.energy)
      ; flag t.completed
      ; flag t.inbox
      ; flag t.archived
      ] )
  | Resource_record r ->
    ( "resources"
    , "name,area_id,resource_type,source,archived"
    , [ text r.name
      ; optional id r.area_id
      ; text (Resource_type.to_string r.resource_type)
      ; text r.source
      ; flag r.archived
      ] )
;;

let create db record =
  let table, columns, values = fields record in
  let placeholders = String.concat ~sep:"," (List.map ~f:(fun _ -> "?") values) in
  execute
    db
    (Printf.sprintf
       "INSERT INTO %s (%s,created_at,updated_at) VALUES \
        (%s,datetime('now'),datetime('now'))"
       table
       columns
       placeholders)
    values;
  Sql.last_insert_rowid db
;;

let update db record =
  let table, columns, values = fields record in
  let assignments =
    String.split columns ~on:','
    |> List.map ~f:(fun column -> column ^ "=?")
    |> String.concat ~sep:","
  in
  execute
    db
    (Printf.sprintf
       "UPDATE %s SET %s,updated_at=datetime('now') WHERE id=?"
       table
       assignments)
    (values @ [ id (snd (identity record)) ]);
  if Sql.changes db <> 1 then raise (Error "Record no longer exists")
;;

let delete db (kind, record_id) =
  transaction db (fun () ->
    (match kind with
     | Area ->
       execute
         db
         "UPDATE projects SET area_id=NULL,updated_at=datetime('now') WHERE area_id=?"
         [ id record_id ];
       execute
         db
         "UPDATE resources SET area_id=NULL,updated_at=datetime('now') WHERE area_id=?"
         [ id record_id ]
     | Project ->
       execute
         db
         "UPDATE tasks SET project_id=NULL,updated_at=datetime('now') WHERE project_id=?"
         [ id record_id ];
       execute
         db
         "DELETE FROM project_resources WHERE project_id=?"
         [ id record_id ]
     | Resource ->
       execute
         db
         "DELETE FROM project_resources WHERE resource_id=?"
         [ id record_id ]
     | Task -> ());
    execute
      db
      (Printf.sprintf "DELETE FROM %s WHERE id=?" (table_name kind))
      [ id record_id ];
    if Sql.changes db <> 1 then raise (Error "Record no longer exists"))
;;

let set_field db kind column record_id value =
  execute
    db
    (Printf.sprintf
       "UPDATE %s SET %s=?,updated_at=datetime('now') WHERE id=?"
       (table_name kind)
       column)
    [ value; id record_id ];
  if Sql.changes db <> 1 then raise (Error "Record no longer exists")
;;

let set_task_completed db task_id value = set_field db Task "completed" task_id (flag value)
let complete_task db task_id = set_task_completed db task_id true
let set_task_inbox db task_id value = set_field db Task "inbox" task_id (flag value)
let set_task_archived db task_id value = set_field db Task "archived" task_id (flag value)

let set_task_urgency db task_id value =
  set_field db Task "urgency" task_id (text (Urgency.to_string value))
;;

let set_task_energy db task_id value =
  set_field db Task "energy" task_id (text (Energy.to_string value))
;;

let set_area_completed db area_id value = set_field db Area "done" area_id (flag value)
let set_area_archived db area_id value = set_field db Area "archived" area_id (flag value)

let set_project_completed db project_id value =
  set_field db Project "done" project_id (flag value)
;;

let set_project_archived db project_id value =
  set_field db Project "archived" project_id (flag value)
;;

let set_resource_archived db resource_id value =
  set_field db Resource "archived" resource_id (flag value)
;;

let set_resource_type db resource_id value =
  set_field db Resource "resource_type" resource_id (text (Resource_type.to_string value))
;;

let load db kind =
  let table, columns, _ = fields (new_record kind "") in
  let decode row =
    let id = Sql.column_int64 row 0 in
    let name = Sql.column_text row 1 in
    let string = Sql.column_text row in
    let flag column = Sql.column_bool row column in
    let optional decode column =
      match Sql.column row column with
      | Sql.Data.NULL -> None
      | _ -> Some (decode column)
    in
    let date = optional (fun column -> Date.of_string (string column)) in
    match kind with
    | Area ->
      Area_record
        { id
        ; name
        ; category = string 2
        ; completed = flag 3
        ; archived = flag 4
        ; start_date = date 5
        ; due_date = date 6
        ; created_at = string 7
        ; updated_at = string 8
        }
    | Project ->
      Project_record
        { id
        ; name
        ; area_id = optional (Sql.column_int64 row) 2
        ; start_date = date 3
        ; due_date = date 4
        ; completed = flag 5
        ; archived = flag 6
        ; created_at = string 7
        ; updated_at = string 8
        }
    | Task ->
      Task_record
        { id
        ; name
        ; project_id = optional (Sql.column_int64 row) 2
        ; start_date = date 3
        ; due_date = date 4
        ; urgency = Urgency.of_string (string 5)
        ; energy = Energy.of_string (string 6)
        ; completed = flag 7
        ; inbox = flag 8
        ; archived = flag 9
        ; created_at = string 10
        ; updated_at = string 11
        }
    | Resource ->
      Resource_record
        { id
        ; name
        ; area_id = optional (Sql.column_int64 row) 2
        ; resource_type = Resource_type.of_string (string 3)
        ; source = string 4
        ; archived = flag 5
        ; created_at = string 6
        ; updated_at = string 7
        }
  in
  query
    db
    (Printf.sprintf
       "SELECT id,%s,created_at,updated_at FROM %s ORDER BY id"
       columns
       table)
    []
    decode
;;

let attachments db =
  query
    db
    "SELECT project_id,resource_id FROM project_resources ORDER BY project_id,resource_id"
    []
    (fun row -> Sql.column_int64 row 0, Sql.column_int64 row 1)
;;

type snapshot =
  { records : record list
  ; attachments : (id * id) list
  }

let snapshot db =
  transaction ~write:false db (fun () ->
    let records = List.concat_map [ Area; Project; Task; Resource ] ~f:(load db) in
    let attachments = attachments db in
    { records; attachments })
;;

let attach db ~project_id ~resource_id =
  execute
    db
    "INSERT INTO project_resources (project_id,resource_id) VALUES (?,?) ON CONFLICT DO \
     NOTHING"
    [ id project_id; id resource_id ]
;;

let detach db ~project_id ~resource_id =
  execute
    db
    "DELETE FROM project_resources WHERE project_id=? AND resource_id=?"
    [ id project_id; id resource_id ]
;;

let save_resource db resource project_ids =
  transaction db (fun () ->
    let record = Resource_record resource in
    let resource_id =
      if Int64.equal resource.id 0L
      then create db record
      else (
        update db record;
        resource.id)
    in
    let existing =
      query
        db
        "SELECT project_id FROM project_resources WHERE resource_id=?"
        [ id resource_id ]
        (fun row -> Sql.column_int64 row 0)
    in
    List.iter
      ~f:(fun project_id ->
        if not (List.mem project_ids project_id ~equal:equal_id)
        then detach db ~project_id ~resource_id)
      existing;
    List.iter ~f:(fun project_id -> attach db ~project_id ~resource_id) project_ids;
    resource_id)
;;
