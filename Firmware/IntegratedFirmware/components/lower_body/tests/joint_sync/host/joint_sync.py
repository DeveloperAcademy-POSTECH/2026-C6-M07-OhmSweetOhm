"""Jog one Yangpaca STS3215 joint and replay the ESP's accepted targets."""

import argparse
import csv
import curses
from datetime import datetime
import math
from pathlib import Path
import sys
import time

import mujoco
import numpy as np

JOINT_NAMES = {
    11: "l_hip_roll",
    12: "l_hip_pitch",
    13: "l_knee_pitch",
    14: "l_ankle_pitch",
    21: "r_hip_roll",
    22: "r_hip_pitch",
    23: "r_knee_pitch",
    24: "r_ankle_pitch",
}
SERVO_IDS = tuple(JOINT_NAMES)
MODEL_DIR = (Path(__file__).resolve().parent / "../../../../../../Simulation/Yangpaca").resolve()
HEARTBEAT_S = 0.10
RESPONSE_TIMEOUT_S = 0.35
SPACE_REPEAT_GUARD_S = 0.75


class Models:
    def __init__(self, directory):
        spec = mujoco.MjSpec.from_file(str(directory / "scene.xml"))
        # Match a suspended bench setup, with the original XML kept on disk.
        spec.delete(spec.joint("torso_assembly_freejoint"))
        spec.option.disableflags |= int(mujoco.mjtDisableBit.mjDSBL_CONTACT)
        self.mjcf = spec.compile()
        self.urdf = mujoco.MjModel.from_xml_path(str(directory / "yangpaca.urdf"))
        self.sim = mujoco.MjData(self.mjcf)
        self.reference = mujoco.MjData(self.urdf)
        self.base_offset = self.mjcf.body("torso_assembly").pos.copy()
        self.epoch_us = None
        self.indices = {}
        for servo, name in JOINT_NAMES.items():
            dynamic = self.mjcf.joint(name)
            reference = self.urdf.joint(name)
            actuator = self.mjcf.actuator(name)
            if (
                dynamic.type[0] != mujoco.mjtJoint.mjJNT_HINGE
                or reference.type[0] != mujoco.mjtJoint.mjJNT_HINGE
                or actuator.trntype[0] != mujoco.mjtTrn.mjTRN_JOINT
                or actuator.trnid[0] != dynamic.id
                or not actuator.ctrllimited[0]
                or actuator.gear[0] != 1
            ):
                raise ValueError(f"Expected a unit-ratio position actuator and hinge for {name}")
            ranges = (dynamic.range, reference.range, actuator.ctrlrange)
            lower = math.ceil(max(bounds[0] for bounds in ranges) * 1_000_000)
            upper = math.floor(min(bounds[1] for bounds in ranges) * 1_000_000)
            if lower >= upper:
                raise ValueError(f"No common model range for {name}")
            self.indices[servo] = (dynamic.qposadr[0], reference.id, actuator.id, lower, upper)
        mujoco.mj_forward(self.mjcf, self.sim)
        mujoco.mj_forward(self.urdf, self.reference)

    def limits(self, servo):
        return self.indices[servo][3:]

    def sync_pose(self, angles):
        mujoco.mj_resetData(self.mjcf, self.sim)
        mujoco.mj_resetData(self.urdf, self.reference)
        for servo, angle in zip(SERVO_IDS, angles, strict=True):
            dynamic_index, reference_id, actuator_id, _, _ = self.indices[servo]
            self.sim.qpos[dynamic_index] = angle
            self.sim.ctrl[actuator_id] = angle
            self.reference.qpos[self.urdf.jnt_qposadr[reference_id]] = angle
        mujoco.mj_forward(self.mjcf, self.sim)
        mujoco.mj_forward(self.urdf, self.reference)

    def start(self, servo, esp_us, angle):
        self.sim.qpos[self.indices[servo][0]] = angle
        self.epoch_us = esp_us
        self.target(servo, esp_us, angle)
        mujoco.mj_forward(self.mjcf, self.sim)

    def advance(self, esp_us):
        elapsed = (esp_us - self.epoch_us) / 1_000_000
        steps = int((elapsed - self.sim.time + 1e-9) / self.mjcf.opt.timestep)
        if steps > 0:
            mujoco.mj_step(self.mjcf, self.sim, nstep=steps)

    def target(self, servo, esp_us, angle):
        self.advance(esp_us)
        _, reference_id, actuator_id, _, _ = self.indices[servo]
        self.sim.ctrl[actuator_id] = angle
        self.reference.qpos[self.urdf.jnt_qposadr[reference_id]] = angle
        mujoco.mj_forward(self.urdf, self.reference)

    def angle(self, servo):
        return float(self.sim.qpos[self.indices[servo][0]])

    def draw_reference(self, scene, servo):
        """Draw URDF child-link axes at the selected joint's target pose."""
        scene.ngeom = 0
        if servo is None:
            return
        reference_id = self.indices[servo][1]
        body = self.urdf.jnt_bodyid[reference_id]
        origin = self.reference.xanchor[reference_id] + self.base_offset
        rotation = self.reference.xmat[body].reshape(3, 3)
        colors = ((1, 0.25, 0.25, 1), (0.25, 1, 0.25, 1), (0.3, 0.6, 1, 1))
        for axis, rgba in zip(rotation.T, colors):
            geom = scene.geoms[scene.ngeom]
            mujoco.mjv_initGeom(
                geom, mujoco.mjtGeom.mjGEOM_LINE, np.zeros(3), origin,
                np.eye(3).ravel(), np.asarray(rgba, dtype=np.float32),
            )
            mujoco.mjv_connector(
                geom, mujoco.mjtGeom.mjGEOM_LINE, 3.0, origin, origin + 0.035 * axis,
            )
            scene.ngeom += 1


