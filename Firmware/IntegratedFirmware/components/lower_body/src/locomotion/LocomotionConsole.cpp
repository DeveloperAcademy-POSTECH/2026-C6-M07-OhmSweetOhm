#include "locomotion/LocomotionConsole.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <limits>

namespace tilt::locomotion {
using diagnostics::Tag;
using runtime::ControllerState;
namespace {
constexpr float kRadToDeg = 57.2957795f;

template <std::size_t N> float nextPreset(float current, const float (&presets)[N]) {
    const auto next = std::upper_bound(presets, presets + N, current);
    return next == presets + N ? presets[0] : *next;
}

const char* onOff(bool enabled) { return enabled ? "ON" : "OFF"; }
}  // namespace

const char* LocomotionConsole::stateName(ControllerState s) {
    switch (s) {
        case ControllerState::kUnarmed: return "UNARMED";
        case ControllerState::kArmedHold: return "ARMED_HOLD";
        case ControllerState::kMovingToStand: return "MOVING_TO_STAND";
        case ControllerState::kStanding: return "STANDING";
        case ControllerState::kStepping: return "STEPPING";
        case ControllerState::kStepTest: return loco_.mode() == WalkMode::kIdle ? "STEP_TEST" : "SIM2REAL_WALK";
    }
    return "?";
}


void LocomotionConsole::printHelp() {
    if (mode_sink_) {
        log_.logLine(Tag::kHelp, "Modes: w walk | x stop walk | SPACE E-STOP | r recover (level/still only)");
        log_.logLine(Tag::kHelp, "1-9: walk N steps at current stride, then stop and return to EMOTION");
        log_.logLine(Tag::kHelp, "a: action 14 (walk with arms extended)");
        log_.logLine(Tag::kHelp, "b: action 15 (walk, arms held at neutral)");
    }
    log_.logLine(Tag::kHelp, "Experiments: e/E damping/Kd | f/F pitch/Kp | g/G swing leveling/gain");
    log_.logLine(Tag::kHelp, "m lean preset | n soft start | d/D walk head pitch -1/+1 deg (0..-5) | q show experiments | 0 reset experiments");
    log_.logLine(Tag::kHelp, "IMU: i live values ON/OFF | SPACE torque off | ? help");
    log_.logLine(Tag::kHelp, "H: dump STS3215 diagnostic registers (read only, stationary)");
    log_.logLine(Tag::kHelp, "Direction (torque off): left side down -> roll -; right side down -> roll +");
    log_.logLine(Tag::kHelp, "Pitch: lean forward -> pitch +; lean backward -> pitch -");
    log_.logLine(Tag::kHelp, "Adjust: X/Y/Z flip axis sign | W swap X/Y (stationary only)");
    log_.logLine(Tag::kHelp, "Then hold level: L calibrate (~1 s) -> k confirm -> P print constants");
}

void LocomotionConsole::printParams() {
    const auto& p = gait_.params();
    log_.logLine(Tag::kParams, "params: stride=%.1f mm lift=%.1f mm roll_target=%.1f deg k_push=%.2f push_ext=%.1f mm "
                "roll_trig=%.1f deg land=%s rate_land=%.1f dps t_push/lift/land/dsp=%lu/%lu/%lu/%lu ms "
                "timeout=%lu ms vmax=%.0f dps",
                double(p.stride_mm), double(p.lift_mm), double(p.roll_target_deg), double(p.k_push),
                double(p.push_ext_mm), double(p.roll_trig_deg),
                p.land_mode == LandMode::kRate ? "rate" : p.land_mode == LandMode::kPeak ? "peak" : "level",
                double(p.rate_land_dps), (unsigned long)p.t_push_ms, (unsigned long)p.t_lift_ms,
                (unsigned long)p.t_land_ms, (unsigned long)p.t_dsp_ms, (unsigned long)p.timeout_ms,
                double(p.vmax_deg_s));
}

void LocomotionConsole::printStatus() {
    if (mode_sink_) mode_sink_->printModeStatus(log_);
    const auto& imu = runtime_.imuProcessor().sample();
    log_.logLine(Tag::kStatus, "state=%s mode=%s imu=%s roll=%.1f pitch=%.1f phase=%s stance=%c steps=%lu push=%.1f mm",
                stateName(controller_.state()),
                loco_.mode() == WalkMode::kWalking ? "walking" : loco_.mode() == WalkMode::kReturning ? "returning" : "idle",
                imu.valid ? "ok" : "invalid", double(imu.roll_rad * kRadToDeg), double(imu.pitch_rad * kRadToDeg),
                phaseName(gait_.phase()), gait_.stance() == Leg::kLeft ? 'L' : 'R',
                (unsigned long)gait_.steps(), double(gait_.pushNow()));
}

void LocomotionConsole::printStop(const char* reason, esp_err_t result) {
    log_.logLine(Tag::kStop, "STOP: %s; torque-off %s", reason, esp_err_to_name(result));
}

void LocomotionConsole::printImuMap() {
    const auto& m = runtime_.imuProcessor().mounting();
    log_.logLine(Tag::kMap, "swap_xy=%d sign=%d/%d/%d verified=%d checked_this_boot=%d", int(m.swap_xy),
            m.sign[0], m.sign[1], m.sign[2], int(m.verified), int(loco_.mappingCheckedThisBoot()));
}

void LocomotionConsole::printMounting() {
    const auto& m = runtime_.imuProcessor().mounting();
    log_.logLine(Tag::kMount, "#pragma once");
    log_.logLine(Tag::kMount, "#include \"imu/ImuProcessor.h\"");
    log_.logLine(Tag::kMount, "#include \"config/tilt_config.h\"");
    log_.logLine(Tag::kMount, "namespace tilt::config {");
    log_.logLine(Tag::kMount, "inline constexpr bool kImuSwapXY = %s;", m.swap_xy ? "true" : "false");
    const char* axes[] = {"X", "Y", "Z"};
    for (int j = 0; j < 3; ++j)
        log_.logLine(Tag::kMount, "inline constexpr int kImuSign%s = %+d;", axes[j], m.sign[j]);
    log_.logLine(Tag::kMount, "inline constexpr bool kImuVerified = %s;", m.verified ? "true" : "false");
    log_.logLine(Tag::kMount, "inline constexpr float kImuMountRollDeg = %.6ff;", double(m.roll_rad * kRadToDeg));
    log_.logLine(Tag::kMount, "inline constexpr float kImuMountPitchDeg = %.6ff;", double(m.pitch_rad * kRadToDeg));
    log_.logLine(Tag::kMount, "inline constexpr float kImuGyroBiasCounts[3] = {%.6ff, %.6ff, %.6ff};",
            double(m.gyro_bias_counts[0]), double(m.gyro_bias_counts[1]), double(m.gyro_bias_counts[2]));
    log_.logLine(Tag::kMount, "inline imu::Mounting defaultImuMounting() {");
    log_.logLine(Tag::kMount, "    return {kImuSwapXY, {kImuSignX, kImuSignY, kImuSignZ},");
    log_.logLine(Tag::kMount, "            kImuMountRollDeg * DEG2RAD, kImuMountPitchDeg * DEG2RAD,");
    log_.logLine(Tag::kMount, "            {kImuGyroBiasCounts[0], kImuGyroBiasCounts[1], kImuGyroBiasCounts[2]}, kImuVerified};");
    log_.logLine(Tag::kMount, "}");
    log_.logLine(Tag::kMount, "}  // namespace tilt::config");
}

void LocomotionConsole::printImuMonitor() {
    const auto& imu = runtime_.imuProcessor().sample();
    if (!imu.valid) { log_.logLine(Tag::kImu, "IMU unavailable (no valid sample)"); return; }
    const auto& r = runtime_.imuProcessor().robotRaw();
    const double ax = tilt::accel_to_g(r.ax), ay = tilt::accel_to_g(r.ay), az = tilt::accel_to_g(r.az);
    log_.logLine(Tag::kImu, "IMU roll=%+6.2f pitch=%+6.2f deg | gyro[dps] x=%+6.1f y=%+6.1f z=%+6.1f | acc[g] x=%+.2f y=%+.2f z=%+.2f |g|=%.3f",
            double(imu.roll_rad*kRadToDeg), double(imu.pitch_rad*kRadToDeg),
            double(r.gx)/tilt::imu::ImuProcessor::kGyroLsbPerDps,
            double(r.gy)/tilt::imu::ImuProcessor::kGyroLsbPerDps,
            double(r.gz)/tilt::imu::ImuProcessor::kGyroLsbPerDps,
            ax, ay, az, std::sqrt(ax*ax + ay*ay + az*az));
}

void LocomotionConsole::armServos() {
    const auto report = loco_.armWithServoProfile();
    const auto& armed = report.armed;
    if (armed.error != ESP_OK) {
        log_.logLine(Tag::kInfo, "arm rejected: %s (stage %d, joint %d, cleanup %s)", esp_err_to_name(armed.error),
                     int(armed.stage), armed.failed_joint, esp_err_to_name(armed.cleanup_error));
        return;
    }
    const auto& acc = report.acceleration;
    if (acc.error != ESP_OK) {
        log_.logLine(Tag::kInfo, "reg85/reg41 setup failed at joint %d: %s", acc.failed_joint, esp_err_to_name(acc.error));
        printStop(report.stop.reason, report.stop.torque_off);
        return;
    }
    for (const int j : tilt::ACTIVE_JOINT)
        log_.logLine(Tag::kInfo, "armed %s reg85/reg41=%u/%u (volatile)", tilt::JOINT_NAME[j],
                     unsigned(acc.after_policy[j].r85), unsigned(acc.after_policy[j].r41));
    log_.logLine(Tag::kInfo, "next: s (stand), verify IMU and k, then w (walk)");
}

void LocomotionConsole::startWalking() {
    switch (loco_.startWalk()) {
        case StartResult::kNotStanding: log_.logLine(Tag::kInfo, "walk rejected: reach STANDING first (o, s)"); return;
        case StartResult::kCalibrating: log_.logLine(Tag::kInfo, "walk rejected: level calibration in progress"); return;
        case StartResult::kMappingUnchecked: log_.logLine(Tag::kInfo, "walk rejected: confirm IMU mapping with k this boot (see README sign table)"); return;
        case StartResult::kImuUnavailable: log_.logLine(Tag::kInfo, "walk rejected: IMU unavailable or mapping not verified"); return;
        case StartResult::kControllerRejected: log_.logLine(Tag::kInfo, "walk rejected by controller"); return;
        case StartResult::kStarted: break;
    }
    printWalkStarted();
}

void LocomotionConsole::printExperiment() {
    const auto& exp = loco_.supervisor().experiment();
    const auto& p = exp.balance;
    const auto& soft = exp.soft_start;
    log_.logLine(Tag::kInfo,
        "exp: damp=%s kd=%.2f | angle=%s kp=%.2f | swing=%s g=%.1f | lean=%.0f | soft=%s(%u steps, push %.1fmm) | head=%d",
        onOff(p.damp_enabled), double(p.kd_deg_per_dps), onOff(p.angle_enabled),
        double(p.kp_deg_per_deg), onOff(p.swing_level_enabled), double(p.swing_level_gain),
        double(p.lean_deg), onOff(soft.enabled), unsigned(soft.zero_stride_steps), double(soft.first_push_ext_mm),
        int(exp.walk_head_pitch_deg));
}

void LocomotionConsole::editExperiment(std::uint8_t key) {
    const auto state = controller_.state();
    if (loco_.mode() != WalkMode::kIdle ||
        (mode_sink_ ? !mode_sink_->experimentEditAllowed() :
            state != ControllerState::kUnarmed && state != ControllerState::kArmedHold &&
            state != ControllerState::kStanding)) {
        log_.logLine(Tag::kInfo, "exp change rejected while walking");
        return;
    }
    auto& exp = loco_.supervisor().experiment();
    auto& p = exp.balance;
    constexpr float kd[] = {0.01f, 0.02f, 0.03f, 0.05f};
    constexpr float kp[] = {0.1f, 0.2f, 0.3f, 0.5f};
    constexpr float swing_gain[] = {0.5f, 1.0f};
    constexpr float lean[] = {0.0f, 1.0f, 2.0f, 3.0f, 4.0f};
    switch (key) {
        case 'e': p.damp_enabled = !p.damp_enabled; break;
        case 'E': p.kd_deg_per_dps = nextPreset(p.kd_deg_per_dps, kd); break;
        case 'f': p.angle_enabled = !p.angle_enabled; break;
        case 'F': p.kp_deg_per_deg = nextPreset(p.kp_deg_per_deg, kp); break;
        case 'g': p.swing_level_enabled = !p.swing_level_enabled; break;
        case 'G': p.swing_level_gain = nextPreset(p.swing_level_gain, swing_gain); break;
        case 'm': p.lean_deg = nextPreset(p.lean_deg, lean); break;
        case 'n': exp.soft_start.enabled = !exp.soft_start.enabled; break;
        case 'd':
            exp.walk_head_pitch_deg = std::max<int>(kWalkHeadPitchMinDeg, exp.walk_head_pitch_deg - 1);
            break;
        case 'D':
            exp.walk_head_pitch_deg = std::min<int>(kWalkHeadPitchMaxDeg, exp.walk_head_pitch_deg + 1);
            break;
        case '0': exp = {}; break;
    }
    printExperiment();
}

void LocomotionConsole::printWalkStarted() {
    log_.logLine(Tag::kInfo, "walking: stride %.1f mm (x = stop, SPACE = torque off)", double(gait_.params().stride_mm));
    printExperiment();
    if (csv_) log_.logLine(Tag::kS2rHeader, "walk_ms,phase,stance,steps,roll_deg,rate_dps,pitch_deg,push_mm,peak_deg,"
                           "cmd_LHR,cmd_LHP,cmd_LKP,cmd_LAP,cmd_RHR,cmd_RHP,cmd_RKP,cmd_RAP,"
                           "meas_LHR,meas_LHP,meas_LKP,meas_LAP,meas_RHR,meas_RHP,meas_RKP,meas_RAP,valid_mask,"
                           "pitch_f,gyro_y_f,bal_st_deg,bal_sw_deg,lean_deg,soft_active");
}

template <typename T> void LocomotionConsole::adjust(T& v, T d, T lo, T hi, const char* name) {
    v = std::clamp<T>(v + d, lo, hi);
    log_.logLine(Tag::kInfo, "%s = %.1f", name, double(v));
}

bool LocomotionConsole::stationaryForImuEdit() {
    if (mode_sink_ && !mode_sink_->imuEditAllowed()) {
        log_.logLine(Tag::kInfo, "IMU edit rejected: active motion or transition"); return false;
    }
    const auto result = loco_.stationaryForImuEdit();
    if (result == ImuEditResult::kNotStationary) {
        log_.logLine(Tag::kInfo, "IMU edit rejected: stop in UNARMED/ARMED_HOLD/STANDING first"); return false;
    }
    if (result == ImuEditResult::kCalibrating) {
        log_.logLine(Tag::kInfo, "IMU edit rejected: level calibration in progress"); return false;
    }
    return true;
}

void LocomotionConsole::handleBytes(const std::uint8_t* data, std::size_t n) {
    suppress_cycle_ = false;
    for (std::size_t i = 0; i < n; ++i) suppress_cycle_ |= data[i] == ' ';
    if (suppress_cycle_ && mode_sink_) { mode_sink_->modeRequest(ConsoleRequest::kEStop); return; }
    if (suppress_cycle_) {
        const auto stop = loco_.eStop("operator request");
        printStop(stop.reason, stop.torque_off);
        return;
    }
    for (std::size_t i = 0; i < n; ++i) handleInput(data[i]);
}

void LocomotionConsole::handleInput(std::uint8_t c) {
    auto& p = gait_.params();
    if (mode_sink_) {
        if (c >= '1' && c <= '9') {
            mode_sink_->walkRequest({static_cast<std::uint16_t>(c - '0')});
            return;
        }
        if (c == 'w') { mode_sink_->modeRequest(ConsoleRequest::kWalk); return; }
        if (c == 'a') { mode_sink_->modeRequest(ConsoleRequest::kWalkAction); return; }
        if (c == 'b') { mode_sink_->modeRequest(ConsoleRequest::kWalkActionNoArms); return; }
        if (c == 'r') { mode_sink_->modeRequest(ConsoleRequest::kRecover); return; }
        if (c == 'o' || c == 's') { log_.logLine(Tag::kInfo, "mode manager handles arm/stand"); return; }
        if (c == 'x' && !mode_sink_->uartAllowed()) {
            mode_sink_->modeRequest(ConsoleRequest::kStopWalk);
            return;
        }
    }
    switch (c) {
        case 'o':
            if (loco_.calibrating()) log_.logLine(Tag::kInfo, "arm rejected: level calibration in progress");
            else if (loco_.mode() == WalkMode::kIdle) armServos();
            break;
        case 's': if (!loco_.beginStanding()) log_.logLine(Tag::kInfo, "stand rejected"); break;
        case 'w': if (loco_.mode() == WalkMode::kIdle) startWalking(); break;
        case 'x': {
            const auto stop = loco_.requestStop();
            if (stop == StopRequest::kRequested) log_.logLine(Tag::kInfo, "stop requested: finishing with a zero-stride step");
            else if (stop == StopRequest::kAborted) log_.logLine(Tag::kInfo, "abort: slewing to stand");
            break;
        }
        case 'q': printExperiment(); break;
        case 'e': case 'E': case 'f': case 'F': case 'g': case 'G': case 'm': case 'n': case 'd': case 'D': case '0':
            editExperiment(c); break;
        case '+': adjust(loco_.supervisor().requestedStrideMm(), 5.0f, 0.0f, loco_.supervisor().safety().stride_max_mm, "stride_mm"); break;
        case '-': adjust(loco_.supervisor().requestedStrideMm(), -5.0f, 0.0f, loco_.supervisor().safety().stride_max_mm, "stride_mm"); break;
        case 't': adjust(p.roll_target_deg, 0.5f, 2.0f, 8.0f, "roll_target_deg"); break;
        case 'y': adjust(p.roll_target_deg, -0.5f, 2.0f, 8.0f, "roll_target_deg"); break;
        case '[': adjust(p.rate_land_dps, -5.0f, -60.0f, 20.0f, "rate_land_dps"); break;
        case ']': adjust(p.rate_land_dps, 5.0f, -60.0f, 20.0f, "rate_land_dps"); break;
        case 'u': adjust(p.lift_mm, 2.0f, 4.0f, 20.0f, "lift_mm"); break;
        case 'j': adjust(p.lift_mm, -2.0f, 4.0f, 20.0f, "lift_mm"); break;
        case 'c':
            csv_ = !csv_;
            if (csv_) imu_monitor_ = false;
            log_.logLine(Tag::kInfo, "CSV %s", csv_ ? "ON (IMU monitor OFF)" : "OFF");
            break;
        case 'i':
            imu_monitor_ = !imu_monitor_;
            if (imu_monitor_) { csv_ = false; loco_.imuStats().reset(); next_monitor_us_ = 0; }
            log_.logLine(Tag::kInfo, "IMU monitor %s", imu_monitor_ ? "ON (i to stop)" : "OFF");
            break;
        case 'X': case 'Y': case 'Z': case 'W':
            if (!stationaryForImuEdit()) break;
            if (c == 'W') loco_.swapXY();
            else loco_.flipAxis(c == 'X' ? 0 : c == 'Y' ? 1 : 2);
            printImuMap();
            break;
        case 'L':
            if (!stationaryForImuEdit()) break;
            if (loco_.startLevelCalibration() != ImuEditResult::kOk) { log_.logLine(Tag::kInfo, "calibration rejected: IMU unavailable"); break; }
            log_.logLine(Tag::kCal, "level calibration: keep still for 100 successful samples (~1 s), then k");
            break;
        case 'k':
            if (!stationaryForImuEdit()) break;
            if (loco_.confirmMapping() != ImuEditResult::kOk) {
                log_.logLine(Tag::kInfo, "mapping confirmation rejected: IMU unavailable/invalid"); break;
            }
            printImuMap();
            break;
        case 'P': if (stationaryForImuEdit()) printMounting(); break;
        case 'p': printStatus(); break;
        case 'v': printParams(); break;
        case 'H': {
            // Read-only STS3215 diagnostic dump. Run while stationary; servo power must stay on
            // (an alarm latched in reg65 is lost on a servo power cycle).
            if (loco_.mode() != WalkMode::kIdle) { log_.logLine(Tag::kInfo, "H: stop walking first"); break; }
            struct Field { const char* name; std::uint8_t addr, len; };
            constexpr Field fields[] = {
                {"mode33", 33, 1}, {"torque40", 40, 1}, {"maxTq16", 16, 2}, {"tqLim48", 48, 2},
                {"minAng9", 9, 2}, {"maxAng11", 11, 2}, {"unload19", 19, 1}, {"minV15", 15, 1},
                {"r34", 34, 1}, {"r35", 35, 1}, {"r36", 36, 1},
                {"pos56", 56, 2}, {"load60", 60, 2}, {"volt62", 62, 1}, {"temp63", 63, 1}, {"stat65", 65, 1}, {"cur69", 69, 2}};
            for (int j = 0; j < tilt::NUM_JOINTS; ++j) {
                if (!tilt::jointPresent(j)) {
                    log_.logLine(Tag::kInfo, "%s id%u: ABSENT (fixed, HIP_ROLL_FIXED)",
                                     tilt::JOINT_NAME[j], unsigned(tilt::SERVO_ID[j]));
                    continue;
                }
                char line[400]; int n = std::snprintf(line, sizeof(line), "%s id%u:", tilt::JOINT_NAME[j], unsigned(tilt::SERVO_ID[j]));
                std::uint8_t last_status = 0;
                for (const auto& f : fields) {
                    std::uint8_t d[2]{}, st = 0;
                    const esp_err_t e = runtime_.readRegister(j, f.addr, d, f.len, &st);
                    if (st) last_status = st;
                    if (n < 0 || n >= int(sizeof(line))) break;
                    if (e != ESP_OK) n += std::snprintf(line + n, sizeof(line) - n, " %s=ERR", f.name);
                    else n += std::snprintf(line + n, sizeof(line) - n, " %s=%u", f.name,
                                            unsigned(f.len == 2 ? (d[0] | (d[1] << 8)) : d[0]));
                }
                if (n > 0 && n < int(sizeof(line)) && last_status)
                    std::snprintf(line + n, sizeof(line) - n, " ERRBYTE=0x%02X", unsigned(last_status));
                log_.logLine(Tag::kInfo, "%s", line);
            }
            break;
        }
        case '?': case 'h': printHelp(); break;
        default: break;
    }
}

void LocomotionConsole::printStartup(const runtime::StartupResult& startup) {
    if (startup.bus_error != ESP_OK) { log_.logLine(Tag::kInfo, "servo bus init failed: %s", esp_err_to_name(startup.bus_error)); return; }
    for (int j = 0; j < tilt::NUM_JOINTS; ++j) {
        if (!tilt::jointPresent(j)) {
            log_.logLine(Tag::kInfo, "[SERVO] %s id%u: ABSENT (fixed, HIP_ROLL_FIXED)",
                         tilt::JOINT_NAME[j], unsigned(tilt::SERVO_ID[j]));
            continue;
        }
        log_.logLine(Tag::kInfo, "[SERVO] %s ID %u: %s", tilt::JOINT_NAME[j], unsigned(tilt::SERVO_ID[j]), esp_err_to_name(startup.joints.error[j]));
    }
    if (startup.error != ESP_OK) { log_.logLine(Tag::kInfo, "startup rejected: %s", esp_err_to_name(startup.error)); return; }
    log_.logLine(Tag::kInfo, "[IMU] %s", startup.imu_available ? "ready" : "unavailable (walking disabled)");
    const auto a = standPose(), b = tilt::dcm_gait::standPose(true);
    for (int j = 0; j < tilt::NUM_JOINTS; ++j)
        if (!LocomotionRuntime::standPoseConsistent(j)) log_.logLine(Tag::kInfo, "WARNING: stand pose mismatch at %s (%.3f vs %.3f rad)", tilt::JOINT_NAME[j], double(a[j]), double(b[j]));
    printHelp();
}

void LocomotionConsole::afterCycle(const CycleReport& report, std::int64_t now) {
    if (report.walking) {
        if (report.walk.aborted)
            log_.logLine(Tag::kInfo, "gait abort: tilt %.1f/%.1f deg > %.0f", double(report.walk.roll_deg),
                         double(report.walk.pitch_deg), double(loco_.supervisor().safety().walk_abort_tilt_deg));
        if (report.stop.stopped) printStop(report.stop.reason, report.stop.torque_off);
        if (report.walk.fault == WalkFault::kJointLimit)
            log_.logLine(Tag::kInfo, "  joint %s", report.walk.invalid_joint >= 0 ? tilt::JOINT_NAME[report.walk.invalid_joint] : "?");
        if (report.wrote) {
        const auto& cmd = report.walk.command;
    if (report.walk.phase_changed && !csv_ && !imu_monitor_) {
        if (report.phase == Phase::kPush && report.steps > 0)
            log_.logLine(Tag::kInfo, "step %lu: peak %.1f deg -> push %.1f mm, stance %c", (unsigned long)report.steps,
                        double(report.last_peak), double(report.push), report.stance == Leg::kLeft ? 'L' : 'R');
    }
    if (csv_) {
        double measured[8];
        std::uint32_t mask = 0;
        for (int j = 0; j < 8; ++j) {
            const bool ok = report.measured.error[j] == ESP_OK;
            if (ok) mask |= 1u << j;
            measured[j] = ok ? double(report.measured.position_rad[j] * kRadToDeg) : std::numeric_limits<double>::quiet_NaN();
        }
        const auto& bal = report.walk.balance;
        log_.logLine(Tag::kS2r, "%lu,%s,%c,%lu,%.2f,%.1f,%.2f,%.2f,%.2f,"
                "%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,"
                "%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%lu,%.4f,%.4f,%.4f,%.4f,%.4f,%u",
                (unsigned long)report.walk.walk_ms, phaseName(report.phase),
                report.stance == Leg::kLeft ? 'L' : 'R', (unsigned long)report.steps,
                double(-report.walk.roll_deg), double(-report.walk.rate_dps), double(report.walk.pitch_deg), double(report.push), double(report.peak),
                double((tilt::HIP_ROLL_FIXED ? tilt::ABSENT_JOINT_RAD : cmd[0])*kRadToDeg), double(cmd[1]*kRadToDeg), double(cmd[2]*kRadToDeg), double(cmd[3]*kRadToDeg),
                double((tilt::HIP_ROLL_FIXED ? tilt::ABSENT_JOINT_RAD : cmd[4])*kRadToDeg), double(cmd[5]*kRadToDeg), double(cmd[6]*kRadToDeg), double(cmd[7]*kRadToDeg),
                measured[0], measured[1], measured[2], measured[3], measured[4], measured[5], measured[6], measured[7],
                (unsigned long)mask, double(bal.pitch_f), double(bal.gyro_y_f), double(bal.stance_deg),
                double(bal.swing_deg), double(bal.lean_deg), unsigned(report.walk.soft_active));
    }
        }
        if (report.finished)
            log_.logLine(Tag::kInfo, "walk end (%s): %lu steps in %.1f s, max |roll| %.1f deg, max |pitch| %.1f deg, write errors %lu",
                         report.walk.returning ? "abort" : "stop", (unsigned long)report.steps, double(report.duration_s),
                         double(report.run.max_abs_roll), double(report.run.max_abs_pitch), (unsigned long)report.run.write_errors);
    } else {
        const auto& sample = report.idle;
        if (sample.events.stand_reached) log_.logLine(Tag::kInfo, "reached STANDING (w = walk)");
        if (sample.events.fault != tilt::runtime::ControlFault::kNone) printStop("controller fault", sample.stop_error);
        if (sample.write_error != ESP_OK) printStop("command write failure", sample.stop_error);
        if (report.calibration.completed) {
            const auto& m = runtime_.imuProcessor().mounting();
            log_.logLine(Tag::kCal, "Level calibrated: mount roll=%+.2f pitch=%+.2f deg |g|=%.3f; k confirm, P print constants",
                         double(m.roll_rad*kRadToDeg), double(m.pitch_rad*kRadToDeg), double(report.calibration.gravity_norm_g));
            if (report.calibration.z_downward)
                log_.logLine(Tag::kCal, "IMU Z points down: check axis mapping before confirming");
        }
    }
    if (!report.skip_monitor && imu_monitor_ && now >= next_monitor_us_) {
        printImuMonitor(); next_monitor_us_ = now + 100000;
    }
}

}  // namespace tilt::locomotion
