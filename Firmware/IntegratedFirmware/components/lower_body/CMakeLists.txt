idf_component_register(
    SRCS
        "src/locomotion/RobotModeMachine.cpp"
        "src/locomotion/LowerBodyService.cpp"
        "src/locomotion/RockingStepper.cpp"
        "src/locomotion/WalkSupervisor.cpp"
        "src/locomotion/LocomotionRuntime.cpp"
        "src/locomotion/LocomotionConsole.cpp"
        "src/diagnostics/TaggedLog.cpp"
        "src/leg_actuator/Sts3215Bus.cpp"
        "src/leg_actuator/JointActuatorGroup.cpp"
        "src/motor_driver/Tb6612Driver.cpp"
        "src/runtime/LowerBodyRuntime.cpp"
        "src/runtime/LowerBodyController.cpp"
        "src/imu/ImuProcessor.cpp"
        "src/imu/mpu6050.cpp"
        "src/imu/complementary.cpp"
        "src/kinematics/kinematics.cpp"
        "src/pose/BodyPoseController.cpp"
        "src/pose/BootStand.cpp"
        "src/gait/RockingGait.cpp"
        "src/gait/DcmStepping.cpp"
        "src/gait/GaitFeedback.cpp"
        "src/gait/WalkStride.cpp"
        "src/estimation/CenterOfMass.cpp"
        "src/estimation/DcmEstimator.cpp"

    INCLUDE_DIRS "include"

    REQUIRES
        esp_driver_gpio
        esp_driver_uart
        esp_driver_mcpwm
        esp_driver_i2c
        freertos
        esp_timer
        log
)
