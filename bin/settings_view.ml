open! Base
open Ui_helpers

let create (state : App_state.t) ~packing =
  let scroll =
    GBin.scrolled_window ~hpolicy:`AUTOMATIC ~vpolicy:`AUTOMATIC ~packing ()
  in
  let box =
    GPack.vbox ~spacing:8 ~border_width:14 ~packing:scroll#add_with_viewport ()
  in
  let data_dir = Stdlib.Filename.dirname state.db_path in
  let md_dir = notes_dir data_dir in
  ignore (heading box "Data Folder");
  let path_label = label box ("Database: " ^ state.db_path) in
  path_label#set_selectable true;
  let dir_label = label box ("Folder: " ^ data_dir) in
  dir_label#set_selectable true;
  let notes_label = label box ("Markdown notes: " ^ md_dir) in
  notes_label#set_selectable true;
  let status = label box "" in
  let btn_row = GPack.hbox ~spacing:8 ~packing:(fun w -> box#pack w) () in
  button_with_icon btn_row "Open Data Folder" "folder-open-symbolic" (fun () ->
    try open_data_folder data_dir with
    | exn -> status#set_text ("Unable to open folder. " ^ Exn.to_string exn));
  button_with_icon btn_row "Open Notes Folder" "folder-open-symbolic" (fun () ->
    try open_notes_folder ~data_dir state.snapshot.records with
    | exn -> status#set_text ("Unable to open notes folder. " ^ Exn.to_string exn))
;;
