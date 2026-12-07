#!/usr/bin/env python3
"""Run each scenario in a fresh firmware process; never reuse a booted dylib."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parents[1]
DEFAULT_SCENARIOS = ("boot_emotion", "walk_cycle", "lift_recover", "console_estop")


def positive_int(value):
    number = int(value)
    if number < 1:
        raise argparse.ArgumentTypeError("must be positive")
    return number


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--library", type=Path, default=HERE / "build/libyangpaca_fw.dylib")
    parser.add_argument("--model-dir", type=Path, default=HERE.parent / "Yangpaca")
    parser.add_argument("--results", type=Path, default=HERE / "results")
    parser.add_argument("--scenario", action="append")
    parser.add_argument("--repeat", type=positive_int, default=1)
    parser.add_argument("--scale", type=float)
    parser.add_argument("--jobs", type=positive_int, default=1)
    args = parser.parse_args()
    python = HERE / ".venv/bin/python"
    if not python.exists():
        python = Path(sys.executable)
    runs = [(name, run) for run in range(1, args.repeat + 1) for name in args.scenario or DEFAULT_SCENARIOS]

    def run_scenario(item):
        name, run = item
        if name == "leg_init_retry_after_walk":
            # This scenario expects the startup encoder fault supplied by the fixture.
            entry = [str(HERE / "tests/run_leg_startup_fault.py")]
        else:
            entry = [str(HERE / "python/run_sil.py"), "--headless",
                     "--scenario", str(HERE / "scenarios" / f"{name}.yaml")]
        command = [str(python), *entry, "--library", str(args.library),
                   "--model-dir", str(args.model_dir), "--results", str(args.results)]
        if args.scale is not None:
            command.extend(("--scale", str(args.scale)))
        # Keep per-run logs in run_sil's output files. In parallel, print only
        # the status here so interleaved CSV does not obscure failures.
        result = subprocess.run(command, stdout=None if args.jobs == 1 else subprocess.DEVNULL)
        print(f"SCENARIO {name} run={run} exit={result.returncode}", flush=True)
        return result.returncode

    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        failed = [item for item, code in zip(runs, pool.map(run_scenario, runs)) if code]
    print(f"SCENARIOS failed={failed}", flush=True)
    return int(bool(failed))


if __name__ == "__main__":
    sys.exit(main())
