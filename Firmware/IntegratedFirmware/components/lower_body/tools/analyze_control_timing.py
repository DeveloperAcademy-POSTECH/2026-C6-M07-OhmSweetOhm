#!/usr/bin/env python3
"""Analyze complete TIMING dumps from the standalone tilt_rock measurement adapter.

No third-party dependencies. All times refer to software-observed timestamps.
"""
import argparse
import bisect
import csv
import json
import math
import statistics
from pathlib import Path

JOINTS = ("LHR", "LHP", "LKP", "LAP", "RHR", "RHP", "RKP", "RAP")
TIME_FIELDS = ("due_us", "task_start_us", "task_end_us", "start_us", "imu_done_us",
               "read_done_us", "compute_done_us", "write_begin_us", "end_us")
INT_FIELDS = TIME_FIELDS + ("releases", "model_dt_ms", "input_bytes", "state", "valid_mask",
                           "read_attempted", "write_attempted", "write_error", "stop_error", "fault",
                           "phase", "swing", "steps")


def stats(values):
    values = sorted(values)
    if not values:
        return None
    def percentile(p):
        return values[max(0, math.ceil(p * len(values)) - 1)]
    return {"median": statistics.median(values), "p95": percentile(.95),
            "p99": percentile(.99), "max": values[-1]}


def measurement_time(row, joint):
    # SYNC_READ only provides a transaction-wide receipt interval. Use its end
    # for lag fitting; never interpret zero per-joint timestamps as sampling time.
    return row.get("sync_read_end_us", 0) or row[f"read_at_{joint}"]


def read_captures(path):
    captures, meta, header, rows = [], None, None, []
    for line in Path(path).read_text(errors="replace").splitlines():
        at = line.find("TIMING_")
        if at >= 0:
            marker = line[at:]
            if marker.startswith("TIMING_META,"):
                if meta is not None:
                    raise ValueError("capture missing TIMING_END before next metadata")
                meta = dict(item.split("=", 1) for item in marker.split(",")[1:])
                header, rows = None, []
            elif marker.startswith("TIMING_END,"):
                count = int(marker.split("count=", 1)[1])
                if meta is None or header is None or count != len(rows) or count == 0:
                    raise ValueError("incomplete capture or row count mismatch")
                captures.append((meta, rows))
                meta, header, rows = None, None, []
            elif marker.startswith("TIMING_INFO,") and meta is not None:
                meta.update(dict(item.split("=", 1) for item in marker.split(",")[1:]))
        at = line.find("TIMING,")
        if at < 0:
            continue
        fields = next(csv.reader([line[at + len("TIMING,"):]]))
        if fields[0] == "due_us":
            if meta is None or header is not None:
                raise ValueError("unexpected timing header")
            header = fields
            continue
        if meta is None or header is None or len(fields) != len(header):
            raise ValueError("timing row without matching header")
        row = dict(zip(header, fields))
        for key in INT_FIELDS + tuple(f"read_at_{j}" for j in JOINTS):
            row[key] = int(row[key])
        for key in ("sync_read_start_us", "sync_read_end_us"):
            row[key] = int(row.get(key, 0))
        for joint in JOINTS:
            for prefix in ("servo_status", "velocity_raw"):
                key = f"{prefix}_{joint}"
                row[key] = int(row.get(key, 0))
            key = f"velocity_rad_s_{joint}"
            row[key] = float(row.get(key, "nan"))
            if not 0 <= row[f"servo_status_{joint}"] <= 255 or not 0 <= row[f"velocity_raw_{joint}"] <= 65535:
                raise ValueError("invalid servo status or velocity raw value")
        if row["sync_read_start_us"] or row["sync_read_end_us"]:
            if not row["imu_done_us"] <= row["sync_read_start_us"] <= row["sync_read_end_us"] <= row["read_done_us"]:
                raise ValueError("invalid SYNC_READ timestamps")
        for prefix in ("held", "cmd", "meas"):
            for joint in JOINTS:
                row[f"{prefix}_{joint}"] = float(row[f"{prefix}_{joint}"])
        ordered = [row[k] for k in ("task_start_us", "start_us", "imu_done_us", "read_done_us",
                                    "compute_done_us", "write_begin_us", "end_us", "task_end_us")]
        if (ordered != sorted(ordered) or row["releases"] < 1 or row["model_dt_ms"] < 1
                or not 0 <= row["valid_mask"] <= 255 or not 0 <= row["state"] <= 5):
            raise ValueError("invalid timestamp order or release count")
        if rows and row["due_us"] <= rows[-1]["due_us"]:
            raise ValueError("non-increasing scheduled timestamps")
        for index, joint in enumerate(JOINTS):
            if row["valid_mask"] & (1 << index):
                if not math.isfinite(row[f"meas_{joint}"]) or not row["imu_done_us"] <= measurement_time(row, joint) <= row["read_done_us"]:
                    raise ValueError("invalid measured joint timestamp/value")
            if not all(math.isfinite(row[f"{prefix}_{joint}"]) for prefix in ("held", "cmd")):
                raise ValueError("non-finite command")
        rows.append(row)
    if meta is not None:
        raise ValueError("capture is truncated: missing TIMING_END")
    if not captures:
        raise ValueError("no complete TIMING capture found")
    return captures


