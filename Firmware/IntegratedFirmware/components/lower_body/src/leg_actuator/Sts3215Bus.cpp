#include "leg_actuator/Sts3215Bus.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>

#include "freertos/task.h"
#include "esp_timer.h"
#include "esp_rom_sys.h"
#include "leg_actuator/Sts3215Protocol.h"

namespace tilt::sts3215 {
namespace {

constexpr std::uint8_t kInstructionPing = 0x01;
constexpr std::uint8_t kInstructionRead = 0x02;
constexpr std::uint8_t kInstructionWrite = 0x03;
constexpr std::uint8_t kInstructionSyncWrite = 0x83;

constexpr std::uint8_t kAddressTorqueEnable = 40;
constexpr std::uint8_t kAddressAcceleration = 41;
constexpr std::uint8_t kAddressGoalPosition = 42;
constexpr std::uint8_t kAddressPresentPosition = 56;
constexpr std::uint32_t kFallbackWriteAckTimeoutUs = 1000;

constexpr std::size_t kMaxParameterCount = 253;
constexpr std::size_t kMaxPacketSize = kMaxParameterCount + 6;

bool isServoId(std::uint8_t id) {
    return id < kBroadcastId;
}

bool isWritableId(std::uint8_t id) {
    return id <= kBroadcastId;
}

std::uint8_t lowByte(std::uint16_t value) {
    return static_cast<std::uint8_t>(value & 0xFFu);
}

std::uint8_t highByte(std::uint16_t value) {
    return static_cast<std::uint8_t>((value >> 8u) & 0xFFu);
}

esp_err_t makeInstructionPacket(std::uint8_t id,
                                std::uint8_t instruction,
                                const std::uint8_t* parameters,
                                std::size_t parameter_count,
                                std::uint8_t* packet,
                                std::size_t& packet_size) {
    packet_size = protocol::instruction(id, instruction, parameters, parameter_count, packet);
    return packet_size ? ESP_OK : ESP_ERR_INVALID_ARG;
}

}  // namespace

Sts3215Bus::Sts3215Bus(const BusConfig& config) : config_(config) {}

Sts3215Bus::~Sts3215Bus() {
    deinitialize();
}

esp_err_t Sts3215Bus::initialize() {
    if (initialized_) {
        return ESP_OK;
    }
    if (config_.baud_rate == 0 || config_.response_timeout_ms == 0 ||
        config_.loop_timeout_us == 0 || config_.rx_buffer_size <= 0 || config_.tx_buffer_size < 0) {
        return ESP_ERR_INVALID_ARG;
    }

    if (mutex_ == nullptr) {
        mutex_ = xSemaphoreCreateMutex();
        if (mutex_ == nullptr) {
            return ESP_ERR_NO_MEM;
        }
    }

    uart_config_t uart_config{};
    uart_config.baud_rate = static_cast<int>(config_.baud_rate);
    uart_config.data_bits = UART_DATA_8_BITS;
    uart_config.parity = UART_PARITY_DISABLE;
    uart_config.stop_bits = UART_STOP_BITS_1;
    uart_config.flow_ctrl = UART_HW_FLOWCTRL_DISABLE;
    uart_config.source_clk = UART_SCLK_DEFAULT;

    // Service installs UART before the emotion controller borrows it.
    // ESP-IDF returns ESP_FAIL (also used for allocation/setup failures) on
    // duplicate installation, so query the driver instead of decoding errors.
    owns_uart_driver_ = false;
    if (!uart_is_driver_installed(config_.uart_port)) {
        const esp_err_t result = uart_driver_install(config_.uart_port,
                                                     config_.rx_buffer_size,
                                                     config_.tx_buffer_size,
                                                     0,
                                                     nullptr,
                                                     0);
        if (result != ESP_OK) {
            vSemaphoreDelete(mutex_);
            mutex_ = nullptr;
            return result;
        }
        owns_uart_driver_ = true;
    }

    esp_err_t result = uart_param_config(config_.uart_port, &uart_config);
    if (result == ESP_OK) {
        result = uart_set_pin(config_.uart_port,
                              config_.tx_pin,
                              config_.rx_pin,
                              UART_PIN_NO_CHANGE,
                              UART_PIN_NO_CHANGE);
    }
    if (result != ESP_OK) {
        if (owns_uart_driver_) {
            uart_driver_delete(config_.uart_port);
        }
        owns_uart_driver_ = false;
        vSemaphoreDelete(mutex_);
        mutex_ = nullptr;
        return result;
    }

    initialized_ = true;
    return ESP_OK;
}

esp_err_t Sts3215Bus::deinitialize() {
    esp_err_t result = ESP_OK;
    if (initialized_ && owns_uart_driver_) {
        result = uart_driver_delete(config_.uart_port);
    }
    initialized_ = false;
    owns_uart_driver_ = false;
    if (mutex_ != nullptr) {
        vSemaphoreDelete(mutex_);
        mutex_ = nullptr;
    }
    return result;
}

bool Sts3215Bus::isInitialized() const {
    return initialized_;
}

esp_err_t Sts3215Bus::lock() {
    if (!initialized_ || mutex_ == nullptr) {
        return ESP_ERR_INVALID_STATE;
    }
    const TickType_t wait_ticks = std::max<TickType_t>(
        1, pdMS_TO_TICKS(config_.response_timeout_ms + 20));
    return xSemaphoreTake(mutex_, wait_ticks) == pdTRUE ? ESP_OK
                                                        : ESP_ERR_TIMEOUT;
}

void Sts3215Bus::unlock() {
    xSemaphoreGive(mutex_);
}

esp_err_t Sts3215Bus::setBaudRate(std::uint32_t baud_rate) {
    if (baud_rate == 0) {
        return ESP_ERR_INVALID_ARG;
    }
    esp_err_t result = lock();
    if (result != ESP_OK) {
        return result;
    }
    result = uart_set_baudrate(config_.uart_port, baud_rate);
    if (result == ESP_OK) {
        config_.baud_rate = baud_rate;
    }
    unlock();
    return result;
}

std::uint32_t Sts3215Bus::baudRate() const {
    return config_.baud_rate;
}

esp_err_t Sts3215Bus::sendInstructionUnlocked(
    std::uint8_t id,
    std::uint8_t instruction,
    const std::uint8_t* parameters,
    std::size_t parameter_count) {
    std::array<std::uint8_t, kMaxPacketSize> packet{};
    std::size_t packet_size = 0;
    esp_err_t result = makeInstructionPacket(id,
                                             instruction,
                                             parameters,
                                             parameter_count,
                                             packet.data(),
                                             packet_size);
    if (result != ESP_OK) {
        return result;
    }

    const int written = uart_write_bytes(config_.uart_port,
                                         packet.data(),
                                         packet_size);
    if (written != static_cast<int>(packet_size)) {
        return ESP_FAIL;
    }
    return uart_wait_tx_done(config_.uart_port,
                             pdMS_TO_TICKS(config_.response_timeout_ms));
}

esp_err_t Sts3215Bus::transactForStatusUnlocked(
    std::uint8_t id,
    std::uint8_t instruction,
    const std::uint8_t* parameters,
    std::size_t parameter_count,
    std::uint8_t* response_parameters,
    std::size_t expected_parameter_count,
    std::uint8_t* status_error, std::uint32_t timeout_us) {
    if (!isServoId(id) || expected_parameter_count > kMaxParameterCount ||
        (expected_parameter_count > 0 && response_parameters == nullptr)) {
        return ESP_ERR_INVALID_ARG;
    }

    std::array<std::uint8_t, kMaxPacketSize> request{};
    std::size_t request_size = 0;
    esp_err_t result = makeInstructionPacket(id,
                                             instruction,
                                             parameters,
                                             parameter_count,
                                             request.data(),
                                             request_size);
    if (result != ESP_OK) {
        return result;
    }

    const auto deadline = esp_timer_get_time() +
        (timeout_us ? timeout_us : std::int64_t(config_.response_timeout_ms) * 1000);
    uart_flush_input(config_.uart_port);
    const int written = uart_write_bytes(config_.uart_port,
                                         request.data(),
                                         request_size);
    if (written != static_cast<int>(request_size)) {
        return ESP_FAIL;
    }
    std::uint8_t status = 0;
    bool valid = false;
    protocol::StatusParser parser(&id, 1, expected_parameter_count,
        response_parameters, &status, &valid, request.data(), request_size);
    // At 100Hz, even one RTOS tick is longer than the loop deadline. Poll the
    // buffered UART without blocking; a short ROM delay bounds CPU spin work.
    while (esp_timer_get_time() < deadline) {
        std::uint8_t bytes[64];
        const int count = uart_read_bytes(config_.uart_port, bytes, sizeof(bytes), 0);
        for (int i = 0; i < count; ++i) parser.feed(bytes[i]);
        if (valid) { if (status_error) *status_error = status; return ESP_OK; }
        if (count <= 0) esp_rom_delay_us(20);
    }
    return ESP_ERR_TIMEOUT;
}

esp_err_t Sts3215Bus::ping(std::uint8_t id, std::uint8_t* status_error) {
    esp_err_t result = lock();
    if (result != ESP_OK) {
        return result;
    }
    result = transactForStatusUnlocked(id,
                                       kInstructionPing,
                                       nullptr,
                                       0,
                                       nullptr,
                                       0,
                                       status_error);
    unlock();
    return result;
}

esp_err_t Sts3215Bus::scanIds(std::uint8_t first_id,
                              std::uint8_t last_id,
                              std::uint8_t* found_ids,
                              std::size_t found_capacity,
                              std::size_t& found_count) {
    if (!isServoId(first_id) || !isServoId(last_id) ||
        first_id > last_id || (found_capacity > 0 && found_ids == nullptr)) {
        return ESP_ERR_INVALID_ARG;
    }

    found_count = 0;
    for (std::uint16_t id = first_id; id <= last_id; ++id) {
        if (ping(static_cast<std::uint8_t>(id)) == ESP_OK) {
            if (found_count < found_capacity) {
                found_ids[found_count] = static_cast<std::uint8_t>(id);
            }
            ++found_count;
        }
        vTaskDelay(pdMS_TO_TICKS(2));
    }
    return ESP_OK;
}

esp_err_t Sts3215Bus::readRegister(std::uint8_t id,
                                   std::uint8_t address,
                                   std::uint8_t* data,
                                   std::size_t data_length,
                                   std::uint8_t* status_error, std::uint32_t timeout_us) {
    if (!isServoId(id) || data == nullptr || data_length == 0 ||
        data_length > 253) {
        return ESP_ERR_INVALID_ARG;
    }
    const std::uint8_t parameters[] = {
        address, static_cast<std::uint8_t>(data_length)};
    esp_err_t result = lock();
    if (result != ESP_OK) {
        return result;
    }
    result = transactForStatusUnlocked(id,
                                       kInstructionRead,
                                       parameters,
                                       sizeof(parameters),
                                       data,
                                       data_length,
                                       status_error, timeout_us);
    unlock();
    return result;
}

esp_err_t Sts3215Bus::writeRegister(std::uint8_t id,
                                    std::uint8_t address,
                                    const std::uint8_t* data,
                                    std::size_t data_length,
                                    std::uint8_t* status_error,
                                    WriteAck ack,
                                    std::uint32_t timeout_us) {
    if (status_error != nullptr) *status_error = 0;
    if (!isWritableId(id) || data == nullptr || data_length == 0 ||
        data_length > 252) {
        return ESP_ERR_INVALID_ARG;
    }
    std::array<std::uint8_t, kMaxParameterCount> parameters{};
    parameters[0] = address;
    std::memcpy(parameters.data() + 1, data, data_length);

    esp_err_t result = lock();
    if (result != ESP_OK) {
        return result;
    }
    if (id == kBroadcastId) {
        result = sendInstructionUnlocked(id, kInstructionWrite,
                                         parameters.data(), data_length + 1);
    } else {
        result = transactForStatusUnlocked(id, kInstructionWrite,
            parameters.data(), data_length + 1, nullptr, 0, status_error, timeout_us);
        if (result == ESP_ERR_TIMEOUT && ack == WriteAck::kOptional) result = ESP_OK;
    }
    unlock();
    return result;
}

esp_err_t Sts3215Bus::setTorque(std::uint8_t id, bool enabled) {
    const std::uint8_t value = enabled ? 1 : 0;
    return writeRegister(id, kAddressTorqueEnable, &value, 1);
}

esp_err_t Sts3215Bus::setTorqueAll(const std::uint8_t* ids,
                                   std::size_t id_count,
                                   bool enabled) {
    if (ids == nullptr || id_count == 0) {
        return ESP_ERR_INVALID_ARG;
    }
    esp_err_t first_error = ESP_OK;
    const std::uint8_t value = enabled ? 1 : 0;
    for (std::size_t index = 0; index < id_count; ++index) {
        // This is also the emergency-stop fallback. Drain a delayed ACK, but
        // keep trying other IDs promptly when a servo's response level is zero.
        const esp_err_t result = writeRegister(ids[index], kAddressTorqueEnable,
            &value, 1, nullptr, WriteAck::kOptional, kFallbackWriteAckTimeoutUs);
        if (first_error == ESP_OK && result != ESP_OK) {
            first_error = result;
        }
    }
    return first_error;
}

esp_err_t Sts3215Bus::emergencyStop(const std::uint8_t* ids,
                                    std::size_t id_count) {
    const auto result = syncWriteTorque(ids, id_count, false);
    if (result != ESP_OK && result != ESP_ERR_INVALID_ARG) setTorqueAll(ids, id_count, false);
    return result;
}

esp_err_t Sts3215Bus::setAcceleration(std::uint8_t id,
                                      std::uint8_t acceleration) {
    return writeRegister(id, kAddressAcceleration, &acceleration, 1);
}

esp_err_t Sts3215Bus::readPosition(std::uint8_t id,
                                   std::uint16_t& position_ticks, std::uint8_t* status_error, std::uint32_t timeout_us) {
    std::uint8_t data[2]{};
    const esp_err_t result = readRegister(id,
                                          kAddressPresentPosition,
                                          data,
                                          sizeof(data), status_error, timeout_us);
    if (result != ESP_OK) {
        return result;
    }
    const std::uint16_t position = static_cast<std::uint16_t>(data[0]) |
        (static_cast<std::uint16_t>(data[1]) << 8u);
    if (position > kPositionMax) {
        return ESP_ERR_INVALID_RESPONSE;
    }
    position_ticks = position;
    return ESP_OK;
}

esp_err_t Sts3215Bus::writePosition(std::uint8_t id,
                                    std::uint16_t position_ticks,
                                    std::uint16_t speed,
                                    std::uint16_t move_time) {
    if (position_ticks > kPositionMax) {
        return ESP_ERR_INVALID_ARG;
    }
    const std::uint8_t data[] = {
        lowByte(position_ticks), highByte(position_ticks),
        lowByte(move_time), highByte(move_time),
        lowByte(speed), highByte(speed),
    };
    return writeRegister(id, kAddressGoalPosition, data, sizeof(data));
}

esp_err_t Sts3215Bus::syncWritePositions(
    const std::uint8_t* ids,
    const std::uint16_t* position_ticks,
    std::size_t servo_count,
    std::uint16_t speed,
    std::uint16_t move_time,
    std::optional<std::uint8_t> acceleration) {
    const bool include_acceleration = acceleration.has_value();
    const std::uint8_t data_bytes = include_acceleration ? 7 : 6;
    const std::size_t max_servo_count = (kMaxParameterCount - 2) / (1 + data_bytes);
    if (ids == nullptr || position_ticks == nullptr || servo_count == 0 ||
        servo_count > max_servo_count || acceleration == 255) {
        return ESP_ERR_INVALID_ARG;
    }

    std::array<std::uint8_t, kMaxParameterCount> parameters{};
    std::size_t offset = 0;
    parameters[offset++] = include_acceleration ? kAddressAcceleration : kAddressGoalPosition;
    parameters[offset++] = data_bytes;
    for (std::size_t index = 0; index < servo_count; ++index) {
        if (!isServoId(ids[index]) || position_ticks[index] > kPositionMax) {
            return ESP_ERR_INVALID_ARG;
        }
        parameters[offset++] = ids[index];
        if (include_acceleration) {
            parameters[offset++] = *acceleration;
        }
        parameters[offset++] = lowByte(position_ticks[index]);
        parameters[offset++] = highByte(position_ticks[index]);
        parameters[offset++] = lowByte(move_time);
        parameters[offset++] = highByte(move_time);
        parameters[offset++] = lowByte(speed);
        parameters[offset++] = highByte(speed);
    }

    esp_err_t result = lock();
    if (result != ESP_OK) {
        return result;
    }
    result = sendInstructionUnlocked(kBroadcastId,
                                     kInstructionSyncWrite,
                                     parameters.data(),
                                     offset);
    unlock();
    return result;
}

esp_err_t Sts3215Bus::syncWriteGoalPositions(const std::uint8_t* ids,
    const std::uint16_t* ticks, std::size_t n) {
    std::array<std::uint8_t, protocol::kMaxPacket> packet{};
    const auto size = protocol::syncWriteGoals(ids, ticks, n, packet.data());
    if (!size) return ESP_ERR_INVALID_ARG;
    auto result = lock();
    if (result != ESP_OK) return result;
    result = sendInstructionUnlocked(kBroadcastId, 0x83, packet.data() + 5, size - 6);
    unlock(); return result;
}
esp_err_t Sts3215Bus::syncWriteTorque(const std::uint8_t* ids, std::size_t n, bool enabled) {
    std::array<std::uint8_t, protocol::kMaxPacket> packet{};
    const auto size = protocol::syncWriteTorque(ids, n, enabled, packet.data());
    if (!size) return ESP_ERR_INVALID_ARG;
    auto result = lock();
    if (result != ESP_OK) return result;
    result = sendInstructionUnlocked(kBroadcastId, 0x83, packet.data() + 5, size - 6);
    unlock(); return result;
}
esp_err_t Sts3215Bus::syncRead(const std::uint8_t* ids, std::size_t n,
    std::uint8_t addr, std::uint8_t len, std::uint8_t* out,
    esp_err_t* per_id_error, std::uint8_t* per_id_status, std::uint32_t timeout_us) {
    if (!out || !per_id_error || !per_id_status) return ESP_ERR_INVALID_ARG;
    std::array<std::uint8_t, protocol::kMaxPacket> request{};
    const auto size = protocol::syncRead(ids, n, addr, len, request.data());
    if (!size) return ESP_ERR_INVALID_ARG;
    for (std::size_t i = 0; i < n; ++i) {
        per_id_error[i] = ESP_ERR_TIMEOUT; per_id_status[i] = 0;
    }
    auto result = lock();
    if (result != ESP_OK) {
        for (std::size_t i = 0; i < n; ++i) per_id_error[i] = result;
        return result;
    }
    std::array<bool, 251> valid{};
    protocol::StatusParser parser(ids, n, len, out, per_id_status, valid.data(), request.data(), size);
    uart_flush_input(config_.uart_port);
    // Whole sync transaction (request transmission plus all responses) shares
    // one microsecond deadline; never spend the timeout again for a missing ID.
    const auto deadline = esp_timer_get_time() + (timeout_us ? timeout_us : config_.loop_timeout_us);
    const int written = uart_write_bytes(config_.uart_port, request.data(), size);
    result = written == static_cast<int>(size) ? ESP_OK : ESP_FAIL;
    while (result == ESP_OK && esp_timer_get_time() < deadline && parser.count() < n) {
        std::uint8_t bytes[64];
        const int count = uart_read_bytes(config_.uart_port, bytes, sizeof(bytes), 0);
        for (int i = 0; i < count; ++i) parser.feed(bytes[i]);
        if (count <= 0) esp_rom_delay_us(20);
    }
    for (std::size_t i = 0; i < n; ++i)
        per_id_error[i] = valid[i] ? ESP_OK : (result == ESP_OK ? ESP_ERR_TIMEOUT : result);
    unlock();
    return result != ESP_OK ? result : (parser.count() == n ? ESP_OK : ESP_ERR_TIMEOUT);
}

std::uint16_t Sts3215Bus::clampPosition(std::int32_t position_ticks) {
    if (position_ticks < static_cast<std::int32_t>(kPositionMin)) {
        return kPositionMin;
    }
    if (position_ticks > static_cast<std::int32_t>(kPositionMax)) {
        return kPositionMax;
    }
    return static_cast<std::uint16_t>(position_ticks);
}

float Sts3215Bus::ticksToDegrees(std::uint16_t position_ticks) {
    return static_cast<float>(std::min(position_ticks, kPositionMax)) *
           360.0f / 4096.0f;
}

std::uint16_t Sts3215Bus::degreesToTicks(float degrees) {
    if (!std::isfinite(degrees)) {
        return kPositionMin;
    }
    const float clamped = std::clamp(degrees, 0.0f, 360.0f);
    const auto ticks = static_cast<std::int32_t>(
        std::lround(clamped * 4096.0f / 360.0f));
    return clampPosition(ticks);
}

}  // namespace tilt::sts3215
