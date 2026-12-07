import ctypes
from pathlib import Path
import sys
import unittest
import numpy as np
import yaml
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'python'))
from bridge import PWM, Bridge
from physics import LEGS, pwm_to_joint, load_scene, MODEL_TO_ROBOT
from runtime_io import Scenario
HERE = Path(__file__).resolve().parents[1]

class MappingChecks(unittest.TestCase):
    def test_firmware_neutrals(self):
        config = yaml.safe_load((HERE/'config/upper_body_map.yaml').read_text())
        expected = {'l_ear':58,'r_ear':122,'l_shoulder_pitch':180,'l_arm_roll':90,'r_shoulder_pitch':0,'r_arm_roll':90,'head_pitch':95}
        for name, neutral in expected.items():
            mapping = config['joints'][name];self.assertEqual(mapping['neutral_servo_deg'], neutral)
            pulse = mapping['min_us'] + neutral/180*(mapping['max_us']-mapping['min_us'])
            pwm = PWM(mapping['pin'], round(pulse*1e-6*50*(1<<14)),50,1,0)
            self.assertLess(abs(pwm_to_joint(pwm,mapping)), .001)
            mapping = mapping | {'sign':-1,'scale':2}
            self.assertLess(abs(pwm_to_joint(pwm,mapping)), .002)
    def test_arm_poses_fit_mjcf_without_clipping(self):
        # Real firmware calibration: Raised(150,0)/Opened(90,30) produce
        # LS=30/90, RS=150/90, LA=60, RA=120 servo degrees.
        config = yaml.safe_load((HERE/'config/upper_body_map.yaml').read_text())
        model = load_scene(HERE.parent/'Yangpaca')
        poses = {'l_shoulder_pitch': (30, 150), 'r_shoulder_pitch': (150, -150),
                 'l_arm_roll': (60, 30), 'r_arm_roll': (120, -30)}
        for name, (servo, joint) in poses.items():
            with self.subTest(joint=name):
                mapping = config['joints'][name]
                pulse = mapping['min_us'] + servo/180*(mapping['max_us']-mapping['min_us'])
                pwm = PWM(mapping['pin'], round(pulse*1e-6*50*(1<<14)),50,1,0)
                q = pwm_to_joint(pwm, mapping)
                self.assertAlmostEqual(np.rad2deg(q), joint, delta=.1)
                lo, hi = model.joint(name).range
                self.assertGreater(q, lo);self.assertLess(q, hi)

    def test_fixed_hip_roll_removes_only_the_hinges_and_actuators(self):
        directory = HERE.parent / "Yangpaca"
        original = load_scene(directory)
        pitch = [name for name in LEGS if not name.endswith("hip_roll")]
        fixed = load_scene(directory, pitch)
        self.assertEqual(original.nq - fixed.nq, 2)
        self.assertEqual(original.nu - fixed.nu, 2)
        self.assertEqual(original.nbody, fixed.nbody)
        np.testing.assert_allclose(original.body_mass, fixed.body_mass)
        for name in pitch:
            self.assertGreaterEqual(fixed.joint(name).id, 0)
            self.assertGreaterEqual(fixed.actuator(name).id, 0)

    def test_frames(self):
        self.assertTrue(np.allclose(MODEL_TO_ROBOT@MODEL_TO_ROBOT.T,np.eye(3)))
        self.assertAlmostEqual(np.linalg.det(MODEL_TO_ROBOT),1)
    def test_abi_layout(self):
        self.assertEqual(ctypes.sizeof(PWM),24)
    def test_scenarios_have_explicit_windows(self):
        for file in (HERE/'scenarios').glob('*.yaml'):
            scenario = Scenario(file)
            self.assertGreater(len(scenario.spec['expect']),3)
            for expectation in scenario.spec['expect']:
                a,b = expectation['between'];self.assertLess(a,b);self.assertLessEqual(b,scenario.spec['duration'])
if __name__ == '__main__': unittest.main()
