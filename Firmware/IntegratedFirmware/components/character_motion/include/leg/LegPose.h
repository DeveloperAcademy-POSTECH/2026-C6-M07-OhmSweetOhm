#pragma once

#include "pose/JointMap.h"

// 하체 관절의 논리 각도(rad). 순서는 lower_body의 JointIndex를 따른다.
using LegPose = tilt::pose::JointArray;

namespace LegPoses {

// 부팅 시 사용하는 역방향 서기 자세와 동일하다.
inline constexpr LegPose Neutral = {
    tilt::ZERO_POSE_RAD[tilt::L_HIP_ROLL],
    -tilt::ZERO_POSE_RAD[tilt::L_HIP_PITCH],
    -tilt::ZERO_POSE_RAD[tilt::L_KNEE_PITCH],
    -tilt::ZERO_POSE_RAD[tilt::L_ANKLE_PITCH],
    tilt::ZERO_POSE_RAD[tilt::R_HIP_ROLL],
    -tilt::ZERO_POSE_RAD[tilt::R_HIP_PITCH],
    -tilt::ZERO_POSE_RAD[tilt::R_KNEE_PITCH],
    -tilt::ZERO_POSE_RAD[tilt::R_ANKLE_PITCH],
};

// 양쪽 무릎을 깊게 굽히되 고관절·발목을 함께 움직여 발바닥 각도를 유지한다.
inline constexpr LegPose Disappointed = [] {
    LegPose pose = Neutral;
    for (int leg = 0; leg < 2; ++leg) {
        pose[tilt::jointIndex(leg, 1)] += 20.0f * tilt::DEG2RAD;
        pose[tilt::jointIndex(leg, 2)] -= 40.0f * tilt::DEG2RAD;
        pose[tilt::jointIndex(leg, 3)] += 20.0f * tilt::DEG2RAD;
    }
    return pose;
}();

// Both feet stay planted while hips, knees and ankles make a small bounce.
inline constexpr LegPose DanceDown = [] {
    LegPose pose = Neutral;
    for (int leg = 0; leg < 2; ++leg) {
        pose[tilt::jointIndex(leg, 1)] += 2.0f * tilt::DEG2RAD;
        pose[tilt::jointIndex(leg, 2)] -= 4.0f * tilt::DEG2RAD;
        pose[tilt::jointIndex(leg, 3)] += 2.0f * tilt::DEG2RAD;
    }
    return pose;
}();

// HOME과 같은 0도 자세로 양쪽 무릎을 끝까지 편다.
inline constexpr LegPose Surprised{};

}  // LegPoses 네임스페이스
