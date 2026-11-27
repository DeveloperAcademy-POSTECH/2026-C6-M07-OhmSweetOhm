#include <cassert>
#include <cmath>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>
#include "gait/DcmStepping.h"
#include "locomotion/WalkSupervisor.h"

using namespace tilt::locomotion;

WalkInput sample(const RockingStepper& gait, std::uint32_t ms) {
    WalkInput in;
    in.now_us = 1000000 + ms * 1000LL;
    in.imu.valid = true;
    const float sign = gait.stance() == Leg::kLeft ? 1.0f : -1.0f;
    // Firmware convention is opposite to the Python gait convention.
    if (gait.phase() == Phase::kPush) {
        in.imu.roll_rad = -2.0f * sign * tilt::DEG2RAD;
        in.imu.gyro_rad_s[0] = -20.0f * sign * tilt::DEG2RAD;
    }
    if (gait.phase() == Phase::kSwing) {
        in.imu.roll_rad = -4.0f * sign * tilt::DEG2RAD;
        in.imu.gyro_rad_s[0] = 20.0f * sign * tilt::DEG2RAD;
    }
    return in;
}

void finiteWalk() {
    WalkSupervisor walk;
    walk.experiment().soft_start.enabled = false;
    auto& gait = walk.stepper();
    gait.params().stride_mm = 5;
    walk.start(1000000, {3, 15.0f, 5000});
    assert(gait.params().stride_mm == 15.0f);

    unsigned swings = 0, plan_stops = 0;
    bool finished = false;
    for (unsigned ms = 0; ms < 5000; ms += 10) {
        const auto steps_before = gait.steps();
        const auto d = walk.cycle(sample(gait, ms));
        assert(d.action != WalkAction::kEStop);
        if (gait.steps() == 3 && steps_before == 2) {
            assert(d.plan_stop && gait.stopRequested() && gait.phase() == Phase::kPush);
            assert(walk.endReason() == WalkEndReason::kPlanSteps);
            assert(walk.requestGracefulStop() == StopRequest::kIgnored);
            assert(walk.requestGracefulStop() == StopRequest::kIgnored);
        }
        if (d.plan_stop) ++plan_stops;
        // At the end of landing, the swing ankle has reached its commanded X.
        if (d.phase_changed && gait.phase() == Phase::kDsp) {
            const auto swing = gait.stance() == Leg::kLeft ? Leg::kRight : Leg::kLeft;
            const float expected_x = standX() + (swings < 3 ? 7.5f : 0.0f);
            assert(std::fabs(gait.leg(swing).x_mm - expected_x) < 1e-3f);
            ++swings;
        }
        if (d.action == WalkAction::kFinished) {
            assert(!d.returning && gait.steps() == 4);
            gait.params().stride_mm = 25.0f; // A console edit within the override is temporary.
            walk.finish();
            finished = true;
            break;
        }
    }
    assert(finished && swings == 4 && plan_stops == 1 && gait.params().stride_mm == 5.0f);
    assert(walk.endReason() == WalkEndReason::kPlanSteps);
}

void timeGuardAndRestore() {
    WalkSupervisor walk;
    walk.experiment().soft_start.enabled = false;
    auto& gait = walk.stepper();
    gait.params().stride_mm = 10.0f;
    walk.start(1000000, {3, 100.0f, 50});
    assert(gait.params().stride_mm == walk.safety().stride_max_mm);
    assert(!walk.cycle(sample(gait, 49)).plan_stop);
    assert(walk.cycle(sample(gait, 50)).plan_stop);
    assert(gait.steps() == 0 && walk.endReason() == WalkEndReason::kPlanTime);
    assert(walk.requestGracefulStop() == StopRequest::kIgnored);
    bool finished = false;
    for (unsigned ms = 60; ms < 5000; ms += 10) {
        const auto d = walk.cycle(sample(gait, ms));
        assert(!d.plan_stop && d.action != WalkAction::kEStop);
        if (d.action == WalkAction::kFinished) {
            assert(!d.returning && gait.steps() == 1 && walk.endReason() == WalkEndReason::kPlanTime);
            walk.finish();
            finished = true;
            break;
        }
    }
    assert(finished && gait.params().stride_mm == 10.0f);

    walk.start(1000000, {3, 20.0f, 50});
    assert(walk.cycle(sample(gait, 50)).plan_stop);
    // Console x retains the legacy abort behavior when stop is already requested.
    assert(walk.requestStop() == StopRequest::kAborted);
    assert(walk.endReason() == WalkEndReason::kAbort && gait.params().stride_mm == 10.0f);

    walk.start(1000000, {3, 20.0f});
    assert(walk.requestGracefulStop() == StopRequest::kRequested);
    assert(walk.requestGracefulStop() == StopRequest::kIgnored);
    assert(walk.mode() == WalkMode::kWalking && walk.endReason() == WalkEndReason::kStopRequest);
    walk.emergencyStop();
    assert(gait.params().stride_mm == 10.0f && walk.endReason() == WalkEndReason::kFault);

    walk.start(1000000, {3, 0.0f});
    assert(gait.params().stride_mm == 0.0f && walk.endReason() == WalkEndReason::kNone);
    auto in = sample(gait, 10);
    in.imu.roll_rad = 26 * tilt::DEG2RAD;
    assert(walk.cycle(in).aborted);
    assert(gait.params().stride_mm == 10.0f && walk.endReason() == WalkEndReason::kAbort);
}

