#include <algorithm>
#include <cmath>
#include <cstdio>
#include <vector>

#include "runtime/LowerBodyRuntime.h"

namespace {
using namespace tilt;
using namespace tilt::runtime;
using namespace tilt::actuator;
struct Fake {
    esp_err_t initialize = ESP_OK;
    std::array<esp_err_t, NUM_JOINTS> ping{};
    std::array<esp_err_t, NUM_JOINTS> read{};
    esp_err_t write = ESP_OK;
    esp_err_t torque_on = ESP_OK;
    esp_err_t torque_off = ESP_OK;
    JointTicks ticks{};
    JointTicks sent{};
    std::vector<int> events;
    std::array<std::array<std::uint8_t, 256>, NUM_JOINTS> registers{};
    std::array<std::uint8_t, NUM_JOINTS> status{};
    int modern_writes = 0, legacy_writes = 0, register_writes = 0;
    int absent_accesses = 0;
    int fail_p_joint = -1, fail_p_read_joint = -1;
    bool imu_available = true;
    bool imu_read_ok = true;
    ImuRaw raw = {0, 0, 8192, 0, 0, 0};
} fake;
int failures = 0;
std::int64_t clock_us = 1000;
#define CHECK(condition) do { if (!(condition)) { \
    std::printf("FAIL line %d: %s\n", __LINE__, #condition); ++failures; \
} } while (false)
int jointForId(std::uint8_t id) {
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        if (SERVO_ID[joint] != id) continue;
        if (jointPresent(joint)) return joint;
        ++fake.absent_accesses;
        return -1;
    }
    CHECK(false);
    return -1;
}
void reset() {
    fake = {};
    for (int j = 0; j < NUM_JOINTS; ++j) fake.sent[j] = fake.ticks[j] = ZERO_TICK[j];
    for (auto& r : fake.registers) { r[55] = 1; r[21] = 32; r[18] = 4; }
    clock_us = 1000;
}
void testStartup() {
    reset();
    LowerBodyRuntime runtime;
    CHECK(runtime.arm().error == ESP_ERR_INVALID_STATE);
    CHECK(runtime.writePositions({}) == ESP_ERR_INVALID_STATE);
    CHECK(fake.events.empty());
    auto startup = runtime.initialize();
    CHECK(startup.error == ESP_OK && startup.joints.complete());
    CHECK(startup.imu_available && runtime.imuAvailable());
    CHECK(runtime.hardwareState() == HardwareState::kDisarmed);
    CHECK(fake.events.front() == 1);
    CHECK(fake.events[fake.events.size() - 2] == 40); // torque OFF precedes IMU init
    CHECK(fake.events.back() == 400);
    CHECK(std::count(fake.events.begin(), fake.events.end(), 300) == 0);

    reset();
    LowerBodyRuntime missing;
    fake.ping[R_KNEE_PITCH] = ESP_ERR_TIMEOUT;
    startup = missing.initialize();
    CHECK(startup.error == ESP_ERR_TIMEOUT);
    CHECK(startup.joints.firstFailedJoint() == R_KNEE_PITCH);
    CHECK(fake.events.back() == 40); // still request torque OFF on a failed probe
    CHECK(missing.hardwareState() == HardwareState::kFault);
    CHECK(missing.arm().error == ESP_ERR_INVALID_STATE);

    reset();
    LowerBodyRuntime bad_bus;
    fake.initialize = ESP_FAIL;
    startup = bad_bus.initialize();
    CHECK(startup.bus_error == ESP_FAIL && startup.error == ESP_FAIL);
    CHECK(fake.events.size() == 1);

    reset();
    LowerBodyRuntime bad_off;
    fake.torque_off = ESP_ERR_TIMEOUT;
    startup = bad_off.initialize();
    CHECK(startup.error == ESP_ERR_TIMEOUT);
    CHECK(bad_off.arm().error == ESP_ERR_INVALID_STATE);

    reset();
    LowerBodyRuntime no_imu;
    fake.imu_available = false;
    startup = no_imu.initialize();
    CHECK(startup.error == ESP_OK && !startup.imu_available);
    CHECK(no_imu.arm().error == ESP_OK); // stand remains available without IMU
}
void testArmOrderingAndRollback() {
    reset();
    LowerBodyRuntime runtime;
    CHECK(runtime.initialize(false).error == ESP_OK);
    fake.events.clear();
    const auto armed = runtime.arm({0, 0, 0});
    CHECK(armed.error == ESP_OK && armed.measured.complete());
    CHECK(fake.events.size() == NUM_ACTIVE_JOINTS + 2);
    CHECK(fake.events[NUM_ACTIVE_JOINTS] == 200); // measured hold must precede torque ON
    CHECK(fake.events[NUM_ACTIVE_JOINTS + 1] == 300);
    CHECK(fake.sent == fake.ticks);
    CHECK(runtime.hardwareState() == HardwareState::kArmed);
    const auto event_count = fake.events.size();
    CHECK(runtime.arm().error == ESP_ERR_INVALID_STATE);
    CHECK(runtime.initialize().error == ESP_ERR_INVALID_STATE);
    CHECK(fake.events.size() == event_count); // do not disarm a running client
    CHECK(runtime.disarm() == ESP_OK);

    for (int failure_stage = 0; failure_stage < 3; ++failure_stage) {
        reset();
        LowerBodyRuntime failing;
        CHECK(failing.initialize(false).error == ESP_OK);
        fake.events.clear();
        if (failure_stage == 0) fake.read[L_KNEE_PITCH] = ESP_ERR_TIMEOUT;
        if (failure_stage == 1) fake.write = ESP_FAIL;
        if (failure_stage == 2) fake.torque_on = ESP_FAIL;
        auto result = failing.arm();
        CHECK(result.error != ESP_OK);
        CHECK(failing.hardwareState() == (failure_stage == 0 ? HardwareState::kDisarmed : HardwareState::kFault));
        if (failure_stage == 0) {
            CHECK(result.failed_joint == L_KNEE_PITCH);
            CHECK(std::count(fake.events.begin(), fake.events.end(), 200) == 0);
            CHECK(std::count(fake.events.begin(), fake.events.end(), 300) == 0);
        } else {
            CHECK(fake.events.back() == 40);
            CHECK(result.cleanup_error == ESP_OK);
        }
    }
    reset();
    LowerBodyRuntime unknown_torque;
    CHECK(unknown_torque.initialize(false).error == ESP_OK);
    fake.torque_on = ESP_FAIL;
    fake.torque_off = ESP_ERR_TIMEOUT;
    const auto result = unknown_torque.arm();
    CHECK(result.cleanup_error == ESP_ERR_TIMEOUT);
    CHECK(unknown_torque.hardwareState() == HardwareState::kFault);
    CHECK(unknown_torque.arm().error == ESP_ERR_INVALID_STATE);
}
void testStandAndImu() {
    reset();
    LowerBodyRuntime runtime;
    CHECK(runtime.initialize().error == ESP_OK);
    CHECK(runtime.arm().error == ESP_OK);
    JointArray from{}, target{};
    target[L_HIP_PITCH] = target[R_HIP_PITCH] = 20 * DEG2RAD;
    target[L_KNEE_PITCH] = target[R_KNEE_PITCH] = -40 * DEG2RAD;
    target[L_ANKLE_PITCH] = target[R_ANKLE_PITCH] = 20 * DEG2RAD;
    CHECK(runtime.beginStand(from, target, 2000) == ESP_OK);
    for (int time = 10; time <= 2000; time += 10) {
        const auto stand = runtime.advanceStand(10);
        const float s = time / 2000.0f;
        const float blend = s * s * s * (10 + s * (-15 + 6 * s));
        CHECK(std::fabs(stand.blend - blend) < 1e-6f);
        for (int j = 0; j < NUM_JOINTS; ++j)
            CHECK(std::fabs(stand.position_rad[j] - target[j] * blend) < 1e-6f);
        CHECK(stand.complete == (time == 2000));
    }
    CHECK(runtime.beginStand(from, target, 0) == ESP_ERR_INVALID_ARG);
    CHECK(runtime.beginStand(from, target) == ESP_OK);
    CHECK(runtime.advanceStand(5000).complete);
    runtime.updateImu(0.01f);
    CHECK(runtime.imuProcessor().sample().valid);
    fake.imu_read_ok = false;
    runtime.updateImu(0.01f);
    CHECK(!runtime.imuProcessor().sample().valid);
    CHECK(runtime.disarm() == ESP_OK);
    CHECK(runtime.beginStand(from, target) == ESP_ERR_INVALID_STATE);
    CHECK(!runtime.advanceStand(10).complete);
}
void testImuObservation() {
    reset();
    LowerBodyRuntime runtime;
    CHECK(runtime.initialize().error == ESP_OK);
    CHECK(!runtime.imuReadObservation().attempted);
    fake.raw = {100, -200, 8192, 10, -20, 30};
    runtime.updateImu(0.01f);
    const auto first = runtime.imuReadObservation();
    CHECK(first.attempted && first.succeeded && first.read_us > 0);
    CHECK(first.finished_us == first.last_success_us);
    CHECK(runtime.lastImuRaw().ax == 100 && runtime.lastImuRaw().ay == -200);
    CHECK(runtime.lastImuRaw().gx == 10 && runtime.lastImuRaw().gz == 30);
    fake.imu_read_ok = false;
    fake.raw = {}; // unsuccessful reads must not replace the last good chip value
    runtime.updateImu(0.01f);
    const auto failed = runtime.imuReadObservation();
    CHECK(failed.attempted && !failed.succeeded && failed.read_us > 0);
    CHECK(failed.finished_us > first.finished_us && failed.last_success_us == first.last_success_us);
    CHECK(runtime.lastImuRaw().ax == 100 && !runtime.imuProcessor().sample().valid);
    fake.imu_read_ok = true;
    runtime.updateImu(0.01f);
    CHECK(runtime.imuReadObservation().last_success_us > failed.finished_us);
    CHECK(runtime.initialize(false).error == ESP_OK);
    CHECK(!runtime.imuReadObservation().attempted && runtime.lastImuRaw().ax == 0);
    runtime.updateImu(0.01f);
    CHECK(!runtime.imuReadObservation().attempted && !runtime.imuReadObservation().succeeded);
    CHECK(runtime.imuReadObservation().read_us == 0);
}
void testCycleStepAndFault() {
    reset();
    LowerBodyRuntime runtime;
    CHECK(runtime.initialize().error == ESP_OK);
    CHECK(runtime.arm().error == ESP_OK);
    CHECK(runtime.controller().state() == ControllerState::kArmedHold);
    CHECK(runtime.beginStanding());
    for (int i = 0; i < 200; ++i) {
        const auto before = runtime.controller().output();
        const auto cycle = runtime.step(10);
        CHECK(cycle.held_rad == before);
        CHECK(cycle.valid_mask == 255 && cycle.write_attempted && cycle.write_error == ESP_OK);
        CHECK(cycle.started_us <= cycle.imu_done_us && cycle.imu_done_us <= cycle.read_done_us);
        CHECK(cycle.read_done_us <= cycle.compute_done_us && cycle.compute_done_us <= cycle.write_begin_us);
        CHECK(cycle.write_begin_us <= cycle.finished_us);
    }
    CHECK(runtime.controller().state() == ControllerState::kStanding);
    fake.write = ESP_FAIL;
    const auto failed = runtime.step(10);
    CHECK(failed.write_error == ESP_FAIL);
    CHECK(runtime.controller().state() == ControllerState::kUnarmed);
    CHECK(runtime.hardwareState() == HardwareState::kFault);

    reset();
    LowerBodyRuntime tilted;
    CHECK(tilted.initialize().error == ESP_OK && tilted.arm().error == ESP_OK);
    fake.events.clear(); fake.raw = {-8000, 0, 2000, 0, 0, 0};
    const auto cycle = tilted.step(10);
    CHECK(cycle.events.fault == ControlFault::kTilt);
    CHECK(!cycle.read_attempted && !cycle.write_attempted);
    CHECK(tilted.hardwareState() == HardwareState::kDisarmed);
    CHECK(fake.events.size() == 1 && fake.events[0] == 40);
}
void testStandingFromOutsideJointLimits() {
    constexpr int joint = HIP_ROLL_FIXED ? L_KNEE_PITCH : L_HIP_ROLL;
    constexpr float outside = jointLimit(joint).minimum_rad - 10 * DEG2RAD;
    for (const auto io : {IoPath::kModern, IoPath::kLegacy}) {
        reset();
        LowerBodyRuntime runtime;
        CHECK(runtime.setIoPath(io));
        CHECK(runtime.initialize(false).error == ESP_OK);
        CHECK(pose::radToTick(joint, outside, fake.ticks[joint]));
        const auto armed = runtime.arm();
        CHECK(armed.error == ESP_OK);
        auto previous = armed.measured.position_rad[joint];
        CHECK(runtime.beginStanding(true));
        int invalid = -1;
        CHECK(runtime.writePositions(armed.measured.position_rad, {}, &invalid) == ESP_ERR_INVALID_ARG);
        CHECK(invalid == joint); // Direct writes stay strict even while STAND is moving.
        for (unsigned i = 1; i <= 200; ++i) {
            const auto cycle = runtime.step(10);
            CHECK(cycle.events.fault == ControlFault::kNone);
            CHECK(cycle.write_attempted && cycle.write_error == ESP_OK);
            CHECK(cycle.command_rad[joint] >= previous);
            CHECK(cycle.events.stand_reached == (i == 200));
            previous = cycle.command_rad[joint];
        }
        CHECK(runtime.controller().state() == ControllerState::kStanding);

        // Walking publishes through the strict direct-write API. Diagnostic
        // cycles use the strict controller check after leaving MovingToStand.
        invalid = -1;
        CHECK(runtime.writePositions(armed.measured.position_rad, {}, &invalid) == ESP_ERR_INVALID_ARG);
        CHECK(invalid == joint);
        CHECK(runtime.controller().beginDiagnostic());
        runtime.controller().diagnosticTarget(armed.measured.position_rad);
        const auto fault = runtime.step(10);
        CHECK(fault.events.fault == ControlFault::kJointLimit && fault.events.invalid_joint == joint);
    }

    reset();
    LowerBodyRuntime diagnostic;
    CHECK(diagnostic.initialize(false).error == ESP_OK);
    CHECK(pose::radToTick(joint, outside, fake.ticks[joint]));
    CHECK(diagnostic.arm().error == ESP_OK && diagnostic.beginStanding());
    CHECK(diagnostic.step(10).events.fault == ControlFault::kJointLimit);
}