class JogSession:
    def __init__(self, port, models, writer, log):
        self.port = port
        self.models = models
        self.writer = writer
        self.log = log
        self.selection = 0
        self.sequence = 0
        self.active_sequence = None
        self.pending = None
        self.confirmed_off = False
        self.stop_sequence = None
        self.pose_sequence = None
        self.pose_command = "P"
        self.pose_angles = None
        self.closing = False
        self.sample_deadline = 0.0
        self.input_buffer = bytearray()
        self.next_send = 0.0
        self.next_heartbeat = 0.0
        self.last_space = -math.inf
        self.goal_tick = None
        self.goal = None
        self.measured = None
        self.message = "Waiting for the ESP startup pose"
        self.detail = ""

    @property
    def servo(self):
        return SERVO_IDS[self.selection]

    def send(self, command):
        self.port.write((command + "\n").encode("ascii"))

    def request_pose(self, command="P"):
        self.sequence += 1
        self.pose_sequence = self.sequence
        self.pose_command = command
        self.pose_angles = None
        self.next_send = time.monotonic()
        self.message = "Waiting for the ESP startup pose"
        self.detail = ""

    def stop(self, message):
        self.pose_sequence = None
        self.pose_angles = None
        self.sequence += 1
        self.stop_sequence = self.sequence
        self.send(f"S {self.stop_sequence}")
        self.confirmed_off = False
        self.pending = None
        self.active_sequence = None
        self.goal_tick = self.goal = self.measured = None
        self.next_send = time.monotonic() + HEARTBEAT_S
        self.message = message

    def hold(self, message):
        self.pending = self.active_sequence = None
        self.goal_tick = self.goal = self.measured = None
        self.request_pose("U")
        self.message = message

    def request(self, command, arguments):
        self.sequence += 1
        self.send(f"{command} {self.sequence} {self.servo} {arguments}")
        self.pending = (command, self.sequence, time.monotonic() + RESPONSE_TIMEOUT_S)
        self.message = "Waiting for ESP response"

    def toggle_torque(self):
        now = time.monotonic()
        deliberate_on = now - self.last_space >= SPACE_REPEAT_GUARD_S
        self.last_space = now
        if self.stop_sequence is not None:
            return
        if self.confirmed_off:
            if deliberate_on:
                self.request_pose()
                self.confirmed_off = False
                self.send(f"R {self.pose_sequence}")
                self.message = "Enabling torque and aligning all 8 joints to HOME"
        else:
            self.stop("Waiting for all 8 servos to confirm torque off")

    def key(self, key):
        if key in (ord("q"), ord("Q")):
            return False
        if key == ord(" "):
            self.toggle_torque()
        elif key in (curses.KEY_LEFT, curses.KEY_RIGHT):
            direction = -1 if key == curses.KEY_LEFT else 1
            if self.active_sequence is not None or self.pending is not None:
                self.hold("Holding the previous joint and refreshing the measured pose")
            self.selection = (self.selection + direction) % len(SERVO_IDS)
        elif self.pending is None:
            if (key in (10, 13, curses.KEY_ENTER) and self.active_sequence is None
                    and self.pose_angles is not None):
                lower, upper = self.models.limits(self.servo)
                self.request("A", f"{lower} {upper}")
            elif key in (curses.KEY_UP, curses.KEY_DOWN) and self.active_sequence is not None:
                self.request("J", 1 if key == curses.KEY_UP else -1)
        return True

    def poll(self):
        self.input_buffer.extend(self.port.read(min(self.port.in_waiting, 4096)))
        while (newline := self.input_buffer.find(b"\n")) >= 0:
            line = bytes(self.input_buffer[:newline])
            del self.input_buffer[:newline + 1]
            if line.startswith(b"@JS "):
                self.receive(line.decode("ascii", errors="replace").split())
        if len(self.input_buffer) > 4096:
            self.input_buffer.clear()

        now = time.monotonic()
        if not self.closing and self.stop_sequence is None and now >= self.next_heartbeat:
            self.send("H")
            self.next_heartbeat = now + HEARTBEAT_S
        if self.pending and now >= self.pending[2]:
            self.hold("ESP reply timed out. Waiting for a fresh held pose")
        elif self.active_sequence is not None and now >= self.sample_deadline:
            self.hold("ESP feedback timed out. Waiting for a fresh held pose")
        elif now >= self.next_send:
            if self.stop_sequence is not None:
                self.send(f"S {self.stop_sequence}")
                self.next_send = now + HEARTBEAT_S
            elif self.pose_sequence is not None:
                self.send(f"{self.pose_command} {self.pose_sequence}")
                self.next_send = now + 0.25

    def record(self, event, sequence, servo, esp_us, measured_tick=None, measured=None):
        simulated = self.models.angle(servo)
        self.writer.writerow((
            event, esp_us, esp_us - self.models.epoch_us, sequence, servo, JOINT_NAMES[servo],
            self.goal_tick, self.goal, measured_tick, measured, simulated,
            None if measured is None else simulated - measured,
        ))
        self.log.flush()

    def receive(self, parts):
        if len(parts) >= 3 and self.pose_sequence is not None and parts[2] == str(self.pose_sequence):
            if parts[1] in ("pose", "pose_hold", "pose_latched"):
                self.message = "ESP firmware is older. Flash the updated joint_sync test."
                self.pose_sequence = None
                return
            if parts[1] == "pose_jog" and len(parts) == 3 + len(SERVO_IDS):
                try:
                    angles = tuple(map(float, parts[3:]))
                except ValueError:
                    return
                if not all(math.isfinite(angle) for angle in angles):
                    return
                if any(not (lower <= angle * 1_000_000 <= upper)
                       for servo, angle in zip(SERVO_IDS, angles, strict=True)
                       for lower, upper in (self.models.limits(servo),)):
                    self.pose_sequence = None
                    self.message = "Measured pose outside model limits. Space releases all torque."
                    return
                self.models.sync_pose(angles)
                self.pose_angles = angles
                self.pose_sequence = None
                self.confirmed_off = False
                self.message = "ESP pose synced. Enter to arm selected joint"
                self.detail = ""
                return
            if (len(parts) == 9 and parts[1] == "boot"
                    and parts[3] in ("home_releasing", "home_torque_on_unconfirmed")):
                try:
                    servo, status, value = int(parts[4]), int(parts[7]), int(parts[8])
                except ValueError:
                    return
                direction = "OFF" if parts[3] == "home_releasing" else "ON"
                name = JOINT_NAMES.get(servo, "servo")
                self.message = f"HOME torque {direction} unconfirmed: {name} (ID {servo})"
                state = "?" if value == 255 else str(value)
                self.detail = f"Write {parts[5]}, read {parts[6]}, alarm 0x{status:02X}, torque {state}"
                return
            if len(parts) == 8 and parts[1] == "boot" and parts[3] == "home_start_outside_limits":
                try:
                    servo = int(parts[4])
                    actual, minimum, maximum = map(float, parts[5:])
                except ValueError:
                    return
                if servo in JOINT_NAMES and all(math.isfinite(v) for v in (actual, minimum, maximum)):
                    self.message = f"HOME blocked: {JOINT_NAMES[servo]} (ID {servo}) at {actual:+.1f} deg"
                    self.detail = f"Jog range {minimum:+.1f} to {maximum:+.1f} deg. Reposition toward 0 and reset."
                return
            if parts[1] in ("boot", "error") and len(parts) == 4:
                status = parts[3]
                self.detail = ""
                if status == "home_idle":
                    self.confirmed_off = True
                    self.message = "All torque off. Tap Space to enable torque and align to HOME."
                elif status == "homing":
                    self.message = "ESP is moving all 8 joints to HOME (0 deg)"
                elif status == "home_releasing":
                    self.message = "ESP is verifying that all 8 servos are off"
                elif status in ("invalid_command", "home_moved_after_release"):
                    self.message = "ESP firmware is older. Flash the updated joint_sync test."
                    self.pose_sequence = None
                else:
                    self.message = f"ESP: {status}. Check the robot and reboot if HOME failed."
                return
        if len(parts) == 3 and parts[1] == "off":
            requested = self.stop_sequence is not None and parts[2] == str(self.stop_sequence)
            autonomous = parts[2] == "0" and self.stop_sequence is None
            if requested or autonomous:
                self.confirmed_off = True
                self.stop_sequence = None
                self.pending = self.active_sequence = None
                self.goal_tick = self.goal = self.measured = None
                if not self.closing:
                    self.request_pose()
                elif requested:
                    self.message = "Torque off"
            return
        if len(parts) == 4 and parts[1] == "error":
            if parts[2] == "0" or (self.pending and parts[2] == str(self.pending[1])):
                self.message = f"ESP: {parts[3]}"
                if parts[2] != "0":
                    self.pending = None
                if (parts[3] == "position_write_failed"
                        or (parts[2] == "0" and parts[3] == "position_read_failed")):
                    self.hold(f"ESP: {parts[3]}. Refreshing the held pose.")
            return
        if len(parts) != 7 or parts[1] not in ("armed", "target", "sample"):
            return
        event = parts[1]
        try:
            sequence, servo, esp_us, tick = map(int, parts[2:6])
            angle = float(parts[6])
        except ValueError:
            return
        if servo != self.servo or not math.isfinite(angle):
            return

        if event == "sample":
            if sequence != self.active_sequence:
                return
            self.models.advance(esp_us)
            self.sample_deadline = time.monotonic() + RESPONSE_TIMEOUT_S
            self.measured = angle
            self.record(event, sequence, servo, esp_us, tick, angle)
            return

        expected = "A" if event == "armed" else "J"
        if not self.pending or self.pending[:2] != (expected, sequence):
            return
        self.pending = None
        self.confirmed_off = False
        self.active_sequence = sequence
        self.sample_deadline = time.monotonic() + RESPONSE_TIMEOUT_S
        self.goal_tick, self.goal = tick, angle
        if event == "armed":
            self.measured = angle
            self.models.start(servo, esp_us, angle)
            self.record(event, sequence, servo, esp_us, tick, angle)
        else:
            self.models.target(servo, esp_us, angle)
            self.record(event, sequence, servo, esp_us)
        self.message = "Armed. Use Up / Down to jog"


