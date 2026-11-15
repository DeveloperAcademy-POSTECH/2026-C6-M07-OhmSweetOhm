#pragma once

#include <stdint.h>

namespace AppConfig {

// BLE 액션 14의 목표 걸음 수와 보폭. 정상 종료 시 0mm 마무리 걸음이 추가된다.
constexpr uint16_t WALK_ACTION_STEPS = 60;
constexpr float WALK_ACTION_STRIDE_MM = 10.0f;
constexpr uint8_t WALK_ACTION_SHOULDER_DEG = 120;
constexpr uint8_t WALK_ACTION_ARM_SPREAD_DEG = 20;

// 양파카 기준 좌우 귀 (GPIO 4는 왼쪽, GPIO 5는 오른쪽)
constexpr uint8_t LEFT_EAR_PIN = 4;
constexpr uint8_t RIGHT_EAR_PIN = 5;
// 귀는 Perked를 논리 0도로 두고, 기구상 최저점인 110도까지만 사용한다.
constexpr uint8_t EAR_LOGICAL_MIN_ANGLE = 0;
constexpr uint8_t EAR_LOGICAL_NEUTRAL_ANGLE = 58;
constexpr uint8_t EAR_LOGICAL_MAX_ANGLE = 110;
constexpr uint8_t EAR_SERVO_MIRROR_ANGLE = 180;
constexpr uint8_t LEFT_EAR_SERVO_MIN_ANGLE = EAR_LOGICAL_MIN_ANGLE;
constexpr uint8_t LEFT_EAR_SERVO_MAX_ANGLE = EAR_LOGICAL_MAX_ANGLE;
constexpr uint8_t RIGHT_EAR_SERVO_MIN_ANGLE =
    EAR_SERVO_MIRROR_ANGLE - EAR_LOGICAL_MAX_ANGLE;
constexpr uint8_t RIGHT_EAR_SERVO_MAX_ANGLE =
    EAR_SERVO_MIRROR_ANGLE - EAR_LOGICAL_MIN_ANGLE;
constexpr bool LEFT_EAR_MIRRORED = false;
constexpr bool RIGHT_EAR_MIRRORED = true;

static_assert(LEFT_EAR_SERVO_MAX_ANGLE == 110);
static_assert(RIGHT_EAR_SERVO_MIN_ANGLE == 70);

// 자동 모션은 어깨 서보 0~180도를 사용합니다.
// 팔 관절은 90도에서 아래를 향하며 좌우 거울 방향으로 각각 60도 움직입니다.
constexpr bool ARM_AUTO_MOTION_ENABLED = true;
constexpr uint8_t LEFT_SHOULDER_PIN = 6;
constexpr uint8_t LEFT_ARM_PIN = 7;
constexpr uint8_t RIGHT_SHOULDER_PIN = 15;
constexpr uint8_t RIGHT_ARM_PIN = 16;
// GPIO 7 왼팔: 90도(아래)에서 30도(최대) 방향으로 움직인다.
constexpr uint8_t LEFT_ARM_SERVO_MIN_ANGLE = 30;
constexpr uint8_t LEFT_ARM_SERVO_CENTER_ANGLE = 60;
constexpr uint8_t LEFT_ARM_SERVO_MAX_ANGLE = 90; 

// GPIO 16 오른팔: 90도(아래)에서 150도(최대) 방향으로 움직인다.
constexpr uint8_t RIGHT_ARM_SERVO_MIN_ANGLE = 90;
constexpr uint8_t RIGHT_ARM_SERVO_CENTER_ANGLE = 120;
constexpr uint8_t RIGHT_ARM_SERVO_MAX_ANGLE = 150;

constexpr uint8_t SHOULDER_SERVO_CENTER_ANGLE = 90;
constexpr uint8_t SERVO_MAX_ANGLE = 180;
constexpr int SHOULDER_SERVO_MIN_US = 500;
constexpr int SHOULDER_SERVO_MAX_US = 2400;

// 목 피치 MG996R: 95도 정렬 기준으로 -10도 ~ +11도만 사용
constexpr uint8_t HEAD_PITCH_PIN = 9;
constexpr uint8_t HEAD_PITCH_CENTER_ANGLE = 95;
constexpr int8_t HEAD_PITCH_MIN_OFFSET = -10;
constexpr int8_t HEAD_PITCH_MAX_OFFSET = 11;
constexpr int HEAD_PITCH_SERVO_MIN_US = 500;
constexpr int HEAD_PITCH_SERVO_MAX_US = 2500;

// 공통 서보 설정
constexpr int SERVO_MIN_US = 500;
constexpr int SERVO_MAX_US = 2400;

// Ear Idle 움직임 간격
constexpr unsigned long EAR_IDLE_MIN_INTERVAL_MS = 2000;
constexpr unsigned long EAR_IDLE_MAX_INTERVAL_MS = 5000;

}
