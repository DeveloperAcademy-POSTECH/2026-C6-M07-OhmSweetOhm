"""Numerical checks: known gravity torque, transmission units, validity filtering."""
import math
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

import mujoco
import numpy as np

from torque import JOINTS, KGFCM_TO_NM, TorqueReplay, analyze, read_input, summarize


class TorqueTests(unittest.TestCase):
    def pendulums(self):
        # Eight independent 1 kg pendulums with CoM 0.5 m below each hinge.
        # One transmission is 2:1: actuator force and joint torque must differ.
        bodies = ''.join(f'<body pos="{i * 3} 0 0"><joint name="{j}" axis="0 1 0"/>'
                         '<inertial pos="0 0 -0.5" mass="1" diaginertia="0.1 0.1 0.01"/>'
                         '</body>' for i, j in enumerate(JOINTS))
        motors = ''.join(f'<motor joint="{j}" gear="{2 if i == 2 else 1}"/>'
                         for i, j in enumerate(JOINTS))
        sim = TorqueReplay.__new__(TorqueReplay)
        sim.model = mujoco.MjModel.from_xml_string(
            f'<mujoco><worldbody>{bodies}</worldbody><actuator>{motors}</actuator></mujoco>')
        sim.data = mujoco.MjData(sim.model)
        sim.data.qpos[:] = math.pi / 6
        torque = 1 * 9.81 * 0.5 * math.sin(math.pi / 6)
        sim.data.ctrl[:] = torque
        sim.data.ctrl[2] /= 2
        sim.mode, sim.powered, sim.steps = 'ideal', True, 0
        sim.ids = sim.qids = sim.aids = np.arange(8)
        sim.floor, sim.pads = -1, {}
        sim.sample = lambda: {'sim_roll': 0, 'sim_pitch': 0,
                             'sim_normal_L_N': 40, 'sim_normal_R_N': 40}
        return sim, torque

    def test_known_gravity_torque_and_transmission(self):
        sim, expected = self.pendulums()
        row = sim.physics_sample(0, np.full(8, 30.0), 4, 1, 0, 3, 20)
        for j in JOINTS:
            self.assertAlmostEqual(row[f'tau_{j}_Nm'], expected)
            self.assertAlmostEqual(row[f'tau_{j}_kgfcm'], expected / KGFCM_TO_NM)
            self.assertAlmostEqual(row[f'error_{j}_deg'], 0)
        np.testing.assert_allclose(sim.data.qvel, 0, atol=1e-12)

    def test_tracking_and_support_filter(self):
        sim, expected = self.pendulums()
        good = sim.physics_sample(0, np.full(8, 30.0), 4, 1, 0, 3, 20)
        bad_tracking = dict(good, tracking_valid=0, tau_LKP_Nm=100)
        bad_support = dict(good, ground_valid=0, tau_LKP_Nm=200)
        result = summarize([good, bad_tracking, bad_support], 'ideal')
        self.assertEqual(result['selected_samples'], 1)
        self.assertAlmostEqual(result['joints']['LKP']['peak_Nm'], expected)
        self.assertEqual(summarize([good, bad_tracking], 'bam')['selected_samples'], 2)
        self.assertIsNone(summarize([bad_support], 'ideal')['joints']['LKP'])

    def test_unsupported_frame(self):
        sim, _ = self.pendulums()
        sim.sample = lambda: {'sim_roll': 0, 'sim_pitch': 0,
                             'sim_normal_L_N': 0, 'sim_normal_R_N': 0}
        self.assertEqual(sim.physics_sample(0, np.full(8, 30), 4, 1, 0, 3, 20)['ground_valid'], 0)

    def test_fallen_intervals_cannot_reenter_summary(self):
        sim, _ = self.pendulums()
        sim.sample = lambda: {'sim_roll': 25, 'sim_pitch': 0,
                             'sim_normal_L_N': 40, 'sim_normal_R_N': 40}
        sim.physics_sample(0, np.full(8, 30), 4, 1, 0, 3, 20)
        sim.sample = lambda: {'sim_roll': 0, 'sim_pitch': 0,
                             'sim_normal_L_N': 40, 'sim_normal_R_N': 40}
        row = sim.physics_sample(2, np.full(8, 30), 4, 1, 0, 3, 20)
        self.assertEqual(row['fallen'], 1)
        self.assertEqual(summarize([row], 'ideal')['status'], 'no_valid_stepping_samples')

    def test_timing_requires_explicit_orientation(self):
        with TemporaryDirectory() as d:
            p = Path(d) / 'capture.log'
            p.write_text('TIMING_META,period_us=10000\n')
            with self.assertRaisesRegex(ValueError, 'no IMU pose'):
                read_input(p, 0)

    def test_empty_window(self):
        with self.assertRaisesRegex(ValueError, 'at least two'):
            analyze(None, [])


if __name__ == '__main__':
    unittest.main()
