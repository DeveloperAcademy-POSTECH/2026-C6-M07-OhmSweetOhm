idf_component_register(
    SRCS
        "src/BLEController.cpp"
        "src/BinaryProtocolV1.cpp"

    INCLUDE_DIRS "include"

    REQUIRES
        freertos

    PRIV_REQUIRES
        bt
        log
        nvs_flash
)
