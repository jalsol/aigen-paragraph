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

let schema =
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
PRAGMA user_version = 1;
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
      | [ 0 ] -> exec db schema
      | [ 1 ] -> ()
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

let fields = function
  | Area_record a -> "areas", "name,category", [ text a.name; text a.category ]
  | Project_record p ->
    ( "projects"
    , "name,area_id,start_date,due_date,archived"
    , [ text p.name
      ; optional id p.area_id
      ; date p.start_date
      ; date p.due_date
      ; flag p.archived
      ] )
  | Task_record t ->
    ( "tasks"
    , "name,project_id,start_date,due_date,urgency,energy,completed,inbox,archived"
    , [ text t.name
      ; optional id t.project_id
      ; date t.start_date
      ; date t.due_date
      ; text t.urgency
      ; text t.energy
      ; flag t.completed
      ; flag t.inbox
      ; flag t.archived
      ] )
  | Resource_record r ->
    ( "resources"
    , "name,area_id,resource_type,source"
    , [ text r.name; optional id r.area_id; text r.resource_type; text r.source ] )
;;

let create db record =
  let table, columns, values = fields record in
  let placeholders = String.concat ~sep:"," (List.map ~f:(fun _ -> "?") values) in
  execute
    db
    (Printf.sprintf "INSERT INTO %s (%s) VALUES (%s)" table columns placeholders)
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
    (Printf.sprintf "UPDATE %s SET %s WHERE id=?" table assignments)
    (values @ [ id (snd (identity record)) ]);
  if Sql.changes db <> 1 then raise (Error "Record no longer exists")
;;

let complete_task db task_id =
  execute db "UPDATE tasks SET completed=1 WHERE id=?" [ id task_id ];
  if Sql.changes db <> 1 then raise (Error "Task no longer exists")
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
    let parent () = optional (Sql.column_int64 row) 2 in
    let date = optional (fun column -> Date.of_string (string column)) in
    match kind with
    | Area -> Area_record { id; name; category = string 2 }
    | Project ->
      Project_record
        { id
        ; name
        ; area_id = parent ()
        ; start_date = date 3
        ; due_date = date 4
        ; archived = flag 5
        }
    | Task ->
      Task_record
        { id
        ; name
        ; project_id = parent ()
        ; start_date = date 3
        ; due_date = date 4
        ; urgency = string 5
        ; energy = string 6
        ; completed = flag 7
        ; inbox = flag 8
        ; archived = flag 9
        }
    | Resource ->
      Resource_record
        { id; name; area_id = parent (); resource_type = string 3; source = string 4 }
  in
  query db (Printf.sprintf "SELECT id,%s FROM %s ORDER BY id" columns table) [] decode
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
