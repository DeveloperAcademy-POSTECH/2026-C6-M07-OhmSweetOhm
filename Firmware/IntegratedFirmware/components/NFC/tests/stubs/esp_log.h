#pragma once
inline void nfcTestLog(const char*, const char*, ...) {}
#define ESP_LOGI(tag, ...) nfcTestLog(tag, __VA_ARGS__)
#define ESP_LOGW(tag, ...) nfcTestLog(tag, __VA_ARGS__)
#define ESP_LOGE(tag, ...) nfcTestLog(tag, __VA_ARGS__)
