open! Base

type t =
  { year : int
  ; month : int
  ; day : int
  }
[@@deriving compare, equal]

let year t = t.year
let month t = t.month
let day t = t.day

let is_leap_year y =
  (y % 4 = 0 && y % 100 <> 0) || y % 400 = 0
;;

let days_in_month ~year ~month =
  match month with
  | 1 | 3 | 5 | 7 | 8 | 10 | 12 -> 31
  | 4 | 6 | 9 | 11 -> 30
  | 2 -> if is_leap_year year then 29 else 28
  | _ -> invalid_arg (Printf.sprintf "Calendar_date: invalid month %d" month)
;;

let create_exn ~year ~month ~day =
  if year < 1 || year > 9999
  then invalid_arg (Printf.sprintf "Calendar_date: invalid year %d" year);
  if month < 1 || month > 12
  then invalid_arg (Printf.sprintf "Calendar_date: invalid month %d" month);
  let max_day = days_in_month ~year ~month in
  if day < 1 || day > max_day
  then invalid_arg (Printf.sprintf "Calendar_date: invalid day %d" day);
  { year; month; day }
;;

let to_string { year; month; day } =
  Printf.sprintf "%04d-%02d-%02d" year month day
;;

let parse_digits s ~pos ~len =
  let acc = ref 0 in
  for i = pos to pos + len - 1 do
    let c = s.[i] in
    if not (Char.is_digit c)
    then invalid_arg (Printf.sprintf "Calendar_date: invalid date %S" s);
    acc := (!acc * 10) + (Char.to_int c - Char.to_int '0')
  done;
  !acc
;;

let of_string s =
  if
    String.length s <> 10
    || not (Char.equal s.[4] '-')
    || not (Char.equal s.[7] '-')
  then invalid_arg (Printf.sprintf "Calendar_date: invalid date %S" s);
  let year = parse_digits s ~pos:0 ~len:4 in
  let month = parse_digits s ~pos:5 ~len:2 in
  let day = parse_digits s ~pos:8 ~len:2 in
  create_exn ~year ~month ~day
;;

let sexp_of_t t = Sexp.Atom (to_string t)

let t_of_sexp = function
  | Sexp.Atom s -> of_string s
  | _ -> failwith "Calendar_date.t_of_sexp: expected atom"
;;
