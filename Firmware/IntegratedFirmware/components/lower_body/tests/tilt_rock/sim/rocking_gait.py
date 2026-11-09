"""Yangpaca rocking-gait sketch in MuJoCo (URDF-derived MJCF, 2.375 kg).

Lateral clock = whole-body rocking onto the stance foot's outer edge,
driven by a leg-length difference; sagittal stride is kinematic on top.
Event-based phases use torso roll (IMU stand-in); time is only a timeout.
"""
import math, pathlib, tempfile, xml.etree.ElementTree as ET
from collections import deque
from dataclasses import dataclass, field
import numpy as np
import mujoco

# Repo layout: Firmware/IntegratedFirmware/components/lower_body/tests/tilt_rock/sim/<this file>
_HERE = pathlib.Path(__file__).resolve()
MD = (_HERE.parent / "model") if (_HERE.parent / "model").exists() else _HERE.parents[6] / "Simulation" / "Yangpaca"
MODEL_TO_ROBOT = np.array([[0.0, -1.0, 0.0], [1.0, 0.0, 0.0], [0.0, 0.0, 1.0]])
LEGS = ["l_hip_roll", "l_hip_pitch", "l_knee_pitch", "l_ankle_pitch",
        "r_hip_roll", "r_hip_pitch", "r_knee_pitch", "r_ankle_pitch"]
THIGH, CALF = 68.0, 70.431           # mm, tilt_config.h
D = math.radians


def load_model(servo_kp=50.0, torque_limit=2.9, bam=True):
    """bam=True: leg actuators become torque motors driven by BAM feetech_sts3215_7_4V/m6
    (same conversion as tilt_rock/sim/run.py). bam=False: ideal MJCF position servos."""
    sc = ET.parse(MD / "scene.xml"); rb = ET.parse(MD / "yangpaca.xml")
    if bam:
        acts = rb.find("actuator")
        for i, a in enumerate(list(acts)):
            if a.attrib["name"] in LEGS:
                acts.remove(a); acts.insert(i, ET.Element("motor", name=a.attrib["name"], joint=a.attrib["name"], gear="1"))
    c = rb.find("compiler"); c.set("meshdir", str((MD / c.attrib["meshdir"]).resolve()))
    rb.find(".//default[@class='collision']/geom").attrib.update(contype="1", conaffinity="0")
    sc.find(".//geom[@name='floor']").attrib.update(contype="0", conaffinity="1")
    gl = sc.find("visual/global"); gl.attrib.update(offwidth="1920", offheight="1080")
    td = pathlib.Path(tempfile.mkdtemp()); sc.write(td / "scene.xml"); rb.write(td / "yangpaca.xml")
    m = mujoco.MjModel.from_xml_path(str(td / "scene.xml"))
    m.opt.timestep = 0.002
    for n in LEGS if not bam else []:
        a = m.actuator(n).id
        m.actuator_gainprm[a, 0] = servo_kp; m.actuator_biasprm[a, 1] = -servo_kp
        m.actuator_forcelimited[a] = 1; m.actuator_forcerange[a] = [-torque_limit, torque_limit]
    return m


def leg_ik(x, z, sole_pitch=0.0):
    """Ankle-axis target (x fwd, z up) relative to hip-pitch axis, mm -> (hip, knee, ankle).
    Reversed-knee branch matching stand [hip +20, knee -40, ankle +20]."""
    dist = min(math.hypot(x, z), THIGH + CALF - 1e-3)
    g = math.acos(max(-1.0, min(1.0, (dist**2 - THIGH**2 - CALF**2) / (2 * THIGH * CALF))))
    psi = math.atan2(x, -z)
    t1 = psi - math.atan2(CALF * math.sin(g), THIGH + CALF * math.cos(g))
    hip, knee = -t1, -g
    return hip, knee, -(hip + knee) + sole_pitch


STAND = leg_ik(*(lambda h, k: (THIGH * math.sin(-h) + CALF * math.sin(-(h + k)),
                               -(THIGH * math.cos(h) + CALF * math.cos(h + k))))(D(20), D(-40)))
STAND_X, STAND_Z = (THIGH * math.sin(-D(20)) + CALF * math.sin(D(20)),
                    -(THIGH * math.cos(D(20)) + CALF * math.cos(D(20))))


