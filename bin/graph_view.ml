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
let minimap_w = 160.
let minimap_h = 84.

let kind_color = function
  | Area -> 0.26, 0.52, 0.96
  | Project -> 0.30, 0.69, 0.31
  | Task -> 1.00, 0.65, 0.15
  | Resource -> 0.00, 0.74, 0.83
;;

let set_rgb context (r, g, b) = Cairo.set_source_rgb context r g b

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

let draw_link context (palette : Themes.palette) source target link_kind =
  let forward = Float.(source.x <= target.x) in
  let x1 = if forward then source.x +. width else source.x in
  let y1 = source.y +. (height /. 2.) in
  let x2 = if forward then target.x else target.x +. width in
  let y2 = target.y +. if equal_kind (fst source.key) Area then 16. else 32. in
  let middle = (x1 +. x2) /. 2. in
  set_rgb
    context
    (if equal_kind (fst source.key) Area
     then palette.Themes.area_link
     else palette.Themes.project_link);
  Cairo.set_line_width context 2.;
  (match link_kind with
   | Ownership -> Cairo.set_dash context [||]
   | Attachment -> Cairo.set_dash context [| 6.; 4. |]);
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
      let lane = target.y -. 10. in
      Cairo.curve_to context 195. y1 189. lane 207. lane;
      Cairo.line_to context 384. lane;
      Cairo.curve_to context 402. lane 393. y2 x2 y2
    | _ -> Cairo.curve_to context middle y1 middle y2 x2 y2);
  Cairo.stroke context;
  Cairo.set_dash context [||]
;;

let draw_node context (palette : Themes.palette) selected node =
  let is_selected = Option.equal equal_identity selected (Some node.key) in
  Cairo.rectangle context node.x node.y ~w:width ~h:height;
  set_rgb
    context
    (if is_selected then palette.Themes.node_selected_bg else palette.Themes.node_bg);
  Cairo.fill_preserve context;
  set_rgb
    context
    (if is_selected
     then palette.Themes.node_selected_border
     else palette.Themes.node_border);
  Cairo.set_line_width context (if is_selected then 2. else 1.);
  Cairo.stroke context;
  set_rgb context (kind_color (fst node.key));
  Cairo.rectangle context node.x node.y ~w:width ~h:5.;
  Cairo.fill context;
  set_rgb context palette.Themes.node_muted;
  text
    context
    "Sans 8"
    (kind_label (fst node.key))
    ~x:(node.x +. 10.)
    ~y:(node.y +. 8.)
    ~width:135;
  set_rgb context palette.Themes.node_text;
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

