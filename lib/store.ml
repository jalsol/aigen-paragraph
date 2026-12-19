open! Base
module Sql = Sqlite3

type t = Sql.db

exception Internal_error of string

let fail db rc = raise (Internal_error (Sql.Rc.to_string rc ^ ": " ^ Sql.errmsg db))
let check db rc = if not (Sql.Rc.is_success rc) then fail db rc
let exec db sql = check db (Sql.exec db sql)

let catch f =
  try Ok (f ()) with
  | Internal_error msg -> Or_error.error_string msg
  | Sql.Error msg | Sql.SqliteError msg -> Or_error.error_string msg
  | exn -> Or_error.of_exn exn
;;

let with_statement db sql values use =
  let statement = Sql.prepare db sql in
  Exn.protect
    ~finally:(fun () -> ignore (Sql.finalize statement))
    ~f:(fun () ->
      check db (Sql.bind_values statement values);
      use statement)
;;

let column_map statement =
  let count = Sql.column_count statement in
  let map = Hashtbl.create (module String) ~size:count in
  for idx = 0 to count - 1 do
    Hashtbl.set map ~key:(Sql.column_name statement idx) ~data:idx
  done;
  map
;;

let query_named db sql values decode =
  with_statement db sql values (fun statement ->
    let cols = column_map statement in
    let col name =
      match Hashtbl.find cols name with
      | Some idx -> idx
      | None -> raise (Internal_error ("Missing column in query result: " ^ name))
    in
    let rec read rows =
      match Sql.step statement with
      | Sql.Rc.ROW -> read (decode statement col :: rows)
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
    (try ignore (Sql.exec db "ROLLBACK") with
     | _ -> ());
    raise exn
;;

let ensure_migrations_table =
  {|
CREATE TABLE IF NOT EXISTS schema_migrations (
  version INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  applied_at TEXT NOT NULL
);
|}
;;

let close_raw db = if not (Sql.db_close db) then raise (Internal_error "Database is busy")
let close db = catch (fun () -> close_raw db)

let open_workspace path =
  catch (fun () ->
    let db = Sql.db_open path in
    try
      Sql.busy_timeout db 1000;
      exec db "PRAGMA foreign_keys = ON";
      transaction db (fun () ->
        let current =
          match
            query_named db "PRAGMA user_version" [] (fun row _ -> Sql.column_int row 0)
          with
          | [ v ] -> v
          | _ -> raise (Internal_error "Unable to read workspace schema version")
        in
        if current < 0 || current > Migrations.latest_version
        then
          raise
            (Internal_error
               (Printf.sprintf
                  "Unsupported workspace schema version %d (supported up to %d)"
                  current
                  Migrations.latest_version));
        exec db ensure_migrations_table;
        List.iter Migrations.all ~f:(fun (m : Migrations.migration) ->
          if m.version > current
          then (
            exec db m.sql;
            execute
              db
              "INSERT OR IGNORE INTO schema_migrations (version,name,applied_at) VALUES \
               (?,?,datetime('now'))"
              [ Sql.Data.INT (Int64.of_int m.version); Sql.Data.TEXT m.name ];
            exec db (Printf.sprintf "PRAGMA user_version = %d" m.version))));
      db
    with
    | exn ->
      (try ignore (Sql.db_close db) with
       | _ -> ());
      raise exn)
;;

open Workspace

let text value = Sql.Data.TEXT value
let id value = Sql.Data.INT value
let flag value = id (if value then 1L else 0L)

let optional encode = function
  | None -> Sql.Data.NULL
  | Some value -> encode value
;;

let date = optional (fun value -> text (Calendar_date.to_string value))

let table_name = function
  | Area -> "areas"
  | Project -> "projects"
  | Task -> "tasks"
  | Resource -> "resources"
;;

let fields = function
  | Area_record a ->
    ( "areas"
    , "name,category,done,archived,start_date,due_date,notes"
    , [ text a.name
      ; text a.category
      ; flag a.completed
      ; flag a.archived
      ; date a.start_date
      ; date a.due_date
      ; text a.notes
      ] )
  | Project_record p ->
    ( "projects"
    , "name,area_id,start_date,due_date,done,archived,notes"
    , [ text p.name
      ; optional id p.area_id
      ; date p.start_date
      ; date p.due_date
      ; flag p.completed
      ; flag p.archived
      ; text p.notes
      ] )
  | Task_record t ->
    ( "tasks"
    , "name,project_id,start_date,due_date,urgency,energy,completed,inbox,archived,notes"
    , [ text t.name
      ; optional id t.project_id
      ; date t.start_date
      ; date t.due_date
      ; text (Urgency.to_string t.urgency)
      ; text (Energy.to_string t.energy)
      ; flag t.completed
      ; flag t.inbox
      ; flag t.archived
      ; text t.notes
      ] )
  | Resource_record r ->
    ( "resources"
    , "name,area_id,resource_type,source,archived,notes"
    , [ text r.name
      ; optional id r.area_id
      ; text (Resource_type.to_string r.resource_type)
      ; text r.source
      ; flag r.archived
      ; text r.notes
      ] )
;;

let create_raw db record =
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

let create db record = catch (fun () -> create_raw db record)

let update_raw db record =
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
  if Sql.changes db <> 1 then raise (Internal_error "Record no longer exists")
;;

let update db record = catch (fun () -> update_raw db record)

let delete db (kind, record_id) =
  catch (fun () ->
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
      if Sql.changes db <> 1 then raise (Internal_error "Record no longer exists")))
;;

