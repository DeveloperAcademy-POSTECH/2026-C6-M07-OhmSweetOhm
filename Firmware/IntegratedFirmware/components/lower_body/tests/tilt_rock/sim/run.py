"""Replay tilt_rock's 100 Hz console CSV with the BAM STS3215 model."""

import argparse
from contextlib import nullcontext
import csv
import math
from pathlib import Path
from tempfile import TemporaryDirectory
import time
import xml.etree.ElementTree as ET

from bam.model import load_model
from bam.mujoco import MujocoController
import mujoco
import numpy as np


HERE = Path(__file__).resolve().parent
MODEL_DIR = HERE.parents[5] / "Simulation" / "Yangpaca"
MOTOR = "feetech_sts3215_7_4V"
FRICTION_MODEL = "m6"
PHYSICS_MS = 2
# Yangpaca's model frame is +X left, -Y forward (see generate_robot_model.py).
MODEL_TO_ROBOT = np.array([[0.0, -1.0, 0.0], [1.0, 0.0, 0.0], [0.0, 0.0, 1.0]])
# Match the logical angle order in tilt_rock's CSV and firmware JointIndex.
JOINTS = {
    "LHR": "l_hip_roll",
    "LHP": "l_hip_pitch",
    "LKP": "l_knee_pitch",
    "LAP": "l_ankle_pitch",
    "RHR": "r_hip_roll",
    "RHP": "r_hip_pitch",
    "RKP": "r_knee_pitch",
    "RAP": "r_ankle_pitch",
}
UNARMED = 0
STEPPING = 4


def read_capture(path):
    """Read one contiguous capture, ignoring EVT and other monitor lines."""
    header = None
    records = []
    required = {"t_ms", "state", "roll", "pitch"} | {
        f"{prefix}_{joint}" for prefix in ("cmd", "meas") for joint in JOINTS
    }
    with path.open(encoding="utf-8-sig", errors="replace") as capture:
        for line_number, line in enumerate(capture, 1):
            _, marker, payload = line.partition("CSV,")
            if not marker:
                continue
            fields = next(csv.reader([payload.strip()]))
            if fields and fields[0] == "t_ms":
                if not required.issubset(fields) or len(set(fields)) != len(fields):
                    raise ValueError(f"line {line_number}: incompatible tilt_rock CSV header")
                if header is not None and header != fields:
                    raise ValueError(f"line {line_number}: CSV columns changed during capture")
                header = fields
                continue
            if header is None or len(fields) != len(header):
                raise ValueError(f"line {line_number}: missing header or incomplete CSV row")
            record = dict(zip(header, fields))
            stamp = int(record["t_ms"])
            if records and not 0 < stamp - int(records[-1]["t_ms"]) <= 100:
                raise ValueError(f"line {line_number}: capture has a timestamp reset or a gap over 100 ms")
            records.append(record)
    if len(records) < 2:
        raise ValueError("capture at least two CSV samples with the tilt_rock 'c' key")
    if int(records[0]["state"]) == UNARMED:
        raise ValueError("start the CSV capture after reaching STANDING ('o', then 's')")
    return header, records


def load_scene(model_dir):
    """Compile a temporary BAM scene while reusing the source collision meshes."""
    scene = ET.parse(model_dir / "scene.xml")
    robot = ET.parse(model_dir / "yangpaca.xml")
    compiler = robot.find("compiler")
    compiler.set("meshdir", str((model_dir / compiler.attrib["meshdir"]).resolve()))
    # The imported CAD collision hulls overlap in stand. Keep floor contacts
    # (including body-floor falls) and exclude contact between robot links.
    collision = robot.find(".//default[@class='collision']/geom")
    collision.attrib.update(contype="1", conaffinity="0")
    floor = scene.find(".//geom[@name='floor']")
    floor.attrib.update(contype="0", conaffinity="1")
    actuators = robot.find("actuator")
    converted = set()
    for index, actuator in enumerate(list(actuators)):
        name = actuator.attrib["name"]
        if name in JOINTS.values():
            if actuator.tag != "position" or actuator.attrib.get("joint") != name:
                raise ValueError(f"unexpected Yangpaca actuator definition for {name}")
            actuators.remove(actuator)
            actuators.insert(index, ET.Element("motor", name=name, joint=name, gear="1"))
            converted.add(name)
    if converted != set(JOINTS.values()):
        raise ValueError(f"missing Yangpaca actuators: {sorted(set(JOINTS.values()) - converted)}")
    with TemporaryDirectory(prefix="tilt-rock-bam-") as folder:
        folder = Path(folder)
        scene.write(folder / "scene.xml")
        robot.write(folder / "yangpaca.xml")
        model = mujoco.MjModel.from_xml_path(str(folder / "scene.xml"))
    if not math.isclose(model.opt.timestep, PHYSICS_MS / 1000):
        raise ValueError("tilt_rock replay requires a 2 ms MuJoCo timestep")
    return model


