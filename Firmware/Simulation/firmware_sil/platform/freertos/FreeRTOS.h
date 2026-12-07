#pragma once
#include <cstdint>
#include <mutex>
using TickType_t=std::uint32_t;
using BaseType_t=int;
using UBaseType_t=unsigned;
using portMUX_TYPE=std::recursive_mutex;
#define portMUX_INITIALIZER_UNLOCKED {}
#define portENTER_CRITICAL(m) (m)->lock()
#define portEXIT_CRITICAL(m) (m)->unlock()
#define portENTER_CRITICAL_SAFE(m) portENTER_CRITICAL(m)
#define portEXIT_CRITICAL_SAFE(m) portEXIT_CRITICAL(m)
#define pdTRUE 1
#define pdFALSE 0
#define pdPASS 1
#define pdFAIL 0
#define portMAX_DELAY UINT32_MAX
#define portTICK_PERIOD_MS 10
#define pdMS_TO_TICKS(ms) (static_cast<TickType_t>(ms)/10)
