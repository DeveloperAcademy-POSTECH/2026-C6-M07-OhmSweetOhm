#pragma once
#include "freertos/FreeRTOS.h"
struct SilTask;
using TaskHandle_t=SilTask*;
using TaskFunction_t=void(*)(void*);
BaseType_t xTaskCreate(TaskFunction_t,const char*,std::uint32_t,void*,UBaseType_t,TaskHandle_t*);
BaseType_t xTaskCreatePinnedToCore(TaskFunction_t,const char*,std::uint32_t,void*,UBaseType_t,TaskHandle_t*,BaseType_t);
void vTaskDelay(TickType_t);
void vTaskDelayUntil(TickType_t*,TickType_t);
TickType_t xTaskGetTickCount();
void vTaskDelete(TaskHandle_t);
TaskHandle_t xTaskGetCurrentTaskHandle();
const char* pcTaskGetName(TaskHandle_t);
void xTaskNotifyGive(TaskHandle_t);
std::uint32_t ulTaskNotifyTake(BaseType_t,TickType_t);
