#include <array>
#include <cmath>
#include <cstdio>
#include <limits>
#include <optional>

#include "config/HardwareConfig.h"
#include "leg_actuator/JointActuatorGroup.h"

namespace {
using namespace tilt;
using namespace tilt::actuator;

struct FakeBus {
    JointTicks ticks{}, velocities{};
    std::array<esp_err_t, NUM_JOINTS> errors{};
    std::array<std::uint8_t, NUM_JOINTS> read_ids{};
    std::array<std::uint8_t, NUM_JOINTS> written_ids{};
    JointTicks written_ticks{};
    int reads = 0;
    int writes = 0;
    int torque_calls = 0;
    int stop_calls = 0;
    std::uint16_t speed = 0;
    std::uint16_t move_time = 0;
    std::optional<std::uint8_t> acceleration;
    esp_err_t write_result = ESP_OK;
    bool torque = false;
    std::array<std::array<std::uint8_t, 256>, NUM_JOINTS> registers{};
    std::array<std::uint8_t, NUM_JOINTS> status{};
    esp_err_t sync_torque_result = ESP_OK;
    int sync_torque_calls = 0, register_writes = 0;
    bool reject_limit = false;
} fake;
std::int64_t now_us = 0;
int failures = 0;

#define CHECK(condition) do { if (!(condition)) { \
    std::printf("FAIL line %d: %s\n", __LINE__, #condition); ++failures; \
} } while (false)

void reset() {
    fake = {};
    for (int joint = 0; joint < NUM_JOINTS; ++joint) fake.ticks[joint] = ZERO_TICK[joint];
    for (auto& r : fake.registers) { r[55] = 1; r[85] = 50; r[86] = 1; r[18] = 4; }
    now_us = 1000;
}

void testReadback(JointActuatorGroup& joints) {
    reset();
    // Distinct raw positions expose joint ordering and mirrored signs.
    for (int joint = 0; joint < NUM_JOINTS; ++joint) fake.ticks[joint] += 11 * (joint + 1);
    const auto measured = joints.readPositions();
    CHECK(measured.complete());
    CHECK(fake.reads == NUM_JOINTS);
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        CHECK(fake.read_ids[joint] == SERVO_ID[joint]);
        CHECK(measured.position_ticks[joint] == fake.ticks[joint]);
        const float expected = JOINT_SIGN[joint] * (11 * (joint + 1)) * RAD_PER_TICK;
        CHECK(std::fabs(measured.position_rad[joint] - expected) < 1.0e-6f);
        CHECK(measured.read_completed_us[joint] >= measured.started_us);
        CHECK(measured.read_completed_us[joint] <= measured.finished_us);
    }
    CHECK(measured.finished_us > measured.started_us);
    CHECK(fake.writes == 0 && fake.torque_calls == 0);
}

void testPartialFailure(JointActuatorGroup& joints) {
    reset();
    fake.errors[L_KNEE_PITCH] = ESP_ERR_TIMEOUT;
    const auto measured = joints.readPositions();
    CHECK(!measured.complete());
    CHECK(measured.firstFailedJoint() == L_KNEE_PITCH);
    CHECK(fake.reads == NUM_JOINTS);
    CHECK(std::isnan(measured.position_rad[L_KNEE_PITCH]));
    CHECK(measured.error[L_KNEE_PITCH] == ESP_ERR_TIMEOUT);
    CHECK(measured.error[R_ANKLE_PITCH] == ESP_OK);
    CHECK(joints.holdMeasured(measured) == ESP_ERR_TIMEOUT);
    CHECK(fake.writes == 0 && fake.torque_calls == 0);

    reset();
    fake.errors[L_HIP_PITCH] = ESP_FAIL;
    const auto stopped = joints.readPositions({3, true});
    CHECK(fake.reads == 2);
    CHECK(stopped.firstFailedJoint() == L_HIP_PITCH);
    CHECK(stopped.error[L_KNEE_PITCH] == ESP_ERR_INVALID_STATE);
    CHECK(stopped.read_completed_us[L_KNEE_PITCH] == 0);
    CHECK(std::isnan(stopped.position_rad[L_KNEE_PITCH]));
    CHECK(joints.holdMeasured(JointReadback{}) == ESP_ERR_INVALID_STATE);
    CHECK(fake.writes == 0);
}

