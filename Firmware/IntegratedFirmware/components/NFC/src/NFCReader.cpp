#include "NFCReader.h"
#include "NFCProtocol.h"
#include <cstring>
#include "esp_log.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

namespace {
constexpr char TAG[] = "NFC";
constexpr int ioTimeoutMs = 30;
constexpr int64_t releaseUs = 400000, pollUs = 80000;
}
NFCReader::~NFCReader() { end(); }
void NFCReader::end() {
    if (device_) i2c_master_bus_rm_device(device_);
    device_ = nullptr; initialized_ = held_ = available_ = false;
}
bool NFCReader::readFrame(uint8_t* buffer, size_t size, int timeoutMs) {
    const int64_t deadline = esp_timer_get_time() + int64_t(timeoutMs)*1000;
    while (esp_timer_get_time() < deadline) {
        uint8_t status = 0;
        error_ = i2c_master_receive(device_, &status, 1, ioTimeoutMs);
        if (error_ != ESP_OK) return false;
        if (status & 1) {
            error_ = i2c_master_receive(device_, buffer, size, ioTimeoutMs);
            return error_ == ESP_OK && buffer[0] == 1;
        }
        vTaskDelay(pdMS_TO_TICKS(10));
    }
    error_ = ESP_ERR_TIMEOUT; return false;
}
bool NFCReader::command(const uint8_t* payload, size_t size, uint8_t* response, size_t& responseSize) {
    if (!device_ || !payload || size == 0 || size > 32) { error_ = ESP_ERR_INVALID_ARG; return false; }
    uint8_t frame[40] = {0,0,0xFF};
    frame[3] = uint8_t(size+1); frame[4] = uint8_t(0-frame[3]); frame[5] = 0xD4;
    uint8_t sum = 0xD4;
    for (size_t i=0; i<size; ++i) { frame[6+i] = payload[i]; sum += payload[i]; }
    frame[6+size] = uint8_t(0-sum); frame[7+size] = 0;
    error_ = i2c_master_transmit(device_, frame, size+8, ioTimeoutMs);
    if (error_ != ESP_OK) return false;
    uint8_t ack[7]{};
    constexpr uint8_t expected[] = {1,0,0,0xFF,0,0xFF,0};
    if (!readFrame(ack,sizeof(ack),100) || std::memcmp(ack,expected,sizeof(ack)) != 0) {
        if (error_ == ESP_OK) error_ = ESP_ERR_INVALID_RESPONSE;
        return false;
    }
    uint8_t raw[64]{};
    if (!readFrame(raw,sizeof(raw),300)) return false;
    const size_t length = raw[4];
    if (raw[1] || raw[2] || raw[3] != 0xFF || uint8_t(raw[4]+raw[5]) != 0 ||
        length < 2 || length+8 > sizeof(raw) || raw[6] != 0xD5 || raw[7] != uint8_t(payload[0]+1)) {
        error_ = ESP_ERR_INVALID_RESPONSE; return false;
    }
    uint8_t checksum = 0;
    for (size_t i=6; i<=6+length; ++i) checksum += raw[i];
    if (checksum || raw[7+length] != 0 || length-2 > responseSize) {
        error_ = ESP_ERR_INVALID_RESPONSE; return false;
    }
    responseSize = length-2;
    std::memcpy(response,raw+8,responseSize);
    return true;
}
bool NFCReader::begin(i2c_master_bus_handle_t bus) {
    end();
    if (!bus) { error_ = ESP_ERR_INVALID_ARG; return false; }
    i2c_device_config_t config{};
    config.dev_addr_length = I2C_ADDR_BIT_LEN_7;
    config.device_address = 0x24; config.scl_speed_hz = 100000;
    error_ = i2c_master_bus_add_device(bus,&config,&device_);
    if (error_ != ESP_OK) return false;
    // Allow power-up before the first command. PN532 must already be in I2C mode.
    vTaskDelay(pdMS_TO_TICKS(100));
    uint8_t result[32]{}; size_t size = sizeof(result);
    const uint8_t version[] = {0x02};
    bool ok = command(version,sizeof(version),result,size) && size == 4 && result[0] == 0x32;
    const uint8_t sam[] = {0x14,0x01,0x14,0x01}; size = sizeof(result);
    if (ok) ok = command(sam,sizeof(sam),result,size);
    // Finite passive activation retries: no tag returns an explicit zero-target response.
    const uint8_t retry[] = {0x32,0x05,0xFF,0x01,0x00}; size = sizeof(result);
    if (ok) ok = command(retry,sizeof(retry),result,size);
    if (!ok) {
        const auto saved = error_ == ESP_OK ? ESP_ERR_INVALID_RESPONSE : error_;
        end(); error_ = saved; ESP_LOGE(TAG,"PN532 initialization failed: %s",esp_err_to_name(error_));
        return false;
    }
    initialized_ = true; lastPoll_ = 0;
    ESP_LOGI(TAG,"PN532 ready on borrowed I2C bus, address 0x24"); return true;
}
void NFCReader::update() {
    if (!initialized_ || available_) return;
    const auto now = esp_timer_get_time();
    if (now-lastPoll_ < pollUs) return;
    lastPoll_ = now;
    uint8_t response[32]{}; size_t size = sizeof(response);
    const uint8_t scan[] = {0x4A,0x01,0x00};
    if (!command(scan,sizeof(scan),response,size)) {
        // I/O failures are NOT evidence that the tag was removed.
        initialized_ = false;
        ESP_LOGW(TAG,"PN532 read failed; reinitialize explicitly: %s",esp_err_to_name(error_));
        return;
    }
    const auto observed = esp_timer_get_time();
    if (size == 1 && response[0] == 0) {
        if (held_ && observed-lastSeen_ >= releaseUs) held_ = false;
        return;
    }
    // NbTg, Tg, SENS_RES[2], SEL_RES, UIDLength, UID[7].
    if (size < 13 || response[0] != 1 || response[5] != 7 || !NFCProtocol::isCarrot(response+6,7)) return;
    lastSeen_ = observed;
    if (held_ && std::memcmp(heldUID_.data(),response+6,7) == 0) return;
    if (observed < nextRecognitionAt_) return;
    nextRecognitionAt_ = observed + 5000000;
    std::memcpy(heldUID_.data(),response+6,7); held_ = true;
    event_.uid = heldUID_; event_.sequence = ++sequence_; available_ = true;
}
bool NFCReader::poll(Event& event) {
    if (!available_) return false;
    event = event_; available_ = false; return true;
}
