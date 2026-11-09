// TILT mk.2 rocking with ankle pitch (tilt_rock).
//
// Standalone lower_body test with reversed pitch posture [0, +20, -40, +20].
// Foot-space mode separates lift, advance, lower and settled contact; legacy
// joint-delta mode is available with C. Walk IK uses the reversed knee branch; servo/IMU
// signs and shared ZERO_POSE_RAD are unchanged. See README.md for calibration.

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <optional>

#include "ImuMounting.h"
#include "TestConfig.h"
#include "TimingExperiment.h"
#include "driver/usb_serial_jtag.h"
#include "esp_err.h"
#include "esp_timer.h"
#include <cstring>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "gait/DcmStepping.h"
#include "gait/GaitFeedback.h"
#include "gait/WalkStride.h"
#include "estimation/DcmEstimator.h"
#include "runtime/LowerBodyRuntime.h"
#include "config/tilt_config.h"
#include "imu/tilt_mpu6050.h"
#include "kinematics/tilt_kinematics.h"

namespace {

namespace gait = tilt::dcm_gait;
namespace est = tilt::estimation;
using JointArray = gait::JointArray;
using tilt::pose::withinLimits;

std::uint32_t s_model_dt_ms = 10;
constexpr std::uint32_t kStandTransitionMs = 2000;
constexpr float kEmergencyTiltRad = 60.0f * tilt::DEG2RAD;
constexpr float kGaitStopTiltRad = 20.0f * tilt::DEG2RAD;
constexpr std::size_t kJointCount = tilt::NUM_JOINTS;
constexpr float kRadToDeg = 57.2957795f;

using tilt::runtime::ControllerState;
enum class Monitor { kOff, kImu, kEstimator };

// Board mounting values stay in the test preset; processing is shared.
tilt::imu::Mounting imuMounting() {
    return {tilt_dcm_test::kImuSwapXY,
            {tilt_dcm_test::kImuSignX, tilt_dcm_test::kImuSignY, tilt_dcm_test::kImuSignZ},
            tilt_dcm_test::kImuMountRollDeg * tilt::DEG2RAD,
            tilt_dcm_test::kImuMountPitchDeg * tilt::DEG2RAD,
            {tilt_dcm_test::kImuGyroBiasCounts[0], tilt_dcm_test::kImuGyroBiasCounts[1],
             tilt_dcm_test::kImuGyroBiasCounts[2]}, tilt_dcm_test::kImuVerified};
}

// Standalone experiment storage and clock adapter. Neither is a system scheduler.
TimingExperiment s_experiment;
auto& s_capture = s_experiment.capture();
bool s_capture_start_pending = false;
char s_capture_metadata[2048]{};
void selectTestPeriod();
void toggleCapture();
void dumpCapture();

// ---------------------------------------------------------------- globals
tilt::runtime::LowerBodyRuntime s_runtime(imuMounting());
const auto& s_imu_map = s_runtime.imuProcessor().mounting();
auto& s_controller = s_runtime.controller();
const auto& s_estimator = s_controller.estimator();
auto& s_params = s_controller.params();
auto& s_fb_params = s_controller.feedbackParams();
auto& s_gait = s_controller.gait();
auto& s_feedback = s_controller.feedback();
auto& s_walk = s_controller.walk();
std::uint32_t s_phase_period_ms = 2 * tilt_rock_test::defaultGaitParams().open_period_ms;

Monitor s_monitor = Monitor::kOff;
bool s_csv = false;

const auto& s_command = s_controller.command();
const auto& s_output = s_controller.output();
const auto& s_measured = s_controller.measured();
const auto& s_imu_robot = s_runtime.imuProcessor().robotRaw();
const auto& s_imu_sample = s_runtime.imuProcessor().sample();
constexpr float kGyroLsbPerDps = tilt::imu::ImuProcessor::kGyroLsbPerDps;

std::uint32_t s_overruns = 0;
std::int64_t s_readback_us = 0;
std::int64_t s_cycle_us = 0;
std::int64_t s_boot_us = 0;

// Acceleration/speed selection applies only to the legacy I/O path.
constexpr std::uint8_t kAccOptions[] = {0, 254, 150, 100, 50};
constexpr std::size_t kLegacyAccelerationIndex = 1;
constexpr std::uint16_t kSpeedOptions[] = {0, 3400, 2000, 1000};
bool s_legacy_rocking = false;
std::size_t s_acc_index = 0;
std::size_t s_speed_index = 0;
int s_reg85_set = -1; // -1: no G request this boot; actual registers are logged separately.
std::uint8_t s_reg85_selected = 50;
constexpr unsigned kStepVoltageEverySamples = 10;
bool modernIo() { return s_runtime.ioPath() == tilt::runtime::IoPath::kModern; }
const char* ioPathName() { return modernIo() ? "modern" : "legacy"; }
bool stationary();
void dumpServoConfiguration();
void cycleAccelerationLimit();
void toggleIoPath();
constexpr std::uint8_t kAddressPresentVoltage = 62;
constexpr std::uint8_t kAddressAccelerationReg = 41;
constexpr std::uint8_t kAddressAccelerationLimit = 85;
constexpr std::uint8_t kAddressAccelerationMultiplier = 86;

// Synchronized trajectory test: right pitch chain up, hold, then down.
constexpr int kStepTestSamples = 1200 / 5 + 1;
int s_step_sample_count = 0;
bool s_step_prepared = false;
bool s_step_report_pending = false;
std::uint32_t s_step_prepared_ms = 0;
std::uint32_t s_step_hold_ms = 300;
std::uint32_t s_step_total_ms = 600;
std::uint32_t s_step_settle_remaining_ms = 0;
JointArray s_step_baseline{};
constexpr int kPitchAxisCount = 3;
constexpr int kRightPitchJoint[kPitchAxisCount] = {
    tilt::R_HIP_PITCH, tilt::R_KNEE_PITCH, tilt::R_ANKLE_PITCH};
constexpr const char* kPitchAxisName[kPitchAxisCount] = {"hip", "knee", "ankle"};
struct StepSample {
    std::uint32_t t_ms = 0;
    float cmd_deg[kPitchAxisCount];
    float meas_deg[kPitchAxisCount];
    float volt;
};
StepSample s_step_log[kStepTestSamples];
std::uint32_t s_step_elapsed_ms = 0;

// Stepping statistics.
struct RunStats {
    std::uint32_t swings = 0;
    std::uint32_t dcm_touchdowns = 0;
    std::uint32_t timeouts = 0;
    std::uint32_t dcm_lifts = 0;
    std::uint32_t fallback_lifts = 0;
    std::uint32_t phase_lifts = 0;
    std::uint32_t swing_ms_sum = 0;
    std::uint32_t swing_ms_min = 0xFFFFFFFFu;
    std::uint32_t swing_ms_max = 0;
    float max_abs_roll = 0.0f;
    std::int64_t start_us = 0;
};
RunStats s_run;
std::int64_t s_swing_start_us = 0;

// ---------------------------------------------------------------- helpers
const char* stateName(ControllerState state) {
    switch (state) {
        case ControllerState::kUnarmed: return "UNARMED";
        case ControllerState::kArmedHold: return "ARMED_HOLD";
        case ControllerState::kMovingToStand: return "MOVING_TO_STAND";
        case ControllerState::kStanding: return "STANDING";
        case ControllerState::kStepping: return "STEPPING";
        case ControllerState::kStepTest: return "STEP_TEST";
    }
    return "?";
}

const char* supportName(est::Support s) {
    switch (s) {
        case est::Support::kDouble: return "D";
        case est::Support::kLeft: return "L";
        case est::Support::kRight: return "R";
    }
    return "?";
}

// ---------------------------------------------------------------- printing
const char* walkPathName() { 
    return s_walk.params().path == gait::WalkPath::kFootSpace ? "foot-space" : "joint-delta";
}
 
void printParams() {
    if (s_capture.recording()) return;
    const gait::Params& p = s_params;
    std::printf(
        "params: lift=%.0fdeg (%s) trajectory up/down=%lu/%lums max_steps=%lu | DCM: touchdown_inside=%.0fmm "
        "lift_past_inner=%+.0fmm swing=%lu..%lums double=%lu..%lums start_hold=%lums "
        "abort_outer=%.0fmm fallbacks=%lu auto_first=%s | open-loop: hold=%lums period=%lums\n",
        p.lift_deg, gait::liftModeName(p.lift_mode),
        static_cast<unsigned long>(p.lift_rise_ms),
        static_cast<unsigned long>(p.lift_fall_ms), static_cast<unsigned long>(p.max_steps),
        p.touchdown_dcm_inside_mm,
        p.lift_dcm_past_inner_mm, static_cast<unsigned long>(p.swing_min_ms),
        static_cast<unsigned long>(p.swing_max_ms),
        static_cast<unsigned long>(p.double_min_ms),
        static_cast<unsigned long>(p.double_max_ms),
        static_cast<unsigned long>(p.start_hold_ms), p.abort_outer_mm,
        static_cast<unsigned long>(p.max_double_fallbacks), p.auto_first_swing ? "on" : "off",
        static_cast<unsigned long>(p.open_hold_ms),
        static_cast<unsigned long>(p.open_period_ms));
    std::printf("preset=%s path=%s target=%+.0f mm | lift/%s=%lu/%lu ms lower/settle=%lu/%lu ms\n",
                s_legacy_rocking ? "legacy-rocking" : "standard",
                walkPathName(), static_cast<double>(s_walk.params().stride_target_mm),
                s_legacy_rocking ? "hold-after-rise" : "advance",
        static_cast<unsigned long>(p.lift_rise_ms),
        static_cast<unsigned long>(p.open_hold_ms > p.lift_rise_ms ? p.open_hold_ms - p.lift_rise_ms : 0),
        static_cast<unsigned long>(p.lift_fall_ms), static_cast<unsigned long>(p.landing_settle_ms));
}

void printFeedbackParams() {
    if (s_capture.recording()) return;
    const gait::FeedbackParams& f = s_fb_params;
    std::printf("phase reference: full cycle %lu ms (%.2f Hz, omega %.3f rad/s)\n",
                static_cast<unsigned long>(s_phase_period_ms), 1000.0 / s_phase_period_ms,
                static_cast<double>(f.phase_omega_rad_s));
    std::printf(
        "feedback: [1] roll trim %s (gain %.2f) [5] pitch trim %s (gain %.2f -> target %+.1fdeg) max %.0f/%.0fdeg | "
        "[2] amplitude %s (target %.1fdeg, gain %.2f, max %.0fdeg) | "
        "[3] damping %s (roll %.3f, pitch %.3f deg per deg/s) | [4] start ramp %lu steps | "
        "[6] phase sync %s (window +-%lums)\n",
        f.trim_enabled ? "ON" : "off", static_cast<double>(f.roll_trim_gain),
        f.pitch_trim_enabled ? "ON" : "off", static_cast<double>(f.pitch_trim_gain), static_cast<double>(f.pitch_target_deg),
        static_cast<double>(f.roll_trim_max_deg), static_cast<double>(f.pitch_trim_max_deg),
        f.amp_enabled ? "ON" : "off", static_cast<double>(f.amp_target_deg),
        static_cast<double>(f.amp_gain), static_cast<double>(f.amp_max_deg),
        f.damp_enabled ? "ON" : "off", static_cast<double>(f.damp_roll_gain),
        static_cast<double>(f.damp_pitch_gain), static_cast<unsigned long>(f.ramp_steps),
        f.phase_sync_enabled ? "ON" : "off",
        static_cast<unsigned long>(s_params.lift_hint_window_ms));
}

void printFeedbackState(const char* prefix) {
    if (s_capture.recording()) return;
    const gait::FeedbackState& f = s_feedback.state();
    std::printf(
        "%s trim roll %+.2f pitch %+.2f (applied %+.2f %+.2f) | lift delta L %+.2f R %+.2f | "
        "last excursion L %.1f R %.1f | cycle mean roll %+.2f pitch %+.2f | phase nom L %s%+.0f R %s%+.0f | "
        "walk %+.1f/%+.0f mm | cycles %lu%s%s%s%s\n",
        prefix, static_cast<double>(f.roll_trim_deg), static_cast<double>(f.pitch_trim_deg),
        static_cast<double>(f.applied_roll_deg), static_cast<double>(f.applied_pitch_deg),
        static_cast<double>(f.lift_delta_deg[0]), static_cast<double>(f.lift_delta_deg[1]),
        static_cast<double>(f.excursion_deg[0]), static_cast<double>(f.excursion_deg[1]),
        static_cast<double>(f.cycle_roll_deg), static_cast<double>(f.cycle_pitch_deg),
        f.phase_learned[0] ? "" : "?", static_cast<double>(f.phase_nominal_deg[0]),
        f.phase_learned[1] ? "" : "?", static_cast<double>(f.phase_nominal_deg[1]),
        static_cast<double>(s_walk.stride_mm()), static_cast<double>(s_walk.params().stride_target_mm),
        static_cast<unsigned long>(f.cycles), f.last_window_frozen ? " (frozen)" : "",
        f.rhythm_stable ? " stable" : "",
        f.roll_trim_saturated ? " !ROLL TRIM SATURATED" : "",
        f.pitch_trim_saturated ? " !PITCH TRIM SATURATED" : "");
    std::printf("PATH %s phase=%s foot_x L=%+.2f R=%+.2f mm\n", walkPathName(),
                s_walk.footStage(), static_cast<double>(s_walk.foot_x_mm(0)),
                static_cast<double>(s_walk.foot_x_mm(1)));
}

// Pushes the operator's feedback settings into the controller (the start ramp
// is skipped for single lifts).
void applyFeedbackParams() {
    if (!s_controller.applyFeedbackParams())
        std::printf("feedback edit rejected: lift plus feedback would exceed joint limits; lower lift first\n");
}

void printImuMap() {
    if (s_capture.recording()) return;
    std::printf("IMU map: swap_xy=%s sign x=%+d y=%+d z=%+d  verified=%s\n",
                s_imu_map.swap_xy ? "true" : "false", s_imu_map.sign[0],
                s_imu_map.sign[1], s_imu_map.sign[2],
                s_imu_map.verified ? "yes" : "NO (DCM stepping locked)");
    std::printf("IMU mount tilt: roll=%+.2f deg pitch=%+.2f deg  (kImuMountRollDeg / kImuMountPitchDeg)\n",
                static_cast<double>(s_imu_map.roll_rad * kRadToDeg),
                static_cast<double>(s_imu_map.pitch_rad * kRadToDeg));
    std::printf("IMU gyro bias [counts]: {%.1ff, %.1ff, %.1ff} = %+.2f %+.2f %+.2f dps  (kImuGyroBiasCounts)\n",
                static_cast<double>(s_imu_map.gyro_bias_counts[0]), static_cast<double>(s_imu_map.gyro_bias_counts[1]),
                static_cast<double>(s_imu_map.gyro_bias_counts[2]),
                static_cast<double>(s_imu_map.gyro_bias_counts[0] / kGyroLsbPerDps),
                static_cast<double>(s_imu_map.gyro_bias_counts[1] / kGyroLsbPerDps),
                static_cast<double>(s_imu_map.gyro_bias_counts[2] / kGyroLsbPerDps));
}

void printHelp() {
    std::printf("\nlower_body tilt_rock: REVERSED stand [0,+20,-40,+20] deg; foot-space walking\n");
    std::printf("  8  standalone period 10/20/5 ms (stationary only)\n");
    std::printf("  7  capture 8 s quietly / stop capture   9  dump TIMING CSV (torque off)\n");
    std::printf("  K  load legacy FLASH rocking / standard defaults (torque off)\n");
    std::printf("  o  arm at measured pose      s  move to stand (2 s)      SPACE  E-STOP\n");
    std::printf("  i  IMU monitor (10 Hz)       e  estimator monitor        c  CSV 100 Hz\n");
    std::printf("  X/Y/Z  flip IMU axis sign    W  swap IMU x/y             k  confirm IMU check\n");
    std::printf("  b  servo read-back on/off    p  status                   v  params\n");
    std::printf("  L  level calibration (robot standing level, keep still 1 s)\n");
    std::printf("  T  servo step test (right leg lift, robot hung)  A  legacy I/O acceleration (0=max, 254/150/100/50)\n");
    std::printf("  S  legacy I/O sync speed                         U  read acceleration registers (41/85/86)\n");
    std::printf("  r / l  one open-loop lift (right / left leg)\n");
    std::printf("  G  temporary reg85: 50 -> 254 -> 0 (ARMED_HOLD/STANDING, lock=1 only)\n");
    std::printf("  H  servo configuration dump (stationary)  J  modern/legacy I/O (stationary)\n");
    std::printf("  f  open-loop stepping        d  DCM stepping             x  stop -> stand\n");
    std::printf("  + / -  lift +-1deg           [ / ]  touchdown_inside -+1mm\n");
    std::printf("  V  reversed lift: flash (+L,-L,0) / vertical (+L,-2L,+L)\n");
    std::printf("  ( / ) rise -/+10 ms          < / > fall -/+10 ms (stop first)\n");
    std::printf("  O / P phase full cycle -/+20 ms   R match phase to 2*period (stop first)\n");
    std::printf("  ; / '  lift_past_inner -+1mm , / .  open-loop period -+10ms\n");
    std::printf("  { / }  lift hold -+10ms (open-loop hold and DCM first lift)\n");
    std::printf("  n / m  max_steps -+2 (0 = unlimited)\n");
    std::printf("  IMU feedback (live): 1 roll trim  5 pitch trim  2 amplitude  3 damping  4 start ramp  6 phase sync\n");
    std::printf("  w  phase sync window 20/30/40/60 ms (not while stepping)\n");
    std::printf("  F / B  stride +-2 mm (kept between runs; slew 4 mm/s, next-step landing goal)\n");
    std::printf("  C  foot-space / legacy joint-delta path (stop first)\n");
    std::printf("  foot-space x: ramp stride to zero, centre and land; x again = immediate stop\n");
    std::printf("  g  feedback state   0  reset learned trim/lift (not while stepping)\n");
    std::printf("  u / j  pitch target +-0.5deg   t / y  amplitude target +-0.5deg\n");
    std::printf("  q / a  damping pitch gain +-0.01   Q / z  damping roll gain +-0.005\n");
    std::printf("state=%s imu=%s readback=%s\n", stateName(s_controller.state()),
                s_runtime.imuAvailable() ? "ready" : "unavailable", s_controller.readbackEnabled() ? "on" : "off");
    printImuMap();
    printParams();
    printFeedbackParams();
    std::printf("\n");
}

void printStatus() {
    if (s_capture.recording()) return;
    const est::DcmState& s = s_estimator.state();
    std::printf(
        "state=%s overruns=%lu cycle=%lldus readback=%s (%lldus, failures %lu) "
        "roll=%+.2f pitch=%+.2f h=%.1fmm com_y=%+.1f dcm_y=%+.1f\n",
        stateName(s_controller.state()), static_cast<unsigned long>(s_overruns),
        static_cast<long long>(s_cycle_us), s_controller.readbackEnabled() ? "on" : "off",
        static_cast<long long>(s_readback_us),
        static_cast<unsigned long>(s_controller.readFailures()),
        s_imu_sample.roll_rad * kRadToDeg, s_imu_sample.pitch_rad * kRadToDeg,
        s.height_mm, s.com_mm.y, s.dcm_mm[1]);
}

void printCsvHeader() {
    if (s_capture.recording()) return;
    std::printf(
        "CSV,t_ms,state,phase,swing,steps,support,"
        "cmd_LHR,cmd_LHP,cmd_LKP,cmd_LAP,cmd_RHR,cmd_RHP,cmd_RKP,cmd_RAP,"
        "meas_LHR,meas_LHP,meas_LKP,meas_LAP,meas_RHR,meas_RHP,meas_RKP,meas_RAP,"
        "roll,pitch,gx,gy,gz,com_x,com_y,com_z,vel_y,dcm_x,dcm_y,"
        "inner_L,inner_R,outer_L,outer_R,inside_swing,cycle_us,readback_us,"
        "fb_roll_trim,fb_pitch_trim,fb_lift_L,fb_lift_R,fb_damp_roll,fb_damp_pitch,"
        "walk_stride,foot_x_L,foot_x_R,walk_path,foot_stage,stride_target\n");
}

void printCsvRow() {
    if (s_capture.recording()) return;
    const est::DcmState& s = s_estimator.state();
    const gait::Command& g = s_gait.command();
    const float inside = g.phase == gait::Phase::kSwing
        ? gait::dcmInsideSwingFoot(s, g.swing)
        : NAN;
    const long long t_ms = (esp_timer_get_time() - s_boot_us) / 1000;
    std::printf("CSV,%lld,%d,%s,%s,%lu,%s", t_ms, static_cast<int>(s_controller.state()),
                gait::phaseName(g.phase), g.swing == gait::Side::kLeft ? "L" : "R",
                static_cast<unsigned long>(g.steps), supportName(s.support));
    for (std::size_t j = 0; j < kJointCount; ++j) std::printf(",%.2f", s_output[j] * kRadToDeg);
    for (std::size_t j = 0; j < kJointCount; ++j) {
        if (s_controller.readbackEnabled()) {
            std::printf(",%.2f", s_measured[j] * kRadToDeg);
        } else {
            std::printf(",nan");
        }
    }
    std::printf(",%.2f,%.2f,%.1f,%.1f,%.1f", s_imu_sample.roll_rad * kRadToDeg,
                s_imu_sample.pitch_rad * kRadToDeg,
                s_imu_sample.gyro_rad_s[0] * kRadToDeg,
                s_imu_sample.gyro_rad_s[1] * kRadToDeg,
                s_imu_sample.gyro_rad_s[2] * kRadToDeg);
    std::printf(",%.1f,%.1f,%.1f,%.0f,%.1f,%.1f", s.com_mm.x, s.com_mm.y, s.com_mm.z,
                s.com_velocity_mm_s.y, s.dcm_mm[0], s.dcm_mm[1]);
    std::printf(",%.1f,%.1f,%.1f,%.1f,%.1f,%lld,%lld", s.dcm_past_inner_edge_mm[0],
                s.dcm_past_inner_edge_mm[1], s.dcm_past_outer_edge_mm[0],
                s.dcm_past_outer_edge_mm[1], inside, static_cast<long long>(s_cycle_us),
                static_cast<long long>(s_readback_us));
    const gait::FeedbackState& f = s_feedback.state();
    const float lift_l = g.phase == gait::Phase::kSwing && g.swing == gait::Side::kLeft
        ? s_feedback.extraLiftDeg(g, s_gait.params().lift_deg) : 0.0f;
    const float lift_r = g.phase == gait::Phase::kSwing && g.swing == gait::Side::kRight
        ? s_feedback.extraLiftDeg(g, s_gait.params().lift_deg) : 0.0f;
    std::printf(",%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.1f,%.1f,%.1f,%s,%s,%.1f\n", f.applied_roll_deg,
                f.applied_pitch_deg, lift_l, lift_r, f.damp_roll_deg, f.damp_pitch_deg,
                s_walk.stride_mm(), s_walk.foot_x_mm(0), s_walk.foot_x_mm(1),
                walkPathName(), s_walk.footStage(), s_walk.params().stride_target_mm);
}

void printFootPlacement() {
    if (s_capture.recording()) return;
    std::printf("SOLE x/z in torso frame [mm], command vs encoder FK:\n");
    for (int leg = 0; leg < 2; ++leg) {
        const auto which = leg == 0 ? tilt::Leg::LEFT : tilt::Leg::RIGHT;
        const int base = leg * tilt::NUM_LEG_JOINTS;
        const auto cmd = tilt::fk_foot(which, s_output.data() + base);
        const auto meas = tilt::fk_foot(which, s_measured.data() + base);
        std::printf("  %c cmd x=%+.2f z=%+.2f meas x=%+.2f z=%+.2f readback=%s\n",
                    leg == 0 ? 'L' : 'R', static_cast<double>(cmd.x), static_cast<double>(cmd.z),
                    static_cast<double>(meas.x), static_cast<double>(meas.z), s_controller.readbackEnabled() ? "on" : "off");
    }
}

void printMonitor() {
    if (s_capture.recording()) return;
    if (s_monitor == Monitor::kImu) {
        const tilt::ImuRaw& r = s_imu_robot;
        std::printf(
            "IMU robot-frame acc[g] x=%+.2f y=%+.2f z=%+.2f | gyro[dps] x=%+6.1f y=%+6.1f "
            "z=%+6.1f | roll=%+6.2f pitch=%+6.2f\n",
            tilt::accel_to_g(r.ax), tilt::accel_to_g(r.ay), tilt::accel_to_g(r.az),
            tilt::gyro_to_rad_s(r.gx) * kRadToDeg, tilt::gyro_to_rad_s(r.gy) * kRadToDeg,
            tilt::gyro_to_rad_s(r.gz) * kRadToDeg, s_imu_sample.roll_rad * kRadToDeg,
            s_imu_sample.pitch_rad * kRadToDeg);
    } else if (s_monitor == Monitor::kEstimator) {
        const est::DcmState& s = s_estimator.state();
        std::printf(
            "EST sup=%s h=%.1f w=%.2f com(x=%+.1f y=%+.1f) vy=%+5.0f dcm(x=%+.1f y=%+.1f) "
            "inner L=%+.1f R=%+.1f outer L=%+.1f R=%+.1f roll=%+.2f rb=%s\n",
            supportName(s.support), s.height_mm, s.omega_rad_s, s.com_mm.x, s.com_mm.y,
            s.com_velocity_mm_s.y, s.dcm_mm[0], s.dcm_mm[1], s.dcm_past_inner_edge_mm[0],
            s.dcm_past_inner_edge_mm[1], s.dcm_past_outer_edge_mm[0],
            s.dcm_past_outer_edge_mm[1], s_imu_sample.roll_rad * kRadToDeg,
            s_controller.readbackEnabled() ? "on" : "off");
    }
}

void printEvent(const gait::Command& g) {
    if (s_capture.recording()) return;
    const est::DcmState& s = s_estimator.state();
    const long long t_ms = (esp_timer_get_time() - s_boot_us) / 1000;
    std::printf(
        "EVT t=%lld step=%lu %s%s trig=%s dcm_y=%+.1f inner L=%+.1f R=%+.1f roll=%+.2f",
        t_ms, static_cast<unsigned long>(g.steps), gait::phaseName(g.phase),
        g.phase == gait::Phase::kSwing ? (g.swing == gait::Side::kLeft ? "(L)" : "(R)") : "",
        gait::triggerName(g.last_trigger), s.dcm_mm[1], s.dcm_past_inner_edge_mm[0],
        s.dcm_past_inner_edge_mm[1], s_imu_sample.roll_rad * kRadToDeg);
    if (g.phase == gait::Phase::kSwing && g.running) {
        std::printf(" ph=%+.0f", static_cast<double>(s_feedback.phaseDeg(g.swing)));
    }
    if (!g.running) std::printf(" STOP=%s", gait::stopReasonName(g.stop_reason));
    std::printf("\n");
}

void printRunSummary(const gait::Command& g) {
    if (s_capture.recording()) return;
    const float seconds =
        static_cast<float>(esp_timer_get_time() - s_run.start_us) / 1.0e6f;
    std::printf(
        "\n== run: %s, %lu steps in %.2f s, stop=%s | swings %lu (dcm touchdown %lu, "
        "timeout %lu) lifts (dcm %lu, timer fallback %lu, phase sync %lu) swing ms min/avg/max %lu/%lu/%lu | max |roll| %.1f deg | "
        "overruns %lu readback failures %lu ==\n\n",
        s_gait.params().mode == gait::Mode::kDcm ? "DCM" : "OPEN-LOOP",
        static_cast<unsigned long>(g.steps), seconds, gait::stopReasonName(g.stop_reason),
        static_cast<unsigned long>(s_run.swings),
        static_cast<unsigned long>(s_run.dcm_touchdowns),
        static_cast<unsigned long>(s_run.timeouts),
        static_cast<unsigned long>(s_run.dcm_lifts),
        static_cast<unsigned long>(s_run.fallback_lifts),
        static_cast<unsigned long>(s_run.phase_lifts),
        static_cast<unsigned long>(s_run.swings ? s_run.swing_ms_min : 0),
        static_cast<unsigned long>(s_run.swings ? s_run.swing_ms_sum / s_run.swings : 0),
        static_cast<unsigned long>(s_run.swing_ms_max), s_run.max_abs_roll * kRadToDeg,
        static_cast<unsigned long>(s_overruns),
        static_cast<unsigned long>(s_controller.readFailures()));
    printFeedbackState("== feedback:");
    std::printf("\n");
}

// ---------------------------------------------------------------- actions
void printStopResult(const char* reason, esp_err_t result) {
    if (s_capture.recording()) return;
    std::printf("\n!! EMERGENCY STOP: %s, torque-off request (%s) !!\n", reason, esp_err_to_name(result));
}

void printArmResult(const tilt::runtime::ArmResult& armed) {
    if (s_capture.recording()) return;
    if (armed.error == ESP_OK) {
        std::printf("armed at measured pose; press 's' for stand\n");
    } else if (armed.failed_joint >= 0) {
        std::printf("arm rejected: %s read failed: %s\n", tilt::JOINT_NAME[armed.failed_joint],
                    esp_err_to_name(armed.error));
    } else {
        std::printf("arm rejected: %s (stage %d, torque-off cleanup %s)\n",
                    esp_err_to_name(armed.error), static_cast<int>(armed.stage),
                    esp_err_to_name(armed.cleanup_error));
    }
}

void armServos() {
    const auto requested = kAccOptions[s_acc_index];
    // The hold-at-measured-pose packet sets reg41 before torque is enabled.
    const auto armed = s_runtime.arm({0, 0, requested});
    if (!modernIo() && s_legacy_rocking && armed.error == ESP_OK) {
        for (int joint = 0; joint < tilt::NUM_JOINTS; ++joint) {
            std::uint8_t applied = 0;
            const auto error = s_runtime.readRegister(joint, kAddressAccelerationReg, &applied, 1);
            if (error != ESP_OK) {
                std::printf("legacy arm: %s reg41 read failed: %s\n",
                            tilt::JOINT_NAME[joint], esp_err_to_name(error));
                printStopResult("legacy acceleration readback failed", s_runtime.disarm());
                return;
            }
            std::printf("legacy acceleration %s: requested=%u reg41=%u\n",
                        tilt::JOINT_NAME[joint], unsigned(requested), unsigned(applied));
        }
    }
    printArmResult(armed);
}

void handleStartRequest(gait::Mode mode, std::uint32_t max_steps_override, gait::Side first) {
    if (s_legacy_rocking && mode == gait::Mode::kDcm) {
        if (!s_capture.recording()) std::printf("legacy rocking uses r/l/f; SPACE then K for DCM\n");
        return;
    }
    if (!s_controller.startStepping(mode, max_steps_override, first,
                                    s_runtime.imuAvailable(), s_imu_map.verified)) {
        if (!s_capture.recording()) std::printf("start rejected: need STANDING, ready IMU, verified DCM mapping and valid lift settings\n");
        return;
    }
    if (s_legacy_rocking) s_walk.params().stride_target_mm = s_walk.params().stride_in_place_mm;
    s_run = RunStats{};
    s_run.start_us = esp_timer_get_time();
    s_swing_start_us = s_run.start_us;
    if (s_capture.recording()) return;
    std::printf("stepping started: %s, first swing %s, max_steps %lu\n",
                mode == gait::Mode::kDcm ? "DCM" : "OPEN-LOOP",
                s_gait.command().swing == gait::Side::kLeft ? "L" : "R",
                static_cast<unsigned long>(s_gait.params().max_steps));
    printFeedbackParams(); printFeedbackState("FB start:"); printEvent(s_gait.command());
}

bool idleForEdit() {
    if (s_controller.state() == ControllerState::kStepping || s_controller.state() == ControllerState::kStepTest) {
        std::printf("stop first ('x')\n");
        return false;
    }
    return true;
}

void flipImu(int axis) {
    if (!idleForEdit()) return;
    s_runtime.imuProcessor().flipAxis(axis);
    printImuMap();
}

template <typename T>
void adjust(T& value, T delta, T low, T high, const char* name) {
    if (!idleForEdit()) return;
    value = std::clamp<T>(static_cast<T>(value + delta), low, high);
    std::printf("%s -> ", name);
    printParams();
}

void printAccelerationRegisters() {
    std::printf("acceleration readback (selected reg41=%u)\n",
                static_cast<unsigned>(kAccOptions[s_acc_index]));
    for (std::size_t j = 0; j < kJointCount; ++j) {
        const std::uint8_t id = tilt::SERVO_ID[j];
        std::printf("  %s id%u:", tilt::JOINT_NAME[j], static_cast<unsigned>(id));
        for (const auto address : {kAddressAccelerationReg, kAddressAccelerationLimit,
                                   kAddressAccelerationMultiplier}) {
            std::uint8_t value = 0;
            std::uint8_t status = 0;
            const esp_err_t result = s_runtime.readRegister(static_cast<int>(j), address, &value, 1, &status);
            std::printf(" reg%u=", static_cast<unsigned>(address));
            if (result == ESP_OK) {
                std::printf("%u", static_cast<unsigned>(value));
            } else {
                std::printf("READ_ERROR(%s, status=0x%02X)", esp_err_to_name(result),
                            static_cast<unsigned>(status));
            }
        }
        std::printf("\n");
    }
}

void printServoSettings() {
    if (s_capture.recording()) return;
    std::printf("servo settings: io=%s acceleration=%u  sync speed=%u (A/S legacy only)\n",
                ioPathName(),
                static_cast<unsigned>(kAccOptions[s_acc_index]),
                static_cast<unsigned>(kSpeedOptions[s_speed_index]));
}

void startStepTest() {
    if (s_controller.state() != ControllerState::kStanding) {
        if (!s_capture.recording()) std::printf("rejected: reach STANDING first ('s'); hang the robot so the feet are free\n");
        return;
    }
    s_step_baseline = s_output;  // Preserve the currently applied standing trim.
    JointArray lifted = s_step_baseline;
    gait::addLift(lifted, gait::Side::kRight, s_params.lift_deg * tilt::DEG2RAD,
                  s_params.lift_mode, s_params.reverse_pitch);
    int bad_joint = -1;
    if (!withinLimits(lifted, bad_joint)) {
        if (!s_capture.recording()) std::printf("trajectory test rejected: lift exceeds joint limits\n");
        return;
    }
    s_step_elapsed_ms = 0;
    s_step_hold_ms = std::max<std::uint32_t>(300u, s_params.lift_rise_ms + 100u);
    s_step_total_ms = s_step_hold_ms + s_params.lift_fall_ms + 200u;
    s_step_settle_remaining_ms = 500;
    if (!s_controller.beginDiagnostic()) return;
    s_step_sample_count = 0;
    s_step_report_pending = false;
    if (s_capture.recording()) return;
    std::printf("trajectory test: right leg %s lift %.0f deg, up/down %lu/%lu ms, hold to %lu ms (",
                gait::liftModeName(s_params.lift_mode), static_cast<double>(s_params.lift_deg),
                static_cast<unsigned long>(s_params.lift_rise_ms),
                static_cast<unsigned long>(s_params.lift_fall_ms),
                static_cast<unsigned long>(s_step_hold_ms));
    printServoSettings();
}

void updateStepTest() {
    if (s_step_settle_remaining_ms > 0) {
        s_controller.diagnosticTarget(s_step_baseline);
        s_step_settle_remaining_ms -= std::min(s_model_dt_ms, s_step_settle_remaining_ms);
        return;
    }
    JointArray q = s_step_baseline;
    float lift_scale = 0.0f;
    if (s_step_elapsed_ms < s_step_hold_ms) {
        lift_scale = gait::smoothLiftProgress(s_step_elapsed_ms, s_params.lift_rise_ms);
    } else if (s_step_elapsed_ms < s_step_hold_ms + s_params.lift_fall_ms) {
        lift_scale = 1.0f - gait::smoothLiftProgress(
                                s_step_elapsed_ms - s_step_hold_ms, s_params.lift_fall_ms);
    }
    if (lift_scale > 0.0f) {
        gait::addLift(q, gait::Side::kRight,
                      s_params.lift_deg * tilt::DEG2RAD * lift_scale,
                      s_params.lift_mode, s_params.reverse_pitch);
    }
    s_controller.diagnosticTarget(q);
    s_step_prepared_ms = s_step_elapsed_ms;
    s_step_prepared = true;
    s_step_elapsed_ms += s_model_dt_ms;
    if (s_step_elapsed_ms >= s_step_total_ms) {
        s_controller.finishDiagnostic();
        s_step_report_pending = true;
    }
}

void recordStepSample(const tilt::diagnostics::ControlCycleSample& raw) {
    if (!s_step_prepared || s_step_sample_count >= kStepTestSamples) return;
    auto& sample = s_step_log[s_step_sample_count++];
    sample.t_ms = s_step_prepared_ms;
    std::uint8_t voltage = 0;
    const bool voltage_due = (s_step_sample_count - 1) % kStepVoltageEverySamples == 0;
    const bool ok = voltage_due && s_runtime.readRegister(tilt::R_KNEE_PITCH, kAddressPresentVoltage, &voltage, 1) == ESP_OK;
    for (int axis = 0; axis < kPitchAxisCount; ++axis) {
        const int joint = kRightPitchJoint[axis];
        sample.cmd_deg[axis] = raw.command_rad[joint] * kRadToDeg;
        sample.meas_deg[axis] = raw.valid_mask & (1u << joint) ? raw.measured_rad[joint] * kRadToDeg : NAN;
    }
    sample.volt = ok ? voltage * 0.1f : NAN;
    s_step_prepared = false;
}

void printStepReport() {
    s_step_report_pending = false;
    JointArray lifted = s_step_baseline;
    gait::addLift(lifted, gait::Side::kRight, s_params.lift_deg * tilt::DEG2RAD,
                  s_params.lift_mode, s_params.reverse_pitch);
    float target_delta[kPitchAxisCount];
    for (int axis = 0; axis < kPitchAxisCount; ++axis) {
        const int j = kRightPitchJoint[axis];
        target_delta[axis] = (lifted[j] - s_step_baseline[j]) * kRadToDeg;
    }
    int dead[kPitchAxisCount] = {-1, -1, -1};
    int t50[kPitchAxisCount] = {-1, -1, -1};
    int t90[kPitchAxisCount] = {-1, -1, -1};
    int cmd50[kPitchAxisCount] = {-1, -1, -1};
    int cmd90[kPitchAxisCount] = {-1, -1, -1};
    float peak[kPitchAxisCount] = {0.0f, 0.0f, 0.0f};
    float vmin = 99.0f;
    const int sample_count = s_step_sample_count;
    for (int i = 0; i < sample_count; ++i) {
        const int time_ms = static_cast<int>(s_step_log[i].t_ms);
        for (int axis = 0; axis < kPitchAxisCount; ++axis) {
            if (std::fabs(target_delta[axis]) < 1e-4f) continue;
            const float direction = target_delta[axis] > 0.0f ? 1.0f : -1.0f;
            const float travel = direction *
                (s_step_log[i].meas_deg[axis] - s_step_log[0].meas_deg[axis]);
            const float target = std::fabs(target_delta[axis]);
            if (time_ms < static_cast<int>(s_step_hold_ms)) {
                const float cmd_travel = direction * (s_step_log[i].cmd_deg[axis] - s_step_baseline[kRightPitchJoint[axis]] * kRadToDeg);
                if (cmd50[axis] < 0 && cmd_travel > 0.5f * target) cmd50[axis] = time_ms;
                if (cmd90[axis] < 0 && cmd_travel > 0.9f * target) cmd90[axis] = time_ms;
                if (dead[axis] < 0 && travel > 0.5f) dead[axis] = time_ms;
                if (t50[axis] < 0 && travel > 0.5f * target) t50[axis] = time_ms;
                if (t90[axis] < 0 && travel > 0.9f * target) t90[axis] = time_ms;
            }
            peak[axis] = std::max(peak[axis], travel);
        }
        if (std::isfinite(s_step_log[i].volt)) vmin = std::min(vmin, s_step_log[i].volt);
    }
    std::printf("meas is read before cmd is transmitted in the same row (one-cycle offset).\n");
    std::printf("voltage: one fresh read per %u samples; nan means not sampled/read failed.\n", kStepVoltageEverySamples);
    std::printf("t_ms  cmd_hip meas_hip  cmd_knee meas_knee  cmd_ankle meas_ankle  volt\n");
    for (int i = 0; i < sample_count; i += 2) {
        std::printf("%4d  %7.1f %8.1f  %8.1f %9.1f  %9.1f %10.1f  %4.1f\n",
                    static_cast<int>(s_step_log[i].t_ms),
                    static_cast<double>(s_step_log[i].cmd_deg[0]),
                    static_cast<double>(s_step_log[i].meas_deg[0]),
                    static_cast<double>(s_step_log[i].cmd_deg[1]),
                    static_cast<double>(s_step_log[i].meas_deg[1]),
                    static_cast<double>(s_step_log[i].cmd_deg[2]),
                    static_cast<double>(s_step_log[i].meas_deg[2]),
                    static_cast<double>(s_step_log[i].volt));
    }
    if (vmin == 99.0f) vmin = NAN;
    std::printf("TRAJECTORY RESULT acc=%u speed=%u, min voltage %.1f V (-1 = not reached):\n",
                static_cast<unsigned>(kAccOptions[s_acc_index]),
                static_cast<unsigned>(kSpeedOptions[s_speed_index]), static_cast<double>(vmin));
    if (!std::isfinite(vmin)) std::printf("  voltage unavailable: no successful voltage samples\n");
    int t90_min = 1000000;
    int t90_max = -1;
    int active_axes = 0;
    int reached_axes = 0;
    for (int axis = 0; axis < kPitchAxisCount; ++axis) {
        if (std::fabs(target_delta[axis]) < 1e-4f) {
            std::printf("  %-5s fixed (target 0 deg)\n", kPitchAxisName[axis]);
        } else {
            ++active_axes;
            if (t90[axis] >= 0) {
                ++reached_axes;
                t90_min = std::min(t90_min, t90[axis]);
                t90_max = std::max(t90_max, t90[axis]);
            }
            std::printf("  %-5s dead=%d ms  t50=%d ms  t90=%d ms  peak=%.1f/%.0f deg\n",
                        kPitchAxisName[axis], dead[axis], t50[axis], t90[axis],
                        static_cast<double>(peak[axis]),
                        static_cast<double>(std::fabs(target_delta[axis])));
            std::printf("        cmd t50=%d ms t90=%d ms | meas-cmd delay50=%d ms delay90=%d ms\n",
                cmd50[axis], cmd90[axis],
                t50[axis] >= 0 && cmd50[axis] >= 0 ? t50[axis] - cmd50[axis] : -1,
                t90[axis] >= 0 && cmd90[axis] >= 0 ? t90[axis] - cmd90[axis] : -1);
        }
    }
    if (reached_axes == active_axes) {
        std::printf("  t90 spread=%d ms (smaller is better).\n\n", t90_max - t90_min);
    } else {
        std::printf("  t90 spread unavailable: %d/%d moving axes reached 90%%.\n\n",
                    reached_axes, active_axes);
    }
}

void setPhasePeriod(std::uint32_t full_period_ms) {
    s_phase_period_ms = std::clamp<std::uint32_t>(full_period_ms, 200u, 3000u);
    s_fb_params.phase_omega_rad_s = tilt_rock_test::phaseOmega(s_phase_period_ms);
    s_feedback.reset();
    applyFeedbackParams();
    std::printf("learning reset for new timing\n");
}

void toggleRockingPreset() {
    if (s_runtime.hardwareState() != tilt::runtime::HardwareState::kDisarmed) {
        std::printf("torque off with SPACE before changing the rocking preset\n");
        return;
    }
    if (!s_legacy_rocking && s_experiment.periodMs() != 10) {
        const auto result = s_experiment.setPeriod(10);
        if (result != ESP_OK) {
            std::printf("clock setup failed: %s; restart the test\n", esp_err_to_name(result));
            return;
        }
    }
    s_legacy_rocking = !s_legacy_rocking;
    s_params = s_legacy_rocking ? tilt_rock_test::legacyRockingGaitParams()
                               : tilt_rock_test::defaultGaitParams();
    s_walk.params() = s_legacy_rocking ? tilt_rock_test::legacyRockingWalkParams()
                                      : tilt_rock_test::defaultWalkParams();
    s_fb_params = tilt_rock_test::defaultFeedbackParams();
    s_acc_index = s_legacy_rocking ? kLegacyAccelerationIndex : 0;
    s_speed_index = 0;
    s_walk.reset();
    s_gait.setParams(s_params);
    setPhasePeriod(2 * s_params.open_period_ms);
    printParams();
    printServoSettings();
}

void finishTimingEdit(std::uint32_t old_period_ms) {
    tilt_rock_test::normalizeTiming(s_params, s_legacy_rocking);
    if (old_period_ms != s_params.open_period_ms) {
        setPhasePeriod(2 * s_params.open_period_ms);
    } else {
        s_feedback.reset();
        applyFeedbackParams();
        std::printf("learning reset for new timing\n");
    }
    s_gait.setParams(s_params);
    printParams();
    printFeedbackParams();
}

void adjustHold(int delta_ms) {
    if (!idleForEdit()) return;
    const auto old_period = s_params.open_period_ms;
    const int value = static_cast<int>(s_params.open_hold_ms) + delta_ms;
    s_params.open_hold_ms = static_cast<std::uint32_t>(std::clamp(value, 20, 500));
    finishTimingEdit(old_period);
}

void adjustPeriod(int delta_ms) {
    if (!idleForEdit()) return;
    const auto old_period = s_params.open_period_ms;
    const int value = static_cast<int>(old_period) + delta_ms;
    s_params.open_period_ms = static_cast<std::uint32_t>(std::clamp(value, 20, 1200));
    finishTimingEdit(old_period);
}

void adjustTrajectory(bool rise, int delta_ms) {
    if (!idleForEdit()) return;
    const auto old_period = s_params.open_period_ms;
    auto& duration = rise ? s_params.lift_rise_ms : s_params.lift_fall_ms;
    duration = static_cast<std::uint32_t>(std::clamp(static_cast<int>(duration) + delta_ms, 20, 400));
    finishTimingEdit(old_period);
}

void adjustLift(float delta_deg) {
    if (!idleForEdit()) return;
    auto candidate = s_params;
    candidate.lift_deg = std::clamp(candidate.lift_deg + delta_deg, 4.0f, 22.0f);
    if (!tilt_rock_test::liftSettingsFit(candidate, s_fb_params)) {
        std::printf("lift edit rejected: pose plus enabled feedback exceeds joint limits\n");
        return;
    }
    s_params = candidate;
    s_gait.setParams(s_params);
    s_feedback.reset();
    printParams();
}

void adjustFeedback(float& value, float delta, float low, float high) {
    value = std::clamp(value + delta, low, high);
    applyFeedbackParams();
    printFeedbackParams();
}

void handleInput(std::uint8_t input) {
    if (input == ' ') {
        printStopResult("operator request", s_runtime.disarm());
        return;
    }
    if (input == '7') { toggleCapture(); return; }
    if (input == '8') { if (!s_capture.recording()) selectTestPeriod(); return; }
    if (input == '9') { if (!s_capture.recording()) dumpCapture(); return; }
    if ((s_capture.recording() || s_capture_start_pending) && std::strchr("rlfdTx", static_cast<char>(input)) == nullptr) return;
    gait::Params& p = s_params;
    switch (static_cast<char>(input)) {
        case 'G': cycleAccelerationLimit(); break;
        case 'H': if (stationary()) dumpServoConfiguration(); else std::printf("H: stop motion first\n"); break;
        case 'J': toggleIoPath(); break;
        case 'K': toggleRockingPreset(); break;
        case 'o': armServos(); break;
        case 's': if (!s_runtime.beginStanding()) std::printf("stand rejected: arm first\n"); break;
        case 'x':
            if (s_controller.state() != ControllerState::kStepping) break;
            if (s_controller.requestStop()) {
                if (!s_capture.recording()) std::printf("walk: slowing to a stop, 'x' again = stop now\n");
            } else {
                printEvent(s_gait.command()); printRunSummary(s_gait.command());
            }
            break;
        case 'F':
        case 'B':
            s_controller.nudgeStride(input == 'F' ? 2.0f : -2.0f);
            std::printf("walk stride target %+.0f mm (now %+.1f mm)\n",
                        static_cast<double>(s_controller.strideTarget()), static_cast<double>(s_walk.stride_mm()));
            break;
        case 'C':
            if (!idleForEdit()) break;
            if (s_legacy_rocking) {
                std::printf("legacy rocking uses joint-delta; SPACE then K for foot-space\n");
                break;
            }
            s_walk.params().path = s_walk.params().path == gait::WalkPath::kFootSpace
                ? gait::WalkPath::kJointDelta : gait::WalkPath::kFootSpace;
            s_walk.reset();
            s_feedback.reset();
            printParams();
            break;
        case 'p': printStatus(); break;
        case 'v': printParams(); printImuMap(); break;
        case '?': case 'h': printHelp(); break;
        case 'i':
            s_monitor = s_monitor == Monitor::kImu ? Monitor::kOff : Monitor::kImu;
            break;
        case 'e':
            s_monitor = s_monitor == Monitor::kEstimator ? Monitor::kOff : Monitor::kEstimator;
            break;
        case 'c':
            s_csv = !s_csv;
            if (s_csv) printCsvHeader();
            break;
        case 'b':
            if (!idleForEdit()) break;
            s_controller.setReadback(!s_controller.readbackEnabled());
            std::printf("servo read-back %s\n", s_controller.readbackEnabled() ? "on" : "off");
            break;
        case 'X': flipImu(0); break;
        case 'Y': flipImu(1); break;
        case 'Z': flipImu(2); break;
        case 'W':
            if (!idleForEdit()) break;
            s_runtime.imuProcessor().swapXY();
            printImuMap();
            break;
        case 'L':
            if (!idleForEdit()) break;
            if (!s_runtime.imuAvailable()) {
                std::printf("IMU unavailable\n");
                break;
            }
            s_runtime.imuProcessor().startLevelCalibration();
            std::printf("level calibration: keep the robot level and still for 1 s...\n");
            break;
        case 'k':
            s_runtime.imuProcessor().confirmMapping();
            std::printf("IMU mapping confirmed for this boot. Copy it into main/ImuMounting.h:\n");
            printImuMap();
            break;
        case 'T': startStepTest(); break;
        case 'A':
            if (modernIo()) { std::printf("A is legacy I/O only (J)\n"); break; }
            if (!idleForEdit()) break;
            if (s_legacy_rocking && s_controller.active()) {
                std::printf("legacy acceleration is set at arm; SPACE before changing it\n");
                break;
            }
            s_acc_index = (s_acc_index + 1) % (sizeof(kAccOptions) / sizeof(kAccOptions[0]));
            printServoSettings();
            break;
        case 'U':
            if (!idleForEdit()) break;
            if (s_controller.state() == ControllerState::kMovingToStand) {
                std::printf("wait for STANDING\n");
                break;
            }
            printAccelerationRegisters();
            break;
        case 'S':
            if (modernIo()) { std::printf("S is legacy I/O only (J)\n"); break; }
            if (!idleForEdit()) break;
            s_speed_index = (s_speed_index + 1) % (sizeof(kSpeedOptions) / sizeof(kSpeedOptions[0]));
            printServoSettings();
            break;
        case 'r': handleStartRequest(gait::Mode::kOpenLoop, 1, gait::Side::kRight); break;
        case 'l': handleStartRequest(gait::Mode::kOpenLoop, 1, gait::Side::kLeft); break;
        case 'f': handleStartRequest(gait::Mode::kOpenLoop, 0, gait::Side::kRight); break;
        case 'd': handleStartRequest(gait::Mode::kDcm, 0, gait::Side::kRight); break;
        case '+': adjustLift(+1.0f); break;
        case '-': adjustLift(-1.0f); break;
        case 'V':
            if (!idleForEdit()) break;
            {
                auto candidate = p;
                candidate.lift_mode = p.lift_mode == gait::LiftMode::kFlash ?
                    gait::LiftMode::kVertical : gait::LiftMode::kFlash;
                if (!tilt_rock_test::liftSettingsFit(candidate, s_fb_params)) {
                    std::printf("lift mode rejected: joint limits\n");
                    break;
                }
                p = candidate;
                s_feedback.reset();
            }
            s_gait.setParams(p);
            printParams();
            break;
        case '[': adjust(p.touchdown_dcm_inside_mm, -1.0f, 0.0f, 45.0f, "touchdown_inside"); break;
        case ']': adjust(p.touchdown_dcm_inside_mm, 1.0f, 0.0f, 45.0f, "touchdown_inside"); break;
        case ';': adjust(p.lift_dcm_past_inner_mm, -1.0f, -25.0f, 25.0f, "lift_past_inner"); break;
        case '\'': adjust(p.lift_dcm_past_inner_mm, 1.0f, -25.0f, 25.0f, "lift_past_inner"); break;
        case '{': adjustHold(-10); break;
        case '}': adjustHold(+10); break;
        case '(': adjustTrajectory(true, -10); break;
        case ')': adjustTrajectory(true, +10); break;
        case '<': adjustTrajectory(false, -10); break;
        case '>': adjustTrajectory(false, +10); break;
        case 'O':
        case 'P':
            if (!idleForEdit()) break;
            setPhasePeriod(static_cast<std::uint32_t>(std::clamp(
                static_cast<int>(s_phase_period_ms) + (input == 'P' ? 20 : -20), 200, 3000)));
            printFeedbackParams();
            break;
        case 'R':
            if (!idleForEdit()) break;
            setPhasePeriod(2 * p.open_period_ms);
            printFeedbackParams();
            break;
        case ',': adjustPeriod(-10); break;
        case '.': adjustPeriod(+10); break;
        case 'n':
            if (!idleForEdit()) break;
            p.max_steps = p.max_steps >= 2 ? p.max_steps - 2 : 0;
            printParams();
            break;
        case 'm':
            if (!idleForEdit()) break;
            p.max_steps = std::min<std::uint32_t>(p.max_steps + 2, 100);
            printParams();
            break;
        // ---- IMU feedback (live; settings apply from the next control cycle).
        case '1': s_fb_params.trim_enabled = !s_fb_params.trim_enabled; applyFeedbackParams(); printFeedbackParams(); break;
        case '2': s_fb_params.amp_enabled = !s_fb_params.amp_enabled; applyFeedbackParams(); printFeedbackParams(); break;
        case '3': s_fb_params.damp_enabled = !s_fb_params.damp_enabled; applyFeedbackParams(); printFeedbackParams(); break;
        case 'w': {
            if (!idleForEdit()) break;
            static constexpr std::uint32_t kWindows[] = {20, 30, 40, 60};
            std::size_t k = 0;
            while (k < 4 && kWindows[k] != s_params.lift_hint_window_ms) ++k;
            s_params.lift_hint_window_ms = kWindows[(k + 1) % 4];
            s_gait.setParams(s_params);
            printFeedbackParams();
            break;
        }
        case '6': s_fb_params.phase_sync_enabled = !s_fb_params.phase_sync_enabled; applyFeedbackParams(); printFeedbackParams(); break;
        case '5': s_fb_params.pitch_trim_enabled = !s_fb_params.pitch_trim_enabled; applyFeedbackParams(); printFeedbackParams(); break;
        case '4': s_fb_params.ramp_steps = s_fb_params.ramp_steps > 0 ? 0 : 3; applyFeedbackParams(); printFeedbackParams(); break;
        case '0':
            if (!idleForEdit()) break;
            s_feedback.reset();
            printFeedbackState("FB reset:");
            break;
        case 'g': printFeedbackParams(); printFeedbackState("FB:"); printFootPlacement(); break;
        case 'u': adjustFeedback(s_fb_params.pitch_target_deg, 0.5f, -8.0f, 12.0f); break;
        case 'j': adjustFeedback(s_fb_params.pitch_target_deg, -0.5f, -8.0f, 12.0f); break;
        case 't': adjustFeedback(s_fb_params.amp_target_deg, 0.5f, 2.0f, 12.0f); break;
        case 'y': adjustFeedback(s_fb_params.amp_target_deg, -0.5f, 2.0f, 12.0f); break;
        case 'q': adjustFeedback(s_fb_params.damp_pitch_gain, 0.01f, 0.0f, 0.1f); break;
        case 'a': adjustFeedback(s_fb_params.damp_pitch_gain, -0.01f, 0.0f, 0.1f); break;
        case 'Q': adjustFeedback(s_fb_params.damp_roll_gain, 0.005f, 0.0f, 0.05f); break;
        case 'z': adjustFeedback(s_fb_params.damp_roll_gain, -0.005f, 0.0f, 0.05f); break;
        default: break;
    }
}

// Events are presented by the standalone test; controller/runtime never print.
void recordGaitEvent(const gait::Command& g) {
    if (g.phase == gait::Phase::kDouble || (!g.running && g.stop_reason == gait::StopReason::kStepLimit)) {
        const auto ms = static_cast<std::uint32_t>((esp_timer_get_time() - s_swing_start_us) / 1000);
        ++s_run.swings; s_run.swing_ms_sum += ms;
        s_run.swing_ms_min = std::min(s_run.swing_ms_min, ms);
        s_run.swing_ms_max = std::max(s_run.swing_ms_max, ms);
        if (g.last_trigger == gait::Trigger::kDcmTouchdown) ++s_run.dcm_touchdowns;
        if (g.last_trigger == gait::Trigger::kSwingTimeout) ++s_run.timeouts;
    }
    if (g.phase == gait::Phase::kSwing) {
        s_swing_start_us = esp_timer_get_time();
        if (g.last_trigger == gait::Trigger::kDcmLift) ++s_run.dcm_lifts;
        if (g.last_trigger == gait::Trigger::kDoubleTimeout) ++s_run.fallback_lifts;
        if (g.last_trigger == gait::Trigger::kPhaseSync) ++s_run.phase_lifts;
    }
}

void presentCycle(const tilt::diagnostics::ControlCycleSample& sample) {
    const auto& events = sample.events;
    if (events.phase_changed) { recordGaitEvent(s_gait.command()); printEvent(s_gait.command()); }
    if (s_controller.state() == ControllerState::kStepping)
        s_run.max_abs_roll = std::max(s_run.max_abs_roll, std::fabs(s_imu_sample.roll_rad));
    if (s_capture.recording()) return;
    if (events.run_stopped) printRunSummary(s_gait.command());
    if (events.stand_reached) std::printf("reached STANDING\n");
    if (events.readback_disabled) std::printf("servo read-back disabled after failure timeout\n");
    if (events.feedback_cycle) printFeedbackState("FB");
    if (events.tilt_stop) std::printf("gait stopped: IMU tilt limit\n");
    if (events.fault != tilt::runtime::ControlFault::kNone)
        printStopResult("controller fault", sample.stop_error);
    if (sample.write_error != ESP_OK) printStopResult("command write failure", sample.stop_error);
    const auto& calibration = s_runtime.lastCalibration();
    if (calibration.completed) {
        std::printf("level calibration done: |g| = %.3f g\n", static_cast<double>(calibration.gravity_norm_g));
        printImuMap();
    }
}

// Standalone scheduling and measurement adapter is defined below.
void controlTask(void*);

bool stationary() {
    const auto state = s_controller.state();
    return state == ControllerState::kUnarmed || state == ControllerState::kArmedHold || state == ControllerState::kStanding;
}

void toggleIoPath() {
    const auto next = modernIo() ? tilt::runtime::IoPath::kLegacy : tilt::runtime::IoPath::kModern;
    if (!s_runtime.setIoPath(next)) { std::printf("J: stop motion first\n"); return; }
    printServoSettings();
}

void dumpServoConfiguration() {
    struct Range { std::uint8_t address, length; };
    constexpr Range ranges[] = {{0,5}, {7,2}, {16,3}, {21,3}, {26,2}, {33,6},
                                {40,2}, {48,2}, {55,1}, {80,7}};
    std::printf("servo configuration (read only):\n");
    for (int j = 0; j < tilt::NUM_JOINTS; ++j) {
        std::printf("%s id%u:", tilt::JOINT_NAME[j], unsigned(tilt::SERVO_ID[j]));
        for (const auto range : ranges) {
            std::uint8_t data[7]{}, status = 0;
            const auto result = s_runtime.readRegister(j, range.address, data, range.length, &status);
            if (result != ESP_OK) { std::printf(" r%u..%u=ERR(%s)", unsigned(range.address),
                unsigned(range.address + range.length - 1), esp_err_to_name(result)); continue; }
            for (int k = 0; k < range.length; ++k)
                std::printf(" r%u=%u", unsigned(range.address + k), unsigned(data[k]));
            if (status) std::printf(" status=0x%02X", unsigned(status));
        }
        std::printf("\n");
    }
}

void cycleAccelerationLimit() {
    const auto state = s_controller.state();
    if (state != ControllerState::kStanding && state != ControllerState::kArmedHold) {
        std::printf("G requires ARMED_HOLD or STANDING\n"); return;
    }
    const std::uint8_t next = s_reg85_selected == 50 ? 254 : s_reg85_selected == 254 ? 0 : 50;
    const std::uint8_t policy = modernIo() ? 0 : kAccOptions[s_acc_index];
    const auto result = s_runtime.setAccelerationLimit(next, policy);
    // Record attempted setting even after partial failure; actual reads in
    // TIMING_META distinguish requested from applied settings.
    s_reg85_set = next;
    for (int j = 0; j < tilt::NUM_JOINTS; ++j) {
        const auto& before = result.before[j];
        const auto& limit = result.after_limit[j];
        const auto& after = result.after_policy[j];
        std::printf("reg85 set (volatile, lock=1): %s id%u before lock=%u r85=%u r86=%u r41=%u [%s]",
            tilt::JOINT_NAME[j], unsigned(tilt::SERVO_ID[j]), unsigned(before.lock), unsigned(before.r85),
            unsigned(before.r86), unsigned(before.r41), esp_err_to_name(before.error));
        if (limit.error == ESP_OK) std::printf(" -> lock=%u r85=%u r86=%u r41=%u",
            unsigned(limit.lock), unsigned(limit.r85), unsigned(limit.r86), unsigned(limit.r41));
        if (after.error == ESP_OK) std::printf(" -> policy%u lock=%u r85=%u r86=%u r41=%u",
            unsigned(policy), unsigned(after.lock), unsigned(after.r85), unsigned(after.r86), unsigned(after.r41));
        std::printf("\n");
    }
    if (result.error != ESP_OK) {
        std::printf("G ABORT joint=%d: %s; lock must be 1; write refusal/partial result needs inspection with H\n",
            result.failed_joint, esp_err_to_name(result.error));
        return;
    }
    s_reg85_selected = next;
}

void selectTestPeriod() {
    if (!stationary() || s_capture.recording() || s_capture_start_pending) {
        std::printf("stop motion and capture before changing the standalone period\n"); return;
    }
    const auto current = s_experiment.periodMs();
    const auto result = s_experiment.setPeriod(current == 10 ? 20 : current == 20 ? 5 : 10);
    if (result != ESP_OK) {
        printStopResult("experiment timer failure", s_runtime.disarm());
        std::printf("clock stopped: %s; restart the test\n", esp_err_to_name(result));
    } else {
        std::printf("standalone period=%lu ms; system scheduler configuration unchanged\n",
                    static_cast<unsigned long>(s_experiment.periodMs()));
    }
}

void toggleCapture() {
    if (s_capture.recording()) { s_capture.stop(); return; }
    if (s_controller.state() != ControllerState::kStanding || !s_controller.readbackEnabled()) {
        std::printf("capture needs STANDING and servo readback on\n"); return;
    }
    const auto& f = s_fb_params;
    // Explicit values only: never hash object padding or depend on mutable globals at dump time.
    std::snprintf(s_capture_metadata, sizeof(s_capture_metadata),
        "TIMING_META,capture_id_us=%lld,period_us=%lu,acc=%u,speed=%u,lift_deg=%.3f,rise_ms=%lu,fall_ms=%lu,hold_ms=%lu,gait_period_ms=%lu,settle_ms=%lu,"
        "stride_mm=%.3f,path=%s,preset=%s,acc_policy=%s,trim=%d,pitch_trim=%d,amp=%d,damp=%d,phase_sync=%d,ramp_steps=%lu,"
        "roll_gain=%.4f,pitch_gain=%.4f,amp_gain=%.4f,damp_roll=%.4f,damp_pitch=%.4f,"
        "roll_max=%.3f,pitch_max=%.3f,amp_max=%.3f,damp_max=%.3f,phase_omega=%.5f,"
        "pitch_target=%.3f,amp_target=%.3f,imu_verified=%d,read_failure_ms=%lu,dt_policy=elapsed_releases,read_every_cycle=1",
        (long long)esp_timer_get_time(), static_cast<unsigned long>(s_experiment.periodMs() * 1000), unsigned(kAccOptions[s_acc_index]), unsigned(kSpeedOptions[s_speed_index]),
        double(s_params.lift_deg), static_cast<unsigned long>(s_params.lift_rise_ms), static_cast<unsigned long>(s_params.lift_fall_ms),
        static_cast<unsigned long>(s_params.open_hold_ms), static_cast<unsigned long>(s_params.open_period_ms),
        static_cast<unsigned long>(s_params.landing_settle_ms),
        double(s_legacy_rocking ? s_walk.params().stride_in_place_mm : s_controller.strideTarget()),
        walkPathName(), s_legacy_rocking ? "legacy-rocking" : "standard",
        modernIo() ? "position-only" : (s_legacy_rocking ? "arm-only" : "per-write"),
        f.trim_enabled, f.pitch_trim_enabled, f.amp_enabled, f.damp_enabled, f.phase_sync_enabled,
        static_cast<unsigned long>(f.ramp_steps), double(f.roll_trim_gain), double(f.pitch_trim_gain), double(f.amp_gain),
        double(f.damp_roll_gain), double(f.damp_pitch_gain), double(f.roll_trim_max_deg), double(f.pitch_trim_max_deg),
        double(f.amp_max_deg), double(f.damp_max_deg), double(f.phase_omega_rad_s), double(f.pitch_target_deg), double(f.amp_target_deg),
        s_imu_map.verified, static_cast<unsigned long>(s_controller.config().read_failure_ms));
    auto used = std::strlen(s_capture_metadata);
    std::snprintf(s_capture_metadata + used, sizeof(s_capture_metadata) - used,
        ",io_path=%s,read_mode=%s,write_bytes=%u,servo_timeout_us=%lu,reg85_set=%d,soft_start_p=off",
        ioPathName(), modernIo() ? "sync" : "sequential", modernIo() ? 2u : (s_legacy_rocking ? 6u : 7u),
        static_cast<unsigned long>(s_runtime.servoTimeoutUs()), s_reg85_set);
    // Capture actual values before acquisition. Colon-delimited joint order is
    // LHR/LHP/LKP/LAP/RHR/RHP/RKP/RAP; error is explicit, never a stale value.
    for (const unsigned address : {41u, 85u, 86u, 18u}) {
        used = std::strlen(s_capture_metadata);
        std::snprintf(s_capture_metadata + used, sizeof(s_capture_metadata) - used, ",reg%u=", address);
        for (int j = 0; j < tilt::NUM_JOINTS; ++j) {
            std::uint8_t value = 0, status = 0;
            const auto result = s_runtime.readRegister(j, address, &value, 1, &status);
            used = std::strlen(s_capture_metadata);
            if (result == ESP_OK) std::snprintf(s_capture_metadata + used, sizeof(s_capture_metadata) - used,
                "%s%u/0x%02X", j ? ":" : "", unsigned(value), unsigned(status));
            else std::snprintf(s_capture_metadata + used, sizeof(s_capture_metadata) - used,
                "%sERR", j ? ":" : "");
        }
    }
    s_experiment.setMetadata(s_capture_metadata);
    s_csv = false; s_monitor = Monitor::kOff;
    s_capture_start_pending = true;
    std::printf("capture starts next cycle, runs 8 s; r/l/f/d/T to move, x to stop, SPACE torque off\n");
}

void dumpCapture() {
    if (s_capture.recording() || s_capture_start_pending || s_controller.state() != ControllerState::kUnarmed) {
        std::printf("stop capture with 7 and torque off with SPACE before dump\n"); return;
    }
    if (s_capture.size() == 0) { std::printf("no timing capture\n"); return; }
    s_experiment.dump();
}

void controlTask(void*) {
    if (s_experiment.initialize() != ESP_OK) {
        printStopResult("experiment timer setup failed", s_runtime.disarm()); vTaskDelete(nullptr); return;
    }
    if (!s_experiment.storageAvailable()) std::printf("measurement storage unavailable (PSRAM)\n");
    std::int64_t next_monitor_us = 0, next_csv_us = 0;
    while (true) {
        const auto release = s_experiment.wait();
        const auto releases = release.count;
        const auto task_start = release.started_us;
        const auto due = release.due_us;
        s_model_dt_ms = release.model_dt_ms;
        std::uint32_t input_bytes = 0;
        std::uint8_t input = 0;
        // Bound input work, prioritise a stop anywhere in this small received batch.
        std::uint8_t inputs[32]{};
        while (input_bytes < sizeof(inputs) && usb_serial_jtag_read_bytes(&input, 1, 0) > 0) inputs[input_bytes++] = input;
        bool stop = false;
        for (std::uint32_t i = 0; i < input_bytes; ++i) if (inputs[i] == ' ') stop = true;
        if (stop) { printStopResult("operator request", s_runtime.disarm()); }
        else for (std::uint32_t i = 0; i < input_bytes; ++i) handleInput(inputs[i]);
        if (release.generation != s_experiment.generation()) continue;
        const bool gap_stop = s_model_dt_ms > 50 && !stationary();
        esp_err_t gap_stop_error = ESP_OK;
        if (gap_stop) {
            gap_stop_error = s_runtime.disarm();
            printStopResult("experiment release gap > 50 ms", gap_stop_error);
        }
        if (s_controller.state() == ControllerState::kStepTest) updateStepTest();
        if (!modernIo()) {
            const auto acceleration = s_legacy_rocking ? std::nullopt
                : std::optional{kAccOptions[s_acc_index]};
            s_runtime.setMotionOptions({kSpeedOptions[s_speed_index], 0, acceleration});
        }
        auto sample = s_runtime.step(s_model_dt_ms, s_monitor == Monitor::kEstimator);
        if (gap_stop) { sample.events.fault = tilt::runtime::ControlFault::kTimingGap; sample.stop_error = gap_stop_error; }
        s_readback_us = sample.read_done_us - sample.imu_done_us;
        s_cycle_us = sample.finished_us - task_start;
        if (s_step_prepared) recordStepSample(sample);
        const bool recording = s_capture.recording();
        if (!recording) {
            presentCycle(sample);
            if (s_step_report_pending && stationary()) printStepReport();
            const auto now = esp_timer_get_time();
            if (s_csv && now >= next_csv_us) { printCsvRow(); next_csv_us = now + 10000; }
            if (!s_csv && now >= next_monitor_us) { printMonitor(); next_monitor_us = now + 100000; }
        } else {
            // Statistics updates only, no formatted output during acquisition.
            presentCycle(sample);
        }
        const auto task_end = esp_timer_get_time();
        auto* recorded = s_capture.record({sample, due, task_start, task_end, releases, s_model_dt_ms, input_bytes});
        const auto recorded_end = esp_timer_get_time();
        if (recorded) recorded->task_end_us = recorded_end; // includes buffer copy overhead
        if (recorded_end > due + s_experiment.periodMs() * 1000) ++s_overruns;
        if (s_capture_start_pending) {
            s_capture_start_pending = false;
            if (!s_capture.start(task_end)) std::printf("capture could not start (check PSRAM storage)\n");
        }
        if (recording && !s_capture.recording())
            std::printf("capture done: %u rows, full=%d; x stops motion, SPACE torque off, 9 dumps\n",
                        unsigned(s_capture.size()), s_capture.full());
    }
}

void printStartupResult(const tilt::runtime::StartupResult& startup) {
    if (startup.bus_error != ESP_OK) {
        std::printf("servo bus initialization failed: %s\n", esp_err_to_name(startup.bus_error));
        return;
    }
    for (std::size_t joint = 0; joint < kJointCount; ++joint) {
        std::printf("[SERVO] %s ID %u: %s\n", tilt::JOINT_NAME[joint], tilt::SERVO_ID[joint],
                    esp_err_to_name(startup.joints.error[joint]));
    }
    std::printf("[SERVO] startup torque-off request: %s\n", esp_err_to_name(startup.torque_off_error));
    printServoSettings();
}

}  // namespace

