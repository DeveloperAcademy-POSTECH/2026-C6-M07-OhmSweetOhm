#!/usr/bin/env python3
"""Compare recorder truth and named firmware S2R columns across fresh SIL runs."""
import argparse
import csv
from importlib.metadata import version
import json
from pathlib import Path
import re

import numpy as np

CONDITIONS = (
    "exp_w0", "exp_w5", "exp_a14", "exp_a15", "exp_a14_d",
    "exp_a14_dps", "exp_a14_soft", "exp_a14_all", "exp_lean_sign",
)
ARMS = tuple(f"{side}_{joint}" for side in ("l", "r") for joint in ("shoulder_pitch", "arm_roll"))
STOP = re.compile(r"walk end \((\w+)\): (\d+) steps")
MODE = re.compile(r"\[t=([0-9.]+)s\].*\bmode=(WALK|TRANSITION|E-STOP)\b")
SETTINGS = re.compile(r"^walking:.*\n(exp:.*)$", re.MULTILINE)
MISSING = float("nan")


def s2r_columns(log):
    columns = None
    frames = []
    for line in log.splitlines():
        if line.startswith("S2R_HEADER,"):
            columns = line.split(",")[3:]
        elif columns and line.startswith("S2R,"):
            fields = line.split(",")[3:]
            if len(fields) == len(columns):
                frames.append(dict(zip(columns, fields)))
    return frames


def rms(values):
    return float(np.sqrt(np.mean(np.square(values)))) if len(values) else MISSING


def correlation(a, b):
    return float(np.corrcoef(a, b)[0, 1]) if len(a) > 2 and np.std(a) and np.std(b) else MISSING


def peak_frequency(values, dt):
    if len(values) * dt < 1 or not np.std(values):
        return MISSING
    spectrum = abs(np.fft.rfft((values - values.mean()) * np.hanning(len(values))))
    return float(np.fft.rfftfreq(len(values), dt)[1 + np.argmax(spectrum[1:])])


def low_pass(values, hz, dt):
    filtered = np.empty_like(values)
    filtered[0] = values[0]
    alpha = -np.expm1(-2 * np.pi * hz * dt)
    for i in range(1, len(values)):
        filtered[i] = filtered[i - 1] + alpha * (values[i] - filtered[i - 1])
    return filtered


def load_truth(path):
    numeric = ("sim_s", "firmware_s", "roll_deg", "pitch_deg", "x_m", "gyro_y_rad_s",
               *(f"{kind}_{arm}" for arm in ARMS for kind in ("q", "target")))
    with path.open(newline="") as stream:
        reader = csv.DictReader(stream)
        data = np.array([tuple(float(row[field]) for field in numeric) for row in reader])
    return dict(zip(numeric, data.T))


