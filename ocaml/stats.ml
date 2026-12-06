(* stats.ml - mean, median and mode (plus a few extras) of a list of integers.
   Functional version for MSCS-632 Assignment 7.

   Build:  ocamlopt -o ocaml/stats ocaml/stats.ml
   Usage:  ocaml/stats [--freq] [FILE]

   All data lives in immutable lists, records and variants. The statistics are
   pure functions built from List.fold_left, List.map and List.filter, and
   errors are values of type result rather than exceptions. There are no refs,
   arrays, hash tables or loops; only the last section performs I/O. *)

let bar_width = 30
let int32_min = -2147483648
let int32_max = 2147483647
let usage = "usage: stats [--freq] [FILE]\n"

let help =
  usage
  ^ "\n\
     Reads integers from FILE (or standard input when FILE is omitted or '-')\n\
     and prints their count, sum, min, max, range, mean, median, mode, and\n\
     population standard deviation. Values may be separated by spaces, tabs,\n\
     commas, or newlines; '#' starts a comment that runs to the end of the line.\n\
     Each value must be a whole number from -2147483648 to 2147483647.\n\
     \n\
     options:\n\
    \  --freq      also print a frequency table with a bar for each value\n\
    \  -h, --help  show this help and exit\n\
     \n\
     exit status: 0 success, 1 invalid or empty input, 2 file cannot be read,\n\
     64 invalid command line\n"

(* ------------------------------------------------- parsing text into ints *)

type input_error =
  | Not_an_integer of int * string (* line number, token *)
  | Out_of_range of int * string
  | No_values

let is_digit c = c >= '0' && c <= '9'

(* A valid token is an optional sign followed by one or more decimal digits,
   and its value must fit in 32 bits. *)
let parse_int lineno tok =
  let digits =
    if tok.[0] = '+' || tok.[0] = '-' then String.sub tok 1 (String.length tok - 1)
    else tok
  in
  if digits = "" || not (String.for_all is_digit digits) then
    Error (Not_an_integer (lineno, tok))
  else
    match int_of_string_opt tok with
    | Some v when v >= int32_min && v <= int32_max -> Ok v
    | _ -> Error (Out_of_range (lineno, tok))

(* Splits a line into tokens: '#' starts a comment, and spaces, tabs,
   carriage returns and commas separate values. *)
let tokens line =
  let code =
    match String.index_opt line '#' with
    | Some i -> String.sub line 0 i
    | None -> line
  in
  code
  |> String.map (fun c -> if c = '\t' || c = '\r' || c = ',' then ' ' else c)
  |> String.split_on_char ' '
  |> List.filter (fun t -> t <> "")

(* Parses all lines into a list of values. The fold carries a result: once it
   holds an Error, Result.bind passes that first error through unchanged. *)
let parse_lines lines =
  let add_token lineno acc tok =
    Result.bind acc (fun vs -> Result.map (fun v -> v :: vs) (parse_int lineno tok))
  in
  let add_line acc (lineno, line) = List.fold_left (add_token lineno) acc (tokens line) in
  lines
  |> List.mapi (fun i line -> (i + 1, line))
  |> List.fold_left add_line (Ok [])
  |> Result.map List.rev
  |> Fun.flip Result.bind (fun vs -> if vs = [] then Error No_values else Ok vs)

(* -------------------------------------------- statistics as pure functions *)

let sum values = List.fold_left ( + ) 0 values
let count values = List.length values
let minimum values = List.fold_left min (List.hd values) values
let maximum values = List.fold_left max (List.hd values) values
let mean values = float_of_int (sum values) /. float_of_int (count values)

let median sorted =
  let n = count sorted in
  let nth i = float_of_int (List.nth sorted i) in
  if n mod 2 = 1 then nth (n / 2) else (nth ((n / 2) - 1) +. nth (n / 2)) /. 2.0

(* Run-length encoding of a sorted list: each distinct value with its count.
   [1; 1; 2; 5; 5; 5] -> [(1, 2); (2, 1); (5, 3)] *)
let frequencies sorted =
  sorted
  |> List.fold_left
       (fun acc v ->
         match acc with
         | (u, c) :: rest when u = v -> (u, c + 1) :: rest
         | _ -> (v, 1) :: acc)
       []
  |> List.rev

(* The mode(s): every value whose count equals the highest count, ascending,
   paired with that count. *)
let mode freqs =
  let top = List.fold_left (fun m (_, c) -> max m c) 0 freqs in
  (freqs |> List.filter (fun (_, c) -> c = top) |> List.map fst, top)

(* Population standard deviation, summing in input order. *)
let std_dev values =
  let mu = mean values in
  let squares =
    List.fold_left (fun acc v -> let d = float_of_int v -. mu in acc +. (d *. d)) 0.0 values
  in
  sqrt (squares /. float_of_int (count values))