def display(screen, session, log_path):
    def degrees(angle):
        return "   --   " if angle is None else f"{math.degrees(angle):+7.2f}"

    armed = session.active_sequence is not None
    synced_angle = None if session.pose_angles is None else session.pose_angles[session.selection]
    measured = session.measured if armed else synced_angle
    sim_angle = session.models.angle(session.servo) if armed or synced_angle is not None else None
    lines = (
        "Yangpaca | STS3215 Joint Sync",
        f"Joint {session.selection + 1}/{len(SERVO_IDS)}  "
        f"{JOINT_NAMES[session.servo]}  ID {session.servo}",
        "",
        f"ESP goal / URDF   {degrees(session.goal)} deg",
        f"STS3215 measured  {degrees(measured)} deg",
        f"MJCF response     {degrees(sim_angle)} deg",
        "",
        "Left/Right select | Enter arm | Up/Down +/-1 deg",
        "Space torque ON/OFF (ON aligns HOME) | q quit and hold",
        "RGB axes: URDF target",
        session.message,
        session.detail,
        f"CSV: {log_path}",
    )
    height, width = screen.getmaxyx()
    screen.erase()
    for row, line in enumerate(lines[:height - 1]):
        screen.addnstr(row, 0, line, max(0, width - 1))
    screen.refresh()


