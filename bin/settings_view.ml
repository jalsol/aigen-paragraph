open! Core
open Ui_helpers

let create (state : App_state.t) ~packing =
  let scroll =
    GBin.scrolled_window ~hpolicy:`AUTOMATIC ~vpolicy:`AUTOMATIC ~packing ()
  in
  let box =
    GPack.vbox ~spacing:8 ~border_width:14 ~packing:scroll#add_with_viewport ()
  in
  let data_dir = Filename.dirname state.db_path in
  ignore (heading box "Data Folder");
  let path_label = label box ("Database: " ^ state.db_path) in
  path_label#set_selectable true;
  let dir_label = label box ("Folder: " ^ data_dir) in
  dir_label#set_selectable true;
  let status = label box "" in
  button box "Open Data Folder" (fun () ->
    try open_data_folder data_dir with
    | exn -> status#set_text ("Unable to open folder. " ^ Exn.to_string exn))
;;
