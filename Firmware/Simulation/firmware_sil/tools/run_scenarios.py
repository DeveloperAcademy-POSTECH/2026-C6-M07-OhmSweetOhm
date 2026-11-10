#!/usr/bin/env python3
"""Run each scenario in a fresh firmware process; never reuse a booted dylib."""
import argparse
from pathlib import Path
import subprocess
import sys
HERE = Path(__file__).resolve().parents[1]
p = argparse.ArgumentParser();p.add_argument("--library", type=Path, default=HERE/"build/libyangpaca_fw.dylib")
p.add_argument("--model-dir", type=Path, default=HERE.parent/"Yangpaca")
p.add_argument("--results", type=Path, default=HERE/"results")
p.add_argument("--scenario", action="append")
args = p.parse_args();failed = []
python = HERE/".venv/bin/python"
if not python.exists(): python = Path(sys.executable)
for name in args.scenario or ("boot_emotion", "walk_cycle", "lift_recover", "console_estop"):
    result = subprocess.run([str(python), str(HERE/"python/run_sil.py"), "--headless", "--library", str(args.library),
                             "--model-dir", str(args.model_dir), "--results", str(args.results),
                             "--scenario", str(HERE/"scenarios"/f"{name}.yaml")])
    if result.returncode: failed.append(name)
print(f"SCENARIOS failed={failed}", flush=True)
sys.exit(bool(failed))
