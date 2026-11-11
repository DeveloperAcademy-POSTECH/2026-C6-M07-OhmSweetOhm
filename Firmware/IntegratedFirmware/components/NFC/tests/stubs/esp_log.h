#pragma once
inline unsigned nfcTestVisibleLogs = 0;
inline void nfcTestLog(const char*, const char*, ...) { ++nfcTestVisibleLogs; }
inline void nfcTestDebugLog(const char*, const char*, ...) {}
#define ESP_LOGD(tag, ...) nfcTestDebugLog(tag, __VA_ARGS__)
#define ESP_LOGI(tag, ...) nfcTestLog(tag, __VA_ARGS__)
#define ESP_LOGW(tag, ...) nfcTestLog(tag, __VA_ARGS__)
#define ESP_LOGE(tag, ...) nfcTestLog(tag, __VA_ARGS__)
