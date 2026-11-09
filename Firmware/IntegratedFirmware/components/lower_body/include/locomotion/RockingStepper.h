#pragma once

// Rocking gait for Yangpaca, ported 1:1 from the MuJoCo-verified reference
// tests/tilt_rock/sim/rocking_gait.py (class RockingGait + leg_ik + BASE).
//
// Lateral clock = whole-body rocking onto the stance foot's outer edge, started
// by a leg-length difference. Phases advance on IMU events (roll, gyro roll
// rate); time is only a timeout. Per step: PUSH -> SWING -> LAND -> DSP.
//
// Pure C++17: no ESP-IDF, UART or IMU dependency, so the host test can replay
// the Python golden trajectory (tests/host_test/data/). Time is integer milliseconds so
// phase decisions match the Python reference exactly.
//
// Conventions (same as the reference):
//   * roll input: degrees, POSITIVE = LEFT SIDE DOWN (body tilted onto the left
//     foot). Firmware ImuSample.roll_rad is positive = left side UP, so pass
//     -roll. Same for the roll rate (pass -gyro_x).
//   * Joint output order/signs = tilt::JointIndex logical angles, reversed-pitch
//     stand pose [0, +20, -40, +20] deg per leg.

#include <array>
#include <cstdint>
#include "pose/JointMap.h"

namespace tilt::locomotion {

using JointArray = tilt::pose::JointArray;

enum class Leg : std::uint8_t { kLeft = 0, kRight = 1 };
enum class Phase : std::uint8_t { kIdle = 0, kSettle, kPush, kSwing, kLand, kDsp, kStopped };
enum class LandMode : std::uint8_t { kRate = 0, kPeak, kLevel };

const char* phaseName(Phase phase);

// Defaults = BASE in rocking_gait.py (BAM STS3215 + 40 ms latency + complementary
// filter sweep, 2026-11-09). Lengths in mm, times in ms, angles in deg.
struct StepperParams {
    float push_ext_mm = 4.0f;       // initial push: extend the swing-side leg
    float push_sink_mm = 0.0f;      // shorten the stance leg during push
    std::uint32_t t_push_ms = 60;
    float roll_trig_deg = 1.0f;     // roll toward stance that starts the swing
    float lift_mm = 10.0f;          // swing retraction
    std::uint32_t t_lift_ms = 80;
    float stride_mm = 0.0f;         // swing advance; stance sweeps back by the same
    std::uint32_t t_swing_min_ms = 0;
    LandMode land_mode = LandMode::kRate;
    float rate_land_dps = -15.0f;   // kRate: land when roll rate toward stance < this
    float land_drop_deg = 0.5f;     // kPeak: land once roll falls this far below its peak
    float roll_land_deg = 2.5f;     // kLevel: land when roll toward stance < this
    std::uint32_t t_land_ms = 60;
    std::uint32_t t_dsp_ms = 0;
    std::uint32_t timeout_ms = 600;
    std::uint32_t settle_ms = 500;  // hold stand before the first push
    float hip_roll_swing_deg = 0.0f;  // + = swing foot outward
    float roll_target_deg = 4.5f;   // > 0 enables step-to-step push regulation
    float k_push = 0.5f;            // mm of push per deg of peak-roll error
    float push_max_mm = 8.0f;
    float vmax_deg_s = 400.0f;      // joint command rate limit (upper-layer limiter)
};

// Leg geometry (tilt_config.h): thigh 68, calf 70.431 mm.
constexpr float kThighMm = tilt::THIGH_LENGTH_MM;
constexpr float kCalfMm = tilt::CALF_LENGTH_MM;

// Ankle-axis target (x forward, z up) relative to the hip-pitch axis, mm ->
// {hip_pitch, knee_pitch, ankle_pitch} rad on the reversed-knee branch, sole
// parallel to the torso. Matches leg_ik() in rocking_gait.py.
std::array<float, 3> legIk(float x_mm, float z_mm);

// Ankle-axis position of the reversed stand pose [+20, -40, +20] deg.
float standX();
float standZ();
JointArray standPose();

struct LegTarget { float x_mm, z_mm, hip_roll_rad; };

class RockingStepper {
public:
    explicit RockingStepper(const StepperParams& params = {});

    // Begin from the stand pose; the first push comes after settle_ms.
    void start(std::uint32_t now_ms, Leg first_stance = Leg::kLeft);
    // Graceful stop: following swings use stride 0; the stepper reaches
    // kStopped (legs back in the stand pose) at the end of that step.
    void requestStop() { stop_requested_ = true; }
    // Immediate abort: no more phase changes; output slews to the stand pose.
    void abort();

    // One 100 Hz update. roll/rate: positive = left side down (see header).
    void update(std::uint32_t now_ms, float roll_deg, float rate_dps, bool rate_valid = true);

    // Gait target (before rate limiting), as in RockingGait.joints().
    JointArray target() const;
    // Rate-limited command (Sim.control in the reference); call once per cycle.
    const JointArray& limit(float dt_s);
    const JointArray& command() const { return cmd_; }
    bool commandAtTarget(float tol_rad = 1e-3f) const;

    StepperParams& params() { return p_; }
    const StepperParams& params() const { return p_; }
    Phase phase() const { return phase_; }
    Leg stance() const { return stance_; }
    std::uint32_t steps() const { return steps_; }
    float pushNow() const { return push_now_; }
    float peak() const { return peak_; }
    float lastPeak() const { return last_peak_; }
    bool phaseChanged() const { return phase_changed_; }
    bool stopRequested() const { return stop_requested_; }
    const LegTarget& leg(Leg l) const { return legs_[static_cast<int>(l)]; }

private:
    void enter(Phase phase, std::uint32_t t);
    void move(std::uint32_t t, const std::array<LegTarget, 2>& to, std::uint32_t duration_ms);
    void interp(std::uint32_t t);
    void push(std::uint32_t t);
    float swingStride() const { return stop_requested_ ? 0.0f : p_.stride_mm; }

    StepperParams p_;
    Phase phase_ = Phase::kIdle;
    Leg stance_ = Leg::kLeft;
    std::uint32_t t0_ = 0, tm_ = 0, T_ = 1, steps_ = 0;
    std::array<LegTarget, 2> legs_{}, from_{}, to_{};
    bool moving_ = false, phase_changed_ = false;
    bool stop_requested_ = false, stop_step_ = false;
    float peak_ = 0.0f, last_peak_ = 0.0f, push_now_ = 0.0f;
    JointArray cmd_{};
};

}  // namespace tilt::locomotion
