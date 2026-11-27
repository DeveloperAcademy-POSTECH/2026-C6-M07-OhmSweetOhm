#include <algorithm>
#include <array>
#include <cstdio>
#include <vector>
#include "leg_actuator/JointActuatorGroup.h"
#include "leg_actuator/Sts3215Bus.h"
#include "leg_actuator/Sts3215Protocol.h"

using namespace tilt::sts3215;
namespace {
int failures = 0, fail_writes = 0;
bool driver_installed = false;
int install_calls = 0, delete_calls = 0;
esp_err_t install_error = ESP_OK, param_error = ESP_OK;
std::int64_t now = 0;
bool echo = false;
int write_ack_delay_us = -1; // -1: no WRITE reply (response level 0)
std::uint8_t write_ack_status = 0;
struct DelayedAck { std::int64_t due; std::vector<std::uint8_t> bytes; };
std::vector<DelayedAck> delayed_acks;
bool auto_registers = false;
std::array<std::uint8_t, 256> registers{};
int collisions = 0, readback_timeouts = 0, readback_reads = 0, retry_delays = 0;
std::uint8_t readback_status = 0;
std::vector<std::uint8_t> pending, rx;
std::vector<std::vector<std::uint8_t>> sent;
#define CHECK(c) do { if (!(c)) { std::printf("FAIL %d: %s\n", __LINE__, #c); ++failures; } } while (false)
void response(std::uint8_t id, std::uint8_t status, const std::vector<std::uint8_t>& data) {
    std::uint8_t packet[protocol::kMaxPacket]{};
    const auto n = protocol::instruction(id, status, data.data(), data.size(), packet);
    pending.insert(pending.end(), packet, packet + n);
}
void deliverAcks() {
    for (auto it = delayed_acks.begin(); it != delayed_acks.end();) {
        if (now < it->due) { ++it; continue; }
        rx.insert(rx.end(), it->bytes.begin(), it->bytes.end());
        it = delayed_acks.erase(it);
    }
}
}
std::int64_t esp_timer_get_time() { return ++now; }
void esp_rom_delay_us(std::uint32_t us) { now += us; if (us == 200) ++retry_delays; }
void vTaskDelay(TickType_t ticks) { now += ticks * 10000; }
SemaphoreHandle_t xSemaphoreCreateMutex() { return &now; }
int xSemaphoreTake(SemaphoreHandle_t, TickType_t) { return 1; }
int xSemaphoreGive(SemaphoreHandle_t) { return 1; }
void vSemaphoreDelete(SemaphoreHandle_t) {}
esp_err_t uart_driver_install(uart_port_t, int, int, int, void*, int) {
    ++install_calls;
    if (driver_installed) return ESP_FAIL; // ESP-IDF's real duplicate result.
    if (install_error != ESP_OK) return install_error;
    driver_installed = true; return ESP_OK;
}
bool uart_is_driver_installed(uart_port_t) { return driver_installed; }
esp_err_t uart_driver_delete(uart_port_t) { ++delete_calls; driver_installed = false; return ESP_OK; }
esp_err_t uart_param_config(uart_port_t, const uart_config_t*) { return param_error; }
esp_err_t uart_set_pin(uart_port_t, int, int, int, int) { return ESP_OK; }
esp_err_t uart_set_baudrate(uart_port_t, std::uint32_t) { return ESP_OK; }
esp_err_t uart_flush_input(uart_port_t) { rx.clear(); return ESP_OK; }
esp_err_t uart_wait_tx_done(uart_port_t, TickType_t) { return ESP_OK; }
int uart_write_bytes(uart_port_t, const void* data, std::size_t n) {
    const auto* p = static_cast<const std::uint8_t*>(data);
    sent.emplace_back(p, p + n);
    if (fail_writes) { --fail_writes; return -1; }
    deliverAcks();
    // A READ sent while the servo still owes its delayed WRITE response loses
    // its reply on this half-duplex model. Delayed bytes survive flush_input.
    const bool collision = p[4] == 2 && !delayed_acks.empty();
    if (collision) ++collisions;
    if (echo) rx.insert(rx.end(), p, p + n);
    if (p[4] == 3 && p[2] != kBroadcastId) {
        if (auto_registers)
            for (std::size_t i = 6; i + 1 < n; ++i) registers[p[5] + i - 6] = p[i];
        if (write_ack_delay_us >= 0) {
            std::uint8_t ack[6]{};
            protocol::instruction(p[2], write_ack_status, nullptr, 0, ack);
            delayed_acks.push_back({now + write_ack_delay_us, {ack, ack + 6}});
            deliverAcks();
        }
    }
    if (auto_registers && p[4] == 2 && !collision) {
        if (p[5] == 85) ++readback_reads;
        if (p[5] == 85 && readback_timeouts > 0) --readback_timeouts;
        else response(p[2], p[5] == 85 ? readback_status : 0,
            {registers.begin() + p[5], registers.begin() + p[5] + p[6]});
    }
    if (collision) pending.clear();
    rx.insert(rx.end(), pending.begin(), pending.end()); pending.clear();
    return int(n);
}
int uart_read_bytes(uart_port_t, void* data, std::uint32_t n, TickType_t wait) {
    CHECK(wait == 0); // A 10ms FreeRTOS tick must never defeat the 3ms cap.
    deliverAcks();
    n = std::min<std::size_t>(std::min<std::size_t>(n, rx.size()), 3);
    std::copy_n(rx.begin(), n, static_cast<std::uint8_t*>(data));
    rx.erase(rx.begin(), rx.begin() + n);
    return int(n);
}

