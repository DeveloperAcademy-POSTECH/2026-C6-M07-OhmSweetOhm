"""Deliberate SIL-only encoder error during boot handoff (current ModeConfig timing).
Run with .venv/bin/python tests/run_leg_startup_fault.py --scale .5.
This fixture changes neither physical state nor original firmware source.
"""
import sys, math
from pathlib import Path
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'python'))
from physics import Plant
old=Plant.send_sensors
announced=False
def inject(self):
    global announced
    old(self)
    t=self.bridge.now()
    if 5.0<=t<=5.5:
        q=self.data.qpos[self.bam.qpos_indexes].copy();q[2]+=math.radians(4)
        self.bridge.lib.sil_set_legs(self.bridge.ptr(q),self.bridge.ptr(self.data.qvel[self.bam.dof_indexes].copy()))
        if not announced:
            print('INJECTED_FAULT: encoder LKP +4deg only at t=5.0..5.5 during emotion begin',flush=True);announced=True
if __name__ == '__main__':
    Plant.send_sensors=inject
import run_sil
if __name__ == '__main__':
    sys.argv[1:] = ['--headless', '--scenario', str(root/'scenarios/leg_init_retry_after_walk.yaml'), *sys.argv[1:]]
    sys.exit(run_sil.main())
