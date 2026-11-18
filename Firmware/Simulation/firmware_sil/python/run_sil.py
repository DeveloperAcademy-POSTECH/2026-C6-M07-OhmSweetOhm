#!/usr/bin/env python3
"""Run the actual IntegratedFirmware against MuJoCo/BAM; use mjpython for the viewer."""
import argparse
from contextlib import nullcontext
from datetime import datetime
from zoneinfo import ZoneInfo
import json
import math
from pathlib import Path
import shlex
import sys
import time
import numpy as np
from bridge import Bridge, stats_to_dict
from physics import Plant, DT
from runtime_io import LogCapture, Terminal, Recorder, Scenario

HERE = Path(__file__).resolve().parents[1]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--library", type=Path, default=HERE / "build/libyangpaca_fw.dylib")
    parser.add_argument("--model-dir", type=Path, default=HERE.parent / "Yangpaca")
    parser.add_argument("--upper-map", type=Path, default=HERE / "config/upper_body_map.yaml")
    parser.add_argument("--config", type=Path, default=HERE / "config/defaults.json")
    parser.add_argument("--scenario", type=Path)
    parser.add_argument("--headless", action="store_true")
    parser.add_argument("--initial", choices=["sit", "stand"], default="sit")
    parser.add_argument("--duration", type=float, default=0)
    parser.add_argument("--scale", type=float)
    parser.add_argument("--results", type=Path, default=HERE / "results")
    parser.add_argument("--csv", action="store_true")
    parser.add_argument("--show-periodic", action="store_true", help="also print 1 Hz REALTIME/UART_WRITES lines (always kept in .log)")
    args = parser.parse_args()
    options = json.loads(args.config.read_text())
    if args.scale is not None: options["time_scale"] = args.scale
    scenario = Scenario(args.scenario) if args.scenario else None
    if scenario:
        options.update(scenario.spec.get("config", {}));args.initial = scenario.spec.get("initial", args.initial)
    args.results.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now(ZoneInfo("Asia/Seoul")).strftime("%Y%m%d-%H%M%S-%f")
    stem = args.results / f"{stamp}-{scenario.spec['name'] if scenario else 'interactive'}"
    bridge = Bridge(args.library, options);plant = Plant(args.model_dir, args.upper_map, bridge, args.initial)
    capture = LogCapture(stem.with_suffix(".log"), bridge, args.show_periodic);recorder = Recorder(stem.with_suffix(".csv"))
    terminal = Terminal(bridge.key)
    capture.start();recorder.enable(args.csv or bool(scenario));terminal.start()
    state = {"quit": False, "paused": False, "scale": options.get("time_scale", 1)}
    def command(line):
        parts = shlex.split(line.lstrip(":"))
        if not parts: return
        name, values = parts[0], parts[1:]
        def numbers(count):
            if len(values) != count: raise ValueError(f"{name} expects {count} arguments")
            a = list(map(float, values))
            if not all(map(math.isfinite, a)): raise ValueError("finite values required")
            return a
        if name in ("emotion", "action"):
            value, = numbers(1)
            if value != int(value) or int(value) not in (range(7) if name == "emotion" else (10, 11, 12, 13, 14, 15)): raise ValueError("invalid emotion/action")
            bridge.ble(0 if name == "emotion" else 1, int(value))
        elif name == "attach":
            attached, = numbers(1)
            if attached not in (0, 1): raise ValueError("attach 0 or 1")
            bridge.gpio(3, 0 if attached else 1) # Firmware GPIO3 is active-low.
        elif name == "lift":
            if len(values) not in (0, 1, 3): raise ValueError("lift [height] [roll pitch]")
            plant.lift(*numbers(len(values)))
        elif name == "place": plant.place(values[0] if values else "sit")
        elif name == "shake":
            if not plant.held: raise ValueError("lift before shake")
            plant.shaking = True;print("SHAKE fixture moving", flush=True)
        elif name == "push":
            if len(values) not in (2, 3): raise ValueError("push fx fy [ms]")
            v = numbers(len(values));plant.push_force[:] = [v[0], v[1], 0];plant.push_until = plant.data.time + (v[2] if len(v) == 3 else 200)/1000
        elif name == "reset": plant.reset(values[0] if values else "sit")
        elif name in ("pause", "resume"):
            state["paused"] = name == "pause";bridge.pause(state["paused"])
        elif name == "scale":
            value, = numbers(1);bridge.scale(value);state["scale"] = value
        elif name == "log":
            if values not in (["csv", "on"], ["csv", "off"]): raise ValueError("log csv on/off")
            recorder.enable(values[-1] == "on")
        elif name == "quit": state["quit"] = True
        else: raise ValueError(f"unknown simulator command {name}")
    duration = args.duration or (scenario.spec["duration"] if scenario else 0)
    report = None;ratios = [];lags = [];next_stats = 1.;next_render = 0.;last_wall = time.monotonic();last_sim = 0.
    try:
        if args.headless: viewer_context = nullcontext(None)
        else:
            import mujoco.viewer
            viewer_context = mujoco.viewer.launch_passive(plant.model, plant.data)
        with viewer_context as viewer:
            if viewer:
                viewer.cam.type = mujoco.mjtCamera.mjCAMERA_TRACKING;viewer.cam.trackbodyid = plant.torso;viewer.cam.distance = .8;viewer.cam.elevation = -20
            started_wall = time.monotonic()
            bridge.pause(False)
            bridge.start()
            print(f"SIL_STARTED initial={args.initial} scale={state['scale']} dt={DT} output={stem}", flush=True)
            while not state["quit"] and (not viewer or viewer.is_running()):
                t = bridge.now()
                if duration and t >= duration: break
                while (line := terminal.poll()) is not None:
                    try: command(line)
                    except (ValueError, IndexError) as exc: print(f"COMMAND_ERROR {exc}", flush=True)
                if scenario: scenario.dispatch(t, bridge.key, command, time.monotonic()-started_wall)
                if state["paused"]:
                    if viewer: viewer.sync()
                    time.sleep(.02);continue
                if plant.data.time + DT > t:
                    time.sleep(min(.001, (plant.data.time+DT-t)/state["scale"]));continue
                guard = viewer.lock() if viewer else nullcontext()
                with guard:
                    plant.step()
                recorder.record(plant.sample() | {"mode": capture.last_mode})
                if scenario: scenario.observe(t, bridge, plant, capture.last_mode)
                if t >= next_stats:
                    wall = time.monotonic();ratio = (plant.data.time-last_sim)/max(wall-last_wall, 1e-9)
                    lag = max(0., t-plant.data.time);ratios.append(ratio);lags.append(lag)
                    stats = bridge.stats()
                    print(f"REALTIME t={t:.3f} rtf={ratio:.4f} scale={state['scale']} lag_ms={lag*1000:.2f} BUS_VIOLATION={stats.bus_violations}", flush=True)
                    if lag > .02: print(f"RT_LAG {lag*1000:.2f} ms (reduce :scale if persistent)", flush=True)
                    last_sim, last_wall, next_stats = plant.data.time, wall, t+1
                if viewer and t >= next_render:
                    viewer.set_texts((None, None, "SIL time\nRTF\nBUS_VIOLATION\nFirmware", f"{t:.3f}s\n{ratios[-1] if ratios else 0:.3f}\n{bridge.stats().bus_violations}\n{capture.last_mode_line}"))
                    viewer.sync();next_render = t+1/30
            bridge.stop()
            realtime = {"mean_rtf": float(np.mean(ratios)) if ratios else None, "min_rtf": min(ratios) if ratios else None,
                        "max_lag_ms": max(lags, default=0)*1000, "scale": state["scale"], "physics_s": plant.data.time, "firmware_s": bridge.now()}
            print(f"REALTIME_SUMMARY {json.dumps(realtime)}", flush=True)
            time.sleep(.05) # stdout reader finishes the final firmware lines.
            if scenario: report = scenario.evaluate(capture.snapshot(), bridge.stats(), stem.with_suffix(".json"), realtime)
            else: stem.with_suffix(".json").write_text(json.dumps({"realtime": realtime, "stats": stats_to_dict(bridge.stats())}, indent=2)+"\n")
    finally:
        bridge.stop();terminal.close();recorder.close();capture.close()
    return 0 if report is None or report["passed"] else 1
if __name__ == "__main__":
    try: sys.exit(main())
    except (OSError, ValueError, RuntimeError) as exc: print(f"SIL_ERROR {exc}", file=sys.stderr);sys.exit(2)
