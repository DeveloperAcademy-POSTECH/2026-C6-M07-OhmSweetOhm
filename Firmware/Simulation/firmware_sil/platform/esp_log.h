#pragma once
void sil_log(int,const char*,const char*,...) __attribute__((format(printf,3,4)));
#define ESP_LOGE(tag,...) sil_log(0,tag,__VA_ARGS__)
#define ESP_LOGW(tag,...) sil_log(1,tag,__VA_ARGS__)
#define ESP_LOGI(tag,...) sil_log(2,tag,__VA_ARGS__)
#define ESP_LOGD(tag,...) sil_log(3,tag,__VA_ARGS__)
#define ESP_LOGV(tag,...) sil_log(4,tag,__VA_ARGS__)
