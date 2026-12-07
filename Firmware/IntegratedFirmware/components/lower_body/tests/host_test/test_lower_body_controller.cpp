#include <array>
#include <cmath>
#include <cstdio>
#include "runtime/LowerBodyController.h"
#include "diagnostics/ControlMeasurement.h"
#include "kinematics/tilt_kinematics.h"
#include "pose/JointMap.h"
#include "../tilt_rock/main/TestConfig.h"

namespace {
using namespace tilt;
using namespace tilt::runtime;
namespace gait = tilt::dcm_gait;
int failures = 0;
#define CHECK(condition) do { if (!(condition)) { \
    std::printf("FAIL line %d: %s\n", __LINE__, #condition); ++failures; \
} } while (false)
ControllerConfig config() {
    ControllerConfig c;
    c.gait = tilt_rock_test::defaultGaitParams();
    c.feedback = tilt_rock_test::defaultFeedbackParams();
    c.walk = tilt_rock_test::defaultWalkParams();
    return c;
}
void reachStand(LowerBodyController& controller, std::uint32_t dt_ms) {
    controller.onArmed({});
    CHECK(controller.beginStand());
    estimation::ImuSample imu{}; imu.valid = true;
    for (unsigned t = 0; t < 2000; t += dt_ms) {
        controller.observe(controller.output(), 255, dt_ms);
        controller.step(imu, dt_ms);
    }
    CHECK(controller.state() == ControllerState::kStanding);
    const auto target = gait::standPose(true);
    for (int j = 0; j < NUM_JOINTS; ++j) CHECK(std::fabs(controller.output()[j] - target[j]) < 1e-6f);
}
void testReferenceTrajectory() {
    const auto c = config();
    LowerBodyController controller(c);
    reachStand(controller, 10);
    CHECK(controller.startStepping(gait::Mode::kOpenLoop, 0, gait::Side::kRight, true, true));
    // Existing standalone pipeline, with feedback disabled, is the regression oracle.
    auto p = c.gait; p.mode = gait::Mode::kOpenLoop; p.auto_first_swing = false;
    gait::DcmStepping reference(p);
    gait::WalkStride walk(c.walk, true);
    reference.start(); walk.reset();
    estimation::ImuSample imu{}; imu.valid = true;
    for (unsigned t = 0; t < 4000; t += 10) {
        controller.observe(controller.output(), 255, 10);
        const auto events = controller.step(imu, 10);
        const auto& g = reference.update({}, 10);
        auto q = g.position_rad;
        walk.update(g, p, 10);
        CHECK(walk.applyFootSpace(q, gait::standPose(true)));
        CHECK(events.fault == ControlFault::kNone);
        CHECK(controller.gait().command().phase == g.phase);
        CHECK(controller.gait().command().steps == g.steps);
        for (int j = 0; j < NUM_JOINTS; ++j) CHECK(std::fabs(controller.output()[j] - q[j]) < 1e-6f);
    }
    controller.nudgeStride(4);
    CHECK(controller.requestStop());
    controller.emergencyStop();
    CHECK(controller.state() == ControllerState::kUnarmed);
    CHECK(!controller.stopPending() && controller.strideTarget() == 4);
    controller.stopSteppingNow();
    CHECK(controller.state() == ControllerState::kUnarmed);
}
void testElapsedFailurePolicy() {
    for (unsigned dt : {5u, 10u, 20u}) {
        LowerBodyController controller(config());
        reachStand(controller, dt);
        unsigned elapsed = 0;
        while (elapsed < 50) {
            controller.observe({}, 0, dt); elapsed += dt;
            CHECK(controller.readbackEnabled() == (elapsed < 50));
        }
        const auto events = controller.step({}, dt);
        CHECK(events.readback_disabled);
        CHECK(controller.readFailures() == (50 + dt - 1) / dt);
    }
}
void testVerticalSingleLift() {
    const auto c = config();
    LowerBodyController controller(c);
    reachStand(controller, 10);
    controller.nudgeStride(8.0f);
    const auto stand = gait::standPose(c.gait.reverse_pitch);
    estimation::ImuSample imu{};
    imu.valid = true;
    for (const auto side : {gait::Side::kLeft, gait::Side::kRight}) {
        const bool left = side == gait::Side::kLeft;
        const auto leg = left ? Leg::LEFT : Leg::RIGHT;
        const int swing = left ? 0 : NUM_LEG_JOINTS;
        const int stance = left ? NUM_LEG_JOINTS : 0;
        const auto start = fk_foot(leg, stand.data() + swing);
        auto peak = stand;
        gait::addLift(peak, side, c.gait.lift_deg * DEG2RAD, c.gait.lift_mode,
                      c.gait.reverse_pitch);
        const float height = fk_foot(leg, peak.data() + swing).z - start.z;
        CHECK(height > 0.0f);
        CHECK(controller.startStepping(gait::Mode::kOpenLoop, 1, side, true, true));
        bool reached_top = false;
        for (unsigned t = 0; t < c.gait.open_period_ms; t += 10) {
            const auto events = controller.step(imu, 10);
            const auto& q = controller.output();
            const auto foot = fk_foot(leg, q.data() + swing);
            const float progress = controller.gait().command().lift_scale;
            reached_top |= progress == 1.0f;
            CHECK(events.fault == ControlFault::kNone);
            CHECK(std::fabs(foot.x - start.x) < 0.01f);
            CHECK(std::fabs(foot.y - start.y) < 0.01f);
            CHECK(std::fabs(foot.z - (start.z + height * progress)) < 0.01f);
            CHECK(std::fabs(sole_pitch_rad(q.data() + swing) -
                            sole_pitch_rad(stand.data() + swing)) < 1e-5f);
            for (int axis = 0; axis < NUM_LEG_JOINTS; ++axis)
                CHECK(q[stance + axis] == stand[stance + axis]);
        }
        CHECK(reached_top);
        CHECK(controller.state() == ControllerState::kStanding);
        CHECK(controller.output() == stand);
    }
}
void testLegacyRockingPreset() {
    auto c = config();
    c.gait = tilt_rock_test::legacyRockingGaitParams();
    c.walk = tilt_rock_test::legacyRockingWalkParams();
    tilt_rock_test::normalizeTiming(c.gait, true);
    CHECK(c.gait.open_hold_ms == 150 && c.gait.open_period_ms == 300);
    CHECK(c.gait.landing_settle_ms == 0);
    CHECK(c.walk.path == gait::WalkPath::kJointDelta && c.walk.stride_target_mm == -2.0f);
    LowerBodyController controller(c);
    reachStand(controller, 10);
    CHECK(controller.startStepping(gait::Mode::kOpenLoop, 0, gait::Side::kRight, true, true));
    estimation::ImuSample imu{};
    imu.valid = true;
    for (unsigned t = 10; t <= 600; t += 10) {
        CHECK(controller.step(imu, 10).fault == ControlFault::kNone);
        const auto& command = controller.gait().command();
        if (t == 120) {
            CHECK(std::fabs(command.position_rad[R_KNEE_PITCH] / DEG2RAD + 55.0f) < 1e-4f);
            CHECK(std::fabs(command.position_rad[R_ANKLE_PITCH] / DEG2RAD - 20.0f) < 1e-4f);
        } else if (t == 150 || t == 450) {
            CHECK(command.phase == gait::Phase::kDouble && command.phase_ms == 0);
        } else if (t == 300 || t == 600) {
            CHECK(command.phase == gait::Phase::kSwing && command.phase_ms == 0);
            CHECK(command.swing == (t == 300 ? gait::Side::kLeft : gait::Side::kRight));
        }
        for (int joint = 0; joint < NUM_JOINTS; ++joint) {
            std::uint16_t tick = 0;
            CHECK(pose::radToTick(joint, controller.output()[joint], tick));
        }
    }
    controller.stopSteppingNow();
    CHECK(controller.startStepping(gait::Mode::kOpenLoop, 1, gait::Side::kLeft, true, true));
    for (unsigned t = 10; t < 270; t += 10) {
        controller.step(imu, 10);
        CHECK(controller.state() == ControllerState::kStepping);
    }
    controller.step(imu, 10);
    CHECK(controller.state() == ControllerState::kStanding);
}
void testTiltAndFiniteLift() {
    LowerBodyController controller(config());
    reachStand(controller, 10);
    CHECK(!controller.startStepping(gait::Mode::kDcm, 0, gait::Side::kRight, true, false));
    CHECK(controller.startStepping(gait::Mode::kOpenLoop, 1, gait::Side::kRight, true, true));
    estimation::ImuSample imu{}; imu.valid = true;
    unsigned elapsed = 0;
    while (controller.state() == ControllerState::kStepping && elapsed < 1000) {
        controller.observe(controller.output(), 255, 10); controller.step(imu, 10); elapsed += 10;
    }
    CHECK(elapsed == 450);
    CHECK(controller.state() == ControllerState::kStanding);
    CHECK(controller.startStepping(gait::Mode::kOpenLoop, 0, gait::Side::kRight, true, true));
    imu.pitch_rad = 21 * DEG2RAD;
    auto events = controller.step(imu, 10);
    CHECK(events.tilt_stop && controller.state() == ControllerState::kStanding);
    imu.pitch_rad = 61 * DEG2RAD;
    events = controller.step(imu, 10);
    CHECK(events.fault == ControlFault::kTilt && !controller.active());
}
void testCaptureBoundaries() {
    diagnostics::ControlCapture capture;
    CHECK(!capture.start(0));
    std::array<diagnostics::TimingFrame, 2> frames;
    capture.attach(frames.data(), frames.size());
    CHECK(capture.start(0, 100));
    diagnostics::TimingFrame frame;
    frame.task_end_us = 50;
    CHECK(capture.record(frame) != nullptr);
    frame.task_end_us = 100;
    CHECK(capture.record(frame) != nullptr);
    CHECK(!capture.recording() && capture.size() == 2 && !capture.full());
    CHECK(capture.start(0, 1000));
    capture.record(frame); capture.record(frame); capture.record(frame);
    CHECK(capture.full() && !capture.recording() && capture.size() == 2);
}
}
int main() {
    testReferenceTrajectory(); testElapsedFailurePolicy(); testVerticalSingleLift();
    testLegacyRockingPreset(); testTiltAndFiniteLift(); testCaptureBoundaries();
    std::printf("Controller and capture tests: %d failure(s)\n", failures);
    return failures == 0 ? 0 : 1;
}
