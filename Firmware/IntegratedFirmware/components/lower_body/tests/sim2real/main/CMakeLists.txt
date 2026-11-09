idf_component_register(
    SRCS "main.cpp" "RockingStepper.cpp"
    INCLUDE_DIRS "."
    PRIV_REQUIRES
        lower_body
        esp_driver_usb_serial_jtag
        vfs
        esp_timer
        freertos
)
