#!/usr/bin/env python3
"""stats.py - mean, median and mode (plus a few extras) of a list of integers.

Object-oriented version for MSCS-632 Assignment 7.

Usage:  python3 python/stats.py [--freq] [FILE]

Three classes split the work. InputParser turns text into a list of integers
and raises InputError on bad input. StatisticsCalculator owns a private copy of
the data and exposes one method per statistic, counting with a dict.
Report formats a calculator's results as text.
"""
import math
import sys

INT32_MIN, INT32_MAX = -(2**31), 2**31 - 1
BAR_WIDTH = 30
USAGE = "usage: stats [--freq] [FILE]\n"
HELP = USAGE + """
Reads integers from FILE (or standard input when FILE is omitted or '-')
and prints their count, sum, min, max, range, mean, median, mode, and
population standard deviation. Values may be separated by spaces, tabs,
commas, or newlines; '#' starts a comment that runs to the end of the line.
Each value must be a whole number from -2147483648 to 2147483647.

options:
  --freq      also print a frequency table with a bar for each value
  -h, --help  show this help and exit

exit status: 0 success, 1 invalid or empty input, 2 file cannot be read,
64 invalid command line
"""


class InputError(Exception):
    """Invalid input: a bad token, a value out of range, or no values at all."""


class InputParser:
    """Turns text into integers. '#' starts a comment; spaces, tabs, carriage
    returns and commas separate values."""

    _SEPARATORS = str.maketrans({"\t": " ", "\r": " ", ",": " "})

    def parse(self, text):
        values = []
        for lineno, line in enumerate(text.split("\n"), start=1):
            code = line.split("#", 1)[0]
            for token in code.translate(self._SEPARATORS).split(" "):
                if token:
                    values.append(self._to_int(token, lineno))
        return values

    @staticmethod
    def _to_int(token, lineno):
        digits = token[1:] if token[0] in "+-" else token
        if not digits or not all("0" <= c <= "9" for c in digits):
            raise InputError(f"line {lineno}: '{token}' is not an integer")
        # More than 10 significant digits cannot fit in 32 bits, and checking
        # first keeps int() away from Python's limit on very long strings.
        value = int(token) if len(digits.lstrip("0")) <= 10 else None
        if value is None or not INT32_MIN <= value <= INT32_MAX:
            raise InputError(
                f"line {lineno}: {token} is out of range ({INT32_MIN} to {INT32_MAX})")
        return value


class StatisticsCalculator:
    """Statistics over a fixed, non-empty list of integers."""

    def __init__(self, values):
        if not values:
            raise InputError("no values to analyze")
        self._values = list(values)          # a private copy the caller cannot change
        self._sorted = sorted(self._values)  # shared by median, minimum and maximum
        self._counts = None                  # filled in by the first frequencies() call

    def __len__(self):
        return len(self._values)

    def total(self):
        return sum(self._values)

    def minimum(self):
        return self._sorted[0]

    def maximum(self):
        return self._sorted[-1]

    def value_range(self):
        return self.maximum() - self.minimum()

    def mean(self):
        return self.total() / len(self._values)

    def median(self):
        n, mid = len(self._sorted), len(self._sorted) // 2
        if n % 2 == 1:
            return float(self._sorted[mid])
        return (self._sorted[mid - 1] + self._sorted[mid]) / 2

    def frequencies(self):
        """A dict mapping each distinct value to how many times it occurs."""
        if self._counts is None:
            counts = {}
            for v in self._values:
                counts[v] = counts.get(v, 0) + 1
            self._counts = counts
        return dict(self._counts)  # a copy, so callers cannot alter the cache

    def mode(self):
        """Every value with the highest count, ascending, and that count."""
        counts = self.frequencies()
        top = max(counts.values())
        return sorted(v for v, c in counts.items() if c == top), top

    def std_dev(self):
        """Population standard deviation, summing in input order."""
        mu = self.mean()
        squares = 0.0
        for v in self._values:
            d = v - mu
            squares += d * d
        return math.sqrt(squares / len(self._values))


class Report:
    """Formats the results of a StatisticsCalculator as text."""

    def __init__(self, name, calculator):
        self._name = name
        self._calc = calculator

    def summary(self):
        c = self._calc
        return (f"Input:     {self._name}\n"
                f"Count:     {len(c)}\n"
                f"Sum:       {c.total()}\n"
                f"Min:       {c.minimum()}\n"
                f"Max:       {c.maximum()}\n"
                f"Range:     {c.value_range()}\n"
                f"Mean:      {c.mean():.2f}\n"
                f"Median:    {c.median():.2f}\n"
                f"Mode:      {self._mode_text()}\n"
                f"Std dev:   {c.std_dev():.2f} (population)\n")

    def _mode_text(self):
        modes, top = self._calc.mode()
        if top == 1 and len(self._calc) > 1:
            return "none (every value appears once)"
        each = "appears" if len(modes) == 1 else "each appears"
        listed = ", ".join(str(m) for m in modes)
        return f"{listed} ({each} {top} time{'' if top == 1 else 's'})"

    def frequency_table(self):
        counts = self._calc.frequencies()
        _, top = self._calc.mode()
        lines = [f"\n{'Value':>8} {'Count':>6}"]
        for value in sorted(counts):
            n = counts[value]
            bar = "#" * ((n * BAR_WIDTH + top - 1) // top)  # round up
            lines.append(f"{value:8d} {n:6d}  {bar}")
        return "\n".join(lines) + "\n"


def read_text(path):
    """Reads the input as text without translating '\\r', so line numbers
    match the C and OCaml versions."""
    if path is None or path == "-":
        return "standard input", sys.stdin.buffer.read().decode("utf-8", "replace")
    with open(path, "rb") as f:
        return path, f.read().decode("utf-8", "replace")


def main(argv):
    show_freq, path = False, None
    for arg in argv:
        if arg in ("-h", "--help"):
            sys.stdout.write(HELP)
            return 0
        if arg == "--freq":
            show_freq = True
        elif len(arg) > 1 and arg.startswith("-"):
            sys.stderr.write(f"error: unknown option '{arg}'\n{USAGE}")
            return 64
        elif path is not None:
            sys.stderr.write(f"error: more than one input file\n{USAGE}")
            return 64
        else:
            path = arg

    try:
        name, text = read_text(path)
    except OSError as e:
        sys.stderr.write(f"error: cannot read '{path}': {e.strerror}\n")
        return 2
    try:
        calculator = StatisticsCalculator(InputParser().parse(text))
    except InputError as e:
        sys.stderr.write(f"error: {e}\n")
        return 1

    report = Report(name, calculator)
    sys.stdout.write(report.summary())
    if show_freq:
        sys.stdout.write(report.frequency_table())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
