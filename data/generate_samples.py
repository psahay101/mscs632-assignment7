#!/usr/bin/env python3
"""Regenerates the two synthetic sensor files in data/ (fixed seed, so the
files are reproducible). The values are illustrative, not measurements."""
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
rng = random.Random(632)


def write(name, header, values, per_line, sep):
    lines = [f"# {h}" for h in header]
    for i in range(0, len(values), per_line):
        lines.append(sep.join(str(v) for v in values[i:i + per_line]))
    with open(os.path.join(HERE, name), "w") as f:
        f.write("\n".join(lines) + "\n")


# A 1 kHz arm controller should wake every 1000 us; most periods land within a
# few microseconds, and a few scheduling hiccups add long outliers.
latency = [1000 + round(rng.gauss(0, 2)) for _ in range(194)]
latency += [rng.randint(1150, 1600) for _ in range(6)]
rng.shuffle(latency)
write("loop_latency_us.txt",
      ["Control-loop period (microseconds) of a 1 kHz robot arm controller, 200 cycles.",
       "Synthetic sample data from generate_samples.py (seed 632): most cycles are",
       "close to 1000 us, and six scheduling hiccups add long outliers."],
      latency, 10, " ")

# Peak grip force for two kinds of object: a soft one near 12 N and a rigid
# one near 35 N, so the distribution has two clusters.
force = [round(rng.gauss(12, 1.5)) for _ in range(20)] + [round(rng.gauss(35, 2.5)) for _ in range(20)]
rng.shuffle(force)
write("grip_force_n.txt",
      ["Peak grip force (newtons) for 40 grasps: 20 of a soft object, 20 of a rigid one.",
       "Synthetic sample data from generate_samples.py (seed 632), comma-separated."],
      force, 8, ", ")
