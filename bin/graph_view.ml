open! Core
open Paragraph_workspace.Workspace

type node =
  { key : identity
  ; title : string
  ; mutable x : float
  ; mutable y : float
  ; mutable manually_placed : bool
  }

let width = 155.
let height = 48.
let pitch = 76.

let kind_name = function
  | Area -> "Area"
  | Project -> "Project"
  | Task -> "Task"
  | Resource -> "Resource"
;;

let layout graph =
  let column kind x offset =
    List.filter graph.nodes ~f:(fun ((candidate, _), _) -> equal_kind candidate kind)
    |> List.sort ~compare:(fun (first_key, first_title) (second_key, second_title) ->
      match String.compare first_title second_title with
      | 0 -> compare_identity first_key second_key
      | order -> order)
    |> List.mapi ~f:(fun index (key, title) ->
      { key
      ; title
      ; x
      ; y = 22. +. (pitch *. Float.of_int (offset + index))
      ; manually_placed = false
      })
  in
  let tasks = column Task 412. 0 in
  column Area 24. 0
  @ column Project 218. 0
  @ tasks
  @ column Resource 412. (List.length tasks)
;;

let text context font value ~x ~y ~width =
  let layout = Cairo_pango.create_layout context in
  Pango.Layout.set_font_description layout (Pango.Font.from_string font);
  Pango.Layout.set_width layout (width * Pango.scale);
  Pango.Layout.set_ellipsize layout `END;
  Pango.Layout.set_text layout value;
  Cairo.move_to context x y;
  Cairo_pango.show_layout context layout
;;

let draw_link context source target =
  let forward = Float.(source.x <= target.x) in
  let x1 = if forward then source.x +. width else source.x in
  let y1 = source.y +. (height /. 2.) in
  let x2 = if forward then target.x else target.x +. width in
  let y2 = target.y +. if equal_kind (fst source.key) Area then 16. else 32. in
  let middle = (x1 +. x2) /. 2. in
  if equal_kind (fst source.key) Area
  then Cairo.set_source_rgb context 0.16 0.48 0.43
  else Cairo.set_source_rgb context 0.31 0.35 0.64;
  Cairo.set_line_width context 2.;
  if Float.(abs (source.x -. target.x) < width)
  then (
    let down = Float.(source.y <= target.y) in
    let x1 = source.x +. (width /. 2.)
    and x2 = target.x +. (width /. 2.) in
    let y1 = if down then source.y +. height else source.y in
    let y2 = if down then target.y else target.y +. height in
    let middle = (y1 +. y2) /. 2. in
    Cairo.move_to context x1 y1;
    Cairo.curve_to context x1 middle x2 middle x2 y2)
  else (
    Cairo.move_to context x1 y1;
    match fst source.key, fst target.key with
    | Area, Resource when not (source.manually_placed || target.manually_placed) ->
      (* Cross the project column in the gap above the resource's row. *)
      let lane = target.y -. 10. in
      Cairo.curve_to context 195. y1 189. lane 207. lane;
      Cairo.line_to context 384. lane;
      Cairo.curve_to context 402. lane 393. y2 x2 y2
    | _ -> Cairo.curve_to context middle y1 middle y2 x2 y2);
  Cairo.stroke context
;;

let draw_node context selected node =
  Cairo.rectangle context node.x node.y ~w:width ~h:height;
  if Option.equal equal_identity selected (Some node.key)
  then Cairo.set_source_rgb context 0.85 0.93 0.98
  else Cairo.set_source_rgb context 1. 1. 1.;
  Cairo.fill_preserve context;
  if Option.equal equal_identity selected (Some node.key)
  then Cairo.set_source_rgb context 0.19 0.40 0.59
  else Cairo.set_source_rgb context 0.65 0.71 0.75;
  Cairo.set_line_width context 1.;
  Cairo.stroke context;
  Cairo.set_source_rgb context 0.27 0.34 0.40;
  text
    context
    "Sans 9"
    (kind_name (fst node.key))
    ~x:(node.x +. 10.)
    ~y:(node.y +. 5.)
    ~width:135;
  Cairo.set_source_rgb context 0.11 0.17 0.23;
  text
    context
    "Sans Medium 11"
    node.title
    ~x:(node.x +. 10.)
    ~y:(node.y +. 22.)
    ~width:135
;;

type drag =
  { node : node
  ; root_x : float
  ; root_y : float
  ; start_x : float
  ; start_y : float
  ; mutable moved : bool
  }

let create ~packing ~selected ~select =
  let panel = GPack.vbox ~packing () in
  let controls =
    GPack.hbox ~border_width:6 ~packing:(fun widget -> panel#pack widget) ()
  in
  let reset =
    GButton.button ~label:"Reset layout" ~packing:(fun widget -> controls#pack widget) ()
  in
  let scroller =
    GBin.scrolled_window
      ~hpolicy:`AUTOMATIC
      ~vpolicy:`AUTOMATIC
      ~packing:(fun widget -> panel#pack ~expand:true ~fill:true widget)
      ()
  in
  let area = GMisc.drawing_area ~packing:scroller#add_with_viewport () in
  let nodes = ref [] in
  let edges = ref [] in
  let positions = Hashtbl.Poly.create () in
  let drag = ref None in
  let resize () =
    let width, height =
      List.fold !nodes ~init:(592., 120.) ~f:(fun (right, bottom) node ->
        ( Float.max right (node.x +. width +. 24.)
        , Float.max bottom (node.y +. height +. 24.) ))
    in
    area#misc#set_size_request
      ~width:(Int.of_float width)
      ~height:(Int.of_float height)
      ()
  in
  ignore
    (area#misc#connect#draw ~callback:(fun context ->
       Cairo.set_source_rgb context 0.95 0.96 0.97;
       Cairo.paint context;
       List.iter !edges ~f:(fun (source, target) -> draw_link context source target);
       List.iter !nodes ~f:(draw_node context (selected ()));
       if List.is_empty !nodes
       then (
         Cairo.set_source_rgb context 0.27 0.34 0.40;
         text context "Sans 11" "Create a record to see it here." ~x:24. ~y:22. ~width:400);
       true));
  area#event#add [ `BUTTON_PRESS; `BUTTON_RELEASE; `POINTER_MOTION ];
  ignore
    (area#event#connect#button_press ~callback:(fun event ->
       let x = GdkEvent.Button.x event
       and y = GdkEvent.Button.y event in
       if GdkEvent.Button.button event <> 1
       then false
       else (
         match
           List.find (List.rev !nodes) ~f:(fun node ->
             Float.(
               x >= node.x && x <= node.x +. width && y >= node.y && y <= node.y +. height))
         with
         | None -> false
         | Some node ->
           drag
           := Some
                { node
                ; root_x = GdkEvent.Button.x_root event
                ; root_y = GdkEvent.Button.y_root event
                ; start_x = node.x
                ; start_y = node.y
                ; moved = false
                };
           true)));
  let move gesture root_x root_y =
    let dx = root_x -. gesture.root_x in
    let dy = root_y -. gesture.root_y in
    if gesture.moved || Float.(max (abs dx) (abs dy) >= 4.)
    then (
      let node = gesture.node in
      if not gesture.moved
      then (
        nodes
        := List.filter !nodes ~f:(fun other -> not (equal_identity other.key node.key))
           @ [ node ];
        gesture.moved <- true);
      node.x <- Float.max 0. (gesture.start_x +. dx);
      node.y <- Float.max 0. (gesture.start_y +. dy);
      node.manually_placed <- true;
      Hashtbl.set positions ~key:node.key ~data:(node.x, node.y);
      area#misc#queue_draw ())
  in
  ignore
    (area#event#connect#motion_notify ~callback:(fun event ->
       match !drag with
       | None -> false
       | Some gesture ->
         move gesture (GdkEvent.Motion.x_root event) (GdkEvent.Motion.y_root event);
         true));
  ignore
    (area#event#connect#button_release ~callback:(fun event ->
       match !drag with
       | Some gesture when GdkEvent.Button.button event = 1 ->
         drag := None;
         move gesture (GdkEvent.Button.x_root event) (GdkEvent.Button.y_root event);
         if gesture.moved then resize () else select gesture.node.key;
         true
       | _ -> false));
  let current_graph = ref { nodes = []; links = [] } in
  let update graph =
    current_graph := graph;
    drag := None;
    let positioned = layout graph in
    List.iter positioned ~f:(fun node ->
      Option.iter (Hashtbl.find positions node.key) ~f:(fun (x, y) ->
        node.x <- x;
        node.y <- y;
        node.manually_placed <- true));
    let index = Hashtbl.Poly.create ~size:(List.length positioned) () in
    List.iter positioned ~f:(fun node -> Hashtbl.set index ~key:node.key ~data:node);
    let automatic, manual =
      List.partition_tf positioned ~f:(fun node -> not node.manually_placed)
    in
    nodes := automatic @ manual;
    edges
    := List.filter_map graph.links ~f:(fun (source, target) ->
         match Hashtbl.find index source, Hashtbl.find index target with
         | Some source, Some target -> Some (source, target)
         | _ -> None);
    resize ();
    area#misc#queue_draw ()
  in
  ignore
    (reset#connect#clicked ~callback:(fun () ->
       Hashtbl.clear positions;
       update !current_graph;
       scroller#hadjustment#set_value 0.;
       scroller#vadjustment#set_value 0.));
  update, area#misc#queue_draw
;;
