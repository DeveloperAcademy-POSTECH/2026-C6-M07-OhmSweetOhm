#pragma once

#include <Arduino.h>

namespace AppConfig {

constexpr uint8_t LEFT_SERVO_PIN = 4;
constexpr uint8_t RIGHT_SERVO_PIN = 5;

constexpr int SERVO_MIN_US = 500;
constexpr int SERVO_MAX_US = 2400;

constexpr uint8_t LEFT_NEUTRAL_ANGLE = 60;
constexpr uint8_t RIGHT_NEUTRAL_ANGLE = 120;

constexpr uint8_t MIN_SAFE_ANGLE = 10;
constexpr uint8_t MAX_SAFE_ANGLE = 170;

constexpr unsigned long IDLE_MIN_INTERVAL_MS = 2000;
constexpr unsigned long IDLE_MAX_INTERVAL_MS = 5000;

}