void testIoAndSoftStart() {
    reset(); LowerBodyRuntime modern;
    CHECK(modern.ioPath() == IoPath::kModern);
    CHECK(modern.initialize(false).error == ESP_OK && modern.arm().error == ESP_OK);
    CHECK(fake.modern_writes == 1 && fake.legacy_writes == 0 && fake.register_writes == 0);
    fake.status[2] = 0x24;
    const auto sample = modern.step(10);
    CHECK(sample.valid_mask == 255 && sample.servo_status[2] == 0x24);
    CHECK(sample.sync_read_started_us > 0 && sample.sync_read_finished_us >= sample.sync_read_started_us);
    CHECK(sample.read_completed_us[2] == 0);
    CHECK(modern.setIoPath(IoPath::kLegacy));
    modern.step(10); CHECK(fake.legacy_writes == 1);
    CHECK(modern.beginStanding());
    CHECK(!modern.setIoPath(IoPath::kModern));
    const int writes = fake.register_writes;
    CHECK(modern.setAccelerationLimit(254).error == ESP_ERR_INVALID_STATE && fake.register_writes == writes);

    reset(); LowerBodyRuntime soft;
    CHECK(soft.initialize(false).error == ESP_OK && soft.setSoftStart({true,2}));
    fake.events.clear();
    CHECK(soft.arm().error == ESP_OK);
    CHECK(fake.events[NUM_ACTIVE_JOINTS] == 200 && fake.events.back() == 300);
    CHECK(fake.register_writes == NUM_ACTIVE_JOINTS);
    for (int j = 0; j < NUM_JOINTS; ++j)
        CHECK(fake.registers[j][21] == (jointPresent(j) ? 2 : 32) && fake.registers[j][55] == 1);
    CHECK(soft.beginStanding());
    for (int i = 0; i < 200; ++i) soft.step(10);
    CHECK(soft.controller().state() == ControllerState::kStanding);
    for (const auto& r : fake.registers) CHECK(r[21] == 32 && r[55] == 1);
    CHECK(fake.register_writes == NUM_ACTIVE_JOINTS * 2);
    CHECK(soft.disarm() == ESP_OK && soft.hardwareState() == HardwareState::kDisarmed);
    CHECK(fake.register_writes == NUM_ACTIVE_JOINTS * 2 && fake.absent_accesses == 0);

    reset(); LowerBodyRuntime abort_soft_start;
    CHECK(abort_soft_start.initialize(false).error == ESP_OK);
    CHECK(abort_soft_start.setSoftStart({true, 2}) && abort_soft_start.arm().error == ESP_OK);
    CHECK(abort_soft_start.disarm() == ESP_OK);
    CHECK(fake.register_writes == NUM_ACTIVE_JOINTS * 2 && fake.absent_accesses == 0);
    for (const auto& r : fake.registers) CHECK(r[21] == 32);

    reset(); LowerBodyRuntime lock_error;
    CHECK(lock_error.initialize(false).error == ESP_OK && lock_error.setSoftStart({true,2}));
    fake.registers[7][55] = 0; fake.events.clear();
    CHECK(lock_error.arm().error != ESP_OK && fake.register_writes == 0);
    CHECK(std::count(fake.events.begin(), fake.events.end(), 300) == 0);

    reset(); LowerBodyRuntime p_read_error;
    CHECK(p_read_error.initialize(false).error == ESP_OK && p_read_error.setSoftStart({true,2}));
    fake.fail_p_read_joint = 5; fake.events.clear();
    CHECK(p_read_error.arm().error == ESP_ERR_TIMEOUT && fake.register_writes == 0);
    CHECK(std::count(fake.events.begin(), fake.events.end(), 300) == 0 && fake.events.back() == 40);

    reset(); LowerBodyRuntime p_error;
    CHECK(p_error.initialize(false).error == ESP_OK && p_error.setSoftStart({true,2}));
    fake.fail_p_joint = 3; fake.events.clear();
    CHECK(p_error.arm().error != ESP_OK);
    CHECK(std::count(fake.events.begin(), fake.events.end(), 300) == 0);
    CHECK(p_error.hardwareState() == HardwareState::kFault);
    for (int j = 0; j < 3; ++j) CHECK(fake.registers[j][21] == 32);
}
} // namespace

