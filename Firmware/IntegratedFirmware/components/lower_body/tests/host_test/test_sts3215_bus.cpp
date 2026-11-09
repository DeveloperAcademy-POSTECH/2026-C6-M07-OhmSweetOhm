#include <algorithm>
#include <cstdio>
#include <vector>
#include "leg_actuator/Sts3215Bus.h"
#include "leg_actuator/Sts3215Protocol.h"

using namespace tilt::sts3215;
namespace {
int failures = 0, fail_writes = 0;
std::int64_t now = 0;
bool echo = false;
std::vector<std::uint8_t> pending, rx;
std::vector<std::vector<std::uint8_t>> sent;
#define CHECK(c) do { if (!(c)) { std::printf("FAIL %d: %s\n", __LINE__, #c); ++failures; } } while (false)
void response(std::uint8_t id, std::uint8_t status, const std::vector<std::uint8_t>& data) {
    std::uint8_t packet[protocol::kMaxPacket]{};
    const auto n = protocol::instruction(id, status, data.data(), data.size(), packet);
    pending.insert(pending.end(), packet, packet + n);
}
}
std::int64_t esp_timer_get_time() { return ++now; }
void esp_rom_delay_us(std::uint32_t us) { now += us; }
void vTaskDelay(TickType_t ticks) { now += ticks * 10000; }
SemaphoreHandle_t xSemaphoreCreateMutex() { return &now; }
int xSemaphoreTake(SemaphoreHandle_t, TickType_t) { return 1; }
int xSemaphoreGive(SemaphoreHandle_t) { return 1; }
void vSemaphoreDelete(SemaphoreHandle_t) {}
esp_err_t uart_driver_install(uart_port_t, int, int, int, void*, int) { return ESP_OK; }
esp_err_t uart_driver_delete(uart_port_t) { return ESP_OK; }
esp_err_t uart_param_config(uart_port_t, const uart_config_t*) { return ESP_OK; }
esp_err_t uart_set_pin(uart_port_t, int, int, int, int) { return ESP_OK; }
esp_err_t uart_set_baudrate(uart_port_t, std::uint32_t) { return ESP_OK; }
esp_err_t uart_flush_input(uart_port_t) { rx.clear(); return ESP_OK; }
esp_err_t uart_wait_tx_done(uart_port_t, TickType_t) { return ESP_OK; }
int uart_write_bytes(uart_port_t, const void* data, std::size_t n) {
    const auto* p = static_cast<const std::uint8_t*>(data);
    sent.emplace_back(p, p + n);
    if (fail_writes) { --fail_writes; return -1; }
    if (echo) rx.insert(rx.end(), p, p + n);
    rx.insert(rx.end(), pending.begin(), pending.end()); pending.clear();
    return int(n);
}
int uart_read_bytes(uart_port_t, void* data, std::uint32_t n, TickType_t wait) {
    CHECK(wait == 0); // A 10ms FreeRTOS tick must never defeat the 3ms cap.
    n = std::min<std::size_t>(std::min<std::size_t>(n, rx.size()), 3);
    std::copy_n(rx.begin(), n, static_cast<std::uint8_t*>(data));
    rx.erase(rx.begin(), rx.begin() + n);
    return int(n);
}
int main() {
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
    CHECK(bus.emergencyStop(ids, 3) == ESP_FAIL);
    CHECK(sent.size() == 4); // failed broadcast, then exactly one per-ID retry
    for (int j = 0; j < 3; ++j) CHECK(sent[j+1][2] == ids[j] && sent[j+1][5] == 40 && sent[j+1][6] == 0);
    sent.clear();
    const std::uint8_t bad[] = {11,254};
    CHECK(bus.syncWriteTorque(bad, 2, true) == ESP_ERR_INVALID_ARG && sent.empty());
    std::printf("Bus tests: %d failure(s)\n", failures);
    return failures ? 1 : 0;
}
