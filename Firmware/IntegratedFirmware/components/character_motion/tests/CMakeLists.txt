cmake_minimum_required(VERSION 3.16)
project(character_motion_host CXX)
set(CMAKE_CXX_STANDARD 17)
enable_testing()
add_executable(upper_body_checks UpperBodyChecks.cpp
    ../src/hardware/ServoOutput.cpp ../src/core/SystemTime.cpp ../src/core/MotionEasing.cpp
    ../src/ear/EarController.cpp ../src/ear/EarMotion.cpp ../src/ear/EarPose.cpp ../src/ear/EarCalibration.cpp
    ../src/arm/ArmController.cpp ../src/arm/ArmMotion.cpp ../src/arm/ArmPose.cpp ../src/arm/ArmCalibration.cpp
    ../src/head_pitch/HeadPitchController.cpp ../src/head_pitch/HeadPitchMotion.cpp)
target_include_directories(upper_body_checks PRIVATE stubs ../include)
target_compile_options(upper_body_checks PRIVATE -Wall -Wextra -Werror -UNDEBUG)
add_test(NAME upper_body_checks COMMAND upper_body_checks)
