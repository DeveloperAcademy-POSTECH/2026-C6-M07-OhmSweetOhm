#pragma once  
// 이건 뭐임?
// 헤더가 중복 include 되는것을 방지

#include <cstdint>

#include "leg_stand/JointCalibration.h"

namespace tilt {


inline constexpr float THIGH_LENGTH_MM = 68.0f;
inline constexpr float CALF_LENGTH_MM = 70.431f;  // Knee pitch axis -> ankle pitch axis.
// Perpendicular distance from the ankle pitch axis to the foot-pad contact
// plane. The temporary FK/IK model places its sole reference directly below
// the ankle axis by this amount when the sole is flat.
inline constexpr float FOOT_LENGTH_MM = 22.9f;
inline constexpr float Y_HIP_MM = 13.0f;            // 몸통 중심 → H (hip roll·pitch 축 교차점)
inline constexpr float HIP_LEG_OFFSET_Y_MM = 41.875f; // H → 다리 중심면 (왼다리 +, 오른다리 −)

// Sole pitch relative to the torso when every leg pitch joint (hip, knee, ankle) is 0.
// mk.2 + ankle: 0 — the leg is straight and the sole is flat (servo_tool HOME, 2026-10-13).
// sole pitch = ANKLE_FIXED_RAD + hip_pitch + knee_pitch + ankle_pitch  (0 = flat, + = toes down)
// (mk.2 without the ankle had a fixed bracket here: -20 deg.)
inline constexpr float ANKLE_FIXED_RAD = 0.0f * DEG2RAD;

// The knee bracket contributes this fixed mechanical offset to the calf.
inline constexpr float KNEE_OFFSET_RAD = +0.0f * DEG2RAD;

// mk.1에 있던 yaw 관절 전용 ik 파라미터. roll 에선 불필요
inline constexpr float YAW_SINGULARITY_EPS_MM = 1.0f; // 얜 뭐지?

inline constexpr int IMU_I2C_PORT = 0;
inline constexpr int IMU_SDA_PIN = 8;
inline constexpr int IMU_SCL_PIN = 10;
inline constexpr std::uint8_t IMU_I2C_ADDR = 0x68;
inline constexpr float IMU_FILTER_ALPHA = 0.98f;
inline constexpr std::uint32_t IMU_SAMPLE_PERIOD_MS = 10;

// Hip-pitch axis -> sole contact plane at ZERO_POSE_RAD, derived from the
// current 68 / 70.431 / 22.9 mm temporary kinematic model (L/R mean).
inline constexpr float ZERO_POSE_HEIGHT_MM = 152.982f;

}  // namespace tilt