extern "C" void app_main() {
    s_boot_us = esp_timer_get_time();
    tilt::runtime::ControllerConfig control_config;
    control_config.gait = tilt_rock_test::defaultGaitParams();
    control_config.feedback = tilt_rock_test::defaultFeedbackParams();
    control_config.feedback.phase_omega_rad_s = tilt_rock_test::phaseOmega(s_phase_period_ms);
    control_config.walk = tilt_rock_test::defaultWalkParams();
    control_config.emergency_tilt_rad = kEmergencyTiltRad;
    control_config.gait_stop_tilt_rad = kGaitStopTiltRad;
    control_config.stand_transition_ms = kStandTransitionMs;
    s_controller.configure(control_config);
    usb_serial_jtag_driver_config_t console_config = USB_SERIAL_JTAG_DRIVER_CONFIG_DEFAULT();
    const esp_err_t console_result = usb_serial_jtag_driver_install(&console_config);
    if (console_result != ESP_OK && console_result != ESP_ERR_INVALID_STATE) {
        std::printf("USB console initialization failed: %s\n", esp_err_to_name(console_result));
        return;
    }

    const auto startup = s_runtime.initialize();
    printStartupResult(startup);
    if (startup.error != ESP_OK) {
        std::printf("lower-body startup rejected: %s\n", esp_err_to_name(startup.error));
        return;
    }
    dumpServoConfiguration();
    if (startup.imu_available) {
        std::printf("[IMU] ready; E-STOP at %.0f deg, gait stop at %.0f deg\n",
                    kEmergencyTiltRad * kRadToDeg, kGaitStopTiltRad * kRadToDeg);
    } else {
        std::printf("[IMU] unavailable; stepping is disabled\n");
    }
    printHelp();

    if (xTaskCreate(controlTask, "tilt_rock", 8192, nullptr, 5, nullptr) != pdPASS)
        printStopResult("task creation failure", s_runtime.disarm());
}
