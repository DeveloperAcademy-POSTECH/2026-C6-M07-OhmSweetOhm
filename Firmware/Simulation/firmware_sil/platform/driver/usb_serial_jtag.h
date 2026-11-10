#pragma once
#include <cstddef>
#include "esp_err.h"
#include "freertos/FreeRTOS.h"
struct usb_serial_jtag_driver_config_t { unsigned tx_buffer_size=256,rx_buffer_size=256; };
#define USB_SERIAL_JTAG_DRIVER_CONFIG_DEFAULT() usb_serial_jtag_driver_config_t{}
esp_err_t usb_serial_jtag_driver_install(const usb_serial_jtag_driver_config_t*);
int usb_serial_jtag_read_bytes(void*,std::size_t,TickType_t);
int usb_serial_jtag_write_bytes(const void*,std::size_t,TickType_t);
