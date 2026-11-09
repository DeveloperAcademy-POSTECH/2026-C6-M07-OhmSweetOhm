// sim2real: Yangpaca rocking gait on hardware.
//
// The gait (RockingStepper) is a 1:1 port of the MuJoCo-verified reference
// tests/tilt_rock/sim/rocking_gait.py (BAM STS3215 + 40 ms latency + complementary
// filter). Hardware lifecycle, IMU, servo I/O and safety reuse the lower_body
// component unchanged (LowerBodyRuntime). tilt_rock is not modified.
//
// While walking, each 10 ms cycle mirrors Sim.control() in the reference:
//   IMU update -> servo read (logging) -> gait.update(roll, gyro roll rate)
//   -> joint rate limit (400 deg/s) -> SYNC_WRITE goal positions.
// Outside walking (arm, stand) the runtime's own step() is used as in tilt_rock.

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>

#include "ImuMounting.h"
#include "RockingStepper.h"
#include "config/tilt_config.h"
#include "driver/usb_serial_jtag.h"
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
std::int64_t s_boot_us = 0, s_walk_start_us = 0, s_last_cycle_us = 0;
bool s_csv = false, s_imu_monitor = false;
std::int64_t s_next_monitor_us = 0;
tilt::actuator::JointReadback s_last_read;
bool s_have_read = false;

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
    std::printf(
        "\nsim2real (rocking gait from rocking_gait.py)\n"
        "  SPACE  torque off (E-stop)          o  arm (+ reg85=0, reg41=0 volatile)\n"
        "  s      stand                         w  start walking (first stance L)\n"
        "  x      stop after this step (x again: abort -> stand)\n"
        "  + / -  stride +-5 mm (0..30)         t / y  roll target +-0.5 deg\n"
        "  [ / ]  landing rate -+5 deg/s        u / j  lift +-2 mm\n"
        "  c      CSV log toggle (S2R rows)     i  IMU monitor toggle\n"
        "  L      IMU level calibration (stand still)\n"
        "  p      status     v  parameters     ?  help\n\n");
}

void printParams() {
    const auto& p = s_gait.params();
    std::printf("params: stride=%.1f mm lift=%.1f mm roll_target=%.1f deg k_push=%.2f push_ext=%.1f mm "
                "roll_trig=%.1f deg land=%s rate_land=%.1f dps t_push/lift/land/dsp=%lu/%lu/%lu/%lu ms "
                "timeout=%lu ms vmax=%.0f dps\n",
                double(p.stride_mm), double(p.lift_mm), double(p.roll_target_deg), double(p.k_push),
                double(p.push_ext_mm), double(p.roll_trig_deg),
                p.land_mode == sim2real::LandMode::kRate ? "rate" : p.land_mode == sim2real::LandMode::kPeak ? "peak" : "level",
                double(p.rate_land_dps), (unsigned long)p.t_push_ms, (unsigned long)p.t_lift_ms,
                (unsigned long)p.t_land_ms, (unsigned long)p.t_dsp_ms, (unsigned long)p.timeout_ms,
                double(p.vmax_deg_s));
}

void printStatus() {
    const auto& imu = s_runtime.imuProcessor().sample();
    std::printf("state=%s mode=%s imu=%s roll=%.1f pitch=%.1f phase=%s stance=%c steps=%lu push=%.1f mm\n",
                stateName(s_controller.state()),
                s_mode == Mode::kWalking ? "walking" : s_mode == Mode::kReturning ? "returning" : "idle",
                imu.valid ? "ok" : "invalid", double(imu.roll_rad * kRadToDeg), double(imu.pitch_rad * kRadToDeg),
                sim2real::phaseName(s_gait.phase()), s_gait.stance() == sim2real::Leg::kLeft ? 'L' : 'R',
                (unsigned long)s_gait.steps(), double(s_gait.pushNow()));
}

void printStop(const char* reason, esp_err_t result) {
    std::printf("STOP: %s; torque-off %s\n", reason, esp_err_to_name(result));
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
        std::printf("arm rejected: %s (stage %d, joint %d, cleanup %s)\n", esp_err_to_name(armed.error),
                    int(armed.stage), armed.failed_joint, esp_err_to_name(armed.cleanup_error));
        return;
    }
    const auto acc = s_runtime.setAccelerationLimit(0, 0);
    if (acc.error != ESP_OK) {
        std::printf("reg85/reg41 setup failed at joint %d: %s\n", acc.failed_joint, esp_err_to_name(acc.error));
        eStop("acceleration setup failed (servo would keep the 50 cap)");
        return;
    }
    std::printf("armed; reg85/reg41 (volatile):");
    for (int j = 0; j < tilt::NUM_JOINTS; ++j)
        std::printf(" %s %u/%u", tilt::JOINT_NAME[j], unsigned(acc.after_policy[j].r85), unsigned(acc.after_policy[j].r41));
    std::printf("\nnext: s (stand), then w (walk)\n");
}