// The pre-experiment walk used this same stepper and limiter directly.
void replayGolden(const char* path, float stride, const WalkPlan& plan) {
    WalkSupervisor walk;
    walk.experiment().soft_start.enabled = false;
    walk.stepper().params().stride_mm = stride;
    walk.start(1000000, plan);
    RockingStepper reference(walk.stepper().params());
    reference.start(0);
    std::ifstream csv(path);
    assert(csv);
    std::string line;
    unsigned rows = 0;
    for (; std::getline(csv, line);) {
        if (line.empty() || line.front() == '#') continue;
        std::replace(line.begin(), line.end(), ',', ' ');
        std::istringstream row(line);
        std::uint32_t ms;
        float roll, rate;
        assert(row >> ms >> roll >> rate);
        auto in = sample(walk.stepper(), ms);
        in.imu.roll_rad = -roll / 57.2957795f;
        in.imu.gyro_rad_s[0] = -rate / 57.2957795f;
        in.imu.pitch_rad = -3 * tilt::DEG2RAD;
        in.imu.gyro_rad_s[1] = 15 * tilt::DEG2RAD;
        reference.update(ms, -in.imu.roll_rad * 57.2957795f, -in.imu.gyro_rad_s[0] * 57.2957795f);
        if (plan.steps && reference.steps() >= plan.steps) reference.requestStop();
        const auto& expected = reference.limit(0.01f);
        const auto d = walk.cycle(in);
        assert(std::memcmp(d.command.data(), expected.data(), sizeof(float) * expected.size()) == 0);
        assert(d.action != WalkAction::kEStop && !d.soft_active);
        ++rows;
        if (d.action == WalkAction::kFinished) break;
    }
    assert(rows > 100);
}

void softStart() {
    WalkSupervisor walk;
    auto& gait = walk.stepper();
    gait.params().stride_mm = 10;
    walk.experiment().soft_start.enabled = true;
    walk.experiment().soft_start.first_push_ext_mm = 2;
    walk.experiment().soft_start.lean_ramp_ms = 200;
    walk.experiment().balance.lean_deg = 2;
    walk.start(1000000, {3, 15}, -2 * tilt::DEG2RAD);
    assert(std::fabs(walk.experiment().balance.pitch_ref_deg + 2) < 1e-5f);
    assert(gait.pushNow() == 2 && gait.params().push_ext_mm == 4);
    unsigned landings = 0;
    bool finished = false;
    for (unsigned ms = 0; ms < 5000; ms += 10) {
        const auto d = walk.cycle(sample(gait, ms));
        assert(d.action != WalkAction::kEStop);
        if (ms == 0) assert(d.balance.lean_deg == 0 && d.soft_active);
        if (ms == 100) assert(d.balance.lean_deg == 1);
        assert(gait.params().stride_mm == (gait.steps() < 2 ? 0 : 15));
        if (d.phase_changed && gait.phase() == Phase::kDsp) {
            const auto swing = gait.stance() == Leg::kLeft ? Leg::kRight : Leg::kLeft;
            assert(std::fabs(gait.leg(swing).x_mm - standX() - (landings == 2 ? 7.5f : 0)) < 1e-3f);
            ++landings;
        }
        if (d.action == WalkAction::kFinished) {
            finished = true;
            walk.finish();
            break;
        }
    }
    assert(finished && landings == 4 && gait.params().stride_mm == 10);
    walk.start(1000000);
    walk.cycle(sample(gait, 0));
    assert(gait.params().stride_mm == 0);
    walk.requestStop();
    assert(walk.requestStop() == StopRequest::kAborted);
    assert(gait.params().stride_mm == 10 && gait.params().push_ext_mm == 4);
    walk.start(1000000, {15, 5});
    walk.cycle(sample(gait, 0));
    walk.emergencyStop();
    assert(gait.params().stride_mm == 10 && gait.params().push_ext_mm == 4);
}

