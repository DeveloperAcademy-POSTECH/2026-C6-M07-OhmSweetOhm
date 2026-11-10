#pragma once

#include <stdint.h>

// ESP-IDF LEDC 채널을 각 서보에 할당하고 공용 50Hz 타이머를 사용합니다.
class ServoOutput {
public:
    void setPeriodHertz(uint16_t frequencyHz);
    int attach(uint8_t pin, int minPulseUs, int maxPulseUs);
    bool attached() const;
    void write(int angle);
    void release();
    bool released() const { return isReleased; }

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
    bool isReleased = false;
};
