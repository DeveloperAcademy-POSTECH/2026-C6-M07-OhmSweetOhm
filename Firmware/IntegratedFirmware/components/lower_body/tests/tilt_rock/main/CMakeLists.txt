idf_component_register(
    SRCS "main.cpp" "TimingExperiment.cpp"
    INCLUDE_DIRS "."
    PRIV_REQUIRES
        lower_body
        esp_driver_usb_serial_jtag
        esp_timer
        freertos
)