void testCommandAndOptions(JointActuatorGroup& joints) {
    reset();
    JointArray command{};
    int bad_joint = 99;
    CHECK(joints.writePositions(command, {2000, 150, 0}, &bad_joint) == ESP_OK);
    CHECK(bad_joint == -1);
    CHECK(fake.writes == 1);
    CHECK(fake.speed == 2000 && fake.move_time == 150);
    CHECK(fake.acceleration.has_value() && *fake.acceleration == 0);
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        CHECK(fake.written_ids[joint] == SERVO_ID[joint]);
        CHECK(fake.written_ticks[joint] == ZERO_TICK[joint]);
    }
    CHECK(joints.writePositions(command) == ESP_OK);
    CHECK(!fake.acceleration.has_value());
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        command[joint] = (joint % 2 == 0 ? -5.0f : 10.0f) * DEG2RAD;
    }
    CHECK(joints.writePositions(command, {3400, 0, 254}) == ESP_OK);
    for (int joint = 0; joint < NUM_JOINTS; ++joint) {
        const auto expected = static_cast<std::uint16_t>(std::lround(
            ZERO_TICK[joint] + JOINT_SIGN[joint] * command[joint] / RAD_PER_TICK));
        CHECK(fake.written_ticks[joint] == expected);
    }
    CHECK(fake.acceleration == 254);
    fake.write_result = ESP_ERR_TIMEOUT;
    CHECK(joints.writePositions(command) == ESP_ERR_TIMEOUT);
    CHECK(fake.torque_calls == 0);  // Application, not the group, chooses the fault policy.
}

void testRejectsBeforeSending(JointActuatorGroup& joints) {
    reset();
    JointArray command{};
    command[R_ANKLE_PITCH] = jointLimit(R_ANKLE_PITCH).maximum_rad + DEG2RAD;
    int bad_joint = -1;
    CHECK(joints.writePositions(command, {}, &bad_joint) == ESP_ERR_INVALID_ARG);
    CHECK(bad_joint == R_ANKLE_PITCH && fake.writes == 0);
    command = {};
    command[L_HIP_PITCH] = std::numeric_limits<float>::quiet_NaN();
    CHECK(joints.writePositions(command, {}, &bad_joint) == ESP_ERR_INVALID_ARG);
    CHECK(bad_joint == L_HIP_PITCH && fake.writes == 0);
}

void testStandWriteLimits(JointActuatorGroup& joints) {
    reset();
    constexpr int joint = L_HIP_ROLL;
    pose::StandJointRange range{};
    range.start[joint] = -30 * DEG2RAD;
    auto command = range.start;
    for (const bool modern : {false, true}) {
        const auto write = [&](const pose::StandJointRange* bounds, int* invalid) {
            return modern ? joints.writeGoalPositions(command, invalid, bounds)
                          : joints.writePositions(command, {}, invalid, bounds);
        };
        int invalid = -1;
        CHECK(write(nullptr, &invalid) == ESP_ERR_INVALID_ARG && invalid == joint);
        CHECK(write(&range, &invalid) == ESP_OK && invalid == -1);
        const auto packets = fake.writes;
        command[joint] = -31 * DEG2RAD;
        CHECK(write(&range, &invalid) == ESP_ERR_INVALID_ARG && invalid == joint);
        auto beyond_ticks = range;
        beyond_ticks.start[joint] = command[joint] = -400 * DEG2RAD;
        CHECK(write(&beyond_ticks, &invalid) == ESP_ERR_INVALID_ARG && invalid == joint);
        auto bad_target = range;
        bad_target.target[joint] = command[joint] = -25 * DEG2RAD;
        CHECK(write(&bad_target, &invalid) == ESP_ERR_INVALID_ARG && invalid == joint);
        CHECK(fake.writes == packets);
        command = range.start;
    }
}

