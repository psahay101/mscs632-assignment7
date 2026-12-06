#!/usr/bin/env bash
# Builds the C and OCaml versions and checks all three implementations:
#   1. on every sample file, C, OCaml and Python print exactly what the
#      independent reference (tests/reference.py) prints;
#   2. invalid input, a missing file, and bad options give identical messages
#      and the documented exit status in all three;
#   3. 1,000 random inputs give identical stdout, stderr and exit status;
#   4. the C version, rebuilt with AddressSanitizer, LeakSanitizer and UBSan,
#      frees every allocation and has no memory errors;
#   5. the OCaml version uses no mutable state (refs, arrays, hash tables, loops).
# Run from anywhere:  tests/check.sh
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

make -s all c/stats-asan
names=(c ocaml python)
cmds=("c/stats" "ocaml/stats" "python3 python/stats.py")

# 1. Sample files against the reference; keep each output in outputs/.
for f in data/*.txt; do
    [ "$f" = data/invalid.txt ] && continue
    base=$(basename "$f" .txt)
    python3 tests/reference.py --freq "$f" > "$tmp/want"
    for i in 0 1 2; do
        ${cmds[$i]} --freq "$f" > "outputs/${names[$i]}_$base.txt"
        diff "$tmp/want" "outputs/${names[$i]}_$base.txt"
    done
done
echo "PASS  sample files: C, OCaml and Python match the reference ($(ls data/*.txt | grep -vc invalid) files)"

# 2. Error handling: same message and exit status everywhere.
expect() {   # expect STATUS STDIN_TEXT ARGS...
    local want=$1 input=$2; shift 2
    local first=""
    for i in 0 1 2; do
        local got=0
        printf '%b' "$input" | ${cmds[$i]} "$@" > "$tmp/out" 2>&1 || got=$?
        if [ "$got" -ne "$want" ]; then
            echo "FAIL  ${names[$i]} $* exited $got, expected $want"; cat "$tmp/out"; exit 1
        fi
        if [ -z "$first" ]; then first=$(cat "$tmp/out")
        elif [ "$first" != "$(cat "$tmp/out")" ]; then
            echo "FAIL  ${names[$i]} $* printed a different message"; exit 1
        fi
    done
}
expect 1 "" data/invalid.txt
expect 1 "1 2 2147483648\n"
expect 1 "-2147483649\n"
expect 0 "2147483647 -2147483648\n"
expect 1 "# only a comment\n\n"
expect 1 ""
expect 2 "" data/no_such_file.txt
expect 2 "" data
expect 64 "" --bogus
expect 64 "" data/sample.txt data/sample.txt
expect 0 "" --help
echo "PASS  error handling: 11 cases give the same message and exit status in all three"

# 3. Random differential test.
echo "PASS  $(python3 tests/fuzz.py --cases 1000)"

# 4. Memory safety of the C version.
export ASAN_OPTIONS=detect_leaks=1:halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1
for f in data/*.txt; do c/stats-asan --freq "$f" > /dev/null 2>&1 || [ "$f" = data/invalid.txt ]; done
got=0; c/stats-asan data/invalid.txt > "$tmp/asan.log" 2>&1 || got=$?
[ "$got" -eq 1 ] && grep -q "is not an integer" "$tmp/asan.log" && ! grep -q Sanitizer "$tmp/asan.log"
echo "PASS  sanitizers: $(python3 tests/fuzz.py --cases 300 --seed 7 --c c/stats-asan) (ASan, LSan, UBSan build)"

# 5. The OCaml version stays functional.
# Strip string literals, then comments (keeping line numbers), before searching.
python3 - ocaml/stats.ml > "$tmp/code.ml" <<'PY'
import re, sys
keep_lines = lambda m: '""' + "\n" * m.group().count("\n")
src = re.sub(r'"(?:\\.|[^"\\])*"', keep_lines, open(sys.argv[1]).read(), flags=re.S)
print(re.sub(r"\(\*.*?\*\)", keep_lines, src, flags=re.S))
PY
if grep -nE '\bref\b|:=|<-|\bmutable\b|Hashtbl|Array\.(make|set|init)|\bwhile\b|\bfor\b' "$tmp/code.ml"; then
    echo "FAIL  ocaml/stats.ml uses mutable state"; exit 1
fi
echo "PASS  ocaml/stats.ml has no refs, mutable fields, arrays, hash tables, or loops"
