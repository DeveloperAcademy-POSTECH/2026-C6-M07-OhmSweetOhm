"""Raw terminal, stdout tee, scenario assertions. No access to firmware internals."""
from collections import deque
import csv
import json
import os
from pathlib import Path
import queue
import re
import select
import sys
import termios
import threading
import time
import tty
import yaml
from bridge import stats_to_dict

class LogCapture:
    # Periodic 1 Hz lines kept in the .log file but hidden from the terminal by default.
    # REALTIME stays visible when BUS_VIOLATION is non-zero; RT_LAG/REALTIME_SUMMARY are never hidden.
    PERIODIC = re.compile(r"^(REALTIME t=.*BUS_VIOLATION=0|\[t=[0-9.]+s\]\[UART\] UART_WRITES .*)$")
    def __init__(self, path, bridge, show_periodic=False):
        self.path = Path(path);self.bridge = bridge;self.records = deque(maxlen=100000);self.show_periodic = show_periodic
        self.last_mode = "BOOT";self.last_mode_line = "awaiting firmware output"
        self.lock = threading.Lock();self.saved = None
    def start(self):
        sys.stdout.flush();self.saved = os.dup(1);read_fd, write_fd = os.pipe()
        os.dup2(write_fd, 1);os.close(write_fd)
        def reader():
            with os.fdopen(read_fd, "rb", buffering=0) as pipe, self.path.open("wb", buffering=0) as log:
                pending = b""
                while True:
                    chunk = pipe.read(8192)
                    if not chunk:
                        if pending: os.write(self.saved, pending)
                        break
                    log.write(chunk);pending += chunk
                    if self.show_periodic: os.write(self.saved, chunk)
                    while b"\n" in pending:
                        raw, pending = pending.split(b"\n", 1);line = raw.decode(errors="replace")
                        if not self.show_periodic and not self.PERIODIC.match(line): os.write(self.saved, raw+b"\n")
                        stamp = self.bridge.now();match = re.search(r"\[t=([0-9.]+)s\]", line)
                        if match: stamp = float(match[1])
                        with self.lock:
                            self.records.append((stamp, line))
                            if re.search(r"\bmode=(BOOT|EMOTION|WALK|TRANSITION|E-STOP)\b", line):
                                self.last_mode_line = line;self.last_mode = re.search(r"\bmode=([A-Z-]+)", line)[1]
        self.thread = threading.Thread(target=reader, name="stdout_tee", daemon=True);self.thread.start()
    def snapshot(self):
        with self.lock: return list(self.records)
    def close(self):
        if self.saved is None: return
        sys.stdout.flush();os.dup2(self.saved, 1);self.thread.join(timeout=2);os.close(self.saved);self.saved = None

class Terminal:
    def __init__(self, send_key):
        self.send_key = send_key;self.commands = queue.Queue();self.stop = threading.Event();self.saved = None
    def start(self):
        if not sys.stdin.isatty(): return
        fd = sys.stdin.fileno();self.saved = termios.tcgetattr(fd)
        # cbreak preserves output formatting while giving byte-wise input.
        tty.setcbreak(fd)
        def reader():
            line = None
            while not self.stop.is_set():
                if not select.select([fd], [], [], .05)[0]: continue
                ch = os.read(fd, 1)
                if not ch: return
                if line is None:
                    if ch == b":": line = bytearray(b":");os.write(2, b"\n:")
                    elif ch in (b"\x03", b"\x04"): self.commands.put(":quit")
                    else: self.send_key(ch)
                elif ch in (b"\r", b"\n"):
                    self.commands.put(line.decode(errors="replace"));line = None;os.write(2, b"\n")
                elif ch in (b"\x7f", b"\x08"):
                    if len(line) > 1: line.pop();os.write(2, b"\b \b")
                else: line.extend(ch);os.write(2, ch)
        self.thread = threading.Thread(target=reader, name="terminal", daemon=True);self.thread.start()
    def poll(self):
        try: return self.commands.get_nowait()
        except queue.Empty: return None
    def close(self):
        self.stop.set()
        if self.saved is not None:
            self.thread.join(timeout=.2);termios.tcsetattr(sys.stdin.fileno(), termios.TCSADRAIN, self.saved)

