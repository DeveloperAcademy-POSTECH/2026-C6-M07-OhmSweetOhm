#include "NFCBridge.h"
#include <atomic>
#include "NFCReader.h"
#include "esp_timer.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

namespace {
std::atomic<bool> suspendRequested{false}, suspended{false};
void scanBus(i2c_master_bus_handle_t bus) {
    ESP_LOGD("I2C_SCAN", "Scanning 7-bit addresses 0x08..0x77; expected PN532=0x24, MPU6050=0x68/0x69");
    unsigned found = 0, errors = 0;
    for (uint16_t address = 0x08; address <= 0x77; ++address) {
        const esp_err_t result = i2c_master_probe(bus, address, 30);
        if (result == ESP_OK) {
            ++found;
            ESP_LOGD("I2C_SCAN", "ACK at 0x%02X", static_cast<unsigned>(address));
        } else if (result != ESP_ERR_NOT_FOUND) {
            ++errors;
            ESP_LOGD("I2C_SCAN", "0x%02X: %s", static_cast<unsigned>(address), esp_err_to_name(result));
        }
        if (address == 0x24 || address == 0x68 || address == 0x69) {
            ESP_LOGD("I2C_SCAN", "Expected address 0x%02X: %s", static_cast<unsigned>(address), esp_err_to_name(result));
        }
        vTaskDelay(1);
    }
    ESP_LOGD("I2C_SCAN", "Scan complete: %u responding addresses, %u bus errors", found, errors);
}

void sensorTask(void* arg) {
    const auto bus = static_cast<i2c_master_bus_handle_t>(arg);
    if (bus) {
        ESP_LOGD("NFC", "Using shared I2C0 bus");
        vTaskDelay(pdMS_TO_TICKS(100));
        scanBus(bus);
        NFCReader reader;
        if (reader.begin(bus)) {
            while (reader.isInitialized()) {
                if (suspendRequested.load()) {
                    suspended.store(true);
                    NFCBridge::tick(); vTaskDelay(pdMS_TO_TICKS(10)); continue;
                }
                suspended.store(false);
                const auto generation = NFCBridge::generation();
                reader.update();
                NFCReader::Event event;
                if (reader.poll(event) && !suspendRequested.load() && generation != 0 && generation == NFCBridge::generation()) {
                    NFCBridge::postTag({event.uid, event.sequence}, generation);
                }
                NFCBridge::tick();
                vTaskDelay(pdMS_TO_TICKS(10));
            }
        }
    } else {
        ESP_LOGE("NFC", "Shared I2C0 bus unavailable");
    }
    // Keep expiry processing alive even if the sensor fails after a tag notification.
    while (true) { suspended.store(suspendRequested.load()); NFCBridge::tick(); vTaskDelay(pdMS_TO_TICKS(50)); }
}
}
bool NFCBridge::start(i2c_master_bus_t* bus) {
    return xTaskCreate(sensorTask, "nfc_reader", 4096, bus, 1, nullptr) == pdPASS;
}

int64_t NFCBridge::nowMs() { return esp_timer_get_time() / 1000; }

void NFCBridge::setSuspended(bool value) { suspendRequested.store(value); }
bool NFCBridge::isSuspended() { return suspended.load(); }
