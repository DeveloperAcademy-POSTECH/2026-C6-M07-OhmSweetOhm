#pragma once
#include "../../stubs/driver/i2c_master.h"
constexpr int I2C_NUM_0=0, GPIO_NUM_8=8, GPIO_NUM_10=10, I2C_CLK_SRC_DEFAULT=0;
struct i2c_master_bus_config_t {
    int i2c_port=0,sda_io_num=0,scl_io_num=0,clk_source=0,glitch_ignore_cnt=0;
    struct { bool enable_internal_pullup=false; } flags;
};
esp_err_t i2c_master_get_bus_handle(int,i2c_master_bus_handle_t*);
esp_err_t i2c_new_master_bus(const i2c_master_bus_config_t*,i2c_master_bus_handle_t*);
esp_err_t i2c_del_master_bus(i2c_master_bus_handle_t);
esp_err_t i2c_master_probe(i2c_master_bus_handle_t,unsigned,int);