@dataclass
class GaitParams:
    push_ext: float = 6.0      # mm, extend the swing-side leg to tilt the body over
    push_sink: float = 6.0     # mm, shorten the stance leg at the same time
    t_push: float = 0.06       # s
    roll_trig: float = 2.0     # deg toward stance -> start swing
    lift: float = 18.0         # mm, swing retraction
    t_lift: float = 0.08
    stride: float = 0.0        # mm, swing foot advance (stance sweeps back by the same)
    t_swing_min: float = 0.10  # s after lift before landing may start
    roll_land: float = 2.5     # deg: land when returning roll drops below this (land_mode='level')
    land_mode: str = 'peak'    # 'peak': start landing once roll falls land_drop below its peak
    land_drop: float = 0.5
    rate_land: float = 0.0     # deg/s ('rate' mode): land when roll rate toward stance falls below this
    t_land: float = 0.06
    t_dsp: float = 0.04
    timeout: float = 0.6
    hip_roll_swing: float = 0.0  # deg, swing hip roll (+ = foot outward)
    delay: float = 0.04        # s servo command latency (measured ~40 ms)
    vmax: float = D(400)       # rad/s command rate limit (upper-layer limiter)
    roll_target: float = 0.0   # deg; >0 enables step-to-step push regulation
    k_push: float = 1.0        # mm of push per deg of peak-roll error
    push_max: float = 8.0


def _ms(seconds):
    return int(round(seconds * 1000))


class RockingGait:
    """Phases per step: PUSH -> SWING -> LAND -> DSP, then mirror.

    Time is handled in integer milliseconds so the firmware port
    (tests/sim2real/main/RockingStepper.cpp) makes identical phase decisions.
    """
    def __init__(self, p: GaitParams, start_stance="L"):
        self.p = p; self.stance = start_stance; self.phase = "SETTLE"; self.t0 = 0
        self.legs = {"L": [STAND_X, STAND_Z, 0.0], "R": [STAND_X, STAND_Z, 0.0]}  # x, z, hip_roll
        self.from_ = None; self.to = None; self.T = 1; self.tm = 0; self.steps = 0; self.log = []
        self.peak = 0.0; self.push_now = p.push_ext; self.peaks = []

    def _move(self, t, targets, T):
        self.from_ = {k: list(v) for k, v in self.legs.items()}; self.to = targets; self.T = max(1, T); self.tm = t

    def _interp(self, t):
        if self.to is None: return
        s = min(1.0, (t - self.tm) / self.T); s = s**3 * (10 - 15 * s + 6 * s * s)
        for k in self.legs:
            self.legs[k] = [a + (b - a) * s for a, b in zip(self.from_[k], self.to[k])]

    def _enter(self, ph, t):
        self.phase, self.t0 = ph, t; self.log.append((t / 1000, ph, self.stance))

    def update(self, t, roll_deg, rate_dps=None):
        """t in seconds (rounded to ms). roll_deg > 0 = left side down (body tilted onto the left foot)."""
        t = _ms(t)
        p = self.p; st = self.stance; sw = "R" if st == "L" else "L"
        toward = roll_deg if st == "L" else -roll_deg      # tilt toward stance foot
        trate = None if rate_dps is None else (rate_dps if st == "L" else -rate_dps)
        el = t - self.t0
        if self.phase in ("PUSH", "SWING", "LAND"): self.peak = max(self.peak, toward)
        if self.phase == "SETTLE":
            if el > 500: self._enter("PUSH", t); self._push(t)
        elif self.phase == "PUSH":
            if toward > p.roll_trig or el > _ms(p.timeout):
                self._enter("SWING", t)
                tgt = {k: list(v) for k, v in self.legs.items()}
                tgt[sw] = [STAND_X + p.stride / 2, STAND_Z + p.lift, D(p.hip_roll_swing) * (1 if sw == "L" else -1)]
                tgt[st] = [STAND_X - p.stride / 2, STAND_Z, 0.0]   # stance back to nominal height + sweep
                self._move(t, tgt, _ms(p.t_lift))
        elif self.phase == "SWING":
            if p.land_mode == 'rate' and trate is not None: cond = trate < p.rate_land
            elif p.land_mode == 'level': cond = toward < p.roll_land
            else: cond = self.peak - toward > p.land_drop
            if (el > _ms(p.t_swing_min) and cond) or el > _ms(p.timeout):
                self._enter("LAND", t)
                tgt = {k: list(v) for k, v in self.legs.items()}
                tgt[sw] = [STAND_X + p.stride / 2, STAND_Z, 0.0]
                self._move(t, tgt, _ms(p.t_land))
        elif self.phase == "LAND":
            if el > _ms(p.t_land):
                self._enter("DSP", t)
        elif self.phase == "DSP":
            if el > _ms(p.t_dsp):
                self.stance = sw; self.steps += 1
                self.peaks.append(self.peak)
                if p.roll_target > 0:
                    self.push_now = min(p.push_max, max(0.0, self.push_now + p.k_push * (p.roll_target - self.peak)))
                self.peak = 0.0
                self._enter("PUSH", t); self._push(t)
        self._interp(t)

    def _push(self, t):
        p = self.p; st = self.stance; sw = "R" if st == "L" else "L"
        tgt = {k: list(v) for k, v in self.legs.items()}
        tgt[sw][1] = STAND_Z - self.push_now   # longer
        tgt[st][1] = STAND_Z + p.push_sink     # shorter
        self._move(t, tgt, _ms(p.t_push))

    def joints(self):
        q = []
        for k in ("L", "R"):
            x, z, hr = self.legs[k]
            q += [hr, *leg_ik(x, z)]
        return np.array(q)


