module Stdlib_unix = Unix
open! Base
open! Stdio
open Paragraph_workspace
open Workspace

let clear (box : GPack.box) = List.iter ~f:(fun child -> child#destroy ()) box#children

let label (box : GPack.box) text =
  GMisc.label ~text ~xalign:0. ~packing:(fun widget -> box#pack widget) ()
;;

let heading (box : GPack.box) text =
  let widget = label box text in
  widget#set_use_markup true;
  widget#set_label ("<b>" ^ Glib.Markup.escape_text text ^ "</b>");
  widget
;;

let button (box : GPack.box) label callback =
  let widget = GButton.button ~label ~packing:(fun widget -> box#pack widget) () in
  ignore (widget#connect#clicked ~callback)
;;

let text_field (box : GPack.box) title value =
  let caption = label box title in
  let entry = GEdit.entry ~text:value ~packing:(fun widget -> box#pack widget) () in
  caption#set_mnemonic_widget (Some entry#coerce);
  fun () -> entry#text
;;

let parse_date_string title raw =
  match String.strip raw with
  | "" -> Ok None
  | value ->
    (try
       let parsed = Calendar_date.of_string value in
       if not (String.equal (Calendar_date.to_string parsed) value)
       then Or_error.errorf "%s must use YYYY-MM-DD" title
       else Ok (Some parsed)
     with
     | _ -> Or_error.errorf "%s must use YYYY-MM-DD" title)
;;

let open_date_picker ~parent ~title ~initial ~on_pick =
  let dialog =
    GWindow.dialog ~title:("Pick " ^ title) ~parent ~modal:true ~destroy_with_parent:true ()
  in
  let calendar =
    GMisc.calendar
      ~packing:(fun widget -> dialog#vbox#pack ~expand:true ~fill:true ~padding:6 widget)
      ()
  in
  Option.iter initial ~f:(fun d ->
    let month = Calendar_date.month d - 1 in
    calendar#select_month ~month ~year:(Calendar_date.year d);
    calendar#select_day (Calendar_date.day d));
  dialog#add_button "Clear" `REJECT;
  dialog#add_button "Cancel" `CANCEL;
  dialog#add_button "OK" `OK;
  ignore
    (dialog#connect#response ~callback:(fun response ->
       (match response with
        | `OK ->
          let year, month0, day = calendar#date in
          let date = Calendar_date.create_exn ~year ~month:(month0 + 1) ~day in
          on_pick (Some date)
        | `REJECT -> on_pick None
        | `CANCEL | `DELETE_EVENT -> ());
       dialog#destroy ()));
  dialog#show ()
;;

let always_show_image_prop : (Gtk.button, bool) Gobject.property =
  { Gobject.name = "always-show-image"; conv = Gobject.Data.boolean }
;;

let set_button_icon (btn : #GButton.button_skel) icon_name =
  let img = GMisc.image ~icon_name ~icon_size:`MENU () in
  btn#set_image img#coerce;
  btn#set_image_position `LEFT;
  Gobject.set always_show_image_prop (GtkButton.Button.cast btn#as_widget) true
;;

let button_with_icon (box : GPack.box) text icon_name callback =
  let widget =
    GButton.button ~label:text ~packing:(fun widget -> box#pack widget) ()
  in
  set_button_icon widget icon_name;
  ignore (widget#connect#clicked ~callback)
;;

let icon_button ?packing icon_name ~tooltip callback =
  let img = GMisc.image ~icon_name ~icon_size:`MENU () in
  let btn = GButton.button ?packing () in
  btn#set_image img#coerce;
  btn#misc#set_tooltip_text tooltip;
  ignore (btn#connect#clicked ~callback);
  btn
;;

let icon_toggle_button ?packing icon_name ~tooltip ~active =
  let img = GMisc.image ~icon_name ~icon_size:`MENU () in
  let btn = GButton.toggle_button ~active ?packing () in
  btn#set_image img#coerce;
  btn#misc#set_tooltip_text tooltip;
  btn
;;

let date_field ~parent (box : GPack.box) title value =
  let caption = label box (title ^ " (YYYY-MM-DD)") in
  let row = GPack.hbox ~spacing:4 ~packing:(fun widget -> box#pack widget) () in
  let entry =
    GEdit.entry
      ~text:(Option.value_map value ~default:"" ~f:Calendar_date.to_string)
      ~packing:(fun widget -> row#pack ~expand:true ~fill:true widget)
      ()
  in
  caption#set_mnemonic_widget (Some entry#coerce);
  ignore
    (icon_button
       ~packing:(fun widget -> row#pack widget)
       "x-office-calendar-symbolic"
       ~tooltip:("Pick " ^ String.lowercase title)
       (fun () ->
          let initial =
            match parse_date_string title entry#text with
            | Ok d -> d
            | Error _ -> None
          in
          open_date_picker ~parent ~title ~initial ~on_pick:(function
            | None -> entry#set_text ""
            | Some d -> entry#set_text (Calendar_date.to_string d))));
  fun () -> parse_date_string title entry#text
;;

let checkbox (box : GPack.box) title active =
  let widget =
    GButton.check_button ~label:title ~active ~packing:(fun widget -> box#pack widget) ()
  in
  fun () -> widget#active
;;

let enum_selector ~all ~label_of ~equal ~current ~packing () =
  let active =
    Option.value_map
      (List.findi all ~f:(fun _ item -> equal item current))
      ~default:0
      ~f:fst
  in
  let selector, _ =
    GEdit.combo_box_text ~strings:(List.map all ~f:label_of) ~active ~packing ()
  in
  selector
;;

let enum_field (box : GPack.box) title ~all ~label_of ~equal current =
  let caption = label box title in
  let selector =
    enum_selector
      ~all
      ~label_of
      ~equal
      ~current
      ~packing:(fun widget -> box#pack widget)
      ()
  in
  caption#set_mnemonic_widget (Some selector#coerce);
  fun () ->
    let idx = max 0 selector#active in
    Option.value (List.nth all idx) ~default:(List.hd_exn all)
;;

let parent_kind = function
  | Project | Resource -> Some Area
  | Task -> Some Project
  | Area -> None
;;

let parent_id = function
  | Project_record project -> project.area_id
  | Task_record task -> task.project_id
  | Resource_record resource -> resource.area_id
  | Area_record _ -> None
;;

let parent_field box kind parents assigned =
  let entries =
    (None, "Unassigned")
    :: List.map ~f:(fun record -> Some (snd (identity record)), name record) parents
  in
  let caption = label box (kind_label kind) in
  let active =
    Option.value_map
      (List.findi entries ~f:(fun _ (id, _) -> Option.equal equal_id id assigned))
      ~default:0
      ~f:fst
  in
  let selector, _ =
    GEdit.combo_box_text
      ~strings:(List.map entries ~f:snd)
      ~active
      ~packing:(fun widget -> box#pack widget)
      ()
  in
  caption#set_mnemonic_widget (Some selector#coerce);
  fun () -> Option.bind (List.nth entries (max 0 selector#active)) ~f:(fun (id, _) -> id)
;;

let attach_context_menu widget items =
  widget#event#add [ `BUTTON_PRESS ];
  ignore
    (widget#event#connect#button_press ~callback:(fun event ->
       if GdkEvent.Button.button event = 3
       then (
         let menu = GMenu.menu () in
         List.iter items ~f:(fun (title, callback) ->
           let item = GMenu.menu_item ~label:title ~packing:menu#append () in
           ignore (item#connect#activate ~callback));
         menu#popup ~button:3 ~time:(GdkEvent.Button.time event);
         true)
       else false))
;;

let confirm_delete ~parent ~kind ~record_name ~impact_text ~on_confirm =
  let dialog =
    GWindow.dialog
      ~title:(Printf.sprintf "Delete %s" (String.lowercase (kind_label kind)))
      ~parent
      ~modal:true
      ~destroy_with_parent:true
      ()
  in
  let body = GPack.vbox ~spacing:8 ~border_width:14 ~packing:dialog#vbox#add () in
  let title =
    heading
      body
      (Printf.sprintf "Delete %s \"%s\"?" (String.lowercase (kind_label kind)) record_name)
  in
  title#set_line_wrap true;
  let detail = label body impact_text in
  detail#set_line_wrap true;
  dialog#add_button "Cancel" `CANCEL;
  dialog#add_button "Delete" `OK;
  ignore
    (dialog#connect#response ~callback:(fun response ->
       dialog#destroy ();
       match response with
       | `OK -> on_confirm ()
       | `CANCEL | `REJECT | `DELETE_EVENT -> ()));
  dialog#show ()
;;

let inline_checkbox ~active ~on_save ~on_error ~on_ok =
  let cb = GButton.check_button ~active () in
  let reverting = ref false in
  ignore
    (cb#connect#toggled ~callback:(fun () ->
       if not !reverting
       then (
         let next = cb#active in
         match on_save next with
         | Ok () -> on_ok ()
         | Error err ->
           reverting := true;
           cb#set_active (not next);
           reverting := false;
           on_error err)));
  cb
;;

let inline_enum ~all ~label_of ~equal ~current ~packing ~on_save ~on_error ~on_ok =
  let sel = enum_selector ~all ~label_of ~equal ~current ~packing () in
  let prev = ref current in
  let reverting = ref false in
  ignore
    (sel#connect#changed ~callback:(fun () ->
       if not !reverting
       then (
         let next =
           Option.value (List.nth all (max 0 sel#active)) ~default:(List.hd_exn all)
         in
         match on_save next with
         | Ok () ->
           prev := next;
           on_ok ()
         | Error err ->
           reverting := true;
           let idx =
             Option.value_map
               (List.findi all ~f:(fun _ item -> equal item !prev))
               ~default:0
               ~f:fst
           in
           sel#set_active idx;
           reverting := false;
           on_error err)));
  sel
;;

let format_date_cell = function
  | None -> "-"
  | Some d -> Calendar_date.to_string d
;;

let make_table ~rows ~columns ~packing =
  GPack.table
    ~rows:(max 1 rows)
    ~columns
    ~row_spacings:4
    ~col_spacings:8
    ~border_width:4
    ~packing
    ()
;;

let table_header (table : GPack.table) headers =
  List.iteri headers ~f:(fun col text ->
    let widget = GMisc.label ~xalign:0. () in
    widget#set_use_markup true;
    widget#set_label ("<b>" ^ Glib.Markup.escape_text text ^ "</b>");
    table#attach ~left:col ~top:0 ~expand:`NONE widget#coerce)
;;

let pluralize count singular plural =
  Printf.sprintf "%d %s" count (if count = 1 then singular else plural)
;;

external shell_open : string -> int = "paragraph_shell_open"

let rec mkdir path =
  if not (Stdlib.Sys.file_exists path)
  then (
    let parent = Stdlib.Filename.dirname path in
    if not (String.equal parent path) then mkdir parent;
    try Stdlib.Sys.mkdir path 0o700 with
    | Sys_error _ when Stdlib.Sys.file_exists path -> ())
;;

let database_path () =
  let path =
    Platform_paths.resolve_database_path
      ~is_win32:Stdlib.Sys.win32
      ~is_relative:Stdlib.Filename.is_relative
      ~concat:Stdlib.Filename.concat
      ~getenv:Stdlib.Sys.getenv_opt
  in
  (match Stdlib.Sys.getenv_opt "PARAGRAPH_DB" with
   | Some override when not (String.is_empty override) -> ()
   | _ -> mkdir (Stdlib.Filename.dirname path));
  path
;;

let posix_opener =
  lazy
    (try
       let ic = Stdlib_unix.open_process_in "uname -s" in
       let line =
         Exn.protect
           ~finally:(fun () -> ignore (Stdlib_unix.close_process_in ic))
           ~f:(fun () -> Stdlib.input_line ic)
       in
       if String.equal (String.lowercase (String.strip line)) "darwin"
       then "open"
       else "xdg-open"
     with
     | _ -> "xdg-open")
;;

let reap_later pid =
  ignore
    (GMain.Timeout.add ~ms:250 ~callback:(fun () ->
       try fst (Stdlib_unix.waitpid [ Stdlib_unix.WNOHANG ] pid) = 0 with
       | Stdlib_unix.Unix_error (Stdlib_unix.ECHILD, _, _) -> false
       | _ -> true))
;;

let open_target target =
  if Stdlib.Sys.win32
  then (
    let code = shell_open target in
    if code <= 32
    then failwith (Printf.sprintf "Windows shell failed to open target (code %d)" code))
  else (
    let prog = force posix_opener in
    let devnull = Stdlib_unix.openfile "/dev/null" [ Stdlib_unix.O_RDWR ] 0 in
    let pid =
      Exn.protect
        ~finally:(fun () -> Stdlib_unix.close devnull)
        ~f:(fun () ->
          Stdlib_unix.create_process prog [| prog; target |] devnull devnull devnull)
    in
    reap_later pid)
;;

let open_data_folder dir =
  mkdir dir;
  open_target dir
;;

let open_uri uri = open_target uri

let notes_dir data_dir = Stdlib.Filename.concat data_dir "notes"

let sync_notes_folder ~data_dir records =
  let root = notes_dir data_dir in
  let subdirs = [ "areas"; "projects"; "tasks"; "resources" ] in
  List.iter subdirs ~f:(fun sub -> mkdir (Stdlib.Filename.concat root sub));
  let entries = Markdown_doc.export_entries records in
  let keep = Hash_set.create (module String) in
  List.iter entries ~f:(fun (rel, content) ->
    let full =
      Platform_paths.join_relative_path ~concat:Stdlib.Filename.concat ~base:root ~rel
    in
    Hash_set.add keep full;
    Out_channel.write_all full ~data:content);
  List.iter subdirs ~f:(fun sub ->
    let dir = Stdlib.Filename.concat root sub in
    List.iter (Array.to_list (Stdlib.Sys.readdir dir)) ~f:(fun entry ->
      let full = Stdlib.Filename.concat dir entry in
      if String.is_suffix entry ~suffix:".md" && not (Hash_set.mem keep full)
      then (
        try Stdlib.Sys.remove full with
        | _ -> ())));
  root
;;

let open_notes_folder ~data_dir records =
  let root = sync_notes_folder ~data_dir records in
  open_data_folder root
;;

let confirm_unsaved_notes ~parent ~record_label ~on_save ~on_discard =
  let dialog =
    GWindow.dialog
      ~title:"Unsaved notes"
      ~parent
      ~modal:true
      ~destroy_with_parent:true
      ()
  in
  let body = GPack.vbox ~spacing:8 ~border_width:14 ~packing:dialog#vbox#add () in
  let msg =
    label
      body
      (Printf.sprintf "You have unsaved notes for \"%s\". Save before continuing?" record_label)
  in
  msg#set_line_wrap true;
  dialog#add_button "Cancel" `CANCEL;
  dialog#add_button "Discard" `REJECT;
  dialog#add_button "Save" `OK;
  ignore
    (dialog#connect#response ~callback:(fun response ->
       dialog#destroy ();
       match response with
       | `OK -> on_save ()
       | `REJECT -> on_discard ()
       | _ -> ()));
  dialog#show ()
;;

let request_delete (state : App_state.t) ~tab key =
  match App_state.find_record state key with
  | None -> ()
  | Some record ->
    let impact = delete_impact state.snapshot.records state.snapshot.attachments key in
    confirm_delete
      ~parent:state.window
      ~kind:(fst key)
      ~record_name:(name record)
      ~impact_text:(format_delete_impact impact)
      ~on_confirm:(fun () ->
        match Store.delete state.db key with
        | Error err ->
          App_state.set_error state tab (App_state.error_text err);
          if Option.equal equal_identity state.selection (Some key)
          then App_state.select ~force:true state key;
          App_state.refresh_tab state tab
        | Ok () ->
          App_state.set_error state tab "";
          if Option.equal equal_identity state.selection (Some key)
          then (
            state.selection <- None;
            App_state.clear_notes state;
            state.clear_inspector ());
          App_state.reload_all state;
          state.sync_notes_dir ())
;;
