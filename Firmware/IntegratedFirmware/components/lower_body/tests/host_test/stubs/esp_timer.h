#pragma once
#include <cstdint>
std::int64_t esp_timer_get_time();
#include "esp_err.h"
using esp_timer_handle_t = void*;
struct esp_timer_create_args_t {
    void (*callback)(void*) = nullptr;
    void* arg = nullptr;
    const char* name = nullptr;
};
esp_err_t esp_timer_create(const esp_timer_create_args_t*, esp_timer_handle_t*);
bool esp_timer_is_active(esp_timer_handle_t);
esp_err_t esp_timer_stop(esp_timer_handle_t);
esp_err_t esp_timer_start_periodic_at(esp_timer_handle_t, std::uint64_t, std::uint64_t);