def run_terminal(screen, session, viewer, log_path):
    screen.keypad(True)
    curses.set_escdelay(25)
    screen.timeout(16)
    session.request_pose("U")
    while viewer.is_running():
        session.poll()
        display(screen, session, log_path)
        with viewer.lock():
            servo = session.servo if session.active_sequence is not None else None
            session.models.draw_reference(viewer.user_scn, servo)
        viewer.sync()
        if not session.key(screen.getch()):
            break


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", help="ESP32-S3 native USB device, e.g. /dev/cu.usbmodemXXXX")
    parser.add_argument("--model-dir", type=Path, default=MODEL_DIR)
    parser.add_argument("--log", type=Path, help="Output CSV path (created exclusively)")
    parser.add_argument("--check-models", action="store_true", help="Validate both models without USB")
    args = parser.parse_args()
    if not (args.check_models or args.port):
        parser.error("--port is required unless --check-models is used")

    models = Models(args.model_dir)
    if args.check_models:
        print(f"URDF and MJCF loaded. Validated {len(models.indices)} joint/actuator mappings.")
        return

    import mujoco.viewer as mj_viewer
    import serial

    log_path = args.log or Path(datetime.now().strftime("joint_sync_%Y%m%d_%H%M%S.csv"))
    port = serial.Serial(baudrate=115200, timeout=0, write_timeout=0.1, exclusive=True)
    port.dtr = False
    port.rts = False
    port.port = args.port
    with port:
        with log_path.open("x", newline="") as log:
            writer = csv.writer(log)
            writer.writerow((
                "event", "esp_us", "elapsed_us", "seq", "servo_id", "joint", "goal_tick",
                "goal_rad", "measured_tick", "measured_rad", "mjcf_rad", "mjcf_minus_measured_rad",
            ))
            session = JogSession(port, models, writer, log)
            try:
                with mj_viewer.launch_passive(
                    models.mjcf, models.sim, show_left_ui=False, show_right_ui=False,
                ) as viewer:
                    curses.wrapper(run_terminal, session, viewer, log_path)
            finally:
                last_status = " ".join(filter(None, (session.message, session.detail)))
                session.closing = True
                if session.stop_sequence is not None:
                    try:
                        deadline = time.monotonic() + 1.0
                        while not session.confirmed_off and time.monotonic() < deadline:
                            session.poll()
                            time.sleep(0.01)
                    except OSError:
                        pass
                    if not session.confirmed_off:
                        print("ESP did not confirm torque off.", file=sys.stderr)
                        print(f"Last ESP state: {last_status}", file=sys.stderr)
                elif not session.confirmed_off:
                    try:
                        session.send(f"U {session.sequence + 1}")
                    except OSError:
                        pass
    print(f"Saved {log_path}")


if __name__ == "__main__":
    main()
