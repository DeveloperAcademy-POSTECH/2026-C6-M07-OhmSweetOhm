idf_component_register(
    SRCS
        "src/BLEController.cpp"
        "src/BinaryProtocolV1.cpp"

    INCLUDE_DIRS "include"

    REQUIRES
        bt
        freertos

    PRIV_REQUIRES
        log
        nvs_flash
)
