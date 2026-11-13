#pragma once
#include <cstdint>
using TickType_t = std::uint32_t;
using TaskHandle_t = void*;
using portMUX_TYPE = int;
#define portMUX_INITIALIZER_UNLOCKED 0
#define portENTER_CRITICAL(mux) ((void)(mux))
#define portEXIT_CRITICAL(mux) ((void)(mux))
#define pdMS_TO_TICKS(ms) ((ms)/10)
#define pdPASS 1
#define pdTRUE 1
