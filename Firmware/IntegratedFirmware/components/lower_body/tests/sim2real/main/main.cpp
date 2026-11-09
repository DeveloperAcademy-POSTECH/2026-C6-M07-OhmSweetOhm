// sim2real: Yangpaca rocking gait on hardware.
//
// The gait (RockingStepper) is a 1:1 port of the MuJoCo-verified reference
// tests/tilt_rock/sim/rocking_gait.py (BAM STS3215 + 40 ms latency + complementary
// filter). Hardware lifecycle, IMU, servo I/O and safety reuse the lower_body
// component (LowerBodyRuntime), with read-only IMU observations. tilt_rock is
// not modified.
//
// While walking, each 10 ms cycle mirrors Sim.control() in the reference:
//   IMU update -> servo read (logging) -> gait.update(roll, gyro roll rate)
//   -> joint rate limit (400 deg/s) -> SYNC_WRITE goal positions.
// Outside walking (arm, stand) the runtime's own step() is used as in tilt_rock.

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdarg>
#include <limits>
#include <cstdio>

#include "DiagnosticLog.h"
#include "ImuMounting.h"
#include "RockingStepper.h"
#include "config/tilt_config.h"
#include "driver/usb_serial_jtag.h"
#include "driver/usb_serial_jtag_vfs.h"
#include "esp_attr.h"
#include "esp_err.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "gait/DcmStepping.h"
#include "pose/JointMap.h"
#include "runtime/LowerBodyRuntime.h"

