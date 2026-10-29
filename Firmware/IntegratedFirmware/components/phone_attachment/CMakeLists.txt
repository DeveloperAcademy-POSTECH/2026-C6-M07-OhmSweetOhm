idf_component_register(
    SRCS "src/PhoneAttachmentSensor.cpp"
    INCLUDE_DIRS "include"
    REQUIRES
        esp_driver_gpio
        esp_timer
        log
)