class Replay:
    def __init__(self, model_dir):
        self.model = load_scene(model_dir)
        self.data = mujoco.MjData(self.model)
        self.controller = MujocoController(
            model=load_model(motor_name=MOTOR, model=FRICTION_MODEL),
            actuator=list(JOINTS.values()),
            mujoco_model=self.model,
            mujoco_data=self.data,
        )
        self.root = int(self.model.joint("torso_assembly_freejoint").qposadr[0])
        self.floor = self.model.geom("floor").id
        self.pads = {}
        for side in ("l", "r"):
            mesh_id = self.model.mesh(f"foot_pad_{side}").id
            geom_ids = np.flatnonzero(
                (self.model.geom_type == mujoco.mjtGeom.mjGEOM_MESH)
                & (self.model.geom_dataid == mesh_id)
                & (self.model.geom_contype != 0)
            )
            if len(geom_ids) != 1:
                raise ValueError(f"expected one collision geom for foot_pad_{side}")
            self.pads[side] = int(geom_ids[0])
        self.steps = 0
        self.powered = True

    def reset(self, angles, roll, pitch):
        mujoco.mj_resetData(self.model, self.data)
        self.data.qpos[self.controller.qpos_indexes] = angles
        # ZYX convention with yaw=0. Use the same starting roll/pitch as the log.
        r, p = np.deg2rad([roll, pitch]) / 2
        cr, sr, cp, sp = math.cos(r), math.sin(r), math.cos(p), math.sin(p)
        robot_to_world = np.empty(9)
        mujoco.mju_quat2Mat(robot_to_world, np.array([cr * cp, sr * cp, cr * sp, -sr * sp]))
        model_to_world = robot_to_world.reshape(3, 3) @ MODEL_TO_ROBOT
        mujoco.mju_mat2Quat(self.data.qpos[self.root + 3:self.root + 7], model_to_world.ravel())
        mujoco.mj_forward(self.model, self.data)
        # Translate the free body so the lowest point of either pad meets the floor.
        lowest = math.inf
        for geom_id in self.pads.values():
            mesh_id = self.model.geom_dataid[geom_id]
            start = self.model.mesh_vertadr[mesh_id]
            end = start + self.model.mesh_vertnum[mesh_id]
            z_axis = self.data.geom_xmat[geom_id, 6:9]
            lowest = min(lowest, self.data.geom_xpos[geom_id, 2] +
                         np.min(self.model.mesh_vert[start:end] @ z_axis))
        self.data.qpos[self.root + 2] += self.data.geom_xpos[self.floor, 2] - lowest
        mujoco.mj_forward(self.model, self.data)
        self.controller.reset()
        self.steps = 0
        self.powered = True

    def set_goal(self, angles, powered):
        if powered != self.powered:
            self.controller.reset()
        self.powered = powered
        for joint, angle in zip(JOINTS.values(), angles):
            self.controller.set_q_target(joint, float(angle))

    def advance_to(self, elapsed_ms):
        # Hold the last target up to the first physics sample at or after this timestamp.
        target_steps = (elapsed_ms + PHYSICS_MS - 1) // PHYSICS_MS
        while self.steps < target_steps:
            self.controller.update()
            if not self.powered:
                self.data.ctrl[self.controller.act_indexes] = 0.0
            mujoco.mj_step(self.model, self.data)
            self.steps += 1
        expected_time = self.steps * PHYSICS_MS / 1000
        if not np.isfinite(self.data.qpos).all() or not math.isclose(self.data.time, expected_time):
            raise ValueError(f"MuJoCo state became invalid at {expected_time:.3f} s")

    def sample(self):
        rotation = np.empty(9)
        mujoco.mju_quat2Mat(rotation, self.data.qpos[self.root + 3:self.root + 7])
        robot_to_world = rotation.reshape(3, 3) @ MODEL_TO_ROBOT.T
        roll = math.atan2(robot_to_world[2, 1], robot_to_world[2, 2])
        pitch = math.atan2(-robot_to_world[2, 0],
                           math.hypot(robot_to_world[0, 0], robot_to_world[1, 0]))
        normal = {"l": 0.0, "r": 0.0}
        wrench = np.empty(6)
        for i in range(self.data.ncon):
            geoms = self.data.contact[i].geom
            if self.floor in geoms:
                for side, pad in self.pads.items():
                    if pad in geoms:
                        mujoco.mj_contactForce(self.model, self.data, i, wrench)
                        normal[side] += wrench[0]
        measured_deg = np.rad2deg(self.data.qpos[self.controller.qpos_indexes])
        return {
            "sim_t_ms": self.steps * PHYSICS_MS,
            **{f"sim_{joint}": angle for joint, angle in zip(JOINTS, measured_deg)},
            "sim_roll": math.degrees(roll),
            "sim_pitch": math.degrees(pitch),
            "sim_normal_L_N": normal["l"],
            "sim_normal_R_N": normal["r"],
        }


