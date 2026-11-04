idf_component_register(
    SRCS
        "src/motor_driver/Tb6612Driver.cpp"
        "src/imu/mpu6050.cpp"
        "src/imu/complementary.cpp"
        "src/kinematics/kinematics.cpp"
        "src/pose/BodyPoseController.cpp"
        "src/gait/RockingGait.cpp"
        "src/gait/DcmStepping.cpp"
        "src/gait/GaitFeedback.cpp"
        "src/gait/WalkStride.cpp"
        "src/estimation/CenterOfMass.cpp"
        "src/estimation/DcmEstimator.cpp"

    INCLUDE_DIRS "include"

    REQUIRES
        leg_stand
        esp_driver_gpio
        esp_driver_uart
        esp_driver_mcpwm
        esp_driver_i2c
        freertos
)
