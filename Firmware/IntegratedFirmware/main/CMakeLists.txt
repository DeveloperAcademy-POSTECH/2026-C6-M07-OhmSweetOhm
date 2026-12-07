idf_component_register(
    SRCS "main.cpp"
    INCLUDE_DIRS "."
    PRIV_REQUIRES
        NFC
        ble_controller
        character_motion
        phone_attachment
        lower_body
        esp_driver_usb_serial_jtag
        freertos
        log
)
