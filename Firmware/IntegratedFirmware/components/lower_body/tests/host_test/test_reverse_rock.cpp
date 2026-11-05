#include <cmath>
#include <cstdio>

#include "../tilt_rock/main/TestConfig.h"
#include "kinematics/tilt_kinematics.h"

namespace {
using namespace tilt;
namespace gait = tilt::dcm_gait;
namespace config = tilt_rock_test;
int failures = 0;
#define CHECK(e) do { if (!(e)) { std::printf("FAIL line %d: %s\n", __LINE__, #e); ++failures; } } while (false)
bool close(float a, float b, float tolerance = 1e-4f) { return std::fabs(a - b) < tolerance; }

void checkPoseAndLift() {
    const auto stand = gait::standPose(true);
    const auto original = gait::standPose();
    CHECK(close(original[L_HIP_PITCH], -20.0f * DEG2RAD));
    CHECK(close(ZERO_POSE_RAD[L_KNEE_PITCH], 40.0f * DEG2RAD));
    for (int j = 0; j < NUM_JOINTS; ++j) {
        CHECK(close(stand[j], original[j] * (jointIndexInLeg(j) == 0 ? 1.0f : -1.0f)));
    }
    for (auto mode : {gait::LiftMode::kFlash, gait::LiftMode::kVertical}) {
        for (int leg = 0; leg < 2; ++leg) {
            const int base = leg * NUM_LEG_JOINTS;
            const auto side = leg == 0 ? gait::Side::kLeft : gait::Side::kRight;
            const auto which = leg == 0 ? Leg::LEFT : Leg::RIGHT;
            float previous_z = fk_foot(which, stand.data() + base).z;
            for (int step = 1; step <= 100; ++step) {
                auto q = stand;
                gait::addLift(q, side, 4.0f * DEG2RAD * step / 100.0f, mode, true);
                const auto foot = fk_foot(which, q.data() + base);
                CHECK(foot.z > previous_z);
                previous_z = foot.z;
                CHECK(close(sole_pitch_rad(q.data() + base), 0.0f));
                CHECK(config::poseFits(q, 0.0f, 0.0f));
            }
        }
    }
}

void checkFiniteStepping() {
    for (auto mode : {gait::LiftMode::kFlash, gait::LiftMode::kVertical}) {
        auto p = config::defaultGaitParams();
        p.mode = gait::Mode::kOpenLoop;
        p.lift_mode = mode;
        p.max_steps = 2;
        gait::DcmStepping controller(p);
        CHECK(controller.command().position_rad == gait::standPose(true));
        controller.start();
        bool left = false, right = false;
        gait::DcmState state;
        for (int k = 0; k < 200 && controller.running(); ++k) {
            const auto& command = controller.update(state, 10);
            if (command.phase == gait::Phase::kSwing) {
                left |= command.swing == gait::Side::kLeft;
                right |= command.swing == gait::Side::kRight;
            }
            CHECK(config::poseFits(command.position_rad, 0.0f, 0.0f));
            for (int leg = 0; leg < 2; ++leg) {
                const float* q = command.position_rad.data() + leg * NUM_LEG_JOINTS;
                CHECK(q[2] < 0.0f);
                CHECK(close(sole_pitch_rad(q), 0.0f));
            }
        }
        CHECK(left && right);
        CHECK(!controller.running());
        CHECK(controller.command().position_rad == gait::standPose(true));
    }
}

void checkFeedbackFold() {
    auto fb_params = config::defaultFeedbackParams();
    fb_params.ramp_steps = 3;
    gait::GaitFeedback fb(fb_params);
    gait::Command command;
    command.phase = gait::Phase::kSwing;
    command.swing = gait::Side::kRight;
    command.running = true;
    command.lift_scale_by_leg[1] = 1.0f;
    for (auto mode : {gait::LiftMode::kFlash, gait::LiftMode::kVertical}) {
        auto q = gait::standPose(true);
        gait::addLift(q, command.swing, 4.0f * DEG2RAD, mode, true);
        fb.apply(q, command, gait::FeedbackContext::kStepping, 4.0f, 1.0f, mode, true);
        auto expected = gait::standPose(true);
        gait::addLift(expected, command.swing, 1.0f * DEG2RAD, mode, true);
        for (int j = 0; j < NUM_JOINTS; ++j) CHECK(close(q[j], expected[j]));
    }
}

void checkReverseIkAndWalk() {
    const auto stand = gait::standPose(true);
    for (int leg = 0; leg < 2; ++leg) {
        const auto which = leg == 0 ? Leg::LEFT : Leg::RIGHT;
        const float* q = stand.data() + leg * NUM_LEG_JOINTS;
        const auto reference = fk_foot(which, q);
        for (int dx = -5; dx <= 5; ++dx) {
            const Vec3 target{reference.x + dx, reference.y, reference.z};
            const auto ik = ik_foot(which, target, 0.0f, KneeBranch::kNegative);
            CHECK(ik.reachable);
            CHECK(ik.theta[2] < 0.0f);
            const auto actual = fk_foot(which, ik.theta);
            CHECK(close(actual.x, target.x, 0.01f));
            CHECK(close(actual.y, target.y, 0.01f));
            CHECK(close(actual.z, target.z, 0.01f));
            CHECK(close(sole_pitch_rad(ik.theta), 0.0f));
        }
    }
    for (float stride : {-4.0f, 0.0f, 4.0f}) {
        auto wp = config::defaultWalkParams();
        wp.path = gait::WalkPath::kJointDelta;
        wp.stride_target_mm = stride;
        gait::WalkStride walk(wp, true);
        gait::Command command;
        command.running = true;
        command.phase = gait::Phase::kSwing;
        command.swing = gait::Side::kRight;
        const auto params = config::defaultGaitParams();
        for (int k = 0; k < 200; ++k) walk.update(command, params, 10);
        auto q = stand;
        walk.apply(q);
        for (int leg = 0; leg < 2; ++leg) {
            const auto which = leg == 0 ? Leg::LEFT : Leg::RIGHT;
            const int base = leg * NUM_LEG_JOINTS;
            const auto reference = fk_foot(which, stand.data() + base);
            const auto actual = fk_foot(which, q.data() + base);
            CHECK(close(actual.x - reference.x, walk.foot_x_mm(leg), 0.01f));
            CHECK(close(actual.z, reference.z, 0.01f));
            CHECK(q[base + 2] < 0.0f);
            CHECK(close(sole_pitch_rad(q.data() + base), 0.0f));
        }
    }
}

void checkTuningLimits() {
    auto p = config::defaultGaitParams();
    auto fb = config::defaultFeedbackParams();
    CHECK(config::liftSettingsFit(p, fb));
    CHECK(!fb.trim_enabled && !fb.amp_enabled && !fb.damp_enabled && !fb.phase_sync_enabled);
    p.lift_deg = 4.0f;  // Feedback-envelope check also fits the original hip limits.
    fb.trim_enabled = fb.pitch_trim_enabled = fb.amp_enabled = fb.damp_enabled = true;
    CHECK(config::liftSettingsFit(p, fb));
    p.lift_deg = 90.0f;  // Outside the calibrated knee/hip envelope, regardless of old +30 hip cap.
    CHECK(!config::liftSettingsFit(p, fb));
    CHECK(close(config::phaseOmega(600), 10.4719755f));
    CHECK(close(config::phaseOmega(1000), 6.2831853f));
    for (unsigned rise : {0u, 120u, 400u, 1000u}) {
        for (unsigned fall : {0u, 120u, 400u, 1000u}) {
            p.lift_rise_ms = rise; p.lift_fall_ms = fall;
            p.open_hold_ms = 20; p.open_period_ms = 20;
            config::normalizeTiming(p);
            CHECK(p.lift_rise_ms >= 20 && p.lift_rise_ms <= 400);
            CHECK(p.lift_fall_ms >= 20 && p.lift_fall_ms <= 400);
            CHECK(p.open_hold_ms >= p.lift_rise_ms);
            CHECK(p.start_hold_ms == p.open_hold_ms);
            CHECK(p.open_period_ms >= p.open_hold_ms + p.lift_fall_ms);
            CHECK(p.open_period_ms >= 120 && p.open_period_ms <= 1200);
        }
    }
}
}  // namespace

int main() {
    checkPoseAndLift();
    checkFiniteStepping();
    checkFeedbackFold();
    checkReverseIkAndWalk();
    checkTuningLimits();
    std::printf("test_reverse_rock: %d failures\n", failures);
    return failures == 0 ? 0 : 1;
}
