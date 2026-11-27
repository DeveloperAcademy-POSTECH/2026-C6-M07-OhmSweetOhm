#include <cassert>
#include "locomotion/FakeHardware.h"
#include "locomotion/LocomotionRuntime.h"
#include "config/ImuMountingConfig.h"
using namespace tilt::locomotion;

void setup(LowerBodyRuntime& runtime, LocomotionRuntime& loco) {
    runtime.controller().configure(LocomotionRuntime::defaultControllerConfig());
    assert(runtime.initialize().error == ESP_OK);
    assert(loco.armWithServoProfile().armed.error == ESP_OK);
    assert(loco.beginStanding());
    for (int i = 0; i < 200; ++i) loco.cycle(10);
    assert(runtime.controller().state() == ControllerState::kStanding);
}

int main() {
    reset();
    LowerBodyRuntime runtime;
    const auto original = runtime.controller().config().gait.reverse_pitch;
    LocomotionRuntime loco(runtime);
    assert(runtime.controller().config().gait.reverse_pitch == original && fake.events.empty());
    assert(loco.startWalk() == StartResult::kNotStanding);
    setup(runtime, loco);
    assert(loco.startWalk() == StartResult::kMappingUnchecked);
    assert(loco.confirmMapping() == ImuEditResult::kOk);
    assert(loco.startWalk() == StartResult::kStarted);
    assert(loco.stationaryForImuEdit() == ImuEditResult::kNotStationary);
    assert(!loco.beginStanding());
    fake.events.clear();
    auto report = loco.cycle(10);
    assert(report.walking && report.wrote && !report.stop.stopped && report.valid_mask == 255);
    assert(fake.events.front() == 401 && fake.events[1] == 100 + ACTIVE_JOINT[0] && fake.events.back() == 200);
    assert(std::count(fake.events.begin(), fake.events.end(), 401) == 1);

    // Gap stops before any IMU or encoder I/O; invalid IMU stops before encoders.
    fake.events.clear(); report = loco.cycle(51);
    assert(report.stop.stopped && report.walk.fault == WalkFault::kGap && report.skip_monitor);
    assert(fake.events.size() == 1 && fake.events[0] == 40);
    setup(runtime, loco); assert(loco.startWalk() == StartResult::kStarted);
    fake.imu_read_ok = false; fake.events.clear(); report = loco.cycle(10);
    assert(report.stop.stopped && report.walk.fault == WalkFault::kImuInvalid);
    assert(fake.events.size() == 2 && fake.events[0] == 401 && fake.events[1] == 40);
    assert(loco.imuStats().consec_fail == 1);
    fake.imu_read_ok = true;
    setup(runtime, loco); assert(loco.startWalk() == StartResult::kStarted);
    fake.raw = {0, 8192, 0, 0, 0, 0};
    runtime.imuProcessor().reset();
    fake.events.clear(); report = loco.cycle(10);
    assert(report.stop.stopped && report.walk.fault == WalkFault::kTilt);
    assert(fake.events.size() == 2 && fake.events[0] == 401 && fake.events[1] == 40);
    fake.raw = {0, 0, 8192, 0, 0, 0};
    setup(runtime, loco); assert(loco.startWalk() == StartResult::kStarted);
    fake.write = ESP_FAIL; report = loco.cycle(10);
    assert(report.stop.stopped && !report.wrote && report.write_error == ESP_FAIL);
    assert(report.run.write_errors == 1 && loco.mode() == WalkMode::kIdle);
    fake.write = ESP_OK;

    setup(runtime, loco); assert(loco.startWalk() == StartResult::kStarted);
    assert(loco.requestStop() == StopRequest::kRequested);
    for (int i = 0; i < 500 && loco.mode() != WalkMode::kIdle; ++i) {
        // Drive hardware IMU using the same synthetic rocking as the pure test.
        const auto phase = loco.supervisor().stepper().phase();
        const float sign = loco.supervisor().stepper().stance() == tilt::locomotion::Leg::kLeft ? -1 : 1;
        runtime.imuProcessor().reset();
        fake.raw = {0, static_cast<std::int16_t>(sign * 400), 8192,
                    static_cast<std::int16_t>(phase == Phase::kSwing ? -sign * 1310 : sign * 1310), 0, 0};
        clock_us += 10000; report = loco.cycle(10);
    }
    assert(report.finished && !report.walk.returning && report.wrote);
    assert(runtime.controller().state() == ControllerState::kStanding && loco.mode() == WalkMode::kIdle);
    loco.eStop("test reset");
    fake.raw = {0, 0, 8192, 0, 0, 0};

    // Mapping edits and level calibration invalidate the boot confirmation.
    setup(runtime, loco);
    assert(loco.flipAxis(0) == ImuEditResult::kOk && !loco.mappingCheckedThisBoot());
    assert(loco.flipAxis(0) == ImuEditResult::kOk);
    loco.cycle(10);
    assert(loco.confirmMapping() == ImuEditResult::kOk);
    assert(loco.startLevelCalibration() == ImuEditResult::kOk);
    assert(loco.calibrating() && !loco.mappingCheckedThisBoot());
    assert(loco.startWalk() == StartResult::kCalibrating);
    assert(!loco.beginStanding() && loco.armWithServoProfile().armed.error != ESP_OK);
    assert(loco.swapXY() == ImuEditResult::kCalibrating);
    for (int i = 0; i < 100; ++i) report = loco.cycle(10);
    assert(report.calibration.completed && !loco.calibrating());
    assert(loco.confirmMapping() == ImuEditResult::kOk);
    for (int j = 0; j < NUM_JOINTS; ++j) assert(LocomotionRuntime::standPoseConsistent(j));
    const auto mount = tilt::config::defaultImuMounting();
    assert(!mount.swap_xy && mount.sign[0] == -1 && mount.sign[1] == -1 && mount.sign[2] == 1);
    assert(mount.verified && mount.gyro_bias_counts[0] == 312.9f);

    reset(); LowerBodyRuntime failed; LocomotionRuntime bad(failed);
    assert(failed.initialize().error == ESP_OK);
    fake.registers[2][55] = 0;
    const auto arm = bad.armWithServoProfile();
    assert(arm.armed.error == ESP_OK && arm.acceleration.error != ESP_OK && arm.acceleration.failed_joint == 2);
    assert(arm.stop.stopped && failed.hardwareState() == HardwareState::kDisarmed);
    assert(fake.events.back() == 40);
    reset(); LowerBodyRuntime no_imu; LocomotionRuntime no_check(no_imu, {}, false);
    fake.imu_available = false; setup(no_imu, no_check);
    assert(no_check.startWalk() == StartResult::kImuUnavailable);
    assert(no_check.startLevelCalibration() == ImuEditResult::kUnavailable);
    assert(failures == 0);
}
