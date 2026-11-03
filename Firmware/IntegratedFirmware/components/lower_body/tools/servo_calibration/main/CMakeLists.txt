idf_component_register(
    SRCS "main.cpp"
    INCLUDE_DIRS "."
    PRIV_REQUIRES
        lower_body
        esp_driver_usb_serial_jtag
        nvs_flash
        esp_timer
        freertos
)
