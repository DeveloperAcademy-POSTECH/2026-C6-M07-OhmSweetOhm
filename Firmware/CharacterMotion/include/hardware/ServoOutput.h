#pragma once

#include <Arduino.h>

// ESP32Servo의 ESP32-S3 MCPWM 핀 연결은 타이머 1에도 타이머 0 신호를
// 사용하여 GPIO 7이 귀 서보 신호를 따라갑니다. LEDC 채널을 따로 할당합니다.
class ServoOutput {
public:
    void setPeriodHertz(uint16_t frequencyHz);
    int attach(uint8_t pin, int minPulseUs, int maxPulseUs);
    bool attached() const;
    void write(int angle);

private:
    static constexpr uint8_t RESOLUTION_BITS = 14;
    static constexpr uint8_t CHANNEL_COUNT = 8;
    static uint8_t nextChannel;

    uint8_t channel = 0;
    uint8_t attachedPin = 0;
    uint16_t frequencyHz = 50;
    int minPulseUs = 500;
    int maxPulseUs = 2400;
    bool isAttached = false;
};