namespace {

using tilt::runtime::ControllerState;
using sim2real::Phase;
constexpr float kRadToDeg = 57.2957795f;
constexpr float kEmergencyTiltRad = 60.0f * tilt::DEG2RAD;  // runtime E-stop (torque off)
constexpr float kWalkAbortTiltDeg = 25.0f;                   // gait abort -> slew to stand
constexpr std::uint32_t kGapAbortMs = 50;
constexpr float kStrideMaxMm = 30.0f;
constexpr bool kRequireImuCheckEachBoot = true;

enum class Tag { kInfo, kHelp, kParams, kStatus, kStop, kImu, kS2r,
                 kS2rHeader, kMap, kMount, kCal, kCount };
constexpr const char* kTags[] = {"INFO", "HELP", "PARAMS", "STATUS", "STOP", "IMU",
                                "S2R", "S2R_HEADER", "MAP", "MOUNT", "CAL"};
DRAM_ATTR sim2real::DiagnosticLog s_log;
std::uint32_t s_sequences[static_cast<int>(Tag::kCount)]{};
std::int64_t s_boot_us = 0;

void logLine(Tag tag, const char* format, ...) __attribute__((format(printf, 2, 3)));
void logLine(Tag tag, const char* format, ...) {
    const auto index = static_cast<int>(tag);
    std::va_list args;
    va_start(args, format);
    s_log.push(kTags[index], ++s_sequences[index], (esp_timer_get_time() - s_boot_us) / 1000,
               format, args, tag == Tag::kS2r || tag == Tag::kS2rHeader);
    va_end(args);
}

// Only this low-priority task touches stdout after console initialization.
void logTask(void*) {
    sim2real::DiagnosticLog::Line line;
    std::uint32_t reported_drops = 0;
    while (true) {
        if (!s_log.pop(line)) { vTaskDelay(1); continue; }
        const auto drops = s_log.dropped();
        if (drops != reported_drops) {
            char notice[96];
            const int n = std::snprintf(notice, sizeof(notice), "Log warning: %lu lines dropped\n", static_cast<unsigned long>(drops));
            std::fwrite(notice, 1, static_cast<std::size_t>(n), stdout);
            reported_drops = drops;
        }
        std::fwrite(line.text, 1, line.size, stdout);
    }
}

tilt::imu::Mounting imuMounting() {
    return {tilt_dcm_test::kImuSwapXY,
            {tilt_dcm_test::kImuSignX, tilt_dcm_test::kImuSignY, tilt_dcm_test::kImuSignZ},
            tilt_dcm_test::kImuMountRollDeg * tilt::DEG2RAD,
            tilt_dcm_test::kImuMountPitchDeg * tilt::DEG2RAD,
            {tilt_dcm_test::kImuGyroBiasCounts[0], tilt_dcm_test::kImuGyroBiasCounts[1],
             tilt_dcm_test::kImuGyroBiasCounts[2]}, tilt_dcm_test::kImuVerified};
}

tilt::runtime::LowerBodyRuntime s_runtime(imuMounting());
auto& s_controller = s_runtime.controller();
sim2real::RockingStepper s_gait;

enum class Mode { kIdle, kWalking, kReturning };
Mode s_mode = Mode::kIdle;
std::int64_t s_walk_start_us = 0, s_last_cycle_us = 0;
bool s_csv = false, s_imu_monitor = false;
std::int64_t s_next_monitor_us = 0;
bool s_mapping_checked_this_boot = false, s_calibrating = false;

struct ImuStats {
    std::uint32_t ok = 0, fail = 0, consec_fail = 0;
    std::int64_t read_us_max = 0, dt_min_us = 0, dt_max_us = 0, loop_dt_max_us = 0;
    std::int64_t previous_success_us = 0;
} s_imu_stats;

void observeImuRead() {
    const auto& r = s_runtime.imuReadObservation();
    if (!r.attempted) return;  // no physical read when IMU initialization failed
    s_imu_stats.read_us_max = std::max(s_imu_stats.read_us_max, r.read_us);
    if (!r.succeeded) { ++s_imu_stats.fail; ++s_imu_stats.consec_fail; return; }
    ++s_imu_stats.ok;
    s_imu_stats.consec_fail = 0;
    if (s_imu_stats.previous_success_us != 0) {
        const auto dt = r.finished_us - s_imu_stats.previous_success_us;
        if (s_imu_stats.dt_min_us == 0 || dt < s_imu_stats.dt_min_us) s_imu_stats.dt_min_us = dt;
        s_imu_stats.dt_max_us = std::max(s_imu_stats.dt_max_us, dt);
    }
    s_imu_stats.previous_success_us = r.finished_us;
}
tilt::actuator::JointReadback s_last_read;

// Walk statistics for the run summary.
struct RunStats { float max_abs_roll = 0, max_abs_pitch = 0; std::uint32_t write_errors = 0; } s_run;

const char* stateName(ControllerState s) {
    switch (s) {
        case ControllerState::kUnarmed: return "UNARMED";
        case ControllerState::kArmedHold: return "ARMED_HOLD";
        case ControllerState::kMovingToStand: return "MOVING_TO_STAND";
        case ControllerState::kStanding: return "STANDING";
        case ControllerState::kStepping: return "STEPPING";
        case ControllerState::kStepTest: return s_mode == Mode::kIdle ? "STEP_TEST" : "SIM2REAL_WALK";
    }
    return "?";
}

void printHelp() {
    logLine(Tag::kHelp, "IMU: i live values ON/OFF | SPACE torque off | ? help");
    logLine(Tag::kHelp, "Direction (torque off): left side down -> roll -; right side down -> roll +");
    logLine(Tag::kHelp, "Pitch: lean forward -> pitch +; lean backward -> pitch -");
    logLine(Tag::kHelp, "Adjust: X/Y/Z flip axis sign | W swap X/Y (stationary only)");
    logLine(Tag::kHelp, "Then hold level: L calibrate (~1 s) -> k confirm -> P print constants");
}

void printParams() {
    const auto& p = s_gait.params();
    logLine(Tag::kParams, "params: stride=%.1f mm lift=%.1f mm roll_target=%.1f deg k_push=%.2f push_ext=%.1f mm "
                "roll_trig=%.1f deg land=%s rate_land=%.1f dps t_push/lift/land/dsp=%lu/%lu/%lu/%lu ms "
                "timeout=%lu ms vmax=%.0f dps",
                double(p.stride_mm), double(p.lift_mm), double(p.roll_target_deg), double(p.k_push),
                double(p.push_ext_mm), double(p.roll_trig_deg),
                p.land_mode == sim2real::LandMode::kRate ? "rate" : p.land_mode == sim2real::LandMode::kPeak ? "peak" : "level",
                double(p.rate_land_dps), (unsigned long)p.t_push_ms, (unsigned long)p.t_lift_ms,
                (unsigned long)p.t_land_ms, (unsigned long)p.t_dsp_ms, (unsigned long)p.timeout_ms,
                double(p.vmax_deg_s));
}

void printStatus() {
    const auto& imu = s_runtime.imuProcessor().sample();
    logLine(Tag::kStatus, "state=%s mode=%s imu=%s roll=%.1f pitch=%.1f phase=%s stance=%c steps=%lu push=%.1f mm",
                stateName(s_controller.state()),
                s_mode == Mode::kWalking ? "walking" : s_mode == Mode::kReturning ? "returning" : "idle",
                imu.valid ? "ok" : "invalid", double(imu.roll_rad * kRadToDeg), double(imu.pitch_rad * kRadToDeg),
                sim2real::phaseName(s_gait.phase()), s_gait.stance() == sim2real::Leg::kLeft ? 'L' : 'R',
                (unsigned long)s_gait.steps(), double(s_gait.pushNow()));
}

void printStop(const char* reason, esp_err_t result) {
    logLine(Tag::kStop, "STOP: %s; torque-off %s", reason, esp_err_to_name(result));
}

void eStop(const char* reason) {
    s_mode = Mode::kIdle;
    printStop(reason, s_runtime.disarm());
}

// Arm, then remove the factory acceleration cap (reg85=50 -> 0, volatile with
// lock=1) and set reg41=0 so the servo matches the BAM model (no profile).
void armServos() {
    const auto armed = s_runtime.arm();
    if (armed.error != ESP_OK) {
        logLine(Tag::kInfo, "arm rejected: %s (stage %d, joint %d, cleanup %s)", esp_err_to_name(armed.error),
                    int(armed.stage), armed.failed_joint, esp_err_to_name(armed.cleanup_error));
        return;
    }
    const auto acc = s_runtime.setAccelerationLimit(0, 0);
    if (acc.error != ESP_OK) {
        logLine(Tag::kInfo, "reg85/reg41 setup failed at joint %d: %s", acc.failed_joint, esp_err_to_name(acc.error));
        eStop("acceleration setup failed (servo would keep the 50 cap)");
        return;
    }
    for (int j = 0; j < tilt::NUM_JOINTS; ++j)
        logLine(Tag::kInfo, "armed %s reg85/reg41=%u/%u (volatile)", tilt::JOINT_NAME[j],
                unsigned(acc.after_policy[j].r85), unsigned(acc.after_policy[j].r41));
    logLine(Tag::kInfo, "next: s (stand), verify IMU and k, then w (walk)");
}

void startWalking() {
    const auto& imu = s_runtime.imuProcessor().sample();
    if (s_controller.state() != ControllerState::kStanding) { logLine(Tag::kInfo, "walk rejected: reach STANDING first (o, s)"); return; }
    if (s_calibrating) { logLine(Tag::kInfo, "walk rejected: level calibration in progress"); return; }
    if (kRequireImuCheckEachBoot && !s_mapping_checked_this_boot) {
        logLine(Tag::kInfo, "walk rejected: confirm IMU mapping with k this boot (see README sign table)"); return;
    }
    if (!s_runtime.imuAvailable() || !imu.valid || !s_runtime.imuProcessor().mounting().verified) {
        logLine(Tag::kInfo, "walk rejected: IMU unavailable or mapping not verified"); return;
    }
    if (!s_controller.beginDiagnostic()) { logLine(Tag::kInfo, "walk rejected by controller"); return; }
    s_walk_start_us = esp_timer_get_time();
    s_gait.start(0, sim2real::Leg::kLeft);
    s_controller.diagnosticTarget(s_gait.command());
    s_run = RunStats{};
    s_mode = Mode::kWalking;
    logLine(Tag::kInfo, "walking: stride %.1f mm (x = stop, SPACE = torque off)", double(s_gait.params().stride_mm));
    if (s_csv) logLine(Tag::kS2rHeader, "walk_ms,phase,stance,steps,roll_deg,rate_dps,pitch_deg,push_mm,peak_deg,"
                           "cmd_LHR,cmd_LHP,cmd_LKP,cmd_LAP,cmd_RHR,cmd_RHP,cmd_RKP,cmd_RAP,"
                           "meas_LHR,meas_LHP,meas_LKP,meas_LAP,meas_RHR,meas_RHP,meas_RKP,meas_RAP,valid_mask");
}

void requestStop() {
    if (s_mode != Mode::kWalking) return;
    if (!s_gait.stopRequested()) { s_gait.requestStop(); logLine(Tag::kInfo, "stop requested: finishing with a zero-stride step"); }
    else { s_gait.abort(); s_mode = Mode::kReturning; logLine(Tag::kInfo, "abort: slewing to stand"); }
}

template <typename T> void adjust(T& v, T d, T lo, T hi, const char* name) {
    v = std::clamp<T>(v + d, lo, hi);
    logLine(Tag::kInfo, "%s = %.1f", name, double(v));
}

bool stationaryForImuEdit() {
    const auto state = s_controller.state();
    if (s_mode != Mode::kIdle || (state != ControllerState::kUnarmed &&
        state != ControllerState::kArmedHold && state != ControllerState::kStanding)) {
        logLine(Tag::kInfo, "IMU edit rejected: stop in UNARMED/ARMED_HOLD/STANDING first"); return false;
    }
    if (s_calibrating) { logLine(Tag::kInfo, "IMU edit rejected: level calibration in progress"); return false; }
    return true;
}

void printImuMap() {
    const auto& m = s_runtime.imuProcessor().mounting();
    logLine(Tag::kMap, "swap_xy=%d sign=%d/%d/%d verified=%d checked_this_boot=%d", int(m.swap_xy),
            m.sign[0], m.sign[1], m.sign[2], int(m.verified), int(s_mapping_checked_this_boot));
}

void printMounting() {
    const auto& m = s_runtime.imuProcessor().mounting();
    logLine(Tag::kMount, "#pragma once");
    logLine(Tag::kMount, "namespace tilt_dcm_test {");
    logLine(Tag::kMount, "inline constexpr bool kImuSwapXY = %s;", m.swap_xy ? "true" : "false");
    const char* axes[] = {"X", "Y", "Z"};
    for (int j = 0; j < 3; ++j)
        logLine(Tag::kMount, "inline constexpr int kImuSign%s = %+d;", axes[j], m.sign[j]);
    logLine(Tag::kMount, "inline constexpr bool kImuVerified = %s;", m.verified ? "true" : "false");
    logLine(Tag::kMount, "inline constexpr float kImuMountRollDeg = %.6ff;", double(m.roll_rad * kRadToDeg));
    logLine(Tag::kMount, "inline constexpr float kImuMountPitchDeg = %.6ff;", double(m.pitch_rad * kRadToDeg));
    logLine(Tag::kMount, "inline constexpr float kImuGyroBiasCounts[3] = {%.6ff, %.6ff, %.6ff};",
            double(m.gyro_bias_counts[0]), double(m.gyro_bias_counts[1]), double(m.gyro_bias_counts[2]));
    logLine(Tag::kMount, "}  // namespace tilt_dcm_test");
}

void handleInput(std::uint8_t c) {
    auto& p = s_gait.params();
    switch (c) {
        case 'o':
            if (s_calibrating) logLine(Tag::kInfo, "arm rejected: level calibration in progress");
            else if (s_mode == Mode::kIdle) armServos();
            break;
        case 's': if (s_calibrating || s_mode != Mode::kIdle || !s_runtime.beginStanding()) logLine(Tag::kInfo, "stand rejected"); break;
        case 'w': if (s_mode == Mode::kIdle) startWalking(); break;
        case 'x': requestStop(); break;
        case '+': adjust(p.stride_mm, 5.0f, 0.0f, kStrideMaxMm, "stride_mm"); break;
        case '-': adjust(p.stride_mm, -5.0f, 0.0f, kStrideMaxMm, "stride_mm"); break;
        case 't': adjust(p.roll_target_deg, 0.5f, 2.0f, 8.0f, "roll_target_deg"); break;
        case 'y': adjust(p.roll_target_deg, -0.5f, 2.0f, 8.0f, "roll_target_deg"); break;
        case '[': adjust(p.rate_land_dps, -5.0f, -60.0f, 20.0f, "rate_land_dps"); break;
        case ']': adjust(p.rate_land_dps, 5.0f, -60.0f, 20.0f, "rate_land_dps"); break;
        case 'u': adjust(p.lift_mm, 2.0f, 4.0f, 20.0f, "lift_mm"); break;
        case 'j': adjust(p.lift_mm, -2.0f, 4.0f, 20.0f, "lift_mm"); break;
        case 'c':
            s_csv = !s_csv;
            if (s_csv) s_imu_monitor = false;
            logLine(Tag::kInfo, "CSV %s", s_csv ? "ON (IMU monitor OFF)" : "OFF");
            break;
        case 'i':
            s_imu_monitor = !s_imu_monitor;
            if (s_imu_monitor) { s_csv = false; s_imu_stats = {}; s_next_monitor_us = 0; }
            logLine(Tag::kInfo, "IMU monitor %s", s_imu_monitor ? "ON (i to stop)" : "OFF");
            break;
        case 'X': case 'Y': case 'Z': case 'W':
            if (!stationaryForImuEdit()) break;
            if (c == 'W') s_runtime.imuProcessor().swapXY();
            else s_runtime.imuProcessor().flipAxis(c == 'X' ? 0 : c == 'Y' ? 1 : 2);
            s_mapping_checked_this_boot = false;
            printImuMap();
            break;
        case 'L':
            if (!stationaryForImuEdit()) break;
            if (!s_runtime.imuAvailable()) { logLine(Tag::kInfo, "calibration rejected: IMU unavailable"); break; }
            s_mapping_checked_this_boot = false;
            s_calibrating = true;
            s_runtime.imuProcessor().startLevelCalibration();
            logLine(Tag::kCal, "level calibration: keep still for 100 successful samples (~1 s), then k");
            break;
        case 'k':
            if (!stationaryForImuEdit()) break;
            if (!s_runtime.imuAvailable() || !s_runtime.imuProcessor().sample().valid) {
                logLine(Tag::kInfo, "mapping confirmation rejected: IMU unavailable/invalid"); break;
            }
            s_runtime.imuProcessor().confirmMapping();
            s_mapping_checked_this_boot = true;
            printImuMap();
            break;
        case 'P': if (stationaryForImuEdit()) printMounting(); break;
        case 'p': printStatus(); break;
        case 'v': printParams(); break;
        case '?': case 'h': printHelp(); break;
        default: break;
    }
}

void finishWalk(const char* why) {
    s_controller.finishDiagnostic();   // controller command = stand pose (gait ended there)
    s_mode = Mode::kIdle;
    const float secs = float(esp_timer_get_time() - s_walk_start_us) / 1e6f;
    logLine(Tag::kInfo, "walk end (%s): %lu steps in %.1f s, max |roll| %.1f deg, max |pitch| %.1f deg, write errors %lu",
                why, (unsigned long)s_gait.steps(), double(secs), double(s_run.max_abs_roll),
                double(s_run.max_abs_pitch), (unsigned long)s_run.write_errors);
}

// One walking cycle; mirrors Sim.control() + Sim.step() of the reference.
void walkCycle(float dt_s) {
    s_runtime.updateImu(dt_s);
    observeImuRead();
    const auto& imu = s_runtime.imuProcessor().sample();
    if (!imu.valid) {
        char reason[128];
        const auto last_ok = s_runtime.imuReadObservation().last_success_us;
        std::snprintf(reason, sizeof(reason), "IMU invalid while walking; consec_fail=%lu last_ok_age_ms=%lld",
            static_cast<unsigned long>(s_imu_stats.consec_fail),
            last_ok == 0 ? -1LL : static_cast<long long>((esp_timer_get_time() - last_ok) / 1000));
        eStop(reason); return;
    }
    const float roll_deg = imu.roll_rad * kRadToDeg, pitch_deg = imu.pitch_rad * kRadToDeg;
    const float rate_dps = imu.gyro_rad_s[0] * kRadToDeg;
    if (std::max(std::fabs(imu.roll_rad), std::fabs(imu.pitch_rad)) > kEmergencyTiltRad) { eStop("tilt > 60 deg"); return; }
    s_run.max_abs_roll = std::max(s_run.max_abs_roll, std::fabs(roll_deg));
    s_run.max_abs_pitch = std::max(s_run.max_abs_pitch, std::fabs(pitch_deg));
    if (s_mode == Mode::kWalking && std::max(std::fabs(roll_deg), std::fabs(pitch_deg)) > kWalkAbortTiltDeg) {
        s_gait.abort(); s_mode = Mode::kReturning;
        logLine(Tag::kInfo, "gait abort: tilt %.1f/%.1f deg > %.0f", double(roll_deg), double(pitch_deg), double(kWalkAbortTiltDeg));
    }

    // Servo read for logging only (the gait itself is IMU-driven, like the sim).
    s_last_read = s_runtime.readPositions();

    const auto now_ms = static_cast<std::uint32_t>((esp_timer_get_time() - s_walk_start_us) / 1000);
    // Reference convention: positive = left side down -> negate firmware roll and gyro x.
    s_gait.update(now_ms, -roll_deg, -rate_dps, true);
    const auto& cmd = s_gait.limit(std::clamp(dt_s, 0.005f, 0.03f));

    tilt::pose::JointArray q;
    for (int j = 0; j < tilt::NUM_JOINTS; ++j) q[j] = cmd[j];
    int bad = -1;
    if (!tilt::pose::withinLimits(q, bad)) { eStop("joint limit"); logLine(Tag::kInfo, "  joint %s", bad >= 0 ? tilt::JOINT_NAME[bad] : "?"); return; }
    s_controller.diagnosticTarget(q);
    int invalid = -1;
    const auto err = s_runtime.writePositions(q, {}, &invalid);
    if (err != ESP_OK) { ++s_run.write_errors; eStop("servo write failed"); return; }

    if (s_gait.phaseChanged() && !s_csv && !s_imu_monitor) {
        if (s_gait.phase() == Phase::kPush && s_gait.steps() > 0)
            logLine(Tag::kInfo, "step %lu: peak %.1f deg -> push %.1f mm, stance %c", (unsigned long)s_gait.steps(),
                        double(s_gait.lastPeak()), double(s_gait.pushNow()), s_gait.stance() == sim2real::Leg::kLeft ? 'L' : 'R');
    }
    if (s_csv) {
        double measured[8];
        std::uint32_t mask = 0;
        for (int j = 0; j < 8; ++j) {
            const bool ok = s_last_read.error[j] == ESP_OK;
            if (ok) mask |= 1u << j;
            measured[j] = ok ? double(s_last_read.position_rad[j] * kRadToDeg) : std::numeric_limits<double>::quiet_NaN();
        }
        logLine(Tag::kS2r, "%lu,%s,%c,%lu,%.2f,%.1f,%.2f,%.2f,%.2f,"
                "%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,"
                "%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%lu",
                (unsigned long)now_ms, sim2real::phaseName(s_gait.phase()),
                s_gait.stance() == sim2real::Leg::kLeft ? 'L' : 'R', (unsigned long)s_gait.steps(),
                double(-roll_deg), double(-rate_dps), double(pitch_deg), double(s_gait.pushNow()), double(s_gait.peak()),
                double(cmd[0]*kRadToDeg), double(cmd[1]*kRadToDeg), double(cmd[2]*kRadToDeg), double(cmd[3]*kRadToDeg),
                double(cmd[4]*kRadToDeg), double(cmd[5]*kRadToDeg), double(cmd[6]*kRadToDeg), double(cmd[7]*kRadToDeg),
                measured[0], measured[1], measured[2], measured[3], measured[4], measured[5], measured[6], measured[7],
                (unsigned long)mask);
    }

    if (s_gait.phase() == Phase::kStopped && s_gait.commandAtTarget())
        finishWalk(s_mode == Mode::kReturning ? "abort" : "stop");
}

void printImuMonitor() {
    const auto& imu = s_runtime.imuProcessor().sample();
    if (!imu.valid) { logLine(Tag::kImu, "IMU unavailable (no valid sample)"); return; }
    const auto& r = s_runtime.imuProcessor().robotRaw();
    const double ax = tilt::accel_to_g(r.ax), ay = tilt::accel_to_g(r.ay), az = tilt::accel_to_g(r.az);
    logLine(Tag::kImu, "IMU roll=%+6.2f pitch=%+6.2f deg | gyro[dps] x=%+6.1f y=%+6.1f z=%+6.1f | acc[g] x=%+.2f y=%+.2f z=%+.2f |g|=%.3f",
            double(imu.roll_rad*kRadToDeg), double(imu.pitch_rad*kRadToDeg),
            double(r.gx)/tilt::imu::ImuProcessor::kGyroLsbPerDps,
            double(r.gy)/tilt::imu::ImuProcessor::kGyroLsbPerDps,
            double(r.gz)/tilt::imu::ImuProcessor::kGyroLsbPerDps,
            ax, ay, az, std::sqrt(ax*ax + ay*ay + az*az));
}

void controlTask(void*) {
    TickType_t last_wake = xTaskGetTickCount();
    const TickType_t period = std::max<TickType_t>(1, pdMS_TO_TICKS(tilt::CONTROL_PERIOD_MS));
    s_last_cycle_us = esp_timer_get_time();
    while (true) {
        vTaskDelayUntil(&last_wake, period);
        const auto now = esp_timer_get_time();
        const auto dt_ms = static_cast<std::uint32_t>((now - s_last_cycle_us) / 1000);
        s_imu_stats.loop_dt_max_us = std::max(s_imu_stats.loop_dt_max_us, now - s_last_cycle_us);
        s_last_cycle_us = now;

        // Console: SPACE anywhere in the batch wins.
        std::uint8_t inputs[32]{}, ch = 0; std::size_t n = 0;
        while (n < sizeof(inputs) && usb_serial_jtag_read_bytes(&ch, 1, 0) > 0) inputs[n++] = ch;
        bool space = false;
        for (std::size_t i = 0; i < n; ++i) space |= inputs[i] == ' ';
        if (space) { eStop("operator request"); continue; }
        for (std::size_t i = 0; i < n; ++i) handleInput(inputs[i]);

        if (s_mode != Mode::kIdle) {
            if (dt_ms > kGapAbortMs) { eStop("control gap > 50 ms while walking"); continue; }
            walkCycle(dt_ms / 1000.0f);
        } else {
            const auto sample = s_runtime.step(std::max<std::uint32_t>(1, dt_ms));
            observeImuRead();
            if (sample.events.stand_reached) logLine(Tag::kInfo, "reached STANDING (w = walk)");
            if (sample.events.fault != tilt::runtime::ControlFault::kNone) printStop("controller fault", sample.stop_error);
            if (sample.write_error != ESP_OK) printStop("command write failure", sample.stop_error);
            if (s_runtime.lastCalibration().completed) {
                s_calibrating = false;
                const auto& m = s_runtime.imuProcessor().mounting();
                logLine(Tag::kCal, "Level calibrated: mount roll=%+.2f pitch=%+.2f deg |g|=%.3f; k confirm, P print constants",
                        double(m.roll_rad*kRadToDeg), double(m.pitch_rad*kRadToDeg),
                        double(s_runtime.lastCalibration().gravity_norm_g));
                if (s_runtime.lastCalibration().z_downward)
                    logLine(Tag::kCal, "IMU Z points down: check axis mapping before confirming");
            }
        }
        if (s_imu_monitor && now >= s_next_monitor_us) { printImuMonitor(); s_next_monitor_us = now + 100000; }
    }
}

}  // namespace

