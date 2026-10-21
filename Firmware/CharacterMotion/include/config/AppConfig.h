#pragma once

#include <Arduino.h>

namespace AppConfig {

// 양파카 기준 좌우 귀 (GPIO 4는 왼쪽, GPIO 5는 오른쪽)
constexpr uint8_t LEFT_EAR_PIN = 4;
constexpr uint8_t RIGHT_EAR_PIN = 5;

// 양쪽 팔: 어깨 관절과 그 아래 팔 관절
constexpr bool ARM_SERVOS_ENABLED = true;
// 자동 모션은 어깨 서보 0~180도, 팔 관절 서보 20~155도 범위를 사용합니다.
constexpr bool ARM_AUTO_MOTION_ENABLED = true;
constexpr uint8_t LEFT_SHOULDER_PIN = 6;
constexpr uint8_t LEFT_ARM_PIN = 7;
constexpr uint8_t RIGHT_SHOULDER_PIN = 15;
constexpr uint8_t RIGHT_ARM_PIN = 16;
// GPIO 7/16 팔 관절 서보의 출력 범위. 어깨 GPIO 6/15는 0~180도를 사용한다.
constexpr uint8_t ARM_SERVO_MIN_ANGLE = 20;
constexpr uint8_t ARM_SERVO_CENTER_ANGLE = 90;
constexpr uint8_t ARM_SERVO_MAX_ANGLE = 155;
constexpr uint8_t SERVO_MAX_ANGLE = 180;
constexpr int SHOULDER_SERVO_MIN_US = 500;
constexpr int SHOULDER_SERVO_MAX_US = 2400;

// 공통 서보 설정
constexpr int SERVO_MIN_US = 500;
constexpr int SERVO_MAX_US = 2400;

constexpr uint8_t MIN_SAFE_ANGLE = 10;
constexpr uint8_t MAX_SAFE_ANGLE = 170;

// Ear Idle 움직임 간격
constexpr unsigned long EAR_IDLE_MIN_INTERVAL_MS = 2000;
constexpr unsigned long EAR_IDLE_MAX_INTERVAL_MS = 5000;

}
