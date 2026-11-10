#pragma once
#include "freertos/FreeRTOS.h"
void vTaskDelay(int);
constexpr int pdPASS=1;
int xTaskCreate(void(*)(void*),const char*,unsigned,void*,unsigned,void*);
