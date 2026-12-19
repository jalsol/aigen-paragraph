open! Core

let abs_env ~is_relative ~getenv name =
  match getenv name with
  | Some path when (not (String.is_empty path)) && not (is_relative path) -> Some path
  | _ -> None
;;

let first_some xs = List.find_map xs ~f:Fn.id

let resolve_database_path ~is_win32 ~is_relative ~concat ~getenv =
  match getenv "PARAGRAPH_DB" with
  | Some path when not (String.is_empty path) -> path
  | _ ->
    let abs = abs_env ~is_relative ~getenv in
    let base =
      if is_win32
      then (
        match
          first_some
            [ abs "LOCALAPPDATA"
            ; abs "APPDATA"
            ; Option.map (abs "USERPROFILE") ~f:(fun p ->
                concat (concat p "AppData") "Local")
            ; Option.map (abs "HOME") ~f:(fun p -> concat (concat p ".local") "share")
            ]
        with
        | Some dir -> dir
        | None ->
          failwith
            "Unable to resolve Windows data directory: set PARAGRAPH_DB, LOCALAPPDATA, \
             APPDATA, USERPROFILE, or HOME")
      else (
        match
          first_some
            [ abs "XDG_DATA_HOME"
            ; Option.map (abs "HOME") ~f:(fun p -> concat (concat p ".local") "share")
            ]
        with
        | Some dir -> dir
        | None ->
          failwith
            "Unable to resolve data directory: set PARAGRAPH_DB, XDG_DATA_HOME, or HOME")
    in
    concat (concat base "paragraph") "workspace.sqlite3"
;;

let join_relative_path ~concat ~base ~rel =
  String.split_on_chars rel ~on:[ '/'; '\\' ]
  |> List.filter ~f:(fun seg -> not (String.is_empty seg))
  |> List.fold ~init:base ~f:concat
;;
