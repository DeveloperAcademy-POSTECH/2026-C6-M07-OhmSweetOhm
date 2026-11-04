cmake_minimum_required(VERSION 3.16)
project(lower_body_host_test CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

enable_testing()

include_directories("../../../leg_stand/include")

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