void startWalking() {
    const auto& imu = s_runtime.imuProcessor().sample();
    if (s_controller.state() != ControllerState::kStanding) { std::printf("walk rejected: reach STANDING first (o, s)\n"); return; }
    if (!s_runtime.imuAvailable() || !imu.valid || !s_runtime.imuProcessor().mounting().verified) {
        std::printf("walk rejected: IMU unavailable or mapping not verified\n"); return;
    }
    if (!s_controller.beginDiagnostic()) { std::printf("walk rejected by controller\n"); return; }
    s_walk_start_us = esp_timer_get_time();
    s_gait.start(0, sim2real::Leg::kLeft);
    s_controller.diagnosticTarget(s_gait.command());
    s_run = RunStats{};
    s_mode = Mode::kWalking;
    std::printf("walking: stride %.1f mm (x = stop, SPACE = torque off)\n", double(s_gait.params().stride_mm));
    if (s_csv) std::printf("S2R_HEADER,t_ms,phase,stance,steps,roll_deg,rate_dps,pitch_deg,push_mm,peak_deg,"
                           "cmd_LHR,cmd_LHP,cmd_LKP,cmd_LAP,cmd_RHR,cmd_RHP,cmd_RKP,cmd_RAP,"
                           "meas_LHR,meas_LHP,meas_LKP,meas_LAP,meas_RHR,meas_RHP,meas_RKP,meas_RAP,valid_mask\n");
}

void requestStop() {
    if (s_mode != Mode::kWalking) return;
    if (!s_gait.stopRequested()) { s_gait.requestStop(); std::printf("stop requested: finishing with a zero-stride step\n"); }
    else { s_gait.abort(); s_mode = Mode::kReturning; std::printf("abort: slewing to stand\n"); }
}

template <typename T> void adjust(T& v, T d, T lo, T hi, const char* name) {
    v = std::clamp<T>(v + d, lo, hi);
    std::printf("%s = %.1f\n", name, double(v));
}

