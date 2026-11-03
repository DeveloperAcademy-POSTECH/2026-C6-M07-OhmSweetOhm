idf_component_register(
    SRCS "src/NFCReader.cpp" "src/NFCBridge.cpp"
    INCLUDE_DIRS "include"
    REQUIRES esp_driver_i2c esp_timer freertos log
)
