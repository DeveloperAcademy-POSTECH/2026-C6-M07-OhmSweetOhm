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
    ESP_LOGI("I2C_SCAN", "Scanning 7-bit addresses 0x08..0x77; expected PN532=0x24, MPU6050=0x68/0x69");
    unsigned found = 0, errors = 0;
    for (uint16_t address = 0x08; address <= 0x77; ++address) {
        const esp_err_t result = i2c_master_probe(bus, address, 30);
        if (result == ESP_OK) {
            ++found;
            ESP_LOGI("I2C_SCAN", "ACK at 0x%02X", static_cast<unsigned>(address));
        } else if (result != ESP_ERR_NOT_FOUND) {
            ++errors;
            ESP_LOGW("I2C_SCAN", "0x%02X: %s", static_cast<unsigned>(address), esp_err_to_name(result));
        }
        if (address == 0x24 || address == 0x68 || address == 0x69) {
            ESP_LOGI("I2C_SCAN", "Expected address 0x%02X: %s", static_cast<unsigned>(address), esp_err_to_name(result));
        }
        vTaskDelay(1);
    }
    ESP_LOGI("I2C_SCAN", "Scan complete: %u responding addresses, %u bus errors", found, errors);
}

void sensorTask(void*) {
    i2c_master_bus_handle_t bus = nullptr;
    bool ownsBus = false;
    esp_err_t result = i2c_master_get_bus_handle(I2C_NUM_0, &bus);
    if (result != ESP_OK) {
        i2c_master_bus_config_t config{};
        config.i2c_port = I2C_NUM_0;
        config.sda_io_num = GPIO_NUM_8;
        config.scl_io_num = GPIO_NUM_10;
        config.clk_source = I2C_CLK_SRC_DEFAULT;
        config.glitch_ignore_cnt = 7;
        config.flags.enable_internal_pullup = true;
        result = i2c_new_master_bus(&config, &bus);
        ownsBus = result == ESP_OK;
    }
    if (result == ESP_OK) {
        ESP_LOGI("I2C_SCAN", "%s I2C0 bus%s", ownsBus ? "Created" : "Borrowed",
                 ownsBus ? " on SDA GPIO8 / SCL GPIO10" : "; using existing pin configuration");
        vTaskDelay(pdMS_TO_TICKS(100));
        scanBus(bus);
        // Scope guarantees the borrowed device is removed before deleting an owned bus.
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
        ESP_LOGE("NFC", "I2C initialization failed: %s", esp_err_to_name(result));
    }
    if (ownsBus) i2c_del_master_bus(bus);
    // Keep expiry processing alive even if the sensor fails after a tag notification.
    while (true) { suspended.store(suspendRequested.load()); NFCBridge::tick(); vTaskDelay(pdMS_TO_TICKS(50)); }
}
}
bool NFCBridge::start() {
    return xTaskCreate(sensorTask, "nfc_reader", 4096, nullptr, 1, nullptr) == pdPASS;
}

int64_t NFCBridge::nowMs() { return esp_timer_get_time() / 1000; }

void NFCBridge::setSuspended(bool value) { suspendRequested.store(value); }
bool NFCBridge::isSuspended() { return suspended.load(); }
