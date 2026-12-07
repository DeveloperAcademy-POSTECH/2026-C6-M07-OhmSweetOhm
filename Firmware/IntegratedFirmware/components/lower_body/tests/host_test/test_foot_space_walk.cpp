#include <cmath>
#include <cstdio>
#include <cstring>

#include "../tilt_rock/main/TestConfig.h"
#include "kinematics/tilt_kinematics.h"

namespace {
namespace gait = tilt::dcm_gait;
namespace config = tilt_rock_test;
using namespace tilt;
int failures = 0;
#define CHECK(e) do { if (!(e)) { if (failures < 20) std::printf("FAIL line %d: %s\n", __LINE__, #e); ++failures; } } while (false)
bool close(float a, float b, float tolerance = 0.01f) { return std::fabs(a - b) < tolerance; }

struct Run {
    gait::Params p = config::defaultGaitParams();
    gait::DcmStepping controller;
    gait::WalkStride walk;
    gait::DcmState state;
    gait::JointArray output = gait::standPose(true);
    gait::JointArray posture = gait::standPose(true);
    Run(float stride, gait::LiftMode mode = gait::LiftMode::kVertical)
        : controller(p), walk(config::defaultWalkParams(), true) {
        p.mode = gait::Mode::kOpenLoop;
        p.lift_mode = mode;
        controller.setParams(p);
        walk.params().stride_target_mm = stride;
    }
    void start() { controller.setParams(p); controller.start(); }
    const gait::Command& step(bool posture_feedback = false) {
        const auto& g = controller.update(state, 10);
        walk.update(g, p, 10);
        output = g.position_rad;
        posture = gait::standPose(true);
        if (posture_feedback) {
            for (int leg = 0; leg < 2; ++leg) {
                // Mimic trim plus damping without the pitch lift fold.
                const int base = leg * NUM_LEG_JOINTS;
                posture[base] += 2.0f * DEG2RAD;
                posture[base + 1] += 1.0f * DEG2RAD;
                output[base] += 2.0f * DEG2RAD;
                output[base + 1] += 1.0f * DEG2RAD;
                // Additional feedback lift must also lose its fore-aft drift.
                gait::addLift(output, leg == 0 ? gait::Side::kLeft : gait::Side::kRight,
                              g.lift_scale_by_leg[leg] * DEG2RAD, p.lift_mode, true);
            }
        }
        const auto folded = output;
        CHECK(walk.applyFootSpace(output, posture));
        for (int leg = 0; leg < 2; ++leg) {
            const auto which = leg == 0 ? Leg::LEFT : Leg::RIGHT;
            const int base = leg * NUM_LEG_JOINTS;
            const auto before = fk_foot(which, folded.data() + base);
            const auto ref = fk_foot(which, posture.data() + base);
            const auto after = fk_foot(which, output.data() + base);
            CHECK(close(after.x, ref.x + walk.foot_x_mm(leg)));
            CHECK(close(after.y, before.y));
            CHECK(close(after.z, before.z));
            CHECK(close(sole_pitch_rad(output.data() + base), sole_pitch_rad(folded.data() + base), 1e-4f));
            CHECK(output[base + 2] < 0.0f);
        }
        CHECK(config::poseFits(output, 0.0f, 0.0f));
        return g;
    }
};

void testTrackingAndContact() {
    for (float stride : {-8.0f, 0.0f, 8.0f}) {
        for (auto mode : {gait::LiftMode::kFlash, gait::LiftMode::kVertical}) {
            Run run(stride, mode);
            run.start();
            float previous_x[2] = {};
            float landing_x[2] = {};
            bool saw_lift = false, saw_advance = false, saw_lower = false, saw_settle = false;
            bool prev_double = false;
            // Quintic smoothstep has a peak slope of 1.875. Scale the
            // per-tick travel bound to the configured advance duration.
            const float advance_ms = static_cast<float>(run.p.open_hold_ms - run.p.lift_rise_ms);
            const float max_tick_travel_mm = 1.875f * std::fabs(stride) * 10.0f / advance_ms;
            for (int k = 0; k < 650; ++k) {
                const auto& g = run.step(true);
                const bool lift = g.phase == gait::Phase::kSwing && g.phase_ms <= run.p.lift_rise_ms;
                const bool contact = g.phase == gait::Phase::kDouble;
                saw_lift |= lift;
                saw_advance |= std::strcmp(run.walk.footStage(), "advance") == 0;
                saw_lower |= std::strcmp(run.walk.footStage(), "lower") == 0;
                saw_settle |= std::strcmp(run.walk.footStage(), "settle") == 0;
                for (int leg = 0; leg < 2; ++leg) {
                    const float x = run.walk.foot_x_mm(leg);
                    CHECK(std::fabs(x - previous_x[leg]) <= max_tick_travel_mm + 0.01f);
                    if (lift) CHECK(close(x, previous_x[leg], 1e-5f));
                    if (contact) {
                        if (!prev_double) landing_x[leg] = x;
                        CHECK(close(x, landing_x[leg], 1e-5f));
                    }
                    previous_x[leg] = x;
                }
                if (k > 300 && contact) {
                    const int swing = g.swing == gait::Side::kLeft ? 0 : 1;
                    CHECK(close(run.walk.foot_x_mm(swing), 0.5f * stride));
                    CHECK(close(run.walk.foot_x_mm(1 - swing), -0.5f * stride));
                }
                prev_double = contact;
            }
            CHECK(saw_lift && saw_advance && saw_lower && saw_settle);
        }
    }
}

void testLiveReversalAndStop() {
    Run run(8.0f);
    run.start();
    for (int k = 0; k < 420; ++k) run.step();
    // Reverse the target during a lift. The current step keeps its endpoint.
    while (!(run.controller.command().phase == gait::Phase::kSwing &&
             run.controller.command().phase_ms == 100)) run.step();
    const int swing = run.controller.command().swing == gait::Side::kLeft ? 0 : 1;
    run.walk.params().stride_target_mm = -8.0f;
    while (run.controller.command().phase == gait::Phase::kSwing) run.step();
    CHECK(close(run.walk.foot_x_mm(swing), 4.0f));
    for (int k = 0; k < 500; ++k) run.step();
    while (run.controller.command().phase != gait::Phase::kDouble) run.step();
    const int reverse_swing = run.controller.command().swing == gait::Side::kLeft ? 0 : 1;
    CHECK(close(run.walk.foot_x_mm(reverse_swing), -4.0f));
    run.walk.params().stride_target_mm = 0.0f;
    bool centred_and_landed = false;
    for (int k = 0; k < 500; ++k) {
        const auto& g = run.step();
        if (std::fabs(run.walk.stride_mm()) < 1e-4f &&
            std::fabs(run.walk.foot_x_mm(0)) < 1e-4f &&
            std::fabs(run.walk.foot_x_mm(1)) < 1e-4f &&
            g.phase == gait::Phase::kDouble &&
            g.phase_ms >= run.p.lift_fall_ms) {
            const auto before_stop = run.output;
            run.controller.stop();
            run.step();
            for (int j = 0; j < NUM_JOINTS; ++j) CHECK(close(before_stop[j], run.output[j], 1e-4f));
            centred_and_landed = true;
            break;
        }
    }
    CHECK(centred_and_landed);
    run.walk.params().stride_target_mm = 6.0f;
    run.walk.reset();
    CHECK(run.walk.params().stride_target_mm == 6.0f);
    CHECK(run.walk.stride_mm() == 0.0f);
}

void testFiniteAndDwell() {
    for (auto mode : {gait::Mode::kOpenLoop, gait::Mode::kDcm}) {
        for (unsigned count : {1u, 4u}) {
            Run run(8.0f);
            run.p.mode = mode;
            run.p.max_steps = count;
            // Even an aggressively early phase-sync hint must respect landing dwell.
            run.p.open_period_ms = 1;
            run.start();
            std::uint32_t previous_double_ms = 0;
            bool previous_double = false;
            int double_ticks = 0;
            bool stopped = false;
            for (int k = 0; k < 600; ++k) {
                run.controller.setLiftHint(gait::LiftHint::kLift);
                const auto& g = run.step();
                if (previous_double && g.phase != gait::Phase::kDouble) {
                    CHECK(previous_double_ms + 10 >= run.p.lift_fall_ms + run.p.landing_settle_ms);
                    CHECK(double_ticks * 10 >= static_cast<int>(run.p.lift_fall_ms + run.p.landing_settle_ms));
                }
                if (g.phase == gait::Phase::kDouble) {
                    double_ticks = previous_double ? double_ticks + 1 : 1;
                    previous_double_ms = g.phase_ms;
                }
                previous_double = g.phase == gait::Phase::kDouble;
                if (count == 1) {
                    CHECK(run.walk.foot_x_mm(0) == 0.0f && run.walk.foot_x_mm(1) == 0.0f);
                }
                if (!g.running) {
                    CHECK(g.steps == count);
                    CHECK(run.walk.foot_x_mm(0) == 0.0f && run.walk.foot_x_mm(1) == 0.0f);
                    stopped = true;
                    break;
                }
            }
            CHECK(stopped);
        }
    }
}

void testAtomicFailure() {
    Run run(0.0f);
    auto invalid = gait::standPose(true);
    invalid[R_HIP_PITCH] += 180.0f * DEG2RAD;
    const auto original = invalid;
    CHECK(!run.walk.applyFootSpace(invalid, gait::standPose(true)));
    CHECK(invalid == original);
    CHECK(run.walk.failedLeg() == 1);
    CHECK(std::strcmp(run.walk.footError(), "none") != 0);
}
}  // namespace

int main() {
    testTrackingAndContact();
    testLiveReversalAndStop();
    testFiniteAndDwell();
    testAtomicFailure();
    std::printf("test_foot_space_walk: %d failures\n", failures);
    return failures == 0 ? 0 : 1;
}