type summary = {
  n : int;
  total : int;
  lo : int;
  hi : int;
  avg : float;
  mid : float;
  modes : int list;
  top_count : int;
  sd : float;
  freqs : (int * int) list;
}

let summarize values =
  let sorted = List.sort compare values in
  let freqs = frequencies sorted in
  let modes, top_count = mode freqs in
  {
    n = count values;
    total = sum values;
    lo = minimum values;
    hi = maximum values;
    avg = mean values;
    mid = median sorted;
    modes;
    top_count;
    sd = std_dev values;
    freqs;
  }

(* ------------------------------------------------- formatting as strings *)

let plural k = if k = 1 then "" else "s"

let mode_text s =
  if s.top_count = 1 && s.n > 1 then "none (every value appears once)"
  else
    let listed = String.concat ", " (List.map string_of_int s.modes) in
    let each = match s.modes with [ _ ] -> "appears" | _ -> "each appears" in
    Printf.sprintf "%s (%s %d time%s)" listed each s.top_count (plural s.top_count)

let report name s =
  String.concat ""
    [
      Printf.sprintf "Input:     %s\n" name;
      Printf.sprintf "Count:     %d\n" s.n;
      Printf.sprintf "Sum:       %d\n" s.total;
      Printf.sprintf "Min:       %d\n" s.lo;
      Printf.sprintf "Max:       %d\n" s.hi;
      Printf.sprintf "Range:     %d\n" (s.hi - s.lo);
      Printf.sprintf "Mean:      %.2f\n" s.avg;
      Printf.sprintf "Median:    %.2f\n" s.mid;
      Printf.sprintf "Mode:      %s\n" (mode_text s);
      Printf.sprintf "Std dev:   %.2f (population)\n" s.sd;
    ]

let frequency_table s =
  let bar c = String.make (((c * bar_width) + s.top_count - 1) / s.top_count) '#' in
  Printf.sprintf "\n%8s %6s\n" "Value" "Count"
  ^ String.concat "" (List.map (fun (v, c) -> Printf.sprintf "%8d %6d  %s\n" v c (bar c)) s.freqs)

let error_text = function
  | Not_an_integer (line, tok) -> Printf.sprintf "line %d: '%s' is not an integer" line tok
  | Out_of_range (line, tok) ->
      Printf.sprintf "line %d: %s is out of range (%d to %d)" line tok int32_min int32_max
  | No_values -> "no values to analyze"

(* ------------------------------------------------- command line and I/O *)

type command = Help | Run of bool * string option | Usage_error of string

(* Folds over the arguments; the first help request or error wins. *)
let parse_args args =
  let step cmd arg =
    match (cmd, arg) with
    | (Help | Usage_error _), _ -> cmd
    | _, ("-h" | "--help") -> Help
    | Run (_, file), "--freq" -> Run (true, file)
    | Run _, a when String.length a > 1 && a.[0] = '-' ->
        Usage_error (Printf.sprintf "unknown option '%s'" a)
    | Run (freq, None), a -> Run (freq, Some a)
    | Run (_, Some _), _ -> Usage_error "more than one input file"
  in
  List.fold_left step (Run (false, None)) args

(* Reads all lines of a channel; tail-recursive, so long inputs are fine. *)
let read_lines ic =
  let rec loop acc =
    match input_line ic with
    | line -> loop (line :: acc)
    | exception End_of_file -> List.rev acc
  in
  loop []

(* Sys_error messages from open_in start with "path: "; drop that prefix. *)
let reason path msg =
  let prefix = path ^ ": " in
  let k = String.length prefix in
  if String.length msg >= k && String.sub msg 0 k = prefix then
    String.sub msg k (String.length msg - k)
  else msg

let read_input = function
  | None | Some "-" -> (
      match read_lines stdin with
      | lines -> Ok ("standard input", lines)
      | exception Sys_error msg -> Error ("standard input", msg))
  | Some path -> (
      match open_in path with
      | exception Sys_error msg -> Error (path, reason path msg)
      | ic ->
          Fun.protect
            ~finally:(fun () -> close_in_noerr ic)
            (fun () ->
              match read_lines ic with
              | lines -> Ok (path, lines)
              | exception Sys_error msg -> Error (path, reason path msg)))

let () =
  match parse_args (List.tl (Array.to_list Sys.argv)) with
  | Help ->
      print_string help;
      exit 0
  | Usage_error msg ->
      prerr_string ("error: " ^ msg ^ "\n" ^ usage);
      exit 64
  | Run (show_freq, file) -> (
      match read_input file with
      | Error (name, msg) ->
          prerr_string (Printf.sprintf "error: cannot read '%s': %s\n" name msg);
          exit 2
      | Ok (name, lines) -> (
          match parse_lines lines with
          | Error e ->
              prerr_string ("error: " ^ error_text e ^ "\n");
              exit 1
          | Ok values ->
              let s = summarize values in
              print_string (report name s);
              if show_freq then print_string (frequency_table s)))
