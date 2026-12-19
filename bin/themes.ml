open! Core

type rgb = float * float * float

type palette =
  { name : string
  ; bg : string
  ; surface : string
  ; surface_alt : string
  ; fg : string
  ; fg_muted : string
  ; border : string
  ; accent : string
  ; button_bg : string
  ; button_fg : string
  ; graph_bg : rgb
  ; node_bg : rgb
  ; node_selected_bg : rgb
  ; node_border : rgb
  ; node_selected_border : rgb
  ; node_text : rgb
  ; node_muted : rgb
  }

let hex_to_rgb hex =
  let h = String.chop_prefix_if_exists hex ~prefix:"#" in
  let byte offset =
    Float.of_int (Int.of_string ("0x" ^ String.sub h ~pos:offset ~len:2)) /. 255.
  in
  byte 0, byte 2, byte 4
;;

let make
      name
      ~bg
      ~surface
      ~surface_alt
      ~fg
      ~fg_muted
      ~border
      ~accent
      ~button_bg
      ~button_fg
      ~node_selected
  =
  { name
  ; bg
  ; surface
  ; surface_alt
  ; fg
  ; fg_muted
  ; border
  ; accent
  ; button_bg
  ; button_fg
  ; graph_bg = hex_to_rgb bg
  ; node_bg = hex_to_rgb surface
  ; node_selected_bg = hex_to_rgb node_selected
  ; node_border = hex_to_rgb border
  ; node_selected_border = hex_to_rgb accent
  ; node_text = hex_to_rgb fg
  ; node_muted = hex_to_rgb fg_muted
  }
;;

let all =
  [ make
      "Light"
      ~bg:"#f2f5f7"
      ~surface:"#ffffff"
      ~surface_alt:"#e8edf1"
      ~fg:"#1c2b3a"
      ~fg_muted:"#4a5c6c"
      ~border:"#b8c4ce"
      ~accent:"#2f6697"
      ~button_bg:"#ffffff"
      ~button_fg:"#1c2b3a"
      ~node_selected:"#d9edfa"
  ; make
      "Dark"
      ~bg:"#1b1e23"
      ~surface:"#252930"
      ~surface_alt:"#2f353f"
      ~fg:"#e6e9ef"
      ~fg_muted:"#9aa3b2"
      ~border:"#3f4754"
      ~accent:"#5aa2f8"
      ~button_bg:"#2d323b"
      ~button_fg:"#e6e9ef"
      ~node_selected:"#2b4360"
  ; make
      "Classic"
      ~bg:"#191b24"
      ~surface:"#222638"
      ~surface_alt:"#2d324a"
      ~fg:"#e6e6f2"
      ~fg_muted:"#9ca0ba"
      ~border:"#474c6b"
      ~accent:"#6e76c8"
      ~button_bg:"#2c3148"
      ~button_fg:"#e6e6f2"
      ~node_selected:"#39406e"
  ; make
      "Spectrum"
      ~bg:"#f8f8f8"
      ~surface:"#fdfdfd"
      ~surface_alt:"#f4f4f4"
      ~fg:"#323232"
      ~fg_muted:"#767676"
      ~border:"#d3d3d3"
      ~accent:"#2680eb"
      ~button_bg:"#fdfdfd"
      ~button_fg:"#323232"
      ~node_selected:"#e5f0ff"
  ; make
      "Forest Green"
      ~bg:"#0f170f"
      ~surface:"#1f2e1f"
      ~surface_alt:"#172417"
      ~fg:"#d9e6d9"
      ~fg_muted:"#808c80"
      ~border:"#2e472e"
      ~accent:"#73bf73"
      ~button_bg:"#2e592e"
      ~button_fg:"#d9e6d9"
      ~node_selected:"#2a4d2a"
  ; make
      "Amethyst"
      ~bg:"#17121f"
      ~surface:"#261f38"
      ~surface_alt:"#1d172b"
      ~fg:"#ebe6f2"
      ~fg_muted:"#8c8099"
      ~border:"#403359"
      ~accent:"#a673f2"
      ~button_bg:"#403366"
      ~button_fg:"#ebe6f2"
      ~node_selected:"#3e2c61"
  ; make
      "Sapphire"
      ~bg:"#12171f"
      ~surface:"#1f2e42"
      ~surface_alt:"#17212e"
      ~fg:"#e6edf7"
      ~fg_muted:"#6680a6"
      ~border:"#264059"
      ~accent:"#66b3ff"
      ~button_bg:"#2e598c"
      ~button_fg:"#e6edf7"
      ~node_selected:"#234061"
  ; make
      "Amber Yellow"
      ~bg:"#12120f"
      ~surface:"#26241a"
      ~surface_alt:"#1c1a14"
      ~fg:"#fff2cc"
      ~fg_muted:"#80734d"
      ~border:"#4d401a"
      ~accent:"#f2cc1a"
      ~button_bg:"#4d400d"
      ~button_fg:"#fff2cc"
      ~node_selected:"#40350d"
  ; make
      "Crimson Vesuvius"
      ~bg:"#141212"
      ~surface:"#261a1a"
      ~surface_alt:"#1c1414"
      ~fg:"#ffe6e6"
      ~fg_muted:"#806666"
      ~border:"#402626"
      ~accent:"#d92626"
      ~button_bg:"#4d1f1f"
      ~button_fg:"#ffe6e6"
      ~node_selected:"#471e1e"
  ; make
      "Rose Quartz"
      ~bg:"#1f1a1f"
      ~surface:"#332633"
      ~surface_alt:"#261f26"
      ~fg:"#f2e6f2"
      ~fg_muted:"#8c738c"
      ~border:"#594059"
      ~accent:"#f299bf"
      ~button_bg:"#734059"
      ~button_fg:"#f2e6f2"
      ~node_selected:"#593046"
  ; make
      "Dracula"
      ~bg:"#282a36"
      ~surface:"#343746"
      ~surface_alt:"#44475a"
      ~fg:"#f8f8f2"
      ~fg_muted:"#8f98c7"
      ~border:"#6272a4"
      ~accent:"#bd93f9"
      ~button_bg:"#44475a"
      ~button_fg:"#f8f8f2"
      ~node_selected:"#44475a"
  ; make
      "Catppuccin Mocha"
      ~bg:"#1e1e2e"
      ~surface:"#313244"
      ~surface_alt:"#181825"
      ~fg:"#cdd6f4"
      ~fg_muted:"#8994b5"
      ~border:"#45475a"
      ~accent:"#b4befe"
      ~button_bg:"#313244"
      ~button_fg:"#cdd6f4"
      ~node_selected:"#3d4166"
  ; make
      "Gruvbox Hard"
      ~bg:"#1d2021"
      ~surface:"#3c3836"
      ~surface_alt:"#282828"
      ~fg:"#ebdbb2"
      ~fg_muted:"#a89984"
      ~border:"#504945"
      ~accent:"#fabd2f"
      ~button_bg:"#504945"
      ~button_fg:"#ebdbb2"
      ~node_selected:"#5a4d2c"
  ]
