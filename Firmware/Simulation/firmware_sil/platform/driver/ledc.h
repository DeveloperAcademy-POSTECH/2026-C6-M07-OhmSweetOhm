#pragma once
#include <cstdint>
#include "esp_err.h"
using ledc_mode_t=int; using ledc_timer_t=int; using ledc_channel_t=int;
constexpr int LEDC_LOW_SPEED_MODE=0,LEDC_TIMER_0=0,LEDC_TIMER_14_BIT=14,LEDC_AUTO_CLK=0,LEDC_SLEEP_MODE_NO_ALIVE_NO_PD=0;
struct ledc_timer_config_t { int speed_mode=0,duty_resolution=14,timer_num=0; unsigned freq_hz=50; int clk_cfg=0; };
struct ledc_channel_config_t { int gpio_num=0,speed_mode=0,channel=0,timer_sel=0; unsigned duty=0,hpoint=0; int sleep_mode=0; };
esp_err_t ledc_timer_config(const ledc_timer_config_t*);
esp_err_t ledc_channel_config(const ledc_channel_config_t*);
esp_err_t ledc_set_duty(ledc_mode_t,ledc_channel_t,std::uint32_t);
esp_err_t ledc_update_duty(ledc_mode_t,ledc_channel_t);
esp_err_t ledc_stop(ledc_mode_t,ledc_channel_t,std::uint32_t);
