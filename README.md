# MSCS-632 Assignment 7: Multi-Paradigm Problem Solving

One program written three times: it reads a list of integers and prints the
**mean, median, and mode**, plus the count, sum, min, max, range, and population
standard deviation, with an optional frequency table. Each version uses a
different paradigm:

| Language | Paradigm | File |
|---|---|---|
| C | procedural | [`c/stats.c`](c/stats.c) |
| OCaml | functional | [`ocaml/stats.ml`](ocaml/stats.ml) |
| Python | object-oriented | [`python/stats.py`](python/stats.py) |

All three accept the same input, print byte-for-byte identical output, and
report errors with the same messages and exit codes. The tests check this
against an independent reference implementation.

Tested on Ubuntu 22.04 with gcc 11.4, OCaml 4.13.1, and Python 3.10. There are
no third-party dependencies.

## Build and run

```bash
make                                     # builds c/stats and ocaml/stats
c/stats data/sample.txt
ocaml/stats data/sample.txt
python3 python/stats.py data/sample.txt
echo "3 1 4 1 5 9 2 6" | c/stats --freq  # reads standard input when no FILE is given
```

```
Input:     data/sample.txt
Count:     10
Sum:       154
Min:       4
Max:       42
Range:     38
Mean:      15.40
Median:    15.00
Mode:      8, 15 (each appears 3 times)
Std dev:   10.30 (population)
```

Usage: `stats [--freq] [FILE]`. Values may be separated by spaces, tabs, commas,
or newlines, and `#` starts a comment. Each value must be a whole number that
fits in 32 bits. `--freq` adds a table of every distinct value with its count
and a bar. Exit status: `0` success, `1` invalid or empty input, `2` the file
cannot be read, `64` invalid command line.

**Mode.** The mode is every value tied for the highest count, in ascending
order. If no value repeats (and there is more than one value), the program
reports `none (every value appears once)` rather than listing every value.

## How each paradigm shapes the code

**C, procedural.** The data is a plain `int` array that `append` grows with
`realloc`. Separate functions compute each statistic: `mean`, `median`, `mode`,
`std_dev`. Sorting is a hand-written merge sort (`merge_sort`) with a scratch
buffer, and counting is one pass over runs of equal values in the sorted array
(`run_end`), so the mode needs no hash table. Because C has no garbage
collector, every buffer has one owner that frees it: `read_values` frees the
array itself if parsing fails, and `main` frees the values, the sorted copy,
and the modes array before returning.

**OCaml, functional.** Data lives in immutable lists, records, and variants.
The statistics are pure functions built from `List.fold_left`, `List.map`, and
`List.filter`: the sum is a fold, the frequency table is a fold that
run-length encodes the sorted list, and the mode is a filter over that table.
Parsing returns a `result`, and one fold threads it through every token, so the
first error passes through `Result.bind` unchanged. The code has no `ref`,
mutable field, array, hash table, or loop (the tests check this), and only the
final section performs I/O.

**Python, object-oriented.** `InputParser` turns text into integers and raises
`InputError` on bad input. `StatisticsCalculator` keeps a private copy of the
list and exposes one method per statistic (`mean()`, `median()`, `mode()`,
`std_dev()`, and so on), and `frequencies()` counts with a `dict` that is built
once and cached. `Report` formats a calculator's results, keeping calculation
separate from presentation.

## Repository layout

| Path | Contents |
|---|---|
| `c/`, `ocaml/`, `python/` | the three implementations |
| `data/sample.txt` | a small example with two modes |
| `data/loop_latency_us.txt` | 200 control-loop periods of a 1 kHz robot arm controller, with six outliers |
| `data/grip_force_n.txt` | 40 grip-force readings in two clusters |
| `data/invalid.txt` | input with a decimal on line 3, for the error path |
| `data/generate_samples.py` | regenerates the two sensor files (fixed seed); the values are synthetic |
| `tests/check.sh` | builds everything and runs all the checks below |
| `tests/reference.py` | independent reference using Python's `statistics` module |
| `tests/fuzz.py` | random differential test of all three versions against the reference |
| `outputs/` | each version's output for each sample file, written by `tests/check.sh` |
| `screenshots/` | terminal screenshots of the code and the runs |

## Testing

```bash
tests/check.sh     # or: make test
```

The script checks that:

1. on every sample file, all three versions print exactly what
   `tests/reference.py` prints;
2. 11 error and edge cases (a decimal, values just outside the 32-bit range,
   comments only, empty input, a missing file, a directory, an unknown option,
   two files, `--help`) give the same message and exit status in all three;
3. 1,000 random inputs (mostly valid, about 15% with a bad token, some empty)
   give identical stdout, stderr, and exit status across all three versions
   and the reference;
4. a C build with AddressSanitizer, LeakSanitizer, and UBSan runs 300 more
   random inputs with no leaks or memory errors;
5. `ocaml/stats.ml` contains no refs, mutable fields, arrays, hash tables, or
   loops.
