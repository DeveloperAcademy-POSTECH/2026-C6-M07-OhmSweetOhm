#pragma once
// Link-time fake for new locomotion tests; does not change existing runtime tests.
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
    i2c_master_bus_t* imu_bus = nullptr;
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
} // namespace

std::int64_t esp_timer_get_time() { return ++clock_us; }
void vTaskDelay(TickType_t ticks) { clock_us += ticks * 10000; }
void esp_rom_delay_us(std::uint32_t us) { clock_us += us; }
namespace tilt {
bool imu_init(i2c_master_bus_t* bus) { fake.imu_bus = bus; fake.events.push_back(400); return fake.imu_available; }
bool imu_read_raw(ImuRaw& raw) { fake.events.push_back(401); raw = fake.raw; return fake.imu_read_ok; }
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