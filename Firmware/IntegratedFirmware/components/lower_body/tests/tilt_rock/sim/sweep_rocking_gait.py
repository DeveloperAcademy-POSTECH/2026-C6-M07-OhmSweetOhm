"""Parameter sweep of the rocking gait with BAM servos + IMU filter (sequential)."""
import itertools, numpy as np, sys
from rocking_gait import *
m = load_model(bam=True); out = []
for tgt, lift, tl, rl, st in itertools.product([4.5, 6.0, 7.5], [10, 20], [0.08, 0.14], [0.0, -15.0], [0, 15, 30]):
    p = GaitParams(**{**BASE, "roll_target": tgt, "lift": lift, "t_lift": tl}, stride=st, land_mode="rate", rate_land=rl)
    s = Sim(p, model=m, bam=True, imu_filter=True); rec = s.run(10.0)
    sw = [max(x["zl"], x["zr"]) for x in rec if x["phase"] == "SWING"]
    pt = np.array([x["pitch"] for x in rec]); pk = np.array(s.gait.peaks[4:] or [99])
    r = (not rec[-1].get("fell", False), s.gait.steps, (tgt, lift, tl, rl, st), round(rec[-1]["t"], 2),
         round(rec[-1]["x"] - rec[0]["x"]), round(float(np.percentile(sw, 90)) if sw else 0, 1),
         (round(pt.min(), 1), round(pt.max(), 1)), round(pk.mean(), 1), round(pk.std(), 2))
    out.append(r); print(r, flush=True)
print("== stable by stride ==")
for st in (0, 15, 30):
    ok = [r for r in out if r[0] and r[2][4] == st]; print(st, len(ok), "/", len([r for r in out if r[2][4] == st]))
    for r in sorted(ok, key=lambda r: -r[1])[:4]: print("   ", r)
