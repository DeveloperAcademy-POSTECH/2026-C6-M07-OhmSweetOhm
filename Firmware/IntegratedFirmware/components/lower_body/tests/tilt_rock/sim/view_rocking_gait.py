"""Live MuJoCo viewer for the Yangpaca rocking-gait sketch.

Run on macOS from tilt_rock/sim with the existing venv:
    source .venv/bin/activate && mjpython view_rocking_gait.py --stride 15
(BAM STS3215 servos + 40 ms latency + complementary-filter IMU by default; --ideal / --no-imu-filter to compare)
Keys (viewer window): UP/DOWN stride +-10 mm, restart with 'N', '.' slow motion toggle.
"""
import argparse, time
import mujoco, mujoco.viewer
from rocking_gait import Sim, GaitParams, BASE

ap = argparse.ArgumentParser()
ap.add_argument("--stride", type=float, default=15.0, help="swing advance per step, mm")
ap.add_argument("--slow", type=float, default=1.0, help="playback slow-down factor (e.g. 4)")
ap.add_argument("--ideal", action="store_true", help="ideal MJCF position servos instead of BAM")
ap.add_argument("--no-imu-filter", action="store_true", help="use true torso roll instead of the complementary filter")
args = ap.parse_args()

sim = Sim(GaitParams(**BASE, stride=args.stride), bam=not args.ideal, imu_filter=not args.no_imu_filter)
state = {"slow": args.slow, "restart": False}

def on_key(key):
    if key == 265: sim.p.stride += 10; print(f"stride {sim.p.stride:.0f} mm")     # UP
    elif key == 264: sim.p.stride = max(0.0, sim.p.stride - 10); print(f"stride {sim.p.stride:.0f} mm")  # DOWN
    elif key == ord("N"): state["restart"] = True
    elif key == ord("."): state["slow"] = 1.0 if state["slow"] != 1.0 else 4.0; print(f"slow x{state['slow']:.0f}")

PH = {"SETTLE": "settle", "PUSH": "tilt (push)", "SWING": "swing", "LAND": "land", "DSP": "double support"}
with mujoco.viewer.launch_passive(sim.m, sim.d, key_callback=on_key) as v:
    v.cam.type = mujoco.mjtCamera.mjCAMERA_TRACKING; v.cam.trackbodyid = 1
    v.cam.distance = 0.8; v.cam.azimuth = 150; v.cam.elevation = -12
    last = None; fell_at = None; t_wall = time.perf_counter(); t_sim0 = sim.d.time
    while v.is_running():
        if state["restart"] or (fell_at and time.perf_counter() - fell_at > 1.5):
            sim.restart(); state["restart"] = False; fell_at = None
            t_wall = time.perf_counter(); t_sim0 = sim.d.time
        if fell_at is None:
            # advance physics to match wall clock (scaled)
            target = t_sim0 + (time.perf_counter() - t_wall) / state["slow"]
            with v.lock():
                while sim.d.time < target:
                    r = sim.step()
                    if r: last = r
                    if r and r.get("fell"): fell_at = time.perf_counter(); print("fell -> restart"); break
            if last is not None and hasattr(v, "set_texts"):
                sw = "R" if last["stance"] == "L" else "L"
                try:
                    v.set_texts((None, mujoco.mjtGridPos.mjGRID_TOPLEFT,
                                 f"phase {PH[last['phase']]}  stance {last['stance']}/swing {sw}  steps {last['steps']}",
                                 f"roll {last['roll']:+.1f} deg  lift L {max(0,last['zl']):.0f} R {max(0,last['zr']):.0f} mm  stride {sim.p.stride:.0f} mm  slow x{state['slow']:.0f}"))
                except Exception:
                    pass
        v.sync()
        time.sleep(0.005)
