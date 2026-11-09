"""Record the verified Python gait's inputs/outputs for the C++ port's host test."""
import pathlib, sys, numpy as np
from rocking_gait import *

# Writes into ../../sim2real/host_test/ (run from tests/tilt_rock/sim).
OUT = str(pathlib.Path(__file__).resolve().parents[2] / "sim2real" / "host_test") + "/"

def record(stride, T, out):
    s = Sim(GaitParams(**BASE, stride=stride), bam=True, imu_filter=True)
    rows = []
    orig = s.gait.update
    def wrapped(t, roll, rate=None):
        orig(t, roll, rate)
        rows.append([int(round(t * 1000)), roll, rate if rate is not None else float("nan")] + list(s.gait.joints()))
    s.gait.update = wrapped
    # capture the limited command right after control() computes it
    orig_control = s.control
    def control():
        r = orig_control()
        rows[-1] += list(s.cmd)
        rows[-1] += [ "SETTLE PUSH SWING LAND DSP".split().index(s.gait.phase), 0 if s.gait.stance == "L" else 1, s.gait.steps, s.gait.push_now ]
        return r
    s.control = control
    rec = s.run(T)
    with open(out, "w") as f:
        f.write("# t_ms,roll_in_deg,rate_in_dps,tgt0..7_rad,cmd0..7_rad,phase(0=SETTLE..4=DSP),stance(0=L),steps,push_now_mm\n")
        f.write(f"# stride_mm={stride} fell={rec[-1].get('fell', False)} BASE={BASE}\n")
        for r in rows: f.write(",".join(repr(float(v)) if isinstance(v, float) else str(v) for v in r) + "\n")
    print(out, len(rows), "rows, steps", s.gait.steps, "fell", rec[-1].get("fell", False))

record(0.0, 6.0, OUT + "golden_stride0.csv")
record(15.0, 10.0, OUT + "golden_stride15.csv")
