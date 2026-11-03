#include "NFCBridge.h"
#include "NFCReader.h"
#include "esp_timer.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

namespace {
void sensorTask(void*) {
    i2c_master_bus_handle_t bus = nullptr;
    bool ownsBus = false;
    esp_err_t result = i2c_master_get_bus_handle(I2C_NUM_0, &bus);
    if (result != ESP_OK) {
        i2c_master_bus_config_t config{};
        config.i2c_port = I2C_NUM_0;
        config.sda_io_num = GPIO_NUM_8;
        config.scl_io_num = GPIO_NUM_9;
        config.clk_source = I2C_CLK_SRC_DEFAULT;
        config.glitch_ignore_cnt = 7;
        config.flags.enable_internal_pullup = true;
        result = i2c_new_master_bus(&config, &bus);
        ownsBus = result == ESP_OK;
    }
    if (result == ESP_OK) {
        // Scope guarantees the borrowed device is removed before deleting an owned bus.
        NFCReader reader;
        if (reader.begin(bus)) {
            while (reader.isInitialized()) {
                const auto generation = NFCBridge::generation();
                reader.update();
                NFCReader::Event event;
                if (reader.poll(event) && generation != 0 && generation == NFCBridge::generation()) {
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
    while (true) { NFCBridge::tick(); vTaskDelay(pdMS_TO_TICKS(50)); }
}
}
bool NFCBridge::start() {
    return xTaskCreate(sensorTask, "nfc_reader", 4096, nullptr, 1, nullptr) == pdPASS;
}

int64_t NFCBridge::nowMs() { return esp_timer_get_time() / 1000; }