class Recorder:
    def __init__(self, path): self.path = Path(path);self.file = None;self.writer = None
    def enable(self, value):
        if value and self.file is None:
            self.has_header = self.path.exists() and self.path.stat().st_size > 0
            self.file = self.path.open("a", newline="", encoding="utf-8")
        if not value and self.file is not None: self.file.close();self.file = self.writer = None
    def record(self, row):
        if self.file is None: return
        if self.writer is None:
            self.writer = csv.DictWriter(self.file, list(row))
            if not self.has_header: self.writer.writeheader()
        self.writer.writerow(row)
    def close(self): self.enable(False)

class Scenario:
    def __init__(self, path):
        self.path = Path(path);self.spec = yaml.safe_load(self.path.read_text())
        self.events = sorted(self.spec.get("events", []), key=lambda e: e["at"])
        self.next = 0;self.metrics = []
    def dispatch(self, t, key, command, wall=0):
        for event in self.events:
            if event.get("_dispatched") or (wall if event.get("clock") == "wall" else t) < event["at"]:
                continue
            event["_dispatched"] = True;self.next += 1
            print(f"SCENARIO_INPUT t={t:.3f} { {k:v for k,v in event.items() if not k.startswith('_')} }", flush=True)
            if "key" in event: key(event["key"])
            if "command" in event: command(event["command"])
    def observe(self, t, bridge, plant, mode):
        if not self.metrics or t-self.metrics[-1]["t"] >= .02:
            stats = bridge.stats()
            self.metrics.append({"t": t, "mode": mode, "pwm_channels": stats.pwm_channels,
                                 "upper_enabled": int(sum(plant.upper_enabled)), "bus_violations": stats.bus_violations,
                                 "height": float(plant.data.qpos[plant.root+2]),
                                 "forward_m": float(plant.data.qpos[plant.root]),
                                 "leg_deviation_rad": float(max(abs(bridge.target-bridge.stand))),
                                 **{f"q_{name}": float(plant.data.qpos[plant.upper_q[i]])
                                    for i, name in enumerate(plant.upper_names)},
                                 "arm_neutral_error_rad": float(max(abs(plant.data.qpos[plant.upper_q[i]])
                                     for i, name in enumerate(plant.upper_names) if "shoulder" in name or "arm_roll" in name))})
    def evaluate(self, logs, stats, output, realtime):
        results = []
        for expectation in self.spec.get("expect", []):
            start, end = expectation.get("between", [0, self.spec["duration"]])
            if "ordered_logs" in expectation:
                patterns = iter(expectation["ordered_logs"])
                pattern = next(patterns, None)
                evidence = []
                for t, line in logs:
                    if pattern is None:
                        break
                    if start <= t <= end and re.search(pattern, line):
                        evidence.append((t, line))
                        pattern = next(patterns, None)
                passed = pattern is None
            elif "log" in expectation:
                hits = [(t, s) for t, s in logs if start <= t <= end and re.search(expectation["log"], s)]
                passed = not hits if expectation.get("absent") else bool(hits)
                evidence = hits[:5]
            else:
                samples = [m for m in self.metrics if start <= m["t"] <= end]
                field = expectation["metric"]
                def matches(m):
                    if "equals" in expectation: return m[field] == expectation["equals"]
                    if "at_least" in expectation: return m[field] >= expectation["at_least"]
                    return m[field] <= expectation["at_most"]
                passed = bool(samples) and (any(matches(m) for m in samples) if expectation.get("any") else all(matches(m) for m in samples))
                evidence = samples[::max(1, len(samples)//3)][:4]
            results.append({"passed": passed, "expectation": expectation, "evidence": evidence})
        for field in ("bus_violations", "absent_id_packets"):
            value = getattr(stats, field)
            results.append({"passed": value == 0, "expectation": {field: 0}, "evidence": value})
        report = {"scenario": self.spec["name"], "passed": all(r["passed"] for r in results), "assertions": results, "realtime": realtime, "stats": stats_to_dict(stats)}
        Path(output).write_text(json.dumps(report, indent=2, ensure_ascii=False)+"\n")
        for result in results: print(f"{'PASS' if result['passed'] else 'FAIL'} {result['expectation']} evidence={result['evidence']}", flush=True)
        return report