int main(int argc, char** argv) {
    assert(argc == 3);
    replayGolden(argv[1], 0.0f, {});
    replayGolden(argv[2], 15.0f, {});
    replayGolden(argv[2], 0.0f, {15, 5.0f});
    softStart();
    finiteWalk();
    timeGuardAndRestore();
    WalkSupervisor walk;
    walk.experiment().soft_start.enabled = false;
    walk.stepper().params().stride_mm = 15;
    RockingStepper reference(walk.stepper().params());
    walk.start(1000000); reference.start(0);
    bool requested = false, finished = false, phases[7]{};
    for (unsigned ms = 0; ms < 5000; ms += 10) {
        const auto in = sample(walk.stepper(), ms);
        reference.update(ms, -in.imu.roll_rad * 57.2957795f, -in.imu.gyro_rad_s[0] * 57.2957795f);
        const auto expected = reference.limit(0.01f);
        const auto d = walk.cycle(in);
        assert(d.action == WalkAction::kWrite || d.action == WalkAction::kFinished);
        assert(d.command == expected);
        phases[static_cast<int>(walk.stepper().phase())] = true;
        assert(walk.stepper().stance() == reference.stance());
        if (!requested && walk.stepper().steps() >= 4) {
            assert(walk.requestStop() == StopRequest::kRequested);
            reference.requestStop(); requested = true;
        }
        if (d.action == WalkAction::kFinished) {
            assert(!d.returning);
            const auto stand = tilt::dcm_gait::standPose(true);
            for (int j = 0; j < tilt::NUM_JOINTS; ++j) assert(std::fabs(d.command[j] - stand[j]) < 1e-3f);
            walk.finish(); finished = true; break;
        }
    }
    assert(requested && finished && walk.mode() == WalkMode::kIdle);
    for (int i = 1; i <= 6; ++i) assert(phases[i]);

    // The limiter still clamps dt to [5, 30] ms before producing each command.
    for (float dt : {0.001f, 0.100f}) {
        WalkSupervisor bounded;
        bounded.experiment().soft_start.enabled = false;
        RockingStepper ref;
        bounded.start(1000000); ref.start(0);
        for (unsigned ms = 0; ms < 800; ms += 10) {
            auto in = sample(bounded.stepper(), ms); in.dt_s = dt;
            ref.update(ms, -in.imu.roll_rad * 57.2957795f, -in.imu.gyro_rad_s[0] * 57.2957795f);
            assert(bounded.cycle(in).command == ref.limit(std::clamp(dt, 0.005f, 0.03f)));
        }
    }

    walk.start(1000000);
    for (unsigned ms = 0; ms < 650; ms += 10) walk.cycle(sample(walk.stepper(), ms));
    assert(walk.requestStop() == StopRequest::kRequested);
    assert(walk.requestStop() == StopRequest::kAborted);
    assert(walk.mode() == WalkMode::kReturning);
    finished = false;
    for (unsigned ms = 650; ms < 3000; ms += 10) {
        auto d = walk.cycle(sample(walk.stepper(), ms));
        if (d.action == WalkAction::kFinished) { assert(d.returning); walk.finish(); finished = true; break; }
    }
    assert(finished);

    walk.start(1000000);
    auto in = sample(walk.stepper(), 10);
    in.imu.roll_rad = 26 * tilt::DEG2RAD;
    auto d = walk.cycle(in);
    assert(d.aborted && walk.mode() == WalkMode::kReturning && d.action != WalkAction::kEStop);
    in.imu.roll_rad = 61 * tilt::DEG2RAD;
    assert(walk.cycle(in).fault == WalkFault::kTilt);

    walk.start(1000000); in = sample(walk.stepper(), 20);
    in.imu.valid = false; in.imu_consec_fail = 3; in.imu_last_ok_us = 1000000;
    d = walk.cycle(in);
    assert(d.action == WalkAction::kEStop && d.fault == WalkFault::kImuInvalid);
    assert(std::strcmp(d.reason, "IMU invalid while walking; consec_fail=3 last_ok_age_ms=20") == 0);
    walk.start(1000000); in.imu_last_ok_us = 0;
    assert(std::strstr(walk.cycle(in).reason, "last_ok_age_ms=-1"));

    // Gap precedes IMU validation and accepts the exact 50 ms boundary.
    walk.start(1000000); in = sample(walk.stepper(), 20); in.dt_ms = 50;
    assert(walk.cycle(in).action == WalkAction::kWrite);
    in.dt_ms = 51; in.imu.valid = false;
    d = walk.cycle(in);
    assert(d.action == WalkAction::kEStop && d.fault == WalkFault::kGap);

    walk.start(1000000);
    walk.stepper().params().hip_roll_swing_deg = 180;
    walk.stepper().params().t_swing_min_ms = 200;
    walk.stepper().params().vmax_deg_s = 100000;
    bool limited = false;
    for (unsigned ms = 0; ms < 2000; ms += 10) {
        d = walk.cycle(sample(walk.stepper(), ms));
        if (d.action == WalkAction::kEStop) { assert(d.fault == WalkFault::kJointLimit && d.invalid_joint >= 0); limited = true; break; }
    }
    assert(limited);
}
