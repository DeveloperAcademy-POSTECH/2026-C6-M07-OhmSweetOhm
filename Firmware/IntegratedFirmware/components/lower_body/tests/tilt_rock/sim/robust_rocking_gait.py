"""Robustness check of the default gait: stride x latency x friction."""
import numpy as np
from rocking_gait import *
CAND = dict(roll_target=4.5, lift=10, t_lift=0.08, land_mode="rate", rate_land=-15.0)
for st in (0, 15, 30):
    for delay in (0.03, 0.04, 0.05):
        for fr in (0.6, 1.0):
            m = load_model(bam=True)
            m.geom_friction[:, 0] = fr
            p = GaitParams(**{**BASE, **CAND}, stride=st, delay=delay)
            s = Sim(p, model=m, bam=True, imu_filter=True); rec = s.run(10.0)
            sw = [max(x["zl"], x["zr"]) for x in rec if x["phase"] == "SWING"]
            pt = np.array([x["pitch"] for x in rec]); pk = np.array(s.gait.peaks[4:] or [99])
            print(f"stride {st:2d} delay {delay*1000:.0f}ms fric {fr}: {'OK  ' if not rec[-1].get('fell') else 'FELL'} t {rec[-1]['t']:.1f} steps {s.gait.steps:2d} "
                  f"lift90 {np.percentile(sw,90) if sw else 0:4.1f}mm pitch [{pt.min():+.1f},{pt.max():+.1f}] peak {pk.mean():.1f}±{pk.std():.1f} dx {rec[-1]['x']-rec[0]['x']:.0f}", flush=True)
