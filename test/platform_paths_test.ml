open! Base
open! Stdio
open Paragraph_workspace

let win32_is_relative path =
  let len = String.length path in
  let has_drive =
    len >= 3
    && Char.is_alpha path.[0]
    && Char.equal path.[1] ':'
    && (Char.equal path.[2] '\\' || Char.equal path.[2] '/')
  in
  let has_unc = len >= 2 && Char.equal path.[0] '\\' && Char.equal path.[1] '\\' in
  not (has_drive || has_unc)
;;

let win32_concat a b =
  if String.is_empty a
  then b
  else if String.is_suffix a ~suffix:"\\" || String.is_suffix a ~suffix:"/"
  then a ^ b
  else a ^ "\\" ^ b
;;

let posix_is_relative path = not (String.is_prefix path ~prefix:"/")

let posix_concat a b =
  if String.is_empty a
  then b
  else if String.is_suffix a ~suffix:"/"
  then a ^ b
  else a ^ "/" ^ b
;;

let env_of alist name = List.Assoc.find alist ~equal:String.equal name

let resolve_win32 alist =
  Platform_paths.resolve_database_path
    ~is_win32:true
    ~is_relative:win32_is_relative
    ~concat:win32_concat
    ~getenv:(env_of alist)
;;

let resolve_posix alist =
  Platform_paths.resolve_database_path
    ~is_win32:false
    ~is_relative:posix_is_relative
    ~concat:posix_concat
    ~getenv:(env_of alist)
;;

let%expect_test "resolve_database_path handles Windows defaults and fallbacks" =
  print_endline (resolve_win32 [ "LOCALAPPDATA", {|C:\Users\Alex\AppData\Local|} ]);
  print_endline
    (resolve_win32
       [ "LOCALAPPDATA", {|relative\local|}
       ; "APPDATA", {|C:\Users\Alex\AppData\Roaming|}
       ]);
  print_endline (resolve_win32 [ "USERPROFILE", {|C:\Users\Alex|} ]);
  print_endline (resolve_win32 [ "HOME", {|C:\msys64\home\alex|} ]);
  print_endline
    (resolve_win32
       [ "PARAGRAPH_DB", {|D:\work\custom.sqlite3|}
       ; "LOCALAPPDATA", {|C:\Users\Alex\AppData\Local|}
       ]);
  print_endline
    (resolve_win32
       [ "PARAGRAPH_DB", ""; "LOCALAPPDATA", {|C:\Users\Alex\AppData\Local|} ]);
  [%expect
    {|
    C:\Users\Alex\AppData\Local\paragraph\workspace.sqlite3
    C:\Users\Alex\AppData\Roaming\paragraph\workspace.sqlite3
    C:\Users\Alex\AppData\Local\paragraph\workspace.sqlite3
    C:\msys64\home\alex\.local\share\paragraph\workspace.sqlite3
    D:\work\custom.sqlite3
    C:\Users\Alex\AppData\Local\paragraph\workspace.sqlite3
    |}]
;;

let%expect_test "resolve_database_path preserves POSIX defaults and override" =
  print_endline
    (resolve_posix [ "XDG_DATA_HOME", "/data/xdg"; "HOME", "/home/alex" ]);
  print_endline
    (resolve_posix [ "XDG_DATA_HOME", "relative/xdg"; "HOME", "/home/alex" ]);
  print_endline (resolve_posix [ "HOME", "/home/alex" ]);
  print_endline
    (resolve_posix [ "PARAGRAPH_DB", "/tmp/p.sqlite3"; "HOME", "/home/alex" ]);
  [%expect
    {|
    /data/xdg/paragraph/workspace.sqlite3
    /home/alex/.local/share/paragraph/workspace.sqlite3
    /home/alex/.local/share/paragraph/workspace.sqlite3
    /tmp/p.sqlite3
    |}]
;;

let%expect_test "join_relative_path normalizes separators for host OS" =
  print_endline
    (Platform_paths.join_relative_path
       ~concat:win32_concat
       ~base:{|C:\Users\Alex\AppData\Local\paragraph\notes|}
       ~rel:"areas/1-engineering-core.md");
  print_endline
    (Platform_paths.join_relative_path
       ~concat:win32_concat
       ~base:{|C:\notes\|}
       ~rel:{|tasks/3-ship-v4.md|});
  print_endline
    (Platform_paths.join_relative_path
       ~concat:posix_concat
       ~base:"/home/alex/.local/share/paragraph/notes"
       ~rel:"tasks/3-ship-v4.md");
  print_endline
    (Platform_paths.join_relative_path
       ~concat:posix_concat
       ~base:"/notes"
       ~rel:{|projects\2-plan.md|});
  [%expect
    {|
    C:\Users\Alex\AppData\Local\paragraph\notes\areas\1-engineering-core.md
    C:\notes\tasks\3-ship-v4.md
    /home/alex/.local/share/paragraph/notes/tasks/3-ship-v4.md
    /notes/projects/2-plan.md
    |}]
;;
