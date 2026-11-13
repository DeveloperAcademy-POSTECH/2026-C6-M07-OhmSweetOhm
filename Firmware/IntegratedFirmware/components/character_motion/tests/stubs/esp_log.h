#pragma once
template<class... Args> void ignoreLog(const char*,const char*,Args...) {}
#define ESP_LOGI(...) ignoreLog(__VA_ARGS__)
#define ESP_LOGW(...) ignoreLog(__VA_ARGS__)
#define ESP_LOGE(...) ignoreLog(__VA_ARGS__)
