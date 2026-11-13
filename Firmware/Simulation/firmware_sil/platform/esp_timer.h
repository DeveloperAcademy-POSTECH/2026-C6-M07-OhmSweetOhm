#pragma once
#include <cstdint>
#include "esp_err.h"
std::int64_t esp_timer_get_time();
struct SilTimer;
using esp_timer_handle_t=SilTimer*;
struct esp_timer_create_args_t { void (*callback)(void*)=nullptr; void* arg=nullptr; int dispatch_method=0; const char* name="timer"; bool skip_unhandled_events=false; };
constexpr int ESP_TIMER_TASK=0;
esp_err_t esp_timer_create(const esp_timer_create_args_t*,esp_timer_handle_t*);
esp_err_t esp_timer_start_periodic(esp_timer_handle_t,std::uint64_t);
esp_err_t esp_timer_start_once(esp_timer_handle_t,std::uint64_t);
esp_err_t esp_timer_stop(esp_timer_handle_t);
esp_err_t esp_timer_delete(esp_timer_handle_t);