void testMeasuredHoldAndTorque(JointActuatorGroup& joints) {
    reset();
    // Arming must hold measured raw ticks even if a manually moved joint is
    // outside its logical gait limit. Do not round-trip or clamp this position.
    fake.ticks[L_HIP_ROLL] = SERVO_POS_MAX;
    const auto measured = joints.readPositions();
    CHECK(measured.complete());
    CHECK(joints.holdMeasured(measured, {0, 0, 0}) == ESP_OK);
    CHECK(fake.written_ticks[L_HIP_ROLL] == SERVO_POS_MAX);
    CHECK(fake.torque_calls == 0);
    CHECK(joints.setTorque(true) == ESP_OK);
    CHECK(fake.torque_calls == 1 && fake.torque);
    CHECK(joints.emergencyStop() == ESP_OK);
    CHECK(fake.stop_calls == 1 && !fake.torque);
}
void testModernAndConfiguration(JointActuatorGroup& joints) {
    reset();
    joints.cacheVelocityPhases();
    fake.status[2] = 0x24;
    fake.velocities[2] = 0x8064;
    auto measured = joints.readState();
    CHECK(measured.complete() && measured.servo_status[2] == 0x24);
    CHECK(measured.velocity_raw[2] == 0x8064);
    CHECK(std::fabs(measured.velocity_rad_s[2] - JOINT_SIGN[2] * -.152891f) < .0001f);
    CHECK(measured.read_completed_us[2] == 0 && measured.finished_us >= measured.started_us);
    CHECK(joints.holdMeasuredPositionOnly(measured) == ESP_OK && fake.writes == 1);
    reset();
    fake.errors[1] = ESP_ERR_TIMEOUT;
    measured = joints.readState();
    CHECK(!measured.complete() && measured.error[7] == ESP_OK);
    CHECK(joints.holdMeasuredPositionOnly(measured) == ESP_ERR_TIMEOUT && fake.writes == 0);
    reset();
    JointArray bad{}; bad[3] = NAN;
    CHECK(joints.writeGoalPositions(bad) == ESP_ERR_INVALID_ARG && fake.writes == 0);
    CHECK(joints.writeGoalPositions({}) == ESP_OK && fake.writes == 1);
    reset();
    fake.registers[7][55] = 0;
    CHECK(joints.setAccelerationLimit(254).error == ESP_ERR_INVALID_STATE);
    CHECK(fake.register_writes == 0); // all-lock preflight, even for last joint
    reset(); fake.status[6] = 1;
    CHECK(joints.setAccelerationLimit(254).error != ESP_OK && fake.register_writes == 0);
    reset();
    const auto applied = joints.setAccelerationLimit(254);
    CHECK(applied.error == ESP_OK && fake.register_writes == 16);
    for (int j = 0; j < NUM_JOINTS; ++j) {
        CHECK(applied.before[j].r85 == 50 && applied.after_limit[j].r85 == 254);
        CHECK(applied.after_policy[j].r41 == 0 && fake.registers[j][55] == 1);
    }
    reset(); fake.reject_limit = true;
    const auto rejected = joints.setAccelerationLimit(254);
    CHECK(rejected.error == ESP_ERR_INVALID_RESPONSE && rejected.failed_joint == 0);
    CHECK(fake.register_writes == 1 && rejected.after_limit[0].r85 == 50);
    reset();
    CHECK(joints.writeVolatile(0, 55, 0) == ESP_ERR_INVALID_ARG && fake.register_writes == 0);
    fake.sync_torque_result = ESP_FAIL;
    CHECK(joints.setTorque(false) == ESP_FAIL);
    CHECK(fake.sync_torque_calls == 1 && fake.torque_calls == 1 && !fake.torque);
}
}  // namespace

// Link-time fake replaces UART access; production JointActuatorGroup.cpp is
// compiled unchanged, using the real Sts3215Bus public declaration.
std::int64_t esp_timer_get_time() { return ++now_us; }
void vTaskDelay(TickType_t ticks) { now_us += ticks * 10000; }
void esp_rom_delay_us(std::uint32_t us) { now_us += us; }

