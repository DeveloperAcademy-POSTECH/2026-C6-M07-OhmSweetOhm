#include <cassert>
#include <cmath>
#include <cstring>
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

int main() {
    WalkSupervisor walk;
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