class Sim:
    def __init__(self, params: GaitParams, model=None, bam=True, imu_filter=True):
        self.m = model or load_model(bam=bam); self.d = mujoco.MjData(self.m); self.p = params
        self.bam = None
        if self.m.actuator_trntype is not None and self.m.actuator_biastype[self.m.actuator(LEGS[0]).id] == 0:
            from bam.model import load_model as bam_load
            from bam.mujoco import MujocoController
            self.bam = MujocoController(model=bam_load(motor_name="feetech_sts3215_7_4V", model="m6"),
                                        actuator=LEGS, mujoco_model=self.m, mujoco_data=self.d)
        self.imu_filter = imu_filter; self.imu_site = self.m.site("imu").id
        self.qa = [self.m.joint(n).qposadr[0] for n in LEGS]
        self.act = [self.m.actuator(n).id for n in LEGS]
        self.root = self.m.joint("torso_assembly_freejoint").qposadr[0]
        self.pads = {}
        for s in "lr":
            mid = self.m.mesh(f"foot_pad_{s}").id
            self.pads[s] = int(np.flatnonzero((self.m.geom_type == mujoco.mjtGeom.mjGEOM_MESH) &
                                              (self.m.geom_dataid == mid) & (self.m.geom_contype != 0))[0])
        self.gait = RockingGait(params)
        self.reset()

    def restart(self):
        self.gait = RockingGait(self.p); self.reset()

    def padz(self, s):
        g = self.pads[s]; mid = self.m.geom_dataid[g]; a = self.m.mesh_vertadr[mid]
        v = self.m.mesh_vert[a:a + self.m.mesh_vertnum[mid]]
        return (self.d.geom_xpos[g] + v @ self.d.geom_xmat[g].reshape(3, 3).T)[:, 2].min()

    def reset(self):
        m, d = self.m, self.d; mujoco.mj_resetData(m, d)
        q0 = self.gait.joints(); d.qpos[self.qa] = q0; d.ctrl[self.act] = q0
        mujoco.mju_mat2Quat(d.qpos[self.root + 3:self.root + 7], MODEL_TO_ROBOT.ravel())
        mujoco.mj_forward(m, d); d.qpos[self.root + 2] -= min(self.padz("l"), self.padz("r")) - 0.0005
        mujoco.mj_forward(m, d)
        self.buf = deque(); self.cmd = q0.copy(); self._k = 0
        self.roll_est = None
        if self.bam is not None:
            self.bam.reset()
            for n, q in zip(LEGS, q0): self.bam.set_q_target(n, float(q))

    def rpy(self):
        R = self.d.xmat[1].reshape(3, 3) @ MODEL_TO_ROBOT.T
        roll = math.degrees(math.atan2(R[2, 1], R[2, 2]))
        pitch = math.degrees(math.asin(-max(-1, min(1, R[2, 0]))))
        return roll, pitch

    def imu_roll(self, true_roll_deg):
        if not self.imu_filter:
            self.gyro_dps = None; return true_roll_deg
        m, d = self.m, self.d
        mujoco.mj_rnePostConstraint(m, d)
        Rrw = d.xmat[1].reshape(3, 3) @ MODEL_TO_ROBOT.T          # robot -> world
        v6 = np.empty(6); mujoco.mj_objectVelocity(m, d, mujoco.mjtObj.mjOBJ_SITE, self.imu_site, v6, 0)
        a6 = np.empty(6); mujoco.mj_objectAcceleration(m, d, mujoco.mjtObj.mjOBJ_SITE, self.imu_site, a6, 0)
        gyro = Rrw.T @ v6[:3]
        f = Rrw.T @ (a6[3:] - m.opt.gravity)                       # specific force (accelerometer)
        acc_roll = math.degrees(math.atan2(f[1], f[2])); self.gyro_dps = math.degrees(gyro[0])
        if self.roll_est is None: self.roll_est = acc_roll
        self.roll_est = 0.98 * (self.roll_est + math.degrees(gyro[0]) * 0.01) + 0.02 * acc_roll
        return self.roll_est

    def control(self):
        """100 Hz upper-layer update: gait -> rate limit -> 40 ms latency buffer."""
        m, d, p = self.m, self.d, self.p
        roll, pitch = self.rpy()
        r_imu = self.imu_roll(roll)
        rate = None if getattr(self, "gyro_dps", None) is None else -self.gyro_dps
        self.gait.update(d.time, -r_imu, rate)        # +roll in robot frame = left side up
        tgt = self.gait.joints()
        step = p.vmax * 0.01
        self.cmd = self.cmd + np.clip(tgt - self.cmd, -step, step)
        self.buf.append((d.time + p.delay, self.cmd.copy()))
        rec = dict(t=d.time, roll=-roll, roll_imu=-(self.roll_est if self.roll_est is not None else roll), pitch=pitch, zl=self.padz("l") * 1000, zr=self.padz("r") * 1000,
                   x=d.subtree_com[1][0] * 1000, phase=self.gait.phase, stance=self.gait.stance, steps=self.gait.steps)
        if abs(roll) > 35 or abs(pitch) > 35: rec["fell"] = True
        return rec

    def step(self):
        """One 2 ms physics step; returns a record on control ticks, else None."""
        d = self.d; rec = None
        if self._k % 5 == 0: rec = self.control()
        while self.buf and self.buf[0][0] <= d.time + 1e-9:
            q = self.buf.popleft()[1]
            if self.bam is not None:
                for n, v in zip(LEGS, q): self.bam.set_q_target(n, float(v))
            else:
                d.ctrl[self.act] = q
        if self.bam is not None: self.bam.update()
        mujoco.mj_step(self.m, d); self._k += 1
        return rec

    def run(self, T, on_frame=None, fps=50):
        rec = []; nfr = int(round(1 / fps / self.m.opt.timestep))
        while self.d.time < T:
            if self._k % nfr == 0 and on_frame and rec: on_frame(self, rec[-1])
            r = self.step()
            if r:
                rec.append(r)
                if r.get("fell"): break
        return rec


# Defaults from the 2026-11-09 sweep with BAM feetech_sts3215_7_4V/m6 servos, 40 ms command latency
# and the firmware complementary filter (alpha 0.98) on a simulated MPU6050. Landing is triggered by the
# raw gyro roll rate (the filtered roll lags too much). Stable for 10 s at stride 0/15/30 mm,
# latency 30-50 ms, friction 0.6-1.0; stride 30 mm shows +-10-15 deg pitch wobble.
BASE = dict(push_ext=4, push_sink=0, roll_trig=1.0, lift=10, t_lift=0.08, t_swing_min=0.0, t_dsp=0.0,
            roll_target=4.5, k_push=0.5, land_mode="rate", rate_land=-15.0)