extern "C" void app_main() {
    s_boot_us = esp_timer_get_time();
    tilt::runtime::ControllerConfig config;
    config.gait.reverse_pitch = true;  // stand [0, +20, -40, +20] deg = RockingStepper stand
    config.emergency_tilt_rad = kEmergencyTiltRad;
    s_controller.configure(config);

    usb_serial_jtag_driver_config_t console = USB_SERIAL_JTAG_DRIVER_CONFIG_DEFAULT();
    console.tx_buffer_size = 4096;
    console.rx_buffer_size = 256;
    const esp_err_t cr = usb_serial_jtag_driver_install(&console);
    if (cr != ESP_OK) { std::printf("USB console init failed: %s\n", esp_err_to_name(cr)); return; }
    usb_serial_jtag_vfs_use_driver();
    std::setvbuf(stdout, nullptr, _IONBF, 0);
    if (xTaskCreate(logTask, "sim2real_log", 4096, nullptr, 1, nullptr) != pdPASS) {
        std::printf("log task creation failed\n"); return;
    }

    const auto startup = s_runtime.initialize();
    if (startup.bus_error != ESP_OK) { logLine(Tag::kInfo, "servo bus init failed: %s", esp_err_to_name(startup.bus_error)); return; }
    for (int j = 0; j < tilt::NUM_JOINTS; ++j)
        logLine(Tag::kInfo, "[SERVO] %s ID %u: %s", tilt::JOINT_NAME[j], unsigned(tilt::SERVO_ID[j]), esp_err_to_name(startup.joints.error[j]));
    if (startup.error != ESP_OK) { logLine(Tag::kInfo, "startup rejected: %s", esp_err_to_name(startup.error)); return; }
    logLine(Tag::kInfo, "[IMU] %s", startup.imu_available ? "ready" : "unavailable (walking disabled)");

    // Stand pose agreement between the gait port and the shared controller.
    const auto a = sim2real::standPose(), b = tilt::dcm_gait::standPose(true);
    for (int j = 0; j < tilt::NUM_JOINTS; ++j)
        if (std::fabs(a[j] - b[j]) > 1e-3f) logLine(Tag::kInfo, "WARNING: stand pose mismatch at %s (%.3f vs %.3f rad)", tilt::JOINT_NAME[j], double(a[j]), double(b[j]));
    printHelp();
    if (xTaskCreate(controlTask, "sim2real", 8192, nullptr, 5, nullptr) != pdPASS) eStop("task creation failed");
}
