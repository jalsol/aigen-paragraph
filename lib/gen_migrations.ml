let read_file path =
  let ic = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))
;;

let parse_version filename =
  match String.index_opt filename '_' with
  | None -> failwith ("Migration filename must start with NNN_: " ^ filename)
  | Some idx ->
    let prefix = String.sub filename 0 idx in
    (try int_of_string prefix with
     | Failure _ -> failwith ("Invalid migration version prefix: " ^ filename))
;;

let () =
  let dir = Sys.argv.(1) in
  let entries =
    Sys.readdir dir
    |> Array.to_list
    |> List.filter (fun name -> Filename.check_suffix name ".sql")
    |> List.map (fun name -> parse_version name, name, read_file (Filename.concat dir name))
    |> List.sort (fun (a, _, _) (b, _, _) -> compare a b)
  in
  List.iteri
    (fun i (version, name, _) ->
      let expected = i + 1 in
      if version <> expected
      then
        failwith
          (Printf.sprintf
             "Expected migration version %d for %s, got %d"
             expected
             name
             version))
    entries;
  print_endline "type migration = { version : int; name : string; sql : string }";
  print_endline "let all = [";
  List.iter
    (fun (version, name, sql) ->
      Printf.printf "  { version = %d; name = %S; sql = %S };\n" version name sql)
    entries;
  print_endline "]";
  Printf.printf "let latest_version = %d\n" (List.length entries)
;;