void testWriteAcknowledgements(Sts3215Bus& bus) {
    const std::uint8_t value = 254;
    // (a/b) Consume immediate and 500us-delayed ACKs, including request echo,
    // before sending a READ. The old send-only WRITE collides in the latter case.
    for (int delay : {0, 500}) {
        echo = true; write_ack_delay_us = delay;
        const auto started = now;
        CHECK(bus.writeRegister(11, 85, &value, 1) == ESP_OK);
        CHECK(now - started >= delay && now - started < delay + 100);
        CHECK(delayed_acks.empty() && rx.empty());
        response(11, 0, {254});
        std::uint8_t applied = 0;
        CHECK(bus.readRegister(11, 85, &applied, 1) == ESP_OK && applied == 254);
        CHECK(collisions == 0);
    }
    echo = false; write_ack_delay_us = -1;
    // (c) Default is required ACK, using the existing configuration timeout.
    auto started = now;
    CHECK(bus.writeRegister(11, 85, &value, 1) == ESP_ERR_TIMEOUT);
    CHECK(now - started >= 30000 && now - started < 30050);
    // (d) Optional absence succeeds at the requested 1ms cap, not 30ms.
    started = now;
    std::uint8_t status = 0xFF;
    CHECK(bus.writeRegister(11, 40, &value, 1, &status, WriteAck::kOptional, 1000) == ESP_OK);
    CHECK(now - started >= 1000 && now - started < 1050 && status == 0);
    fail_writes = 1;
    CHECK(bus.writeRegister(11, 40, &value, 1, nullptr, WriteAck::kOptional, 1000) == ESP_FAIL);
    // Single-servo torque/acceleration calls keep required ACK semantics.
    CHECK(bus.setTorque(11, false) == ESP_ERR_TIMEOUT);
    CHECK(bus.setAcceleration(11, 0) == ESP_ERR_TIMEOUT);
    // (e) Valid packet with nonzero status is delivered to the caller.
    write_ack_delay_us = 500; write_ack_status = 0x24;
    CHECK(bus.writeRegister(11, 85, &value, 1, &status) == ESP_OK && status == 0x24);
    // (f) Broadcast never waits, even with the default required ACK policy.
    started = now;
    CHECK(bus.writeRegister(kBroadcastId, 85, &value, 1) == ESP_OK);
    CHECK(now - started < 100 && delayed_acks.empty());

    // Exercise writeVolatile with the real bus and group, rather than a bus fake.
    tilt::actuator::JointActuatorGroup group(bus);
    auto_registers = true; registers[55] = 1;
    readback_reads = retry_delays = 0;
    CHECK(group.writeVolatile(tilt::ACTIVE_JOINT[0], 85, 254) == ESP_ERR_INVALID_RESPONSE);
    CHECK(readback_reads == 0 && retry_delays == 0); // ACK status rejects before readback
    // (g) One readback timeout -> 200us delay -> exactly one successful retry.
    write_ack_status = 0; readback_timeouts = 1;
    CHECK(group.writeVolatile(tilt::ACTIVE_JOINT[0], 85, 254) == ESP_OK);
    CHECK(readback_reads == 2 && retry_delays == 1 && registers[85] == 254);
    readback_reads = retry_delays = 0; readback_timeouts = 2;
    CHECK(group.writeVolatile(tilt::ACTIVE_JOINT[0], 85, 254) == ESP_ERR_TIMEOUT);
    CHECK(readback_reads == 2 && retry_delays == 1); // never retry indefinitely
    readback_reads = retry_delays = 0; readback_status = 0x20;
    CHECK(group.writeVolatile(tilt::ACTIVE_JOINT[0], 85, 254) == ESP_ERR_INVALID_RESPONSE);
    CHECK(readback_reads == 1 && retry_delays == 0); // status errors are not retried
    readback_status = 0; write_ack_delay_us = -1;
    readback_reads = retry_delays = 0;
    CHECK(group.writeVolatile(tilt::ACTIVE_JOINT[0], 85, 254) == ESP_ERR_TIMEOUT);
    CHECK(readback_reads == 0 && retry_delays == 0); // required ACK, no verification after ACK timeout
    auto_registers = false;
    // JointActuatorGroup's separate SYNC_WRITE-failure path must also use the
    // optional 1ms-per-ID fallback, while preserving the initial write error.
    sent.clear(); fail_writes = 1; started = now;
    CHECK(group.setTorque(false) == ESP_FAIL);
    constexpr int expected_delay_us = 1000 * tilt::NUM_ACTIVE_JOINTS;
    CHECK(now - started >= expected_delay_us && now - started < expected_delay_us + 300 &&
          sent.size() == tilt::NUM_ACTIVE_JOINTS + 1);
    for (int j = 0; j < tilt::NUM_ACTIVE_JOINTS; ++j)
        CHECK(sent[j + 1][2] == tilt::ACTIVE_SERVO_ID[j] && sent[j + 1][5] == 40 && sent[j + 1][6] == 0);
}
void testDriverOwnership() {
    CHECK(!driver_installed);
    const auto installs = install_calls, deletes = delete_calls;
    {
        Sts3215Bus owner;
        CHECK(owner.initialize() == ESP_OK && driver_installed);
        CHECK(install_calls == installs + 1);
        for (int attempt = 0; attempt < 3; ++attempt) {
            Sts3215Bus borrower;
            CHECK(borrower.initialize() == ESP_OK);
            CHECK(borrower.initialize() == ESP_OK); // Idempotent.
            CHECK(install_calls == installs + 1); // Never attempt duplicate install.
            CHECK(borrower.deinitialize() == ESP_OK);
            CHECK(driver_installed && delete_calls == deletes);
        }
        param_error = ESP_FAIL;
        Sts3215Bus bad_borrower;
        CHECK(bad_borrower.initialize() == ESP_FAIL && !bad_borrower.isInitialized());
        CHECK(driver_installed && delete_calls == deletes);
        param_error = ESP_OK;
        CHECK(bad_borrower.initialize() == ESP_OK);
    }
    CHECK(!driver_installed && delete_calls == deletes + 1);
    // A genuine installation failure must propagate, never masquerade as borrowing.
    install_error = ESP_FAIL;
    Sts3215Bus failed;
    CHECK(failed.initialize() == ESP_FAIL && !failed.isInitialized() && !driver_installed);
    install_error = ESP_OK;
    param_error = ESP_FAIL;
    CHECK(failed.initialize() == ESP_FAIL && !failed.isInitialized() && !driver_installed);
    CHECK(delete_calls == deletes + 2); // Roll back a driver installed by this instance.
    param_error = ESP_OK;
    CHECK(failed.initialize() == ESP_OK);
    CHECK(failed.deinitialize() == ESP_OK && !driver_installed);
}
int main() {
    testDriverOwnership();
    BusConfig config; config.response_timeout_ms = 30; config.loop_timeout_us = 3000;
    Sts3215Bus bus(config);
    CHECK(bus.initialize() == ESP_OK);
    std::uint8_t out[12]{}, statuses[3]{}, ids[] = {11,12,13};
    esp_err_t errors[3]{};
    echo = true;
    response(11, 0x20, {0,8,1,128}); response(13, 0, {12,8,2,0});
    const auto start = now;
    CHECK(bus.syncRead(ids, 3, 56, 4, out, errors, statuses) == ESP_ERR_TIMEOUT);
    CHECK(errors[0] == ESP_OK && errors[1] == ESP_ERR_TIMEOUT && errors[2] == ESP_OK);
    CHECK(statuses[0] == 0x20 && out[1] == 8 && out[8] == 12);
    CHECK(now - start >= 3000 && now - start < 3050);
    CHECK(sent.back()[4] == 0x82 && sent.back()[5] == 56 && sent.back()[6] == 4);
    const auto read_start = now;
    std::uint16_t ticks = 0;
    CHECK(bus.readPosition(11, ticks, nullptr, 3000) == ESP_ERR_TIMEOUT);
    CHECK(now - read_start >= 3000 && now - read_start < 3050);
    response(11, 0x24, {12,8});
    std::uint8_t status = 0;
    CHECK(bus.readPosition(11, ticks, &status, 3000) == ESP_OK && ticks == 2060 && status == 0x24);
    const auto probe_start = now;
    CHECK(bus.ping(11) == ESP_ERR_TIMEOUT);
    CHECK(now - probe_start >= 30000 && now - probe_start < 30050);
    const std::uint16_t goals[] = {0,4095,1234};
    CHECK(bus.syncWriteGoalPositions(ids, goals, 3) == ESP_OK);
    CHECK(sent.back()[5] == 42 && sent.back()[6] == 2 && sent.back().size() == 17);
    sent.clear(); echo = false;
    CHECK(bus.emergencyStop(ids, 3) == ESP_OK);
    CHECK(sent.size() == 1 && sent[0][2] == 254 && sent[0][5] == 40 && sent[0][6] == 1);
    sent.clear(); fail_writes = 1;
    const auto stop_start = now;
    CHECK(bus.emergencyStop(ids, 3) == ESP_FAIL);
    CHECK(now - stop_start >= 3000 && now - stop_start < 3100);
    CHECK(sent.size() == 4); // failed broadcast, then exactly one per-ID retry
    for (int j = 0; j < 3; ++j) CHECK(sent[j+1][2] == ids[j] && sent[j+1][5] == 40 && sent[j+1][6] == 0);
    sent.clear();
    const std::uint8_t bad[] = {11,254};
    CHECK(bus.syncWriteTorque(bad, 2, true) == ESP_ERR_INVALID_ARG && sent.empty());
    testWriteAcknowledgements(bus);
    std::printf("Bus tests: %d failure(s)\n", failures);
    return failures ? 1 : 0;
}
