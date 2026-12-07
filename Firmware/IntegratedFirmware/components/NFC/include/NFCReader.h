#pragma once
#include <array>
#include <cstdint>
#include "driver/i2c_master.h"
#include "esp_err.h"

/// PN532 in I2C mode. Single-task ownership; call update on a dedicated sensor task.
/// Borrow an existing new-driver bus to share with the IMU (address 0x68).
class NFCReader {
public:
    struct Event { std::array<uint8_t,7> uid{}; uint32_t sequence = 0; };
    NFCReader() = default;
    ~NFCReader();
    NFCReader(const NFCReader&) = delete;
    NFCReader& operator=(const NFCReader&) = delete;
    bool begin(i2c_master_bus_handle_t bus);
    void end();
    void update();
    bool poll(Event& event);
    bool isInitialized() const { return device_ != nullptr && initialized_; }
    esp_err_t lastError() const { return error_; }
private:
    bool command(const uint8_t* payload, size_t size, uint8_t* response, size_t& responseSize);
    bool readFrame(uint8_t* buffer, size_t size, int timeoutMs, bool retryNack = false);
    i2c_master_dev_handle_t device_ = nullptr;
    bool initialized_ = false, held_ = false, available_ = false;
    std::array<uint8_t,7> heldUID_{};
    int64_t lastSeen_ = 0, lastPoll_ = 0;
    int64_t nextRecognitionAt_ = 0;
    uint32_t sequence_ = 0;
    Event event_{};
    esp_err_t error_ = ESP_OK;
};
