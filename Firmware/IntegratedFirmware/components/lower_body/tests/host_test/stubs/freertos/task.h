#pragma once
#include "freertos/FreeRTOS.h"
void vTaskDelay(TickType_t ticks);
using TaskHandle_t = void*;
inline constexpr int pdTRUE = 1;
inline constexpr TickType_t portMAX_DELAY = 0xffffffffu;
TaskHandle_t xTaskGetCurrentTaskHandle();
void xTaskNotifyGive(TaskHandle_t);
std::uint32_t ulTaskNotifyTake(int clear, TickType_t wait);