def tracking_lag(rows, joint):
    # Fit a delayed zero-order-held command to measured angles. This combines
    # mechanical/servo response and timestamp uncertainty; it is not bus latency.
    commands = [(row["end_us"], row[f"cmd_{joint}"]) for row in rows
                if row["write_attempted"] and row["write_error"] == 0]
    measured = [(measurement_time(row, joint), row[f"meas_{joint}"]) for row in rows
                if row["state"] in (4, 5) and row["valid_mask"] & (1 << JOINTS.index(joint))
                and math.isfinite(row[f"meas_{joint}"])]
    if len(commands) < 5 or len(measured) < 5 or max(v for _, v in commands) - min(v for _, v in commands) < .5:
        return None
    times = [t for t, _ in commands]
    best = None
    # Use the same observation window at every candidate lag for a fair fit.
    observations = [(t, q) for t, q in measured if t >= times[0] + 300000]
    if len(observations) < 5:
        return None
    for delay_ms in range(0, 301, 5):
        errors = []
        for time, q in observations:
            index = bisect.bisect_right(times, time - delay_ms * 1000) - 1
            errors.append((q - commands[index][1]) ** 2)
        rmse = math.sqrt(statistics.mean(errors))
        if best is None or rmse < best["fit_rmse_deg"]:
            best = {"estimated_tracking_lag_ms": delay_ms, "fit_rmse_deg": rmse,
                    "observations": len(observations)}
    return best


