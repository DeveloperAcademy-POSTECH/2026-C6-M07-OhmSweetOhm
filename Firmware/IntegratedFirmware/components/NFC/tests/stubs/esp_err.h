#pragma once
using esp_err_t = int;
constexpr esp_err_t ESP_OK=0, ESP_ERR_INVALID_ARG=1, ESP_ERR_TIMEOUT=2, ESP_ERR_INVALID_RESPONSE=3;
constexpr esp_err_t ESP_ERR_INVALID_STATE=4;
inline const char* esp_err_to_name(esp_err_t) { return "mock"; }
