#pragma once
#include "freertos/FreeRTOS.h"
void vTaskDelay(TickType_t);
void vTaskDelayUntil(TickType_t*, TickType_t);
TickType_t xTaskGetTickCount();
int xTaskCreatePinnedToCore(void (*)(void*), const char*, unsigned, void*, unsigned, TaskHandle_t*, int);
