idf_component_register(
    SRCS
        "main.cpp"
        "CharacterController.cpp"
        "ble/OSOBLEController.cpp"
        "ble/OSOBLEControllerV4.cpp"
        "ble/OSOBinaryProtocolV1.cpp"
        "arm/ArmCalibration.cpp"
        "arm/ArmController.cpp"
        "arm/ArmMotion.cpp"
        "arm/ArmPose.cpp"
        "core/MotionEasing.cpp"
        "ear/EarCalibration.cpp"
        "ear/EarController.cpp"
        "ear/EarMotion.cpp"
        "ear/EarPose.cpp"
        "hardware/ServoOutput.cpp"
    INCLUDE_DIRS "../include"
    REQUIRES arduino esp_driver_gpio esp_netif
)
