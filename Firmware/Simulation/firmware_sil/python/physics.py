"""MuJoCo plant. No reimplementation of firmware control or mode logic."""
import math
from pathlib import Path
from tempfile import TemporaryDirectory
import xml.etree.ElementTree as ET
import mujoco
import numpy as np
import yaml
from bam.model import load_model
from bam.mujoco import MujocoController

MODEL_TO_ROBOT = np.array([[0., -1., 0.], [1., 0., 0.], [0., 0., 1.]])
LEGS = ["l_hip_roll", "l_hip_pitch", "l_knee_pitch", "l_ankle_pitch",
        "r_hip_roll", "r_hip_pitch", "r_knee_pitch", "r_ankle_pitch"]
DT = .002

def load_scene(directory, active_legs=LEGS):
    # Same collision exclusions and BAM motor conversion as tilt_rock/sim/run.py.
    directory = Path(directory)
    scene = ET.parse(directory / "scene.xml");robot = ET.parse(directory / "yangpaca.xml")
    compiler = robot.find("compiler")
    compiler.set("meshdir", str((directory / compiler.attrib["meshdir"]).resolve()))
    robot.find(".//default[@class='collision']/geom").attrib.update(contype="1", conaffinity="0")
    scene.find(".//geom[@name='floor']").attrib.update(contype="0", conaffinity="1")
    actuators = robot.find("actuator")
    for index, node in enumerate(list(actuators)):
        if node.attrib.get("name") in LEGS:
            actuators.remove(node)
            name = node.attrib["name"]
            if name in active_legs:
                actuators.insert(index, ET.Element("motor", name=name, joint=node.attrib["joint"], gear="1"))
    # With the hinge removed, each hip-roll link is rigid at its authored
    # zero-angle transform. The link bodies, geoms and inertias stay in the model.
    for body in robot.iter("body"):
        for joint in body.findall("joint"):
            if joint.get("name") in LEGS and joint.get("name") not in active_legs:
                body.remove(joint)
    # A disabled mocap weld is a visible fixture for the :lift/:shake commands.
    ET.SubElement(scene.find("worldbody"), "body", name="sil_hand", mocap="true", pos="0 0 1")
    equality = scene.find("equality")
    if equality is None: equality = ET.SubElement(scene.getroot(), "equality")
    ET.SubElement(equality, "weld", name="sil_lift", body1="sil_hand", body2="torso_assembly", active="false", relpose="0 0 0 1 0 0 0", solref="0.01 1")
    with TemporaryDirectory(prefix="yangpaca-sil-xml-") as tmp:
        scene.write(Path(tmp) / "scene.xml");robot.write(Path(tmp) / "yangpaca.xml")
        model = mujoco.MjModel.from_xml_path(str(Path(tmp) / "scene.xml"))
    if not math.isclose(model.opt.timestep, DT): raise ValueError("scene must have 2ms timestep")
    return model

def pwm_to_joint(channel, mapping):
    pulse_us = channel.duty / (1 << 14) / channel.frequency_hz * 1e6
    servo_deg = (pulse_us - mapping["min_us"]) * 180 / (mapping["max_us"] - mapping["min_us"])
    return math.radians(mapping["sign"] * mapping["scale"] * (servo_deg - mapping["neutral_servo_deg"]))