;;

let default = List.hd_exn all

let css p =
  Printf.sprintf
    {|
window, dialog, scrolledwindow, viewport, notebook > stack {
  background-color: %s;
  color: %s;
}
menubar, menu {
  background-color: %s;
  color: %s;
  border-color: %s;
}
menuitem {
  color: %s;
}
menuitem:hover {
  background-color: %s;
  color: %s;
}
notebook > header {
  background-color: %s;
  border-color: %s;
}
notebook > header tab {
  color: %s;
  padding: 4px 10px;
}
notebook > header tab:checked {
  color: %s;
  border-color: %s;
}
label {
  color: %s;
}
button {
  background-image: none;
  background-color: %s;
  color: %s;
  border: 1px solid %s;
  border-radius: 3px;
}
button:hover {
  border-color: %s;
}
button.link, button.link label {
  color: %s;
  background-color: transparent;
  border: none;
}
entry, textview, combobox button {
  background-image: none;
  background-color: %s;
  color: %s;
  border: 1px solid %s;
}
progressbar trough {
  background-color: %s;
  border: 1px solid %s;
}
progressbar progress {
  background-color: %s;
}
progressbar text {
  color: %s;
}
paned > separator, separator {
  background-color: %s;
}
checkbutton check {
  background-color: %s;
  border: 1px solid %s;
}
checkbutton check:checked {
  background-color: %s;
  border-color: %s;
}
|}
    p.bg
    p.fg
    p.surface_alt
    p.fg
    p.border
    p.fg
    p.accent
    p.surface
    p.surface_alt
    p.border
    p.fg_muted
    p.fg
    p.accent
    p.fg
    p.button_bg
    p.button_fg
    p.border
    p.accent
    p.accent
    p.surface
    p.fg
    p.border
    p.surface_alt
    p.border
    p.accent
    p.fg
    p.border
    p.surface
    p.border
    p.accent
    p.accent
;;

let provider_ref : GObj.css_provider option ref = ref None

let apply palette =
  let screen = Gdk.Screen.default () in
  Option.iter !provider_ref ~f:(fun old ->
    GtkData.StyleContext.remove_provider_for_screen screen old#as_css_provider);
  let provider = GObj.css_provider () in
  provider#load_from_data (css palette);
  GtkData.StyleContext.add_provider_for_screen
    screen
    provider#as_css_provider
    GtkData.StyleContext.ProviderPriority.application;
  provider_ref := Some provider
;;
