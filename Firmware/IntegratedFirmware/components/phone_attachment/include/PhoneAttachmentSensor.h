#pragma once

#include <stdint.h>

#include "driver/gpio.h"

class PhoneAttachmentSensor {
public:
    enum class State {
        DETACHED,
        ATTACHED,
    };

    explicit PhoneAttachmentSensor(gpio_num_t gpio = GPIO_NUM_18);

    bool begin();
    void update();

    State getState() const;
    bool isAttached() const;
    bool isInitialized() const;

private:
    static constexpr int64_t DEBOUNCE_TIME_US = 100 * 1000;

    State readState() const;

    gpio_num_t gpio_;
    State stableState_ = State::DETACHED;
    State candidateState_ = State::DETACHED;
    int64_t candidateSinceUs_ = 0;
    bool initialized_ = false;
};