void handleInput(std::uint8_t c) {
    auto& p = s_gait.params();
    switch (c) {
        case 'o': if (s_mode == Mode::kIdle) armServos(); break;
        case 's': if (s_mode != Mode::kIdle || !s_runtime.beginStanding()) std::printf("stand rejected\n"); break;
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
        case 'c': s_csv = !s_csv; std::printf("csv %s\n", s_csv ? "on" : "off"); break;
        case 'i': s_imu_monitor = !s_imu_monitor; break;
        case 'L':
            if (s_mode == Mode::kIdle) { s_runtime.imuProcessor().startLevelCalibration(); std::printf("level calibration: keep still 1 s\n"); }
            break;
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
    std::printf("walk end (%s): %lu steps in %.1f s, max |roll| %.1f deg, max |pitch| %.1f deg, write errors %lu\n",
                why, (unsigned long)s_gait.steps(), double(secs), double(s_run.max_abs_roll),
                double(s_run.max_abs_pitch), (unsigned long)s_run.write_errors);
}

// One walking cycle; mirrors Sim.control() + Sim.step() of the reference.
void walkCycle(float dt_s) {
    s_runtime.updateImu(dt_s);
    const auto& imu = s_runtime.imuProcessor().sample();
    if (!imu.valid) { eStop("IMU invalid while walking"); return; }
    const float roll_deg = imu.roll_rad * kRadToDeg, pitch_deg = imu.pitch_rad * kRadToDeg;
    const float rate_dps = imu.gyro_rad_s[0] * kRadToDeg;
    if (std::max(std::fabs(imu.roll_rad), std::fabs(imu.pitch_rad)) > kEmergencyTiltRad) { eStop("tilt > 60 deg"); return; }
    s_run.max_abs_roll = std::max(s_run.max_abs_roll, std::fabs(roll_deg));
    s_run.max_abs_pitch = std::max(s_run.max_abs_pitch, std::fabs(pitch_deg));
    if (s_mode == Mode::kWalking && std::max(std::fabs(roll_deg), std::fabs(pitch_deg)) > kWalkAbortTiltDeg) {
        s_gait.abort(); s_mode = Mode::kReturning;
        std::printf("gait abort: tilt %.1f/%.1f deg > %.0f\n", double(roll_deg), double(pitch_deg), double(kWalkAbortTiltDeg));
    }

    // Servo read for logging only (the gait itself is IMU-driven, like the sim).
    s_last_read = s_runtime.readPositions();
    s_have_read = true;

    const auto now_ms = static_cast<std::uint32_t>((esp_timer_get_time() - s_walk_start_us) / 1000);
    // Reference convention: positive = left side down -> negate firmware roll and gyro x.
    s_gait.update(now_ms, -roll_deg, -rate_dps, true);
    const auto& cmd = s_gait.limit(std::clamp(dt_s, 0.005f, 0.03f));

    tilt::pose::JointArray q;
    for (int j = 0; j < tilt::NUM_JOINTS; ++j) q[j] = cmd[j];
    int bad = -1;
    if (!tilt::pose::withinLimits(q, bad)) { eStop("joint limit"); std::printf("  joint %s\n", bad >= 0 ? tilt::JOINT_NAME[bad] : "?"); return; }
    s_controller.diagnosticTarget(q);
    int invalid = -1;
    const auto err = s_runtime.writePositions(q, {}, &invalid);
    if (err != ESP_OK) { ++s_run.write_errors; eStop("servo write failed"); return; }

    if (s_gait.phaseChanged() && !s_csv) {
        if (s_gait.phase() == Phase::kPush && s_gait.steps() > 0)
            std::printf("step %lu: peak %.1f deg -> push %.1f mm, stance %c\n", (unsigned long)s_gait.steps(),
                        double(s_gait.lastPeak()), double(s_gait.pushNow()), s_gait.stance() == sim2real::Leg::kLeft ? 'L' : 'R');
    }
    if (s_csv) {
        std::printf("S2R,%lu,%s,%c,%lu,%.2f,%.1f,%.2f,%.2f,%.2f", (unsigned long)now_ms, sim2real::phaseName(s_gait.phase()),
                    s_gait.stance() == sim2real::Leg::kLeft ? 'L' : 'R', (unsigned long)s_gait.steps(),
                    double(-roll_deg), double(-rate_dps), double(pitch_deg), double(s_gait.pushNow()), double(s_gait.peak()));
        for (int j = 0; j < 8; ++j) std::printf(",%.2f", double(cmd[j] * kRadToDeg));
        std::uint32_t mask = 0;
        for (int j = 0; j < 8; ++j) {
            const bool ok = s_last_read.error[j] == ESP_OK;
            if (ok) mask |= 1u << j;
            std::printf(ok ? ",%.2f" : ",nan", double(s_last_read.position_rad[j] * kRadToDeg));
        }
        std::printf(",%lu\n", (unsigned long)mask);
    }

    if (s_gait.phase() == Phase::kStopped && s_gait.commandAtTarget())
        finishWalk(s_mode == Mode::kReturning ? "abort" : "stop");
}

void printImuMonitor() {
    const auto& imu = s_runtime.imuProcessor().sample();
    std::printf("IMU roll %+6.2f pitch %+6.2f gyro %+7.1f %+7.1f %+7.1f dps %s\n",
                double(imu.roll_rad * kRadToDeg), double(imu.pitch_rad * kRadToDeg),
                double(imu.gyro_rad_s[0] * kRadToDeg), double(imu.gyro_rad_s[1] * kRadToDeg),
                double(imu.gyro_rad_s[2] * kRadToDeg), imu.valid ? "" : "(invalid)");
}

void controlTask(void*) {
    TickType_t last_wake = xTaskGetTickCount();
    const TickType_t period = std::max<TickType_t>(1, pdMS_TO_TICKS(tilt::CONTROL_PERIOD_MS));
    s_last_cycle_us = esp_timer_get_time();
    while (true) {
        vTaskDelayUntil(&last_wake, period);
        const auto now = esp_timer_get_time();
        const auto dt_ms = static_cast<std::uint32_t>((now - s_last_cycle_us) / 1000);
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
            if (sample.events.stand_reached) std::printf("reached STANDING (w = walk)\n");
            if (sample.events.fault != tilt::runtime::ControlFault::kNone) printStop("controller fault", sample.stop_error);
            if (sample.write_error != ESP_OK) printStop("command write failure", sample.stop_error);
            if (s_runtime.lastCalibration().completed)
                std::printf("level calibration done: |g| = %.3f g (update ImuMounting.h to keep it)\n",
                            double(s_runtime.lastCalibration().gravity_norm_g));
        }
        if (s_imu_monitor && !s_csv && now >= s_next_monitor_us) { printImuMonitor(); s_next_monitor_us = now + 100000; }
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
    const esp_err_t cr = usb_serial_jtag_driver_install(&console);
    if (cr != ESP_OK && cr != ESP_ERR_INVALID_STATE) { std::printf("USB console init failed: %s\n", esp_err_to_name(cr)); return; }

    const auto startup = s_runtime.initialize();
    if (startup.bus_error != ESP_OK) { std::printf("servo bus init failed: %s\n", esp_err_to_name(startup.bus_error)); return; }
    for (int j = 0; j < tilt::NUM_JOINTS; ++j)
        std::printf("[SERVO] %s ID %u: %s\n", tilt::JOINT_NAME[j], unsigned(tilt::SERVO_ID[j]), esp_err_to_name(startup.joints.error[j]));
    if (startup.error != ESP_OK) { std::printf("startup rejected: %s\n", esp_err_to_name(startup.error)); return; }
    std::printf("[IMU] %s\n", startup.imu_available ? "ready" : "unavailable (walking disabled)");

    // Stand pose agreement between the gait port and the shared controller.
    const auto a = sim2real::standPose(), b = tilt::dcm_gait::standPose(true);
    for (int j = 0; j < tilt::NUM_JOINTS; ++j)
        if (std::fabs(a[j] - b[j]) > 1e-3f) std::printf("WARNING: stand pose mismatch at %s (%.3f vs %.3f rad)\n", tilt::JOINT_NAME[j], double(a[j]), double(b[j]));
    printParams();
    printHelp();
    if (xTaskCreate(controlTask, "sim2real", 8192, nullptr, 5, nullptr) != pdPASS) eStop("task creation failed");
}
