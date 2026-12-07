#pragma once
#include <cstdint>
using ledc_mode_t=int; using ledc_timer_t=int; using ledc_channel_t=int;
constexpr int LEDC_LOW_SPEED_MODE=0, LEDC_TIMER_0=0, LEDC_TIMER_14_BIT=14, LEDC_AUTO_CLK=0, LEDC_SLEEP_MODE_NO_ALIVE_NO_PD=0;
struct ledc_timer_config_t { int speed_mode,duty_resolution,timer_num; unsigned freq_hz; int clk_cfg; };
struct ledc_channel_config_t { int gpio_num,speed_mode,channel,timer_sel; unsigned duty,hpoint; int sleep_mode; };
int ledc_timer_config(const ledc_timer_config_t*);
int ledc_channel_config(const ledc_channel_config_t*);
int ledc_set_duty(int,int,std::uint32_t);
int ledc_update_duty(int,int);
int ledc_stop(int,int,unsigned);
