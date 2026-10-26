idf_component_register(
    SRCS "main.cpp"
    INCLUDE_DIRS "."
    PRIV_REQUIRES
        ble_controller
        character_motion
        freertos
        log
)
