#!/usr/bin/env python3
"""Independent reference used only by the tests. It parses with regular
expressions and computes with Python's statistics module (exact arithmetic),
sharing no code with the three implementations, then prints the same report.
Usage: tests/reference.py [--freq] [FILE]"""
import collections
import re
import statistics
import sys

if hasattr(sys, "set_int_max_str_digits"):
    sys.set_int_max_str_digits(0)
LO, HI = -2147483648, 2147483647


def fail(msg):
    sys.stderr.write(f"error: {msg}\n")
    return 1


def main(argv):
    freq = "--freq" in argv
    files = [a for a in argv if a != "--freq"]
    path = files[0] if files else "-"
    name = "standard input" if path == "-" else path
    raw = sys.stdin.buffer.read() if path == "-" else open(path, "rb").read()
    values = []
    for lineno, line in enumerate(raw.decode().split("\n"), 1):
        for tok in re.split(r"[ \t\r,]+", line.split("#")[0]):
            if not tok:
                continue
            if not re.fullmatch(r"[+-]?[0-9]+", tok):
                return fail(f"line {lineno}: '{tok}' is not an integer")
            if not LO <= int(tok) <= HI:
                return fail(f"line {lineno}: {tok} is out of range ({LO} to {HI})")
            values.append(int(tok))
    if not values:
        return fail("no values to analyze")

    counts = collections.Counter(values)
    top = max(counts.values())
    modes = sorted(statistics.multimode(values))
    if top == 1 and len(values) > 1:
        mode = "none (every value appears once)"
    else:
        mode = (", ".join(map(str, modes)) + (" (appears" if len(modes) == 1 else " (each appears")
                + f" {top} time" + ("" if top == 1 else "s") + ")")
    print(f"Input:     {name}")
    print(f"Count:     {len(values)}")
    print(f"Sum:       {sum(values)}")
    print(f"Min:       {min(values)}")
    print(f"Max:       {max(values)}")
    print(f"Range:     {max(values) - min(values)}")
    print(f"Mean:      {float(statistics.mean(values)):.2f}")
    print(f"Median:    {float(statistics.median(values)):.2f}")
    print(f"Mode:      {mode}")
    print(f"Std dev:   {statistics.pstdev(values):.2f} (population)")
    if freq:
        print(f"\n{'Value':>8} {'Count':>6}")
        for v in sorted(counts):
            print(f"{v:8d} {counts[v]:6d}  " + "#" * -(-counts[v] * 30 // top))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
