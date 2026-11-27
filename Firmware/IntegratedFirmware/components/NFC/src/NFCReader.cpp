#include "NFCReader.h"
#include "NFCProtocol.h"
#include <cstring>
#include <cstdio>
#include "esp_log.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

namespace {
constexpr char TAG[] = "NFC";
constexpr int ioTimeoutMs = 30;
constexpr int64_t releaseUs = 400000, pollUs = 80000;
// Longer than the 8.5 s Dance the app triggers per tag, plus BLE round trip.
constexpr int64_t recognitionCooldownUs = 9000000;
void logBytes(const char* stage, const uint8_t* bytes, size_t size) {
    char hex[64 * 3 + 1]{};
    const size_t count = size < 64 ? size : 64;
    for (size_t i = 0; i < count; ++i) {
        std::snprintf(hex + i * 3, sizeof(hex) - i * 3, "%02X ", bytes[i]);
    }
    ESP_LOGD(TAG, "%s (%u bytes): %s", stage, static_cast<unsigned>(size), hex);
}
}
NFCReader::~NFCReader() { end(); }
void NFCReader::end() {
    if (device_) i2c_master_bus_rm_device(device_);
    device_ = nullptr; initialized_ = held_ = available_ = false;
}
bool NFCReader::readFrame(uint8_t* buffer, size_t size, int timeoutMs, bool retryNack) {
    const int64_t started = esp_timer_get_time();
    const int64_t deadline = started + int64_t(timeoutMs)*1000;
    unsigned retries = 0;
    while (esp_timer_get_time() < deadline) {
        // Read status and frame in one transaction. STOP after a ready status
        // can consume the pending frame before a second receive starts.
        error_ = i2c_master_receive(device_, buffer, size, ioTimeoutMs);
        if (error_ != ESP_OK) {
            // ESP-IDF can report a read NACK as INVALID_RESPONSE while the ACK
            // frame is pending. Retry the receive without sending the command again.
            const bool retryable = error_ == ESP_ERR_INVALID_STATE || error_ == ESP_ERR_TIMEOUT ||
                                   (retryNack && error_ == ESP_ERR_INVALID_RESPONSE);
            if (retryable && retries < 3 && esp_timer_get_time() + 10000 < deadline) {
                ++retries;
                vTaskDelay(pdMS_TO_TICKS(10));
                continue;
            }
            ESP_LOGD(TAG, "Status read failed: %s", esp_err_to_name(error_));
            return false;
        }
        if (buffer[0] & 1) {
            return true;
        }
        vTaskDelay(pdMS_TO_TICKS(10));
    }
    error_ = ESP_ERR_TIMEOUT;
    ESP_LOGD(TAG, "Waiting for ready status timed out after %d ms", timeoutMs);
    return false;
}
bool NFCReader::command(const uint8_t* payload, size_t size, uint8_t* response, size_t& responseSize) {
    if (!device_ || !payload || size == 0 || size > 32) { error_ = ESP_ERR_INVALID_ARG; return false; }
    uint8_t frame[40] = {0,0,0xFF};
    frame[3] = uint8_t(size+1); frame[4] = uint8_t(0-frame[3]); frame[5] = 0xD4;
    uint8_t sum = 0xD4;
    for (size_t i=0; i<size; ++i) { frame[6+i] = payload[i]; sum += payload[i]; }
    frame[6+size] = uint8_t(0-sum); frame[7+size] = 0;
    const bool diagnostic = !initialized_;
    if (diagnostic) logBytes("TX command frame", frame, size + 8);
    error_ = i2c_master_transmit(device_, frame, size+8, ioTimeoutMs);
    if (diagnostic || error_ != ESP_OK) ESP_LOGD(TAG, "Command 0x%02X transmit: %s", payload[0], esp_err_to_name(error_));
    if (error_ != ESP_OK) return false;
    uint8_t ack[7]{};
    constexpr uint8_t expected[] = {1,0,0,0xFF,0,0xFF,0};
    if (!readFrame(ack,sizeof(ack),100,true) || std::memcmp(ack,expected,sizeof(ack)) != 0) {
        if (error_ == ESP_OK) error_ = ESP_ERR_INVALID_RESPONSE;
        ESP_LOGD(TAG, "Command 0x%02X ACK failed: %s (buffer may be partial)", payload[0], esp_err_to_name(error_));
        logBytes("ACK buffer", ack, sizeof(ack));
        return false;
    }
    if (diagnostic) logBytes("ACK received", ack, sizeof(ack));
    uint8_t raw[64]{};
    if (!readFrame(raw,sizeof(raw),300)) {
        ESP_LOGD(TAG, "Command 0x%02X response read failed: %s (buffer may be partial)", payload[0], esp_err_to_name(error_));
        logBytes("Response buffer", raw, sizeof(raw));
        return false;
    }
    if (diagnostic) logBytes("Response received", raw, sizeof(raw));
    const size_t length = raw[4];
    if (raw[1] || raw[2] || raw[3] != 0xFF || uint8_t(raw[4]+raw[5]) != 0 ||
        length < 2 || length+8 > sizeof(raw) || raw[6] != 0xD5 || raw[7] != uint8_t(payload[0]+1)) {
        ESP_LOGD(TAG, "Command 0x%02X response header/length invalid", payload[0]);
        error_ = ESP_ERR_INVALID_RESPONSE; return false;
    }
    uint8_t checksum = 0;
    for (size_t i=6; i<=6+length; ++i) checksum += raw[i];
    if (checksum || raw[7+length] != 0 || length-2 > responseSize) {
        ESP_LOGD(TAG, "Command 0x%02X checksum/postamble/capacity invalid", payload[0]);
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
    ESP_LOGD(TAG, "Register PN532 address 0x24 at 100 kHz: %s", esp_err_to_name(error_));
    if (error_ != ESP_OK) {
        ESP_LOGE(TAG, "PN532 registration failed: %s", esp_err_to_name(error_));
        return false;
    }
    // Allow power-up before the first command. PN532 must already be in I2C mode.
    vTaskDelay(pdMS_TO_TICKS(100));
    uint8_t result[32]{}; size_t size = sizeof(result);
    const uint8_t version[] = {0x02};
    ESP_LOGD(TAG, "Initialization: GetFirmwareVersion (0x02)");
    bool ok = command(version,sizeof(version),result,size) && size == 4 && result[0] == 0x32;
    ESP_LOGD(TAG, "GetFirmwareVersion: %s, payload length=%u, chip=0x%02X", ok ? "OK" : "FAILED", static_cast<unsigned>(size), result[0]);
    const uint8_t sam[] = {0x14,0x01,0x14,0x01}; size = sizeof(result);
    if (ok) {
        ESP_LOGD(TAG, "Initialization: SAMConfig (0x14)");
        ok = command(sam,sizeof(sam),result,size);
    }
    // Finite passive activation retries: no tag returns an explicit zero-target response.
    const uint8_t retry[] = {0x32,0x05,0xFF,0x01,0x00}; size = sizeof(result);
    if (ok) {
        ESP_LOGD(TAG, "Initialization: RFConfiguration retries (0x32)");
        ok = command(retry,sizeof(retry),result,size);
    }
    if (!ok) {
        const auto saved = error_ == ESP_OK ? ESP_ERR_INVALID_RESPONSE : error_;
        end(); error_ = saved; ESP_LOGE(TAG,"PN532 initialization failed: %s",esp_err_to_name(error_));
        return false;
    }
    initialized_ = true; lastPoll_ = 0;
    ESP_LOGD(TAG,"PN532 ready on borrowed I2C bus, address 0x24"); return true;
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
    nextRecognitionAt_ = observed + recognitionCooldownUs;
    std::memcpy(heldUID_.data(),response+6,7); held_ = true;
    event_.uid = heldUID_; event_.sequence = ++sequence_; available_ = true;
    ESP_LOGI(TAG, "Trigger recognized: UID=%02X:%02X:%02X:%02X:%02X:%02X:%02X sequence=%lu",
             unsigned(event_.uid[0]), unsigned(event_.uid[1]), unsigned(event_.uid[2]),
             unsigned(event_.uid[3]), unsigned(event_.uid[4]), unsigned(event_.uid[5]),
             unsigned(event_.uid[6]), static_cast<unsigned long>(event_.sequence));
}
bool NFCReader::poll(Event& event) {
    if (!available_) return false;
    event = event_; available_ = false; return true;
}
