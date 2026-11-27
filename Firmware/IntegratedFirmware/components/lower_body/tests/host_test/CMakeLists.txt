cmake_minimum_required(VERSION 3.16)
project(lower_body_host_test CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

enable_testing()

# Compile hardware-independent sources directly; simulator-reference tests are excluded.

add_executable(test_filter
    "test_filter.cpp"
    "../../src/imu/complementary.cpp"
)
target_include_directories(test_filter PRIVATE "../../include")
add_test(NAME test_filter COMMAND test_filter)

add_executable(test_pose_test
    "test_pose_test.cpp"
)
target_include_directories(test_pose_test PRIVATE "../../include")
add_test(NAME test_pose_test COMMAND test_pose_test)

add_executable(test_wheel_body_pose
    "test_wheel_body_pose.cpp"
    "../../src/pose/BodyPoseController.cpp"
    "../../src/kinematics/kinematics.cpp"
)
target_include_directories(test_wheel_body_pose PRIVATE "../../include")
add_test(NAME test_wheel_body_pose COMMAND test_wheel_body_pose)

add_executable(test_rocking_gait
    "test_rocking_gait.cpp"
    "../../src/gait/RockingGait.cpp"
)
target_include_directories(test_rocking_gait PRIVATE "../../include")
add_test(NAME test_rocking_gait COMMAND test_rocking_gait)

add_executable(test_dcm_stepping
    "test_dcm_stepping.cpp"
    "../../src/gait/DcmStepping.cpp"
)
target_include_directories(test_dcm_stepping PRIVATE "../../include")
add_test(NAME test_dcm_stepping COMMAND test_dcm_stepping)

add_executable(test_gait_feedback
    "test_gait_feedback.cpp"
    "../../src/gait/DcmStepping.cpp"
    "../../src/gait/GaitFeedback.cpp"
)
target_include_directories(test_gait_feedback PRIVATE "../../include")
add_test(NAME test_gait_feedback COMMAND test_gait_feedback)

add_executable(test_walk_stride
    "test_walk_stride.cpp"
    "../../src/gait/DcmStepping.cpp"
    "../../src/gait/WalkStride.cpp"
    "../../src/kinematics/kinematics.cpp"
)
target_include_directories(test_walk_stride PRIVATE "../../include")
add_test(NAME test_walk_stride COMMAND test_walk_stride)

add_executable(test_reverse_rock
    "test_reverse_rock.cpp"
    "../../src/gait/DcmStepping.cpp"
    "../../src/gait/GaitFeedback.cpp"
    "../../src/gait/WalkStride.cpp"
    "../../src/kinematics/kinematics.cpp"
)
target_include_directories(test_reverse_rock PRIVATE "../../include")
add_test(NAME test_reverse_rock COMMAND test_reverse_rock)

add_executable(test_foot_space_walk
    "test_foot_space_walk.cpp"
    "../../src/gait/DcmStepping.cpp"
    "../../src/gait/GaitFeedback.cpp"
    "../../src/gait/WalkStride.cpp"
    "../../src/kinematics/kinematics.cpp"
)
target_include_directories(test_foot_space_walk PRIVATE "../../include")
add_test(NAME test_foot_space_walk COMMAND test_foot_space_walk)

# These legacy pose/gait fixtures intentionally exercise movable hip roll.
# Keep their original eight-servo calibration even in the six-servo test build.
foreach(test_name test_pose_test test_rocking_gait test_reverse_rock test_foot_space_walk)
    target_compile_options(${test_name} PRIVATE -UTILT_HIP_ROLL_FIXED -DTILT_HIP_ROLL_FIXED=0)
endforeach()

# Hardware headers and link-time bus fake are private to this target.
add_executable(test_joint_actuator
    "test_joint_actuator.cpp"
    "../../src/leg_actuator/JointActuatorGroup.cpp"
)
target_include_directories(test_joint_actuator PRIVATE "stubs" "../../include")
add_test(NAME test_joint_actuator COMMAND test_joint_actuator)

add_executable(test_lower_body_runtime
    "test_lower_body_runtime.cpp"
    "../../src/runtime/LowerBodyRuntime.cpp"
    "../../src/runtime/LowerBodyController.cpp"
    "../../src/gait/DcmStepping.cpp"
    "../../src/gait/GaitFeedback.cpp"
    "../../src/gait/WalkStride.cpp"
    "../../src/estimation/DcmEstimator.cpp"
    "../../src/estimation/CenterOfMass.cpp"
    "../../src/kinematics/kinematics.cpp"
    "../../src/leg_actuator/JointActuatorGroup.cpp"
    "../../src/imu/ImuProcessor.cpp"
    "../../src/imu/complementary.cpp"
)
target_include_directories(test_lower_body_runtime PRIVATE "stubs" "../../include")
add_test(NAME test_lower_body_runtime COMMAND test_lower_body_runtime)

add_executable(test_imu_processor
    "test_imu_processor.cpp"
    "../../src/imu/ImuProcessor.cpp"
    "../../src/imu/complementary.cpp"
)
target_include_directories(test_imu_processor PRIVATE "../../include")
add_test(NAME test_imu_processor COMMAND test_imu_processor)

add_executable(test_lower_body_controller
    "test_lower_body_controller.cpp"
    "../../src/runtime/LowerBodyController.cpp"
    "../../src/gait/DcmStepping.cpp"
    "../../src/gait/GaitFeedback.cpp"
    "../../src/gait/WalkStride.cpp"
    "../../src/estimation/DcmEstimator.cpp"
    "../../src/estimation/CenterOfMass.cpp"
    "../../src/kinematics/kinematics.cpp"
)
target_include_directories(test_lower_body_controller PRIVATE "../../include")
add_test(NAME test_lower_body_controller COMMAND test_lower_body_controller)

add_executable(test_timing_experiment
    "test_timing_experiment.cpp"
    "../tilt_rock/main/TimingExperiment.cpp"
)
target_include_directories(test_timing_experiment PRIVATE "stubs" "../../include")
find_package(Python3 COMPONENTS Interpreter REQUIRED)
add_test(NAME test_control_timing_analysis
    COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/test_control_timing_analysis.py" "$<TARGET_FILE:test_timing_experiment>")

add_executable(test_sts3215_protocol test_sts3215_protocol.cpp)
target_include_directories(test_sts3215_protocol PRIVATE "../../include")
add_test(NAME test_sts3215_protocol COMMAND test_sts3215_protocol)

add_executable(test_sts3215_bus test_sts3215_bus.cpp
    "../../src/leg_actuator/Sts3215Bus.cpp"
    "../../src/leg_actuator/JointActuatorGroup.cpp")
target_include_directories(test_sts3215_bus PRIVATE "stubs" "../../include")
add_test(NAME test_sts3215_bus COMMAND test_sts3215_bus)

# Additive locomotion extraction: existing test targets and source lists are unchanged.
add_library(locomotion_logic STATIC
    "../../src/locomotion/RockingStepper.cpp"
    "../../src/locomotion/WalkSupervisor.cpp"
    "../../src/gait/SagittalBalance.cpp"
    "../../src/diagnostics/TaggedLog.cpp")
target_include_directories(locomotion_logic PUBLIC "../../include")
target_compile_options(locomotion_logic PRIVATE -Wall -Wextra -Werror)

add_executable(test_rocking_stepper test_rocking_stepper.cpp "../../src/kinematics/kinematics.cpp")
target_link_libraries(test_rocking_stepper PRIVATE locomotion_logic)
add_test(NAME test_rocking_stepper COMMAND test_rocking_stepper
    "${CMAKE_CURRENT_SOURCE_DIR}/data/golden_stride0.csv"
    "${CMAKE_CURRENT_SOURCE_DIR}/data/golden_stride15.csv")
add_executable(test_walk_supervisor test_walk_supervisor.cpp "../../src/gait/DcmStepping.cpp")
target_link_libraries(test_walk_supervisor PRIVATE locomotion_logic)
add_test(NAME test_walk_supervisor COMMAND test_walk_supervisor
    "${CMAKE_CURRENT_SOURCE_DIR}/data/golden_stride0.csv"
    "${CMAKE_CURRENT_SOURCE_DIR}/data/golden_stride15.csv")
add_executable(test_sagittal_balance test_sagittal_balance.cpp)
target_link_libraries(test_sagittal_balance PRIVATE locomotion_logic)
add_test(NAME test_sagittal_balance COMMAND test_sagittal_balance)
find_package(Threads REQUIRED)
add_executable(test_diagnostic_log test_diagnostic_log.cpp)
target_link_libraries(test_diagnostic_log PRIVATE locomotion_logic Threads::Threads)
add_test(NAME test_diagnostic_log COMMAND test_diagnostic_log)
add_executable(test_imu_read_stats test_imu_read_stats.cpp)
target_link_libraries(test_imu_read_stats PRIVATE locomotion_logic)
add_test(NAME test_imu_read_stats COMMAND test_imu_read_stats)
add_executable(test_tagged_log test_tagged_log.cpp)
target_link_libraries(test_tagged_log PRIVATE locomotion_logic)
add_test(NAME test_tagged_log COMMAND test_tagged_log)

add_library(locomotion_hardware_host STATIC
    "../../src/locomotion/LocomotionRuntime.cpp"
    "../../src/locomotion/LocomotionConsole.cpp"
    "../../src/runtime/LowerBodyRuntime.cpp"
    "../../src/runtime/LowerBodyController.cpp"
    "../../src/gait/DcmStepping.cpp"
    "../../src/gait/GaitFeedback.cpp"
    "../../src/gait/WalkStride.cpp"
    "../../src/estimation/DcmEstimator.cpp"
    "../../src/estimation/CenterOfMass.cpp"
    "../../src/kinematics/kinematics.cpp"
    "../../src/leg_actuator/JointActuatorGroup.cpp"
    "../../src/imu/ImuProcessor.cpp"
    "../../src/imu/complementary.cpp")
target_include_directories(locomotion_hardware_host PUBLIC "locomotion" "stubs" "../../include")
target_compile_options(locomotion_hardware_host PRIVATE -Wall -Wextra -Werror)
target_link_libraries(locomotion_hardware_host PUBLIC locomotion_logic)
foreach(test_name test_locomotion_runtime test_locomotion_console)
    add_executable(${test_name} "${test_name}.cpp")
    target_link_libraries(${test_name} PRIVATE locomotion_hardware_host)
    target_compile_options(${test_name} PRIVATE -Wall -Wextra -Werror)
    add_test(NAME ${test_name} COMMAND ${test_name})
endforeach()
# Keep assertions active even if a caller configures an optimized host build.
foreach(test_name test_rocking_stepper test_walk_supervisor test_sagittal_balance test_diagnostic_log
                  test_imu_read_stats test_tagged_log test_locomotion_runtime test_locomotion_console)
    target_compile_options(${test_name} PRIVATE -Wall -Wextra -Werror -UNDEBUG)
    set_tests_properties(${test_name} PROPERTIES TIMEOUT 30)
endforeach()

add_executable(test_robot_mode_machine test_robot_mode_machine.cpp
    "../../src/locomotion/RobotModeMachine.cpp")
target_include_directories(test_robot_mode_machine PRIVATE "../../include")
target_compile_options(test_robot_mode_machine PRIVATE -Wall -Wextra -Werror -UNDEBUG)
add_test(NAME test_robot_mode_machine COMMAND test_robot_mode_machine)

add_executable(test_lower_body_service test_lower_body_service.cpp
    "../../src/locomotion/LowerBodyService.cpp" "../../src/locomotion/RobotModeMachine.cpp")
target_include_directories(test_lower_body_service BEFORE PRIVATE "service_stubs")
target_link_libraries(test_lower_body_service PRIVATE locomotion_hardware_host)
target_compile_options(test_lower_body_service PRIVATE -Wall -Wextra -Werror -UNDEBUG)
add_test(NAME test_lower_body_service COMMAND test_lower_body_service)
set_tests_properties(test_lower_body_service PROPERTIES TIMEOUT 30)
