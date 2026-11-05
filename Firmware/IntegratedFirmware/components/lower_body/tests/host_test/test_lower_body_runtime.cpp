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
    for (int joint = 0; joint < NUM_JOINTS; ++joint) if (SERVO_ID[joint] == id) return joint;
    CHECK(false);
    return 0;
}
void reset() {
    fake = {};
    for (int j = 0; j < NUM_JOINTS; ++j) fake.ticks[j] = ZERO_TICK[j];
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
    CHECK(fake.events.size() == NUM_JOINTS + 2);
    CHECK(fake.events[NUM_JOINTS] == 200); // measured hold must precede torque ON
    CHECK(fake.events[NUM_JOINTS + 1] == 300);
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
        CHECK(failing.hardwareState() == HardwareState::kDisarmed);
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
    CHECK(runtime.hardwareState() == HardwareState::kDisarmed);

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
} // namespace

std::int64_t esp_timer_get_time() { return ++clock_us; }
void vTaskDelay(TickType_t ticks) { clock_us += ticks * 10000; }
namespace tilt {
bool imu_init() { fake.events.push_back(400); return fake.imu_available; }
bool imu_read_raw(ImuRaw& raw) { raw = fake.raw; return fake.imu_read_ok; }
}
namespace tilt::sts3215 {
Sts3215Bus::Sts3215Bus(const BusConfig& config) : config_(config) {}
Sts3215Bus::~Sts3215Bus() = default;
esp_err_t Sts3215Bus::initialize() { fake.events.push_back(1); return fake.initialize; }
esp_err_t Sts3215Bus::ping(std::uint8_t id, std::uint8_t* status) {
    int joint = jointForId(id);
    fake.events.push_back(10 + joint);
    if (status) *status = fake.ping[joint] == ESP_OK ? 0 : 0x20;
    return fake.ping[joint];
}
esp_err_t Sts3215Bus::readPosition(std::uint8_t id, std::uint16_t& tick) {
    int joint = jointForId(id);
    fake.events.push_back(100 + joint);
    tick = fake.ticks[joint];
    return fake.read[joint];
}
esp_err_t Sts3215Bus::readRegister(std::uint8_t, std::uint8_t, std::uint8_t*, std::size_t, std::uint8_t*) {
    return ESP_FAIL;
}
esp_err_t Sts3215Bus::syncWritePositions(const std::uint8_t* ids, const std::uint16_t* ticks,
    std::size_t count, std::uint16_t, std::uint16_t, std::optional<std::uint8_t>) {
    CHECK(count == NUM_JOINTS);
    fake.events.push_back(200);
    for (std::size_t j = 0; j < count; ++j) { CHECK(ids[j] == SERVO_ID[j]); fake.sent[j] = ticks[j]; }
    return fake.write;
}
esp_err_t Sts3215Bus::setTorqueAll(const std::uint8_t*, std::size_t count, bool enabled) {
    CHECK(count == NUM_JOINTS);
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
    testCycleStepAndFault();
    std::printf("Runtime tests: %d failure(s)\n", failures);
    return failures == 0 ? 0 : 1;
}