let create ~packing ~selected ~select ~theme =
  let panel = GPack.vbox ~packing () in
  let controls =
    GPack.hbox ~spacing:10 ~border_width:6 ~packing:(fun widget -> panel#pack widget) ()
  in
  let reset =
    let btn =
      GButton.button ~label:"Reset layout" ~packing:(fun widget -> controls#pack widget) ()
    in
    let img = GMisc.image ~icon_name:"view-refresh-symbolic" ~icon_size:`MENU () in
    btn#set_image img#coerce;
    btn#set_image_position `LEFT;
    Gobject.set
      { Gobject.name = "always-show-image"; conv = Gobject.Data.boolean }
      (GtkButton.Button.cast btn#as_widget)
      true;
    btn
  in
  List.iter [ Area; Project; Task; Resource ] ~f:(fun kind ->
    let swatch = GMisc.drawing_area ~packing:(fun w -> controls#pack w) () in
    swatch#misc#set_size_request ~width:12 ~height:12 ();
    ignore
      (swatch#misc#connect#draw ~callback:(fun ctx ->
         set_rgb ctx (kind_color kind);
         Cairo.rectangle ctx 0. 2. ~w:10. ~h:10.;
         Cairo.fill ctx;
         true));
    ignore (GMisc.label ~text:(kind_label kind) ~packing:(fun w -> controls#pack w) ()));
  ignore
    (GMisc.label
       ~text:"(dashed = attached resource)"
       ~packing:(fun w -> controls#pack w)
       ());
  let scroller =
    GBin.scrolled_window
      ~hpolicy:`AUTOMATIC
      ~vpolicy:`AUTOMATIC
      ~packing:(fun widget -> panel#pack ~expand:true ~fill:true widget)
      ()
  in
  let area = GMisc.drawing_area ~packing:scroller#add_with_viewport () in
  let footer =
    GPack.hbox ~spacing:8 ~border_width:6 ~packing:(fun widget -> panel#pack widget) ()
  in
  ignore
    (GMisc.label
       ~text:"Minimap (click or drag to pan)"
       ~xalign:0.
       ~packing:(fun w -> footer#pack ~expand:true ~fill:true w)
       ());
  let minimap = GMisc.drawing_area ~packing:(fun w -> footer#pack w) () in
  minimap#misc#set_size_request
    ~width:(Int.of_float minimap_w)
    ~height:(Int.of_float minimap_h)
    ();
  let nodes = ref [] in
  let edges = ref [] in
  let positions = Hashtbl.create (module Identity) in
  let drag = ref None in
  let minimap_dragging = ref false in
  let canvas_bounds () =
    List.fold !nodes ~init:(592., 160.) ~f:(fun (right, bottom) node ->
      Float.max right (node.x +. width +. 24.), Float.max bottom (node.y +. height +. 24.))
  in
  let minimap_transform () =
    let cw, ch = canvas_bounds () in
    let ratio = Float.min ((minimap_w -. 8.) /. cw) ((minimap_h -. 8.) /. ch) in
    cw, ch, ratio, (minimap_w -. (cw *. ratio)) /. 2., (minimap_h -. (ch *. ratio)) /. 2.
  in
  let pan_to_minimap mx my =
    let cw, ch, ratio, ox, oy = minimap_transform () in
    if Float.(ratio > 0.)
    then (
      let cx = (mx -. ox) /. ratio in
      let cy = (my -. oy) /. ratio in
      let hadj = scroller#hadjustment in
      let vadj = scroller#vadjustment in
      let hmax = Float.max 0. (Float.max cw hadj#upper -. hadj#page_size) in
      let vmax = Float.max 0. (Float.max ch vadj#upper -. vadj#page_size) in
      hadj#set_value (Float.clamp_exn ~min:0. ~max:hmax (cx -. (hadj#page_size /. 2.)));
      vadj#set_value (Float.clamp_exn ~min:0. ~max:vmax (cy -. (vadj#page_size /. 2.)));
      minimap#misc#queue_draw ())
  in
  let redraw_all () =
    area#misc#queue_draw ();
    minimap#misc#queue_draw ()
  in
  let resize () =
    let w, h = canvas_bounds () in
    area#misc#set_size_request ~width:(Int.of_float w) ~height:(Int.of_float h) ();
    minimap#misc#queue_draw ()
  in
  ignore
    (area#misc#connect#draw ~callback:(fun context ->
       let palette : Themes.palette = theme () in
       set_rgb context palette.Themes.graph_bg;
       Cairo.paint context;
       List.iter !edges ~f:(fun (source, target, link_kind) ->
         draw_link context palette source target link_kind);
       List.iter !nodes ~f:(draw_node context palette (selected ()));
       if List.is_empty !nodes
       then (
         set_rgb context palette.Themes.node_muted;
         text
           context
           "Sans 11"
           "Create a record to see it here."
           ~x:24.
           ~y:22.
           ~width:400);
       true));
  ignore
    (minimap#misc#connect#draw ~callback:(fun context ->
       let palette : Themes.palette = theme () in
       let _, _, ratio, ox, oy = minimap_transform () in
       set_rgb context palette.Themes.node_bg;
       Cairo.paint context;
       set_rgb context palette.Themes.node_border;
       Cairo.set_line_width context 1.;
       Cairo.rectangle context 0.5 0.5 ~w:(minimap_w -. 1.) ~h:(minimap_h -. 1.);
       Cairo.stroke context;
       List.iter !edges ~f:(fun (s, t, _) ->
         set_rgb context palette.Themes.node_muted;
         Cairo.set_line_width context 0.8;
         Cairo.move_to
           context
           (ox +. ((s.x +. (width /. 2.)) *. ratio))
           (oy +. ((s.y +. (height /. 2.)) *. ratio));
         Cairo.line_to
           context
           (ox +. ((t.x +. (width /. 2.)) *. ratio))
           (oy +. ((t.y +. (height /. 2.)) *. ratio));
         Cairo.stroke context);
       List.iter !nodes ~f:(fun node ->
         set_rgb context (kind_color (fst node.key));
         Cairo.rectangle
           context
           (ox +. (node.x *. ratio))
           (oy +. (node.y *. ratio))
           ~w:(Float.max 4. (width *. ratio))
           ~h:(Float.max 3. (height *. ratio));
         Cairo.fill context);
       let hadj = scroller#hadjustment in
       let vadj = scroller#vadjustment in
       set_rgb context palette.Themes.node_selected_border;
       Cairo.set_line_width context 1.2;
       Cairo.rectangle
         context
         (ox +. (hadj#value *. ratio))
         (oy +. (vadj#value *. ratio))
         ~w:(Float.min minimap_w (hadj#page_size *. ratio))
         ~h:(Float.min minimap_h (vadj#page_size *. ratio));
       Cairo.stroke context;
       true));
  ignore
    (scroller#hadjustment#connect#value_changed ~callback:(fun () ->
       minimap#misc#queue_draw ()));
  ignore
    (scroller#vadjustment#connect#value_changed ~callback:(fun () ->
       minimap#misc#queue_draw ()));
  minimap#event#add [ `BUTTON_PRESS; `BUTTON_RELEASE; `POINTER_MOTION ];
  ignore
    (minimap#event#connect#button_press ~callback:(fun event ->
       if GdkEvent.Button.button event = 1
       then (
         minimap_dragging := true;
         pan_to_minimap (GdkEvent.Button.x event) (GdkEvent.Button.y event);
         true)
       else false));
  ignore
    (minimap#event#connect#motion_notify ~callback:(fun event ->
       if !minimap_dragging
       then (
         pan_to_minimap (GdkEvent.Motion.x event) (GdkEvent.Motion.y event);
         true)
       else false));
  ignore
    (minimap#event#connect#button_release ~callback:(fun event ->
       if GdkEvent.Button.button event = 1
       then (
         minimap_dragging := false;
         true)
       else false));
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
      redraw_all ())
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
  let current_graph = ref { nodes = []; links = []; edges = [] } in
  let update graph =
    current_graph := graph;
    drag := None;
    let positioned = layout graph in
    List.iter positioned ~f:(fun node ->
      Option.iter (Hashtbl.find positions node.key) ~f:(fun (x, y) ->
        node.x <- x;
        node.y <- y;
        node.manually_placed <- true));
    let index = Hashtbl.create (module Identity) ~size:(List.length positioned) in
    List.iter positioned ~f:(fun node -> Hashtbl.set index ~key:node.key ~data:node);
    let automatic, manual =
      List.partition_tf positioned ~f:(fun node -> not node.manually_placed)
    in
    nodes := automatic @ manual;
    edges
    := List.filter_map graph.edges ~f:(fun edge ->
         match Hashtbl.find index edge.source, Hashtbl.find index edge.target with
         | Some source, Some target -> Some (source, target, edge.kind)
         | _ -> None);
    resize ();
    redraw_all ()
  in
  ignore
    (reset#connect#clicked ~callback:(fun () ->
       Hashtbl.clear positions;
       update !current_graph;
       scroller#hadjustment#set_value 0.;
       scroller#vadjustment#set_value 0.));
  update, redraw_all
;;