std::int64_t esp_timer_get_time() { return ++clock_us; }
void vTaskDelay(TickType_t ticks) { clock_us += ticks * 10000; }
void esp_rom_delay_us(std::uint32_t us) { clock_us += us; }
namespace tilt {
bool imu_init(i2c_master_bus_t*) { fake.events.push_back(400); return fake.imu_available; }
bool imu_read_raw(ImuRaw& raw) { raw = fake.raw; return fake.imu_read_ok; }
}
namespace tilt::sts3215 {
Sts3215Bus::Sts3215Bus(const BusConfig& config) : config_(config) {}
Sts3215Bus::~Sts3215Bus() = default;
esp_err_t Sts3215Bus::initialize() { fake.events.push_back(1); return fake.initialize; }
esp_err_t Sts3215Bus::ping(std::uint8_t id, std::uint8_t* status) {
    const int joint = jointForId(id);
    if (joint < 0) return ESP_ERR_TIMEOUT;
    fake.events.push_back(10 + joint);
    if (status) *status = fake.ping[joint] == ESP_OK ? 0 : 0x20;
    return fake.ping[joint];
}
esp_err_t Sts3215Bus::readPosition(std::uint8_t id, std::uint16_t& tick, std::uint8_t* status, std::uint32_t) {
    const int joint = jointForId(id);
    if (joint < 0) return ESP_ERR_TIMEOUT;
    if (status) *status = fake.status[joint];
    fake.events.push_back(100 + joint);
    tick = fake.ticks[joint];
    return fake.read[joint];
}
esp_err_t Sts3215Bus::readRegister(std::uint8_t id, std::uint8_t addr, std::uint8_t* out, std::size_t n, std::uint8_t* status, std::uint32_t) {
    const int j = jointForId(id);
    if (j < 0) return ESP_ERR_TIMEOUT;
    if (addr == 21 && j == fake.fail_p_read_joint) return ESP_ERR_TIMEOUT;
    if (status) *status = fake.status[j];
    for (std::size_t i = 0; i < n; ++i) out[i] = fake.registers[j][addr + i];
    return ESP_OK;
}
esp_err_t Sts3215Bus::syncRead(const std::uint8_t* ids, std::size_t count, std::uint8_t, std::uint8_t length,
    std::uint8_t* out, esp_err_t* errors, std::uint8_t* status, std::uint32_t) {
    for (std::size_t j = 0; j < count; ++j) {
        std::uint16_t tick = 0;
        errors[j] = readPosition(ids[j], tick, &status[j]);
        out[j * length] = tick & 255; out[j * length + 1] = tick >> 8;
    }
    return ESP_OK;
}
esp_err_t Sts3215Bus::syncWriteGoalPositions(const std::uint8_t* ids, const std::uint16_t* ticks, std::size_t n) {
    ++fake.modern_writes;
    const auto result = syncWritePositions(ids, ticks, n);
    --fake.legacy_writes;
    return result;
}
esp_err_t Sts3215Bus::syncWriteTorque(const std::uint8_t* ids, std::size_t n, bool enabled) {
    return setTorqueAll(ids, n, enabled);
}
esp_err_t Sts3215Bus::writeRegister(std::uint8_t id, std::uint8_t addr, const std::uint8_t* data, std::size_t n,
    std::uint8_t* status, WriteAck ack, std::uint32_t) {
    CHECK(ack == WriteAck::kRequire);
    if (status) *status = 0;
    CHECK(n == 1 && addr != 55);
    const int j = jointForId(id);
    if (j < 0) return ESP_ERR_TIMEOUT;
    ++fake.register_writes;
    fake.events.push_back(500 + j);
    if (addr == 21 && j == fake.fail_p_joint) return ESP_FAIL;
    fake.registers[j][addr] = *data;
    return ESP_OK;
}
esp_err_t Sts3215Bus::syncWritePositions(const std::uint8_t* ids, const std::uint16_t* ticks,
    std::size_t count, std::uint16_t, std::uint16_t, std::optional<std::uint8_t>) {
    CHECK(count == NUM_ACTIVE_JOINTS);
    ++fake.legacy_writes;
    fake.events.push_back(200);
    for (std::size_t slot = 0; slot < count; ++slot) {
        const int joint = jointForId(ids[slot]);
        if (joint < 0) return ESP_ERR_TIMEOUT;
        fake.sent[joint] = ticks[slot];
    }
    return fake.write;
}
esp_err_t Sts3215Bus::setTorqueAll(const std::uint8_t* ids, std::size_t count, bool enabled) {
    CHECK(count == NUM_ACTIVE_JOINTS);
    for (std::size_t slot = 0; slot < count; ++slot)
        if (jointForId(ids[slot]) < 0) return ESP_ERR_TIMEOUT;
    fake.events.push_back(enabled ? 300 : 40);
    return enabled ? fake.torque_on : fake.torque_off;
}
esp_err_t Sts3215Bus::emergencyStop(const std::uint8_t* ids, std::size_t count) {
    return setTorqueAll(ids, count, false);
}
}
int main() {
    testStartup();
    testArmOrderingAndRollback();
    testStandAndImu();
    testImuObservation();
    testCycleStepAndFault();
    testIoAndSoftStart();
    testStandingFromOutsideJointLimits();
    std::printf("Runtime tests: %d failure(s)\n", failures);
    return failures == 0 ? 0 : 1;
}