namespace tilt::sts3215 {
Sts3215Bus::Sts3215Bus(const BusConfig& config) : config_(config) {}
Sts3215Bus::~Sts3215Bus() = default;
esp_err_t Sts3215Bus::ping(std::uint8_t, std::uint8_t*) { return ESP_OK; }
esp_err_t Sts3215Bus::readRegister(std::uint8_t id, std::uint8_t addr, std::uint8_t* out, std::size_t n, std::uint8_t* status, std::uint32_t) {
    for (int j = 0; j < NUM_JOINTS; ++j) if (SERVO_ID[j] == id) {
        if (status) *status = fake.status[j];
        for (std::size_t i = 0; i < n; ++i) out[i] = fake.registers[j][addr + i];
        return ESP_OK;
    }
    return ESP_FAIL;
}
esp_err_t Sts3215Bus::readPosition(std::uint8_t id, std::uint16_t& tick, std::uint8_t* status, std::uint32_t) {
    const int joint = fake.reads++;
    if (status) *status = fake.status[joint];
    fake.read_ids[joint] = id;
    now_us += 350;
    tick = fake.ticks[joint];
    return fake.errors[joint];
}
esp_err_t Sts3215Bus::syncRead(const std::uint8_t* ids, std::size_t count, std::uint8_t, std::uint8_t length,
    std::uint8_t* out, esp_err_t* errors, std::uint8_t* status, std::uint32_t) {
    for (std::size_t j = 0; j < count; ++j) {
        std::uint16_t tick = 0;
        errors[j] = readPosition(ids[j], tick, &status[j]);
        out[j * length] = tick & 255; out[j * length + 1] = tick >> 8;
        out[j * length + 2] = fake.velocities[j] & 255; out[j * length + 3] = fake.velocities[j] >> 8;
    }
    return ESP_OK;
}
esp_err_t Sts3215Bus::syncWriteGoalPositions(const std::uint8_t* ids, const std::uint16_t* ticks, std::size_t n) {
    return syncWritePositions(ids, ticks, n);
}
esp_err_t Sts3215Bus::syncWriteTorque(const std::uint8_t* ids, std::size_t n, bool enabled) {
    ++fake.sync_torque_calls;
    return fake.sync_torque_result == ESP_OK ? setTorqueAll(ids, n, enabled) : fake.sync_torque_result;
}
esp_err_t Sts3215Bus::writeRegister(std::uint8_t id, std::uint8_t addr, const std::uint8_t* data, std::size_t n,
    std::uint8_t* status, WriteAck ack, std::uint32_t) {
    CHECK(ack == WriteAck::kRequire);
    if (status) *status = 0;
    CHECK(n == 1 && addr != 55);
    ++fake.register_writes;
    for (int j = 0; j < NUM_JOINTS; ++j) if (SERVO_ID[j] == id) {
        if (!(addr == 85 && fake.reject_limit)) fake.registers[j][addr] = *data;
        return ESP_OK;
    }
    return ESP_FAIL;
}
esp_err_t Sts3215Bus::syncWritePositions(const std::uint8_t* ids,
    const std::uint16_t* ticks, std::size_t count, std::uint16_t speed,
    std::uint16_t move_time, std::optional<std::uint8_t> acceleration) {
    CHECK(count == NUM_JOINTS);
    ++fake.writes;
    for (std::size_t joint = 0; joint < count; ++joint) {
        fake.written_ids[joint] = ids[joint];
        fake.written_ticks[joint] = ticks[joint];
    }
    fake.speed = speed;
    fake.move_time = move_time;
    fake.acceleration = acceleration;
    return fake.write_result;
}
esp_err_t Sts3215Bus::setTorqueAll(const std::uint8_t* ids, std::size_t count, bool enabled) {
    CHECK(count == NUM_JOINTS);
    for (std::size_t joint = 0; joint < count; ++joint) CHECK(ids[joint] == SERVO_ID[joint]);
    ++fake.torque_calls;
    fake.torque = enabled;
    return ESP_OK;
}
esp_err_t Sts3215Bus::emergencyStop(const std::uint8_t* ids, std::size_t count) {
    CHECK(count == NUM_JOINTS);
    for (std::size_t joint = 0; joint < count; ++joint) CHECK(ids[joint] == SERVO_ID[joint]);
    ++fake.stop_calls;
    fake.torque = false;
    return ESP_OK;
}
}  // namespace tilt::sts3215

int main() {
    const auto config = lowerBodyBusConfig();
    CHECK(config.uart_port == tilt::config::hardware::kServoUartPort);
    CHECK(config.tx_pin == tilt::config::hardware::kServoUartTxPin);
    CHECK(config.rx_pin == tilt::config::hardware::kServoUartRxPin);
    CHECK(config.baud_rate == tilt::config::hardware::kServoUartBaudRate);
    CHECK(config.response_timeout_ms == tilt::config::hardware::kServoResponseTimeoutMs);
    tilt::sts3215::Sts3215Bus bus(config);
    JointActuatorGroup joints(bus);
    testReadback(joints);
    testPartialFailure(joints);
    testCommandAndOptions(joints);
    testRejectsBeforeSending(joints);
    testMeasuredHoldAndTorque(joints);
    testStandWriteLimits(joints);
    testModernAndConfiguration(joints);
    std::printf("Joint actuator tests: %d failure(s)\n", failures);
    return failures == 0 ? 0 : 1;
}
