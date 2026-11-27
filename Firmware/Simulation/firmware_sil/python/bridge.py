"""Typed ctypes ABI for the unmodified firmware library."""
import ctypes as C
import json
from pathlib import Path
import numpy as np

class PWM(C.Structure):
    _fields_ = [("pin", C.c_int), ("duty", C.c_uint32), ("frequency_hz", C.c_double),
                ("enabled", C.c_int), ("channel", C.c_int)]
class ThreadStats(C.Structure):
    _fields_ = [("name", C.c_char * 48), ("writes", C.c_uint64),
                ("priority", C.c_int), ("core", C.c_int), ("alive", C.c_int)]
class Stats(C.Structure):
    _fields_ = [(name, C.c_uint32) for name in ("abi_version", "bus_violations", "task_count", "writer_count", "pwm_channels", "checksum_errors", "uart_installs", "imu_reads")] + [
        ("physics_updates", C.c_uint64), ("tasks", ThreadStats * 32), ("writers", ThreadStats * 32),
        ("absent_id_packets", C.c_uint32)]

class Bridge:
    def __init__(self, library, options):
        self.lib = C.CDLL(str(Path(library).resolve()))
        doubles, ints = C.POINTER(C.c_double), C.POINTER(C.c_int)
        definitions = {
            "sil_init": ([C.c_char_p], C.c_int), "sil_start": ([], C.c_int), "sil_stop": ([], None),
            "sil_last_error": ([], C.c_char_p), "sil_now_us": ([], C.c_int64),
            "sil_pause": ([C.c_int], None), "sil_set_scale": ([C.c_double], C.c_int),
            "sil_set_legs": ([doubles, doubles], None), "sil_get_legs": ([doubles, ints, doubles, ints], None),
            "sil_set_imu": ([doubles, doubles], None), "sil_get_pwm": ([C.POINTER(PWM), C.c_int], C.c_int),
            "sil_set_gpio": ([C.c_int, C.c_int], None), "sil_console_input": ([C.c_void_p, C.c_int], None),
            "sil_ble_command": ([C.c_int, C.c_int], None), "sil_stats": ([C.POINTER(Stats)], None),
            "sil_active_joint_mask": ([], C.c_uint32),
            "sil_servo_register": ([C.c_int, C.c_int], C.c_int), "sil_stand_angles": ([doubles], None),
        }
        for name, (args, result) in definitions.items():
            fn = getattr(self.lib, name);fn.argtypes = args;fn.restype = result
        if self.lib.sil_init(json.dumps(options).encode()):
            raise RuntimeError(self.lib.sil_last_error().decode())
        self.lib.sil_pause(1)  # Plant/viewer initialization must not advance firmware time.
        mask = self.lib.sil_active_joint_mask()
        self.active_joints = np.array([j for j in range(8) if mask & (1 << j)])
        self.target = np.zeros(8, np.float64);self.torque = np.zeros(8, np.int32)
        self.gain = np.zeros(8, np.float64);self.reg85 = np.zeros(8, np.int32)
        self._pwm = (PWM * 8)()
        self._stats = Stats()
        self.stand = np.zeros(8, np.float64);self.lib.sil_stand_angles(self.ptr(self.stand))
    @staticmethod
    def ptr(a):
        return a.ctypes.data_as(C.POINTER(C.c_double if a.dtype == np.float64 else C.c_int))
    def start(self):
        if self.lib.sil_start(): raise RuntimeError(self.lib.sil_last_error().decode())
    def stop(self): self.lib.sil_stop()
    def now(self): return self.lib.sil_now_us() / 1e6
    def actuators(self):
        self.lib.sil_get_legs(self.ptr(self.target), self.ptr(self.torque), self.ptr(self.gain), self.ptr(self.reg85))
        return self.target, self.torque, self.gain, self.reg85
    def measurements(self, q, qd, force, gyro):
        q, qd, force, gyro = [np.ascontiguousarray(a, np.float64) for a in (q, qd, force, gyro)]
        self.lib.sil_set_legs(self.ptr(q), self.ptr(qd));self.lib.sil_set_imu(self.ptr(force), self.ptr(gyro))
    def pwm(self):
        n = self.lib.sil_get_pwm(self._pwm, 8)
        return list(self._pwm[:n])
    def stats(self):
        self.lib.sil_stats(C.byref(self._stats))
        if self._stats.abi_version != 2: raise RuntimeError("SIL ABI version mismatch")
        return self._stats
    def key(self, value):
        data = value.encode() if isinstance(value, str) else value
        self.lib.sil_console_input(data, len(data))
    def ble(self, kind, value): self.lib.sil_ble_command(kind, value)
    def gpio(self, pin, value): self.lib.sil_set_gpio(pin, value)
    def pause(self, paused): self.lib.sil_pause(paused)
    def scale(self, value):
        if self.lib.sil_set_scale(value): raise ValueError("scale must be finite and in [0.01, 4]")

def stats_to_dict(stats):
    return {**{name: int(getattr(stats, name)) for name in
               ("abi_version", "bus_violations", "pwm_channels", "checksum_errors", "uart_installs", "imu_reads", "physics_updates", "absent_id_packets")},
            "tasks": [{"name": t.name.decode(), "priority": t.priority, "core": t.core, "alive": bool(t.alive)} for t in stats.tasks[:stats.task_count]],
            "writers": [{"name": t.name.decode(), "writes": t.writes} for t in stats.writers[:stats.writer_count]]}
