#pragma once
#include <cstddef>
#include "freertos/FreeRTOS.h"
struct SilQueue;
using QueueHandle_t=SilQueue*;
QueueHandle_t xQueueCreate(UBaseType_t,UBaseType_t);
BaseType_t xQueueSend(QueueHandle_t,const void*,TickType_t);
BaseType_t xQueueReceive(QueueHandle_t,void*,TickType_t);
BaseType_t xQueueOverwrite(QueueHandle_t,const void*);
BaseType_t xQueueReset(QueueHandle_t);
void vQueueDelete(QueueHandle_t);
UBaseType_t uxQueueMessagesWaiting(QueueHandle_t);