def run_metrics(path):
    report = json.loads(path.read_text())
    log = path.with_suffix(".log").read_text(errors="replace")
    settings = SETTINGS.search(log)
    stop = STOP.search(log)
    modes = [(float(stamp), mode) for stamp, mode in MODE.findall(log)]
    stats = report["realtime"]
    row = {
        "scenario": report["scenario"], "run": path.stem, "passed": report["passed"],
        "scale": stats["scale"], "mean_rtf": stats["mean_rtf"], "max_lag_ms": stats["max_lag_ms"],
        "rt_lag_count": sum(line.startswith("RT_LAG ") for line in log.splitlines()),
        "estop": any(mode == "E-STOP" for _, mode in modes),
        "tilt_abort": "gait abort:" in log, "walk_end": stop is not None,
        "settings": settings[1] if settings else "",
    }
    frames = s2r_columns(log)
    push_index = next((i for i, frame in enumerate(frames) if frame["phase"] == "PUSH"), None)
    walk_mode = next((stamp for stamp, mode in modes if mode == "WALK"), None)
    starts = [hit[0] for item in report["assertions"] if item["expectation"].get("log", "").startswith("walking:")
              for hit in item["evidence"]]
    if push_index is None or walk_mode is None or not starts:
        return row, None
    truth = load_truth(path.with_suffix(".csv"))
    if not truth:
        return row, None
    fw_time = np.array([float(frame["walk_ms"]) / 1000 + starts[0] for frame in frames])
    start = fw_time[push_index]
    end = min(fw_time[-1], next((stamp for stamp, mode in modes
                               if stamp > walk_mode and mode in {"TRANSITION", "E-STOP"}), np.inf))
    mask = (truth["firmware_s"] >= max(walk_mode, start)) & (truth["firmware_s"] <= end)
    if np.count_nonzero(mask) < 3:
        return row, None
    t = truth["sim_s"][mask] - np.interp(start, truth["firmware_s"], truth["sim_s"])
    dt = float(np.median(np.diff(t)))
    roll, pitch = (truth[key][mask] for key in ("roll_deg", "pitch_deg"))
    gyro = np.rad2deg(truth["gyro_y_rad_s"][mask])
    pitch_rate = np.gradient(pitch, dt)
    filtered_rate = low_pass(pitch_rate, 20, dt)
    initial, steady = t < 1.5, t >= 1.5
    frame_indices = np.nonzero((fw_time >= start) & (fw_time <= end))[0]
    fw_t = fw_time[frame_indices]

    def field(name):
        return np.array([float(frames[i][name]) for i in frame_indices])

    steps = field("steps")
    push_markers = [i for i in frame_indices
                    if frames[i]["phase"] == "PUSH" and (i == push_index or frames[i - 1]["phase"] != "PUSH")]
    periods = np.diff(fw_time[push_markers])
    row.update(
        start_min_pitch_deg=float(pitch[initial].min()) if initial.any() else MISSING,
        pitch_rate_rms_dps=rms(filtered_rate), pitch_rate_max_abs_dps=float(abs(filtered_rate).max()),
        pitch_roll_r=correlation(pitch, roll), gyro_y_truth_rate_r=correlation(gyro, pitch_rate),
        peak_abs_roll_deg=float(abs(roll).max()),
        step_period_mean_s=float(periods.mean()) if len(periods) else MISSING,
        step_period_std_s=float(periods.std()) if len(periods) else MISSING,
        push_mm_by_step=" ".join(f"{float(frames[i]['push_mm']):g}" for i in push_markers),
        steps=int(stop[2]) if stop else int(steps[-1]), walk_s=end - walk_mode, post_push_s=end - start,
        x_m=float(truth["x_m"][mask][-1] - np.interp(walk_mode, truth["firmware_s"], truth["x_m"])),
        firmware_pitch_rms_error_deg=rms(field("pitch_deg") - np.interp(fw_t, truth["firmware_s"], truth["pitch_deg"])),
    )
    if steady.sum() > 1:
        row.update(steady_pitch_std_deg=float(pitch[steady].std()), steady_min_pitch_deg=float(pitch[steady].min()),
                   steady_mean_pitch_deg=float(pitch[steady].mean()), pitch_peak_hz=peak_frequency(pitch[steady], dt),
                   roll_peak_hz=peak_frequency(roll[steady], dt))
    if "gyro_y_f" in frames[0] and row["settings"] and (
        "damp=ON" in row["settings"] or "angle=ON" in row["settings"]
        or "swing=ON" in row["settings"] or "lean=0" not in row["settings"]
    ):
        truth_rate = np.interp(fw_t, truth["firmware_s"][mask], low_pass(pitch_rate, 12, dt))
        row["firmware_gyro_y_truth_rate_r"] = correlation(field("gyro_y_f"), truth_rate)
    if "soft_active" in frames[0]:
        for label, offset in (("stance", "bal_st_deg"), ("swing", "bal_sw_deg")):
            values = field(offset)
            row[f"{label}_offset_max_abs_deg"] = float(abs(values).max())
            row[f"{label}_offset_rms_deg"] = rms(values)
            role = np.ones(len(values), dtype=bool) if label == "stance" else np.array(
                [frames[i]["phase"] in {"SWING", "LAND"} for i in frame_indices])
            row[f"{label}_saturated_pct"] = float(100 * np.mean(abs(values[role]) >= 6)) if role.any() else MISSING
        row["soft_active_frames"] = int(field("soft_active").sum())
    arm_mask = (truth["firmware_s"] >= walk_mode) & (truth["firmware_s"] <= end)
    for arm in ARMS:
        row[f"{arm}_range_deg"] = float(np.rad2deg(np.ptp(truth[f"q_{arm}"][arm_mask])))
        row[f"{arm}_target_range_deg"] = float(np.rad2deg(np.ptp(truth[f"target_{arm}"][arm_mask])))
    row["arm_max_range_deg"] = max(row[f"{arm}_range_deg"] for arm in ARMS)
    row["arm_max_target_range_deg"] = max(row[f"{arm}_target_range_deg"] for arm in ARMS)
    return row, (t, pitch)


