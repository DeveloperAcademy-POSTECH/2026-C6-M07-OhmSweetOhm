#include "hardware/ServoOutput.h"
#include "config/AppConfig.h"
#include <esp_arduino_version.h>

uint8_t ServoOutput::nextChannel = 0;

void ServoOutput::setPeriodHertz(uint16_t frequency) {
    if (!isAttached && frequency > 0) {
        frequencyHz = frequency;
    }
}

int ServoOutput::attach(uint8_t pin, int minimumUs, int maximumUs) {
    if (isAttached) {
        return channel;
    }

    if (nextChannel >= CHANNEL_COUNT || minimumUs >= maximumUs) {
        Serial.printf("Servo GPIO%u: invalid channel or pulse range\n", pin);
        return -1;
    }

    const uint8_t assignedChannel = nextChannel;
#if ESP_ARDUINO_VERSION_MAJOR >= 3
    if (!ledcAttachChannel(pin, frequencyHz, RESOLUTION_BITS, assignedChannel)) {
#else
    if (ledcSetup(assignedChannel, frequencyHz, RESOLUTION_BITS) == 0) {
#endif
        Serial.printf("Servo GPIO%u: LEDC setup failed\n", pin);
        return -1;
    }

#if ESP_ARDUINO_VERSION_MAJOR < 3
    ledcAttachPin(pin, assignedChannel);
#endif
    channel = assignedChannel;
    attachedPin = pin;
    minPulseUs = minimumUs;
    maxPulseUs = maximumUs;
    isAttached = true;
    ++nextChannel;

    Serial.printf("Servo GPIO%u: LEDC channel %u\n", pin, channel);
    return channel;
}

bool ServoOutput::attached() const {
    return isAttached;
}

void ServoOutput::write(int angle) {
    if (!isAttached) {
        return;
    }

    const bool isArmJoint = attachedPin == AppConfig::LEFT_ARM_PIN ||
        attachedPin == AppConfig::RIGHT_ARM_PIN;
    const int minimumAngle = isArmJoint
        ? AppConfig::ARM_SERVO_MIN_ANGLE
        : 0;
    const int maximumAngle = isArmJoint
        ? AppConfig::ARM_SERVO_MAX_ANGLE
        : AppConfig::SERVO_MAX_ANGLE;
    const int safeAngle = constrain(
        angle, minimumAngle, maximumAngle
    );
    const uint32_t pulseUs = minPulseUs +
        (static_cast<uint32_t>(maxPulseUs - minPulseUs) * safeAngle + 90) / 180;
    const uint32_t duty =
        (static_cast<uint64_t>(pulseUs) * frequencyHz *
            (1UL << RESOLUTION_BITS) + 500000) / 1000000;

#if ESP_ARDUINO_VERSION_MAJOR >= 3
    ledcWriteChannel(channel, duty);
#else
    ledcWrite(channel, duty);
#endif
}