let set_field db kind column record_id value =
  catch (fun () ->
    execute
      db
      (Printf.sprintf
         "UPDATE %s SET %s=?,updated_at=datetime('now') WHERE id=?"
         (table_name kind)
         column)
      [ value; id record_id ];
    if Sql.changes db <> 1 then raise (Internal_error "Record no longer exists"))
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

let set_notes db kind record_id value =
  set_field db kind "notes" record_id (text value)
;;

let load_raw db kind =
  let table, columns, _ = fields (new_record kind "") in
  let decode row col =
    let get_text name = Sql.column_text row (col name) in
    let get_bool name = Sql.column_bool row (col name) in
    let get_id name = Sql.column_int64 row (col name) in
    let get_opt decode_fn name =
      let idx = col name in
      match Sql.column row idx with
      | Sql.Data.NULL -> None
      | _ -> Some (decode_fn idx)
    in
    let get_opt_id = get_opt (Sql.column_int64 row) in
    let get_opt_date = get_opt (fun idx -> Calendar_date.of_string (Sql.column_text row idx)) in
    let id = get_id "id" in
    let name = get_text "name" in
    let notes = get_text "notes" in
    let created_at = get_text "created_at" in
    let updated_at = get_text "updated_at" in
    match kind with
    | Area ->
      Area_record
        { id
        ; name
        ; category = get_text "category"
        ; completed = get_bool "done"
        ; archived = get_bool "archived"
        ; start_date = get_opt_date "start_date"
        ; due_date = get_opt_date "due_date"
        ; notes
        ; created_at
        ; updated_at
        }
    | Project ->
      Project_record
        { id
        ; name
        ; area_id = get_opt_id "area_id"
        ; start_date = get_opt_date "start_date"
        ; due_date = get_opt_date "due_date"
        ; completed = get_bool "done"
        ; archived = get_bool "archived"
        ; notes
        ; created_at
        ; updated_at
        }
    | Task ->
      Task_record
        { id
        ; name
        ; project_id = get_opt_id "project_id"
        ; start_date = get_opt_date "start_date"
        ; due_date = get_opt_date "due_date"
        ; urgency = Urgency.of_string (get_text "urgency")
        ; energy = Energy.of_string (get_text "energy")
        ; completed = get_bool "completed"
        ; inbox = get_bool "inbox"
        ; archived = get_bool "archived"
        ; notes
        ; created_at
        ; updated_at
        }
    | Resource ->
      Resource_record
        { id
        ; name
        ; area_id = get_opt_id "area_id"
        ; resource_type = Resource_type.of_string (get_text "resource_type")
        ; source = get_text "source"
        ; archived = get_bool "archived"
        ; notes
        ; created_at
        ; updated_at
        }
  in
  query_named
    db
    (Printf.sprintf
       "SELECT id,%s,created_at,updated_at FROM %s ORDER BY id"
       columns
       table)
    []
    decode
;;

let load db kind = catch (fun () -> load_raw db kind)

let attachments_raw db =
  query_named
    db
    "SELECT project_id,resource_id FROM project_resources ORDER BY project_id,resource_id"
    []
    (fun row col ->
      Sql.column_int64 row (col "project_id"), Sql.column_int64 row (col "resource_id"))
;;

let attachments db = catch (fun () -> attachments_raw db)

type snapshot =
  { records : record list
  ; attachments : (id * id) list
  }

let snapshot db =
  catch (fun () ->
    transaction ~write:false db (fun () ->
      let records = List.concat_map [ Area; Project; Task; Resource ] ~f:(load_raw db) in
      let attachments = attachments_raw db in
      { records; attachments }))
;;

let attach_raw db ~project_id ~resource_id =
  execute
    db
    "INSERT INTO project_resources (project_id,resource_id) VALUES (?,?) ON CONFLICT DO \
     NOTHING"
    [ id project_id; id resource_id ]
;;

let attach db ~project_id ~resource_id =
  catch (fun () -> attach_raw db ~project_id ~resource_id)
;;

let detach_raw db ~project_id ~resource_id =
  execute
    db
    "DELETE FROM project_resources WHERE project_id=? AND resource_id=?"
    [ id project_id; id resource_id ]
;;

let detach db ~project_id ~resource_id =
  catch (fun () -> detach_raw db ~project_id ~resource_id)
;;

let save_resource db resource project_ids =
  catch (fun () ->
    transaction db (fun () ->
      let record = Resource_record resource in
      let resource_id =
        if Int64.equal resource.id 0L
        then create_raw db record
        else (
          update_raw db record;
          resource.id)
      in
      let existing =
        query_named
          db
          "SELECT project_id FROM project_resources WHERE resource_id=?"
          [ id resource_id ]
          (fun row col -> Sql.column_int64 row (col "project_id"))
      in
      List.iter
        ~f:(fun project_id ->
          if not (List.mem project_ids project_id ~equal:equal_id)
          then detach_raw db ~project_id ~resource_id)
        existing;
      List.iter
        ~f:(fun project_id -> attach_raw db ~project_id ~resource_id)
        project_ids;
      resource_id))
;;

let get_setting db ~key =
  catch (fun () ->
    match
      query_named
        db
        "SELECT value FROM app_settings WHERE key=?"
        [ text key ]
        (fun row col -> Sql.column_text row (col "value"))
    with
    | [ value ] -> Some value
    | _ -> None)
;;

let set_setting db ~key ~value =
  catch (fun () ->
    execute
      db
      "INSERT INTO app_settings (key,value) VALUES (?,?) ON CONFLICT(key) DO UPDATE SET \
       value=excluded.value"
      [ text key; text value ])
;;