def stats(values):
    finite = [value for value in values if value is not None and np.isfinite(value)]
    return (float(np.mean(finite)), float(np.std(finite, ddof=1 if len(finite) > 1 else 0))) if finite else (MISSING, MISSING)


def fmt(group, field, digits=2):
    mean, sd = stats(row.get(field) for row in group)
    return f"{mean:.{digits}f} ± {sd:.{digits}f}" if np.isfinite(mean) else "—"


def metric_table(groups, fields):
    lines = ["| 조건 | " + " | ".join(label for _, label in fields) + " |",
             "|---|" + "---:|" * len(fields)]
    for name, group in groups.items():
        lines.append("| " + " | ".join([name, *(fmt(group, field, 3) for field, _ in fields)]) + " |")
    return lines


def summarize(groups, repeat, retries):
    lines = [
        "# 양파카 보행 뒤로 넘어짐 실험", "",
        f"MuJoCo {version('mujoco')} · BAM {version('better-actuator-models')} · 목표 {repeat}회/조건",
        "", "recorder 2 ms의 truth와 펌웨어 S2R 약 100 Hz를 사용했다. 보행 구간은 mode=WALK부터 "
        "walk end에 해당하는 마지막 S2R까지이며, 첫 PUSH를 t=0으로 정렬했다. "
        "완료 로그가 없는 실행은 마지막 S2R에서 잘랐다. 평균 ± 표본 표준편차이며 구간이 없으면 —로 표기했다.",
        "", "| 조건 | 통과/실행 | 출발 최저 ° | 이후 pitch σ ° | 이후 최저 ° | 이후 평균 ° | 전진 m | E-STOP / tilt abort |",
        "|---|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for name, group in groups.items():
        cells = [name, f"{sum(row['passed'] for row in group)}/{len(group)}",
                 *(fmt(group, key, 3 if key == "x_m" else 2) for key in (
                     "start_min_pitch_deg", "steady_pitch_std_deg", "steady_min_pitch_deg", "steady_mean_pitch_deg", "x_m")),
                 f"{sum(row['estop'] for row in group)} / {sum(row['tilt_abort'] for row in group)}"]
        lines.append("| " + " | ".join(cells) + " |")
    lines += ["", "## 보행 시계와 팔", "",
              "| 조건 | 걸음 수 | 보행 s | 걸음 주기 s | 실행 내 주기 σ s | peak abs(roll) ° | 팔 실측 최대 가동 ° | 팔 목표 최대 가동 ° |",
              "|---|---:|---:|---:|---:|---:|---:|---:|"]
    for name, group in groups.items():
        cells = [name, *(fmt(group, key, 3) for key in ("steps", "walk_s", "step_period_mean_s",
                  "step_period_std_s", "peak_abs_roll_deg", "arm_max_range_deg", "arm_max_target_range_deg"))]
        lines.append("| " + " | ".join(cells) + " |")
    lines += ["", "## pitch·roll 및 발목 피드백", ""]
    lines += metric_table(groups, (
        ("pitch_rate_rms_dps", "pitch rate RMS °/s"),
        ("pitch_rate_max_abs_dps", "pitch rate peak °/s"),
        ("pitch_peak_hz", "pitch 주파수 Hz"),
        ("roll_peak_hz", "roll 주파수 Hz"),
        ("pitch_roll_r", "pitch–roll r"),
        ("firmware_pitch_rms_error_deg", "추정 pitch RMS 오차 °"),
    ))
    lines += [""]
    lines += metric_table(groups, (
        ("stance_offset_max_abs_deg", "stance peak °"),
        ("stance_offset_rms_deg", "stance RMS °"),
        ("stance_saturated_pct", "stance 포화 %"),
        ("swing_offset_max_abs_deg", "swing peak °"),
        ("swing_offset_rms_deg", "swing RMS °"),
        ("swing_saturated_pct", "swing 포화 %"),
    ))
    lines += ["", "## 단계별 PUSH (mm)", ""]
    for condition, group in groups.items():
        series = [[float(value) for value in row.get("push_mm_by_step", "").split()] for row in group]
        steps = zip(*[run for run in series if run])
        formatted = [f"{mean:.2f} ± {sd:.2f}" for mean, sd in map(stats, steps)]
        lines.append(f"- {condition} · " + (", ".join(formatted) if formatted else "—"))
    lines += ["", "각 조건에서 공통으로 관측된 PUSH까지 표시했다.", "", "## 부호 검증", ""]
    if groups["exp_w0"] and groups["exp_lean_sign"]:
        delta = stats(row.get("steady_mean_pitch_deg") for row in groups["exp_lean_sign"])[0] - stats(
            row.get("steady_mean_pitch_deg") for row in groups["exp_w0"])[0]
        check = "기대 방향과 일치" if delta > 0 else "기대 방향 미확인"
        lines.append(f"- lean 2°와 w 0 mm의 정상 보행 평균 pitch 차이 {delta:+.3f}° ({check}).")
    all_rows = [row for group in groups.values() for row in group]
    lines += [
        f"- body gyro_y와 truth pitch 미분의 실행별 상관 {fmt(all_rows, 'gyro_y_truth_rate_r', 3)}.",
        f"- 펌웨어 LPF gyro_y와 12 Hz LPF truth pitch 미분의 실행별 상관 "
        f"{fmt(all_rows, 'firmware_gyro_y_truth_rate_r', 3)}.",
        "", "## 실행 조건", "",
    ]
    for scale in sorted({row["scale"] for row in all_rows}):
        group = [row for row in all_rows if row["scale"] == scale]
        lines.append(f"- scale {scale:g}, {len(group)}회, 평균 RTF {fmt(group, 'mean_rtf', 4)}, "
                     f"최대 관측 lag {max(row['max_lag_ms'] for row in group):.1f} ms, "
                     f"RT_LAG {sum(row['rt_lag_count'] for row in group)}회.")
    if retries:
        lines += ["", "RT_LAG가 기록된 조건은 동일한 시나리오를 낮은 scale로 한 번씩 재실행했다. "
                  "위 결과에는 동일 scale의 기본 실행 45회가 들어간다.", ""]
        retry_groups = {name: [row for row in retries if row["scenario"] == name]
                        for name in groups if any(row["scenario"] == name for row in retries)}
        lines += metric_table(retry_groups, (
            ("scale", "scale"), ("mean_rtf", "RTF"), ("max_lag_ms", "최대 lag ms"),
            ("start_min_pitch_deg", "출발 최저 °"), ("steady_pitch_std_deg", "이후 pitch σ °"),
        ))
        lines += ["", f"재실행 {sum(row['passed'] for row in retries)}/{len(retries)}회 통과, "
                  f"RT_LAG {sum(row['rt_lag_count'] for row in retries)}회."]
    lines += [
        "", "15걸음 plan에 soft start의 두 걸음이 포함된다. 정상 종료 로그에는 기존의 마지막 "
        "0 mm 정지 걸음이 더해진다. metrics.csv에는 실행별 push 추이, rate와 주파수, "
        "추정 pitch 오차 및 발목 피드백 목표를 기록했다. 포화율은 기본 6° clamp 도달 프레임 비율이다.",
        "", "SIL의 질량 중심과 실제 양파카의 질량 중심에 차이가 있을 수 있다. SIL 수치는 조건 간 "
        "비교에 사용했다. 실물에서 시험할 때는 가장 낮은 게인 프리셋부터 시작한다. 뒤쪽 외력 스윕은 미실시.",
    ]
    return "\n".join(lines) + "\n"


def plot_traces(path, traces, zoom_only):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    plt.style.use("seaborn-v0_8-whitegrid")
    fig, axes = plt.subplots(1, 1 if zoom_only else 2, figsize=(10 if zoom_only else 15, 5.4), squeeze=False)
    axes = axes[0]
    colors = ("#374151", "#00897b", "#bf402e", "#a97400", "#7c3ea0", "#2767bb", "#75952a", "#bd527c", "#067f9c")
    for (name, runs), color in zip(traces.items(), colors):
        if not runs:
            continue
        # Stop each mean at the shortest run so its sample count stays fixed.
        t = np.arange(0, min(x[-1] for x, _ in runs), .002)
        if not len(t):
            continue
        mean = np.mean([np.interp(t, x, y) for x, y in runs], axis=0)
        for ax in axes:
            ax.plot(t, mean, label=name.removeprefix("exp_"), color=color, lw=1.7)
    for ax in axes:
        ax.set(xlabel="Seconds from first PUSH", ylabel="Pitch (deg)")
        ax.axhline(0, color="#a1a1aa", lw=0.8)
        ax.axvline(1.5, color="#71717a", lw=0.9, ls="--")
    axes[-1].set(xlim=(0, 2), title="Start · 0–2 s")
    if not zoom_only:
        axes[0].set(title="Walking interval", xlim=(0, None))
    handles, labels = axes[-1].get_legend_handles_labels()
    fig.legend(handles, labels, loc="lower center", ncols=5 if zoom_only else 9, frameon=False)
    fig.suptitle("Yangpaca · Mean body pitch by SIL condition")
    fig.tight_layout(rect=(0, .10 if zoom_only else .06, 1, .96))
    fig.savefig(path, dpi=160)
    plt.close(fig)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="directory with scenario .json/.csv/.log sets")
    parser.add_argument("--output", type=Path, help="report directory (defaults to parent of input)")
    parser.add_argument("--retries", type=Path, help="optional reruns after RT_LAG")
    parser.add_argument("--repeat", type=int, default=5)
    args = parser.parse_args()
    if args.repeat < 1:
        parser.error("--repeat must be positive")
    output = args.output or args.input.parent
    groups = {name: [] for name in CONDITIONS}
    traces = {name: [] for name in CONDITIONS}
    for path in sorted(args.input.glob("*.json")):
        if not any(path.stem.endswith(f"-{name}") for name in CONDITIONS):
            continue
        if not path.with_suffix(".log").is_file() or not path.with_suffix(".csv").is_file():
            parser.error(f"missing .log or .csv for {path.stem}")
        row, trace = run_metrics(path)
        groups[row["scenario"]].append(row)
        if trace is not None:
            traces[row["scenario"]].append(trace)
    rows = [row for group in groups.values() for row in group]
    if not rows:
        parser.error("no experiment runs found")
    output.mkdir(parents=True, exist_ok=True)
    fields = list(dict.fromkeys(key for row in rows for key in row))
    with (output / "metrics.csv").open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fields)
        writer.writeheader()
        writer.writerows(rows)
    retries = [run_metrics(path)[0] for path in sorted(args.retries.glob("*.json"))] if args.retries else []
    (output / "summary.md").write_text(summarize(groups, args.repeat, retries))
    plot_traces(output / "pitch_overlay.png", traces, zoom_only=False)
    plot_traces(output / "start_zoom.png", traces, zoom_only=True)
    print(f"{len(rows)} runs analyzed in {output}")
    return int(any(len(group) != args.repeat for group in groups.values()))


if __name__ == "__main__":
    raise SystemExit(main())