def angles_deg(record, prefix):
    return np.array([float(record[f"{prefix}_{name}"]) for name in JOINTS])


def run_capture(sim, records, viewer=None):
    t0 = int(records[0]["t_ms"])
    goals = np.array([angles_deg(row, "cmd") for row in records])
    measured = np.array([angles_deg(row, "meas") for row in records])
    if not np.isfinite(goals).all():
        raise ValueError("the capture contains non-finite command angles")
    roll, pitch = (float(records[0][name]) for name in ("roll", "pitch"))
    if not all(map(math.isfinite, (roll, pitch))):
        raise ValueError("initial roll/pitch must be finite")
    start_deg = np.where(np.isfinite(measured[0]), measured[0], goals[0])
    guard = viewer.lock if viewer else nullcontext
    with guard():
        sim.reset(np.deg2rad(start_deg), roll, pitch)
    wall_start = time.monotonic()
    output = []
    for row, goal in zip(records, goals):
        if viewer and not viewer.is_running():
            break
        elapsed = int(row["t_ms"]) - t0
        with guard():
            sim.advance_to(elapsed)
            output.append(row | sim.sample())
            sim.set_goal(np.deg2rad(goal), int(row["state"]) != UNARMED)
        if viewer:
            viewer.sync()
            time.sleep(max(0.0, wall_start + elapsed / 1000 - time.monotonic()))
    return output


def print_summary(rows):
    stepping = [row for row in rows if int(row["state"]) == STEPPING]
    samples = stepping or rows
    print(f"Replay: {len(rows)} samples, {rows[-1]['sim_t_ms']} ms")
    print("Mean absolute error vs hardware encoders (deg):")
    for joint in JOINTS:
        errors = [abs(row[f"sim_{joint}"] - float(row[f"meas_{joint}"])) for row in samples]
        valid = [error for error in errors if math.isfinite(error)]
        value = f"{np.mean(valid):.2f}" if valid else "no readback"
        print(f"  {joint}: {value}")
    for limit in (20, 35):
        crossing = next((row for row in rows if max(abs(row["sim_roll"]),
                         abs(row["sim_pitch"])) > limit), None)
        if crossing is not None:
            print(f"  {limit} deg crossed at {crossing['sim_t_ms']} ms "
                  f"(roll={crossing['sim_roll']:+.1f}, pitch={crossing['sim_pitch']:+.1f})")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument("--replay", type=Path, metavar="CAPTURE")
    modes.add_argument("--check-model", action="store_true")
    parser.add_argument("--model-dir", type=Path, default=MODEL_DIR)
    parser.add_argument("--output", type=Path, default=HERE / "results" / "replay.csv")
    parser.add_argument("--viewer", action="store_true")
    args = parser.parse_args()
    try:
        if args.replay is not None:
            if args.replay.resolve() == args.output.resolve():
                raise ValueError("--output must differ from the input capture")
            header, records = read_capture(args.replay)
        sim = Replay(args.model_dir)
        print(f"Yangpaca: {len(JOINTS)} BAM motors ({MOTOR}/{FRICTION_MODEL}), "
              f"MuJoCo {mujoco.__version__}, {PHYSICS_MS} ms timestep")
        if args.check_model:
            return
        if args.viewer:
            from mujoco import viewer
            with viewer.launch_passive(sim.model, sim.data) as window:
                rows = run_capture(sim, records, window)
        else:
            rows = run_capture(sim, records)
        if not rows:
            return
        args.output.parent.mkdir(parents=True, exist_ok=True)
        with args.output.open("w", newline="", encoding="utf-8") as result:
            writer = csv.DictWriter(result, fieldnames=header + list(sim.sample()))
            writer.writeheader()
            writer.writerows(rows)
        print_summary(rows)
        print(f"Saved {args.output}")
    except (OSError, ValueError, ET.ParseError) as exc:
        parser.exit(1, f"Replay error: {exc}\n")


if __name__ == "__main__":
    main()
