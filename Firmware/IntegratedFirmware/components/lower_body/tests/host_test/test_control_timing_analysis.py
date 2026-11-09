import csv
import importlib.util
import io
import math
from pathlib import Path
import tempfile
import unittest
import subprocess
import sys

MODULE = Path(__file__).resolve().parents[2] / "tools/analyze_control_timing.py"
spec = importlib.util.spec_from_file_location("timing_analysis", MODULE)
analysis = importlib.util.module_from_spec(spec)
spec.loader.exec_module(analysis)


def fixture(modern=False):
    header = list(analysis.INT_FIELDS)
    header += [f"{prefix}_{j}" for prefix in ("held", "cmd", "meas", "read_at") for j in analysis.JOINTS]
    if modern:
        header += ["sync_read_start_us", "sync_read_end_us"]
        header += [f"{prefix}_{j}" for prefix in ("servo_status", "velocity_raw", "velocity_rad_s") for j in analysis.JOINTS]
    result = io.StringIO()
    result.write("monitor noise\nTIMING_META,period_us=10000,acc=0,speed=0,capture_id_us=1\n")
    if modern:
        result.write("TIMING_INFO,io_path=modern,read_mode=sync,write_bytes=2,servo_timeout_us=3000\n")
    result.write("TIMING_INFO,count=120,full=0,capacity=2048\n")
    writer = csv.writer(result, lineterminator="\n")
    writer.writerow(["TIMING", *header])
    for i in range(120):
        base = 1000000 + i * 10000
        row = {k: 0 for k in header}
        row.update(due_us=base, task_start_us=base + 20, task_end_us=base + 4900,
                   start_us=base + 25, imu_done_us=base + 125, read_done_us=base + 3500,
                   compute_done_us=base + 4000, write_begin_us=base + 4100, end_us=base + 4800,
                   releases=1, model_dt_ms=10, state=4, valid_mask=255,
                   read_attempted=1, write_attempted=1, phase=1, swing=(i // 45) % 2, steps=i // 45)
        for index, joint in enumerate(analysis.JOINTS):
            def angle(t):
                return 10 * math.sin(2 * math.pi * t / 90) if index in (1, 2, 3, 5, 6, 7) else 0.0
            row[f"cmd_{joint}"] = angle(i)
            row[f"held_{joint}"] = angle(i - 1)
            row[f"meas_{joint}"] = angle(i - 11)
            row[f"read_at_{joint}"] = 0 if modern else base + 2000
            if modern:
                row["sync_read_start_us"] = base + 150
                row["sync_read_end_us"] = base + 2000
                row[f"servo_status_{joint}"] = 0x24 if i == 2 and index == 2 else 0
                row[f"velocity_raw_{joint}"] = 0x8064
                row[f"velocity_rad_s_{joint}"] = -0.152891
        writer.writerow(["TIMING", *[row[k] for k in header]])
    result.write("TIMING_END,count=120\n")
    return result.getvalue()


class TimingAnalysisTests(unittest.TestCase):
    def parse(self, text):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "monitor.log"
            path.write_text(text)
            return analysis.read_captures(path)

    def test_real_adapter_dump(self):
        if len(sys.argv) < 2 or not Path(sys.argv[1]).is_file():
            self.skipTest("adapter executable not supplied")
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "adapter.log"
            subprocess.run([sys.argv[1], str(log)], check=True)
            meta, rows = analysis.read_captures(log)[0]
            self.assertEqual(len(rows), 3)
            self.assertEqual(meta["period_us"], "5000")
            self.assertAlmostEqual(rows[0]["cmd_LHP"], 1.0, places=3)
            self.assertEqual(rows[0]["read_at_LHP"], 103000)
            self.assertEqual(analysis.summarize(meta, rows)["deadline_misses"], 0)

    def test_valid_capture_and_lag(self):
        meta, rows = self.parse(fixture())[0]
        summary = analysis.summarize(meta, rows)
        self.assertEqual(summary["deadline_misses"], 0)
        self.assertEqual(summary["skipped_releases"], 0)
        self.assertEqual(summary["timing_us"]["write_call_interval"]["median"], 10000)
        self.assertEqual(summary["joint_tracking"]["LHP"]["lag_fit"]["estimated_tracking_lag_ms"], 100)
        self.assertIsNone(summary["joint_tracking"]["LHR"]["lag_fit"])
        self.assertEqual(summary["timing_us"]["swing_start_interval"]["median"], 450000)

    def test_modern_columns_and_status(self):
        meta, rows = self.parse(fixture(modern=True))[0]
        summary = analysis.summarize(meta, rows)
        self.assertEqual(meta["read_mode"], "sync")
        self.assertEqual(rows[0]["read_at_LHP"], 0)
        self.assertEqual(analysis.measurement_time(rows[0], "LHP"), 1002000)
        self.assertEqual(rows[0]["velocity_raw_LKP"], 0x8064)
        self.assertEqual(summary["servo_status_nonzero_frames"], 1)
        self.assertEqual(summary["invalid_active_read_frames"], 0)
        self.assertEqual(summary["joint_tracking"]["LKP"]["servo_status_nonzero_frames"], 1)
        self.assertAlmostEqual(summary["joint_tracking"]["LKP"]["max_abs_velocity_rad_s"], .152891)
        self.assertEqual(summary["joint_tracking"]["LHP"]["lag_fit"]["estimated_tracking_lag_ms"], 100)
        _, old = self.parse(fixture())[0]
        self.assertEqual(old[0]["servo_status_LKP"], 0)
        self.assertTrue(math.isnan(old[0]["velocity_rad_s_LKP"]))

    def test_truncated_and_wrong_count(self):
        with self.assertRaises(ValueError):
            self.parse(fixture().replace("TIMING_END,count=120\n", ""))
        with self.assertRaises(ValueError):
            self.parse(fixture().replace("TIMING_END,count=120", "TIMING_END,count=119"))

    def test_multiple_captures_and_invalid_sample(self):
        text = fixture()
        self.assertEqual(len(self.parse(text + text)), 2)
        meta, rows = self.parse(text)[0]
        rows[-1]["task_end_us"] = rows[-1]["due_us"] + 15000
        rows[-2]["releases"] = 2
        rows[0]["valid_mask"] = 0
        for j in analysis.JOINTS:
            rows[0][f"meas_{j}"] = math.nan
        summary = analysis.summarize(meta, rows)
        self.assertEqual(summary["deadline_misses"], 1)
        self.assertEqual(summary["skipped_releases"], 1)
        self.assertEqual(summary["invalid_active_read_frames"], 1)
        self.assertEqual(summary["joint_tracking"]["LHP"]["valid_samples"], 119)


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0]])