class Plant:
    def __init__(self, directory, mapping, bridge, initial="sit"):
        self.bridge = bridge
        self.active_joints = bridge.active_joints
        active_legs = [LEGS[j] for j in self.active_joints]
        self.model = load_scene(directory, active_legs)
        self.data = mujoco.MjData(self.model)
        self.bam_model = load_model(motor_name="feetech_sts3215_7_4V", model="m6")
        self.bam = MujocoController(self.bam_model, active_legs, self.model, self.data)
        config = yaml.safe_load(Path(mapping).read_text());self.upper = config["joints"];self.speeds = config["servo_speed_deg_s"]
        self.upper_names = list(self.upper);self.upper_ids = np.array([self.model.actuator(n).id for n in self.upper])
        self.upper_q = np.array([int(self.model.joint(n).qposadr[0]) for n in self.upper])
        self.upper_goal = np.zeros(7);self.upper_enabled = np.zeros(7, bool)
        self.base_gain = self.model.actuator_gainprm[self.upper_ids].copy()
        self.base_bias = self.model.actuator_biasprm[self.upper_ids].copy()
        self.root = int(self.model.joint("torso_assembly_freejoint").qposadr[0])
        self.root_dof = int(self.model.joint("torso_assembly_freejoint").dofadr[0])
        self.torso = self.model.body("torso_assembly").id;self.site = self.model.site("imu").id
        self.floor = self.model.geom("floor").id
        self.weld = self.model.equality("sil_lift").id;self.mocap = int(self.model.body("sil_hand").mocapid[0])
        self.pad_ids = {}
        for side in ("l", "r"):
            mesh = self.model.mesh(f"foot_pad_{side}").id
            ids = np.flatnonzero((self.model.geom_type == mujoco.mjtGeom.mjGEOM_MESH) & (self.model.geom_dataid == mesh) & (self.model.geom_contype != 0))
            if len(ids) != 1: raise ValueError(f"invalid foot pad {side}")
            self.pad_ids[side] = int(ids[0])
        self.clipped = set();self.held = False;self.shaking = False;self.push_until = 0;self.push_force = np.zeros(3)
        self.reset(initial)
    def orientation(self, roll=0, pitch=0):
        r, p = np.deg2rad([roll, pitch]) / 2
        quat = np.array([math.cos(r)*math.cos(p), math.sin(r)*math.cos(p), math.cos(r)*math.sin(p), -math.sin(r)*math.sin(p)])
        mat = np.empty(9);mujoco.mju_quat2Mat(mat, quat)
        model_to_world = mat.reshape(3, 3) @ MODEL_TO_ROBOT
        result = np.empty(4);mujoco.mju_mat2Quat(result, model_to_world.ravel());return result
    def lowest(self, ids):
        minimum = math.inf
        for gid in ids:
            if self.model.geom_type[gid] == mujoco.mjtGeom.mjGEOM_MESH:
                mesh = self.model.geom_dataid[gid];start = self.model.mesh_vertadr[mesh];end = start + self.model.mesh_vertnum[mesh]
                z = self.data.geom_xpos[gid, 2] + np.min(self.model.mesh_vert[start:end] @ self.data.geom_xmat[gid, 6:9])
            else:
                continue
            minimum = min(minimum, z)
        return minimum
    def floor_align(self, all_links=False):
        ids = np.flatnonzero(self.model.geom_contype) if all_links else list(self.pad_ids.values())
        self.data.qpos[self.root + 2] += self.data.geom_xpos[self.floor, 2] - self.lowest(ids)
        mujoco.mj_forward(self.model, self.data)
    def reset(self, posture="sit"):
        if posture not in ("sit", "stand"): raise ValueError("reset posture: sit or stand")
        previous_time = self.data.time
        mujoco.mj_resetData(self.model, self.data);self.data.time = previous_time
        self.data.qpos[self.bam.qpos_indexes] = self.bridge.stand[self.active_joints]
        if posture == "sit":
            # Fold both pitch chains; passive floor contact, no balancing fixture.
            self.data.qpos[self.bam.qpos_indexes] = np.deg2rad([0, 40, -80, 40, 0, 40, -80, 40])[self.active_joints]
        self.data.qpos[self.root + 3:self.root + 7] = self.orientation()
        mujoco.mj_forward(self.model, self.data);self.floor_align(all_links=True)
        self.bam.reset();self.upper_goal[:] = self.data.qpos[self.upper_q]
        self.data.eq_active[self.weld] = False;self.held = self.shaking = False
        self.send_sensors()
    def send_sensors(self):
        # MuJoCo sensors are SITE-local. Undo the site's mounting first; then
        # model frame -> robot frame exactly once (the imu site is already rotated).
        site_to_world = self.data.site_xmat[self.site].reshape(3, 3)
        model_to_world = self.data.xmat[self.torso].reshape(3, 3)
        site_to_robot = MODEL_TO_ROBOT @ model_to_world.T @ site_to_world
        self.force = site_to_robot @ self.data.sensor("imu_accel").data.copy()
        self.gyro = site_to_robot @ self.data.sensor("imu_gyro").data.copy()
        q, qd = self.leg_state()
        self.bridge.measurements(q, qd, self.force, self.gyro)
    def leg_state(self):
        q, qd = np.zeros(len(LEGS)), np.zeros(len(LEGS))
        q[self.active_joints] = self.data.qpos[self.bam.qpos_indexes]
        qd[self.active_joints] = self.data.qvel[self.bam.dof_indexes]
        return q, qd
    def step(self):
        target, torque, gain, self.reg85 = self.bridge.actuators()
        self.bam.q_target[:] = target[self.active_joints]
        # BAM's actual proportional parameter is kp; vector values give each
        # motor the firmware P(21)/32 ratio without changing the control algorithm.
        self.bam_model.actuator.kp = 32 * gain[self.active_joints]
        self.bam.update();self.data.ctrl[self.bam.act_indexes] *= torque[self.active_joints]
        channels = {p.pin: p for p in self.bridge.pwm()}
        for i, (name, config) in enumerate(self.upper.items()):
            pwm = channels.get(config["pin"]);enabled = bool(pwm and pwm.enabled and pwm.duty)
            self.upper_enabled[i] = enabled
            self.model.actuator_gainprm[self.upper_ids[i]] = self.base_gain[i] * enabled
            self.model.actuator_biasprm[self.upper_ids[i]] = self.base_bias[i] * enabled
            if enabled:
                desired = pwm_to_joint(pwm, config)
                bounds = self.model.joint(name).range
                clipped = float(np.clip(desired, *bounds))
                if desired != clipped and name not in self.clipped:
                    print(f"PWM_CLIPPED joint={name} requested={desired:.4f} range={bounds.tolist()}", flush=True);self.clipped.add(name)
                limit = math.radians(self.speeds[config["servo"]]) * DT
                self.upper_goal[i] += np.clip(clipped-self.upper_goal[i], -limit, limit)
                self.data.ctrl[self.upper_ids[i]] = self.upper_goal[i]
            else:
                self.upper_goal[i] = self.data.qpos[self.upper_q[i]]
        if self.held and self.shaking:
            t = self.data.time-self.lift_started
            self.data.mocap_pos[self.mocap] = self.lift_position + [0, .015*math.sin(2*math.pi*2*t), .01*math.sin(2*math.pi*3*t)]
            self.data.mocap_quat[self.mocap] = self.orientation(self.lift_roll+8*math.sin(2*math.pi*2*t), self.lift_pitch)
        self.data.xfrc_applied[self.torso, :3] = self.push_force if self.data.time < self.push_until else 0
        mujoco.mj_step(self.model, self.data)
        if not np.isfinite(self.data.qpos).all(): raise RuntimeError("MuJoCo produced non-finite state")
        self.send_sensors()
    def lift(self, height=.35, roll=70, pitch=0):
        if height < .05 or height > 2: raise ValueError("lift height must be 0.05..2m")
        self.lift_position = self.data.qpos[self.root:self.root+3].copy();self.lift_position[2] = height
        self.lift_roll, self.lift_pitch, self.lift_started = roll, pitch, self.data.time
        self.data.mocap_pos[self.mocap] = self.lift_position;self.data.mocap_quat[self.mocap] = self.orientation(roll, pitch)
        self.data.eq_active[self.weld] = True;self.held = True;self.shaking = False
        print(f"LIFT height={height} roll={roll} pitch={pitch}", flush=True)
    def place(self, posture="sit"):
        if posture == "sit":
            # User handling of the unpowered body: seat it level and fold the loose
            # legs, then RELEASE it. This resets physical state only, never firmware.
            self.reset("sit")
            print("PLACE seated level with passive folded legs; fixture released", flush=True)
            return
        if posture != "keep": raise ValueError("place [sit|keep]")
        self.data.qpos[self.root+3:self.root+7] = self.orientation();self.data.qvel[self.root_dof:self.root_dof+6] = 0
        self.data.eq_active[self.weld] = False;self.held = self.shaking = False
        mujoco.mj_forward(self.model, self.data);self.floor_align(all_links=True)
        print("PLACE released physical fixture (joint angles unchanged)", flush=True)
    def attitude(self):
        r = self.data.xmat[self.torso].reshape(3, 3) @ MODEL_TO_ROBOT.T
        return math.degrees(math.atan2(r[2, 1], r[2, 2])), math.degrees(math.atan2(-r[2, 0], math.hypot(r[0, 0], r[1, 0])))
    def sample(self):
        roll, pitch = self.attitude();normal = {"l": 0., "r": 0.};wrench = np.empty(6)
        for i in range(self.data.ncon):
            geoms = self.data.contact[i].geom
            if self.floor in geoms:
                for side, pad in self.pad_ids.items():
                    if pad in geoms:
                        mujoco.mj_contactForce(self.model, self.data, i, wrench);normal[side] += wrench[0]
        row = {"sim_s": self.data.time, "firmware_s": self.bridge.now(), "roll_deg": roll, "pitch_deg": pitch,
               "height_m": self.data.qpos[self.root+2], "x_m": self.data.qpos[self.root], "y_m": self.data.qpos[self.root+1],
               **{f"root_quat_{i}": float(self.data.qpos[self.root+3+i]) for i in range(4)}, "contact_L_N": normal["l"], "contact_R_N": normal["r"]}
        q, qd = self.leg_state()
        for j, name in enumerate(LEGS):
            row[f"target_{name}"] = self.bridge.target[j];row[f"q_{name}"] = q[j]
            row[f"qd_{name}"] = qd[j];row[f"reg85_{name}"] = self.reg85[j]
            row[f"torque_{name}"] = int(self.bridge.torque[j]);row[f"gain_{name}"] = float(self.bridge.gain[j])
        for i, name in enumerate(self.upper):
            row[f"target_{name}"] = self.upper_goal[i];row[f"q_{name}"] = self.data.qpos[self.upper_q[i]]
            row[f"enabled_{name}"] = int(self.upper_enabled[i])
        for i, axis in enumerate("xyz"):
            row[f"force_{axis}_m_s2"] = self.force[i];row[f"gyro_{axis}_rad_s"] = self.gyro[i]
        return row
