"""Estimate lower-body shaft torques in a free-base, floor-contact simulation.

BAM reports delivered torque; ideal position servos estimate demand only where
tracking and support checks pass. Neither mode measures hardware shaft torque.
"""

import argparse
import csv
import importlib.util
import json
import math
from pathlib import Path

import mujoco
import numpy as np

from run import JOINTS, MODEL_DIR, PHYSICS_MS, Replay, angles_deg, read_capture

KGFCM_TO_NM = 0.0980665
RATED_NM = 5.0 * KGFCM_TO_NM
STALL_NM = 19.5 * KGFCM_TO_NM


def read_input(path, capture_index, timing_parser=None, initial_roll=None, initial_pitch=None):
    """Keep captures separate; TIMING records lack body orientation and need it explicitly."""
    if "TIMING_META," not in path.read_text(errors="replace"):
        if capture_index != 0:
            raise ValueError("CSV replay contains one capture; use --capture-index 0")
        _, rows = read_capture(path)
        return rows, {"format": "CSV", "orientation": "capture"}
    if initial_roll is None or initial_pitch is None:
        raise ValueError("TIMING has no IMU pose: specify --initial-roll and --initial-pitch (assumptions)")
    parser_path = timing_parser or Path(__file__).resolve().parents[3] / "tools/analyze_control_timing.py"
    spec = importlib.util.spec_from_file_location("control_timing_analysis", parser_path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    captures = module.read_captures(path)
    if not 0 <= capture_index < len(captures):
        raise ValueError(f"--capture-index must be 0..{len(captures) - 1}")
    meta, raw = captures[capture_index]
    rows = []
    for row in raw:
        if row["write_error"] or row["fault"] or not row["write_attempted"]:
            raise ValueError("TIMING torque replay requires successful writes with no faults")
        rows.append({"t_ms": (row["end_us"] - raw[0]["end_us"]) / 1000,
                     "state": row["state"], "phase": row["phase"], "swing": row["swing"],
                     "roll": initial_roll, "pitch": initial_pitch,
                     **{f"{prefix}_{j}": row[f"{prefix}_{j}"]
                        for prefix in ("cmd", "meas") for j in JOINTS}})
    return rows, dict(meta, format="TIMING", orientation="explicit assumed initial pose",
                      initial_roll_deg=initial_roll, initial_pitch_deg=initial_pitch)


class TorqueReplay(Replay):
    def __init__(self, model_dir, mode, total_mass=None, kp=200.0, kv=2.0, armature=None):
        super().__init__(model_dir)
        self.mode = mode
        self.original_mass = float(self.model.body_mass.sum())
        self.mass_scale = 1.0 if total_mass is None else total_mass / self.original_mass
        # Scenario only: no claim that missing hardware mass is distributed uniformly.
        self.model.body_mass[:] *= self.mass_scale
        self.model.body_inertia[:] *= self.mass_scale
        self.model.opt.integrator = mujoco.mjtIntegrator.mjINT_IMPLICITFAST
        self.model.opt.iterations = 100
        self.model.opt.tolerance = 1e-10
        self.ids = np.array(self.controller.dof_indexes)
        self.qids = np.array(self.controller.qpos_indexes)
        self.aids = np.array(self.controller.act_indexes)
        if armature is not None:
            self.model.dof_armature[self.ids] = armature
        if mode == "ideal":
            # Unlimited position servos on the same transmissions and BAM rotor inertia.
            # Use the MJCF's constant frictionloss, not stateful BAM friction updates.
            for a in self.aids:
                self.model.actuator_gainprm[a, :] = 0
                self.model.actuator_gainprm[a, 0] = kp
                self.model.actuator_biastype[a] = mujoco.mjtBias.mjBIAS_AFFINE
                self.model.actuator_biasprm[a, :] = 0
                self.model.actuator_biasprm[a, 1:3] = [-kp, -kv]
                self.model.actuator_ctrllimited[a] = False
                self.model.actuator_forcelimited[a] = False
            self.model.jnt_actfrclimited[self.controller.joint_indexes] = False
        mujoco.mj_setConst(self.model, self.data)

    def set_goal(self, angles, powered):
        super().set_goal(angles, powered)
        if self.mode == "ideal":
            self.data.ctrl[self.aids] = angles

    def physics_sample(self, t_ms, goal_deg, state, phase, swing, max_error_deg, tilt_limit_deg):
        if self.mode == "bam":
            self.controller.update()
        if not self.powered:
            # Ideal servo bias must also be disabled when power is off.
            if self.mode == "ideal":
                raise ValueError("end the analysis window before torque-off in ideal mode")
            self.data.ctrl[self.aids] = 0
        # All fields below refer to one pre-integration state, avoiding mj_step's
        # mixture of integrated qpos and previous-step force/contact fields.
        mujoco.mj_forward(self.model, self.data)
        sample = self.sample()
        torque = self.data.qfrc_actuator[self.ids].copy()
        velocity = self.data.qvel[self.ids].copy()
        error = goal_deg - np.rad2deg(self.data.qpos[self.qids])
        nonfoot = any(self.floor in c.geom and
                      not any(p in c.geom for p in self.pads.values())
                      for c in self.data.contact)
        self.fallen = (getattr(self, "fallen", False) or nonfoot or
                       max(abs(sample["sim_roll"]), abs(sample["sim_pitch"])) > tilt_limit_deg)
        pad_force = sample["sim_normal_L_N"] + sample["sim_normal_R_N"]
        support = not self.fallen and pad_force > 0.05 * self.model.body_mass.sum() * 9.81
        tracking = bool(np.max(np.abs(error)) <= max_error_deg)
        row = {"t_ms": t_ms, "state": state, "phase": phase, "swing": swing,
               "ground_valid": int(support),
               "tracking_valid": int(tracking), "nonfoot_contact": int(nonfoot),
               "fallen": int(self.fallen),
               "roll_deg": sample["sim_roll"], "pitch_deg": sample["sim_pitch"],
               "normal_L_N": sample["sim_normal_L_N"], "normal_R_N": sample["sim_normal_R_N"]}
        for i, j in enumerate(JOINTS):
            row.update({f"tau_{j}_Nm": float(torque[i]),
                        f"tau_{j}_kgfcm": float(torque[i] / KGFCM_TO_NM),
                        f"velocity_{j}_deg_s": float(np.rad2deg(velocity[i])),
                        f"error_{j}_deg": float(error[i]),
                        f"power_{j}_W": float(torque[i] * velocity[i])})
        if not all(math.isfinite(v) for v in row.values()):
            raise ValueError(f"non-finite simulation at {t_ms} ms")
        mujoco.mj_step(self.model, self.data)
        self.steps += 1
        return row


def summarize(rows, mode):
    active = [r for r in rows if r["state"] == 4]
    supported = [r for r in active if r["ground_valid"]]
    demand = [r for r in supported if r["tracking_valid"]]
    selected = demand if mode == "ideal" else supported
    result = {"meaning": "estimated tracking demand" if mode == "ideal" else "BAM delivered torque",
              "samples": len(rows), "stepping_samples": len(active),
              "supported_stepping_samples": len(supported),
              "supported_tracking_samples": len(demand),
              "selected_samples": len(selected), "dt_ms": PHYSICS_MS,
              "first_support_failure_ms": next((r["t_ms"] for r in rows if not r["ground_valid"]), None),
              "first_fall_ms": next((r["t_ms"] for r in rows if r["fallen"]), None),
              "selected_stepping_fraction": len(selected) / len(active) if active else 0,
              "status": ("no_valid_stepping_samples" if not selected else
                         "conditional_estimate" if len(selected) >= .9 * len(active) else
                         "insufficient_valid_coverage"),
              "joints": {}}
    for j in JOINTS:
        values = np.array([r[f"tau_{j}_Nm"] for r in selected])
        if not values.size:
            result["joints"][j] = None
            continue
        rms = float(np.sqrt(np.mean(values ** 2)))
        peak = float(np.max(np.abs(values)))
        result["joints"][j] = {"peak_Nm": peak, "rms_Nm": rms,
                               "peak_kgfcm": peak / KGFCM_TO_NM,
                               "rms_kgfcm": rms / KGFCM_TO_NM,
                               "above_rated_ms": int(np.sum(np.abs(values) > RATED_NM)) * PHYSICS_MS,
                               "above_stall_ms": int(np.sum(np.abs(values) > STALL_NM)) * PHYSICS_MS,
                               "max_tracking_error_deg": max(abs(r[f"error_{j}_deg"]) for r in selected),
                               "phase_peak_Nm": {
                                   str(phase): max(abs(r[f"tau_{j}_Nm"]) for r in selected if r["phase"] == phase)
                                   for phase in sorted({r["phase"] for r in selected})}}
    return result


def analyze(sim, records, max_error_deg=3.0, tilt_limit_deg=20.0, time_scale=1.0):
    if len(records) < 2:
        raise ValueError("analysis window needs at least two records")
    times = np.array([float(r["t_ms"]) for r in records])
    times -= times[0]
    times *= time_scale
    if len(times) < 2 or not np.isfinite(times).all() or np.any(np.diff(times) <= 0):
        raise ValueError("need at least two increasing finite timestamps")
    goals = np.array([angles_deg(r, "cmd") for r in records])
    if not np.isfinite(goals).all():
        raise ValueError("command angles must be finite")
    first = records[0]
    orientation = [float(first["roll"]), float(first["pitch"])]
    if not all(map(math.isfinite, orientation)):
        raise ValueError("initial orientation must be finite")
    # Both modes start at the first target. This isolates the commanded trajectory
    # from initial hardware encoder error; it is a scenario, not exact hardware replay.
    sim.reset(np.deg2rad(goals[0]), *orientation)
    sim.fallen = False
    output = []
    i = 0
    for t in np.arange(0, times[-1], PHYSICS_MS):
        while i + 1 < len(times) and times[i + 1] <= t + 1e-7:
            i += 1
        goal = goals[i]
        # BAM uses the transmitted held target. Ideal estimates the underlying
        # trajectory by linear interpolation, avoiding artificial position jumps
        # being mistaken for required gait acceleration.
        if sim.mode == "ideal" and i + 1 < len(times):
            u = (t - times[i]) / (times[i + 1] - times[i])
            goal = goals[i] * (1 - u) + goals[i + 1] * u
        state = int(records[i]["state"])
        sim.set_goal(np.deg2rad(goal), state != 0)
        phase = int(records[i].get("phase", -1))
        swing = int(records[i].get("swing", -1))
        output.append(sim.physics_sample(float(t), goal, state, phase, swing, max_error_deg, tilt_limit_deg))
    return output


def positive(value):
    value = float(value)
    if not math.isfinite(value) or value <= 0:
        raise argparse.ArgumentTypeError("must be finite and positive")
    return value


def nonnegative(value):
    value = float(value)
    if not math.isfinite(value) or value < 0:
        raise argparse.ArgumentTypeError("must be finite and nonnegative")
    return value


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--replay", type=Path, required=True)
    p.add_argument("--model-dir", type=Path, default=MODEL_DIR)
    p.add_argument("--mode", choices=("bam", "ideal"), default="bam")
    p.add_argument("--capture-index", type=int, default=0, help="zero-based TIMING capture index")
    p.add_argument("--initial-roll", type=float)
    p.add_argument("--initial-pitch", type=float)
    p.add_argument("--total-mass", type=positive, help="uniform mass/inertia scaling scenario, kg")
    p.add_argument("--kp", type=positive, default=200.0)
    p.add_argument("--kv", type=positive, default=2.0)
    p.add_argument("--armature-kg-m2", type=nonnegative,
                   help="override reflected rotor inertia for sensitivity analysis; default BAM preset")
    p.add_argument("--max-error-deg", type=positive, default=3.0)
    p.add_argument("--tilt-limit-deg", type=positive, default=20.0)
    p.add_argument("--start-ms", type=float, default=0.0, help="reset scenario at this capture-relative time")
    p.add_argument("--duration-ms", type=positive)
    p.add_argument("--time-scale", type=positive, default=1.0,
                   help="stretch the entire command timeline; 2 doubles rise/fall/hold/settle")
    p.add_argument("--output", type=Path, required=True, help="2 ms physics CSV; adjacent .json is summary")
    # Useful for standalone staged verification; normal checkout resolves it automatically.
    p.add_argument("--timing-parser", type=Path, help=argparse.SUPPRESS)
    a = p.parse_args()
    try:
        if a.output.suffix.lower() != ".csv":
            raise ValueError("--output must have a .csv extension; summary uses the adjacent .json")
        if not math.isfinite(a.start_ms) or a.start_ms < 0:
            raise ValueError("--start-ms must be finite and nonnegative")
        if a.replay.resolve() in (a.output.resolve(), a.output.with_suffix('.json').resolve()):
            raise ValueError("output must not overwrite the input capture")
        rows, meta = read_input(a.replay, a.capture_index, a.timing_parser, a.initial_roll, a.initial_pitch)
        t0 = float(rows[0]["t_ms"])
        rows = [r for r in rows if float(r["t_ms"]) - t0 >= a.start_ms and
                (a.duration_ms is None or float(r["t_ms"]) - t0 <= a.start_ms + a.duration_ms)]
        sim = TorqueReplay(a.model_dir, a.mode, a.total_mass, a.kp, a.kv, a.armature_kg_m2)
        samples = analyze(sim, rows, a.max_error_deg, a.tilt_limit_deg, a.time_scale)
        result = {"input": str(a.replay.resolve()), "capture": meta, "mode": a.mode,
                  "mujoco_version": mujoco.__version__, "model_dir": str(a.model_dir.resolve()),
                  "integrator": "implicitfast", "contact_iterations": int(sim.model.opt.iterations),
                  "original_mass_kg": sim.original_mass,
                  "scenario_mass_kg": float(sim.model.body_mass.sum()),
                  "mass_scale": sim.mass_scale, "ideal_kp": a.kp, "ideal_kv": a.kv,
                  "max_error_deg": a.max_error_deg, "tilt_limit_deg": a.tilt_limit_deg,
                  "start_ms": a.start_ms, "duration_ms": a.duration_ms, "time_scale": a.time_scale,
                  "rotor_inertia_kg_m2": sim.model.dof_armature[sim.ids].tolist(),
                  "armature_override_kg_m2": a.armature_kg_m2,
                  "assumptions": ["free torso, floor contacts; no operator/harness support",
                                  "initial joints = first command, initial velocities = zero",
                                  "uniform mass and inertia scaling; uncalibrated mass distribution",
                                  "BAM held targets; ideal linearly interpolated targets",
                                  "BAM rotor inertia in both modes; ideal uses MJCF frictionloss",
                                  "rated/stall references at 7.4 V are not a speed-dependent torque envelope",
                                  "RMS torque is descriptive; not a manufacturer thermal certification",
                                  "phase 1 = lift/hold, phase 2 = lower/settle for TIMING captures",
                                  "support/tracking checks are necessary, not proof of feasible walking"],
                  **summarize(samples, a.mode)}
        a.output.parent.mkdir(parents=True, exist_ok=True)
        with a.output.open("w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=list(samples[0]))
            w.writeheader()
            w.writerows(samples)
        a.output.with_suffix(".json").write_text(json.dumps(result, indent=2, allow_nan=False) + "\n")
        print(f"{a.mode}: mass={result['scenario_mass_kg']:.5f} kg; {result['meaning']}")
        print(f"Stepping supported/tracking/all: {result['supported_stepping_samples']}/"
              f"{result['supported_tracking_samples']}/{result['stepping_samples']} physics samples")
        print(f"Status: {result['status']}; first support failure={result['first_support_failure_ms']} ms")
        for j, s in result["joints"].items():
            if s:
                print(f"  {j}: peak={s['peak_Nm']:.3f} Nm ({s['peak_kgfcm']:.2f} kgfcm), "
                      f"rms={s['rms_Nm']:.3f} Nm; above rated={s['above_rated_ms']} ms")
        print(f"Saved {a.output} and {a.output.with_suffix('.json')}")
    except (OSError, ValueError, IndexError) as e:
        p.exit(1, f"Torque analysis error: {e}\n")


if __name__ == "__main__":
    main()
