#!/usr/bin/env python3
"""Random differential test. Generates inputs (mostly valid, some with a bad
token or no values), feeds each one to the C, OCaml and Python versions and to
tests/reference.py, and requires identical stdout, stderr and exit status.
Usage: tests/fuzz.py [--cases N] [--seed S] [--c PATH]   (run from the repo root)"""
import argparse
import concurrent.futures
import random
import subprocess
import sys

LO, HI = -2147483648, 2147483647
BAD_TOKENS = ["12.5", "abc", "1e3", "--4", "+", "-", "0x1F", "1_000", "7a", "3.",
              "2147483648", "-2147483649", "99999999999999999999999", "+2147483648"]
SEPARATORS = [" ", " ", "  ", "\t", ",", ", ", "\n", "\r\n", " # a comment\n"]


def make_case(rng):
    lo, hi = rng.choice([(0, 3), (0, 9), (-50, 50), (995, 1005), (-1000, 1000), (LO, HI)])
    n = rng.choice([1, 2, 3, rng.randint(1, 20), rng.randint(1, 300)])
    values = [rng.randint(lo, hi) for _ in range(n)]
    if rng.random() < 0.1:
        values += [LO, HI, 0]
    tokens = []
    for v in values:
        r = rng.random()
        tokens.append(f"+{v}" if r < 0.05 and v >= 0 else f"00{v}" if r < 0.1 and v >= 0 else str(v))
    kind = rng.random()
    if kind < 0.15:
        tokens.insert(rng.randint(0, len(tokens)), rng.choice(BAD_TOKENS))
    elif kind < 0.18:
        tokens = []
    text = "# header comment\n" if rng.random() < 0.3 else ""
    for tok in tokens:
        text += tok + rng.choice(SEPARATORS)
    args = ["--freq"] if rng.random() < 0.5 else []
    return text.encode(), args


def run(cmd, data):
    p = subprocess.run(cmd, input=data, capture_output=True)
    return p.returncode, p.stdout, p.stderr


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cases", type=int, default=1000)
    ap.add_argument("--seed", type=int, default=632)
    ap.add_argument("--c", default=None, help="test only this C binary against the reference")
    opts = ap.parse_args()
    impls = {"C": ["c/stats"], "OCaml": ["ocaml/stats"], "Python": [sys.executable, "python/stats.py"]}
    if opts.c:
        impls = {"C": [opts.c]}
    rng = random.Random(opts.seed)
    cases = [make_case(rng) for _ in range(opts.cases)]

    def check(case):
        data, args = case
        want = run([sys.executable, "tests/reference.py"] + args, data)
        bad = [name for name, cmd in impls.items() if run(cmd + args, data) != want]
        return bad, want[0], data, args

    failures, statuses = 0, {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        for bad, status, data, args in pool.map(check, cases):
            statuses[status] = statuses.get(status, 0) + 1
            if bad:
                failures += 1
                if failures <= 3:
                    print(f"MISMATCH in {', '.join(bad)} for args {args} and input {data[:200]!r}")
    summary = ", ".join(f"{k} exited {s}" for s, k in sorted(statuses.items()))
    print(f"{opts.cases} random inputs ({summary}): {failures} mismatches")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
