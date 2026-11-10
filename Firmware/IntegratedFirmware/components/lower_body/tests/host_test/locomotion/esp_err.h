#pragma once
#include "../stubs/esp_err.h"
inline const char* esp_err_to_name(esp_err_t error) {
    switch (error) {
        case ESP_OK: return "ESP_OK";
        case ESP_FAIL: return "ESP_FAIL";
        case ESP_ERR_INVALID_STATE: return "ESP_ERR_INVALID_STATE";
        case ESP_ERR_TIMEOUT: return "ESP_ERR_TIMEOUT";
        case ESP_ERR_INVALID_ARG: return "ESP_ERR_INVALID_ARG";
        default: return "UNKNOWN ERROR";
    }
}