def summarize(meta, rows):
    period = int(meta["period_us"])
    writes = [row for row in rows if row["write_attempted"] and row["write_error"] == 0]
    intervals = [b["write_begin_us"] - a["write_begin_us"] for a, b in zip(writes, writes[1:])]
    active = [row for row in rows if row["state"] in (4, 5)]
    errors = {}
    for index, joint in enumerate(JOINTS):
        selected = [row for row in active if row["valid_mask"] & (1 << index)]
        absolute = [abs(row[f"meas_{joint}"] - row[f"held_{joint}"]) for row in selected]
        errors[joint] = {"valid_samples": len(absolute),
                         "mae_deg": statistics.mean(absolute) if absolute else None,
                         "max_abs_deg": max(absolute) if absolute else None,
                         "lag_fit": tracking_lag(rows, joint),
                         "servo_status_nonzero_frames": sum(row[f"servo_status_{joint}"] != 0 for row in selected),
                         "max_abs_velocity_rad_s": max((abs(row[f"velocity_rad_s_{joint}"])
                             for row in selected if math.isfinite(row[f"velocity_rad_s_{joint}"])), default=None)}
    swing_intervals, previous, last_start = [], None, None
    for row in rows:
        if row["state"] != 4:
            previous, last_start = None, None
            continue
        key = row["swing"], row["steps"]
        if row["phase"] == 1 and key != previous:
            if last_start is not None:
                swing_intervals.append(row["write_begin_us"] - last_start)
            last_start, previous = row["write_begin_us"], key
    steady = [row for row in active if row["input_bytes"] == 0]
    chains = {}
    for side, indexes in (("L", (1, 2, 3)), ("R", (5, 6, 7))):
        mask = sum(1 << index for index in indexes)
        values = [abs(sum(row[f"meas_{JOINTS[j]}"] - row[f"held_{JOINTS[j]}"] for j in indexes))
                  for row in active if row["valid_mask"] & mask == mask]
        chains[side] = {"mae_deg": statistics.mean(values) if values else None,
                        "max_abs_deg": max(values) if values else None}
    return {
        "metadata": meta, "frames": len(rows), "active_frames": len(active),
        "skipped_releases": sum(row["releases"] - 1 for row in rows),
        "input_frames": sum(row["input_bytes"] > 0 for row in rows),
        "steady_active_frames": len(steady),
        "steady_active_deadline_misses": sum(row["task_end_us"] > row["due_us"] + period for row in steady),
        "pitch_chain_sum_error_deg": chains,
        "deadline_misses": sum(row["task_end_us"] > row["due_us"] + period for row in rows),
        "write_errors": sum(row["write_error"] != 0 for row in rows),
        "stop_errors": sum(row["stop_error"] != 0 for row in rows),
        "fault_frames": sum(row["fault"] != 0 for row in rows),
        "servo_status_nonzero_frames": sum(any(row[f"servo_status_{j}"] != 0 for j in JOINTS) for row in rows),
        "invalid_active_read_frames": sum(row["valid_mask"] != 255 for row in active),
        "timing_us": {
            "release_lateness": stats([row["task_start_us"] - row["due_us"] for row in rows]),
            "task_work": stats([row["task_end_us"] - row["task_start_us"] for row in rows]),
            "core_work": stats([row["end_us"] - row["start_us"] for row in rows]),
            "imu": stats([row["imu_done_us"] - row["start_us"] for row in rows]),
            "read": stats([row["read_done_us"] - row["imu_done_us"] for row in rows if row["read_attempted"]]),
            "compute": stats([row["compute_done_us"] - row["read_done_us"] for row in rows]),
            "write_call": stats([row["end_us"] - row["write_begin_us"] for row in writes]),
            "write_call_interval": stats(intervals),
            "swing_start_interval": stats(swing_intervals),
        },
        "joint_tracking": errors,
        "tracking_reference": "previous held command at encoder read; angles in degrees",
        "measurement_scope": "standalone lower_body test, software timestamps; not integrated-system scheduling validation",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="+", type=Path)
    parser.add_argument("--output", type=Path, help="JSON summary of all captures")
    args = parser.parse_args()
    summaries = []
    try:
        for path in args.logs:
            for index, (meta, rows) in enumerate(read_captures(path), 1):
                summary = summarize(meta, rows)
                summary.update(source=str(path), capture_index=index)
                summaries.append(summary)
                timing = summary["timing_us"]
                core_p99 = timing["core_work"]["p99"]
                print(f"{path.name} #{index}: period={int(meta['period_us']) / 1000:g}ms, "
                      f"rows={len(rows)}, core p99={core_p99}us, "
                      f"misses={summary['deadline_misses']}, skipped={summary['skipped_releases']}, "
                      f"faults={summary['fault_frames']}, full={meta.get('full', '?')}")
                for joint, result in summary["joint_tracking"].items():
                    if result["mae_deg"] is not None:
                        lag = result["lag_fit"]
                        suffix = f", fitted lag={lag['estimated_tracking_lag_ms']}ms" if lag else ""
                        print(f"  {joint}: MAE={result['mae_deg']:.2f}deg, max={result['max_abs_deg']:.2f}deg{suffix}")
        ignored = {"period_us", "capture_id_us", "count", "capacity", "full"}
        for summary in summaries[1:]:
            a, b = summaries[0]["metadata"], summary["metadata"]
            differences = sorted(k for k in set(a) | set(b) if k not in ignored and a.get(k) != b.get(k))
            if differences:
                print("Comparison conditions differ: " + ", ".join(differences))
        if args.output:
            if any(args.output.resolve() == path.resolve() for path in args.logs):
                raise ValueError("output must not overwrite an input capture")
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(json.dumps(summaries, ensure_ascii=False, indent=2, allow_nan=False) + "\n")
    except (OSError, ValueError, KeyError, TypeError) as exc:
        parser.exit(2, f"Timing analysis error: {exc}\n")


if __name__ == "__main__":
    main()
