idf_component_register(
    SRCS
        "src/core/SystemTime.cpp"
        "src/CharacterController.cpp"
        "src/core/MotionEasing.cpp"

        "src/ear/EarCalibration.cpp"
        "src/ear/EarController.cpp"
        "src/ear/EarMotion.cpp"
        "src/ear/EarPose.cpp"

        "src/arm/ArmCalibration.cpp"
        "src/arm/ArmController.cpp"
        "src/arm/ArmMotion.cpp"
        "src/arm/ArmPose.cpp"

        "src/head_pitch/HeadPitchController.cpp"
        "src/head_pitch/HeadPitchMotion.cpp"

        "src/leg/LegController.cpp"
        "src/leg/LegMotion.cpp"

        "src/hardware/ServoOutput.cpp"

    INCLUDE_DIRS "include"

    REQUIRES lower_body

    PRIV_REQUIRES
        esp_timer
        esp_driver_ledc
        esp_driver_gpio
        log
        esp_hw_support
)
