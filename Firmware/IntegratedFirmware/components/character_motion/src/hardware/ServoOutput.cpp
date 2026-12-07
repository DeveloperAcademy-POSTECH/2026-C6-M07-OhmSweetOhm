#include "hardware/ServoOutput.h"
#include "config/AppConfig.h"

#include <algorithm>

#include "driver/ledc.h"
#include "esp_err.h"
#include "esp_log.h"

namespace {

constexpr char TAG[] = "ServoOutput";
constexpr ledc_mode_t SPEED_MODE = LEDC_LOW_SPEED_MODE;
constexpr ledc_timer_t TIMER = LEDC_TIMER_0;

bool timerConfigured = false;
uint16_t timerFrequencyHz = 0;

}  // namespace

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
        ESP_LOGE(
            TAG,
            "GPIO%u: invalid channel or pulse range",
            static_cast<unsigned int>(pin)
        );
        return -1;
    }

    if (!timerConfigured) {
        ledc_timer_config_t timerConfig {};
        timerConfig.speed_mode = SPEED_MODE;
        timerConfig.duty_resolution = LEDC_TIMER_14_BIT;
        timerConfig.timer_num = TIMER;
        timerConfig.freq_hz = frequencyHz;
        timerConfig.clk_cfg = LEDC_AUTO_CLK;

        const esp_err_t result = ledc_timer_config(&timerConfig);
        if (result != ESP_OK) {
            ESP_LOGE(
                TAG,
                "LEDC timer setup failed: %s",
                esp_err_to_name(result)
            );
            return -1;
        }

        timerConfigured = true;
        timerFrequencyHz = frequencyHz;
    } else if (frequencyHz != timerFrequencyHz) {
        ESP_LOGE(
            TAG,
            "GPIO%u: frequency %u Hz does not match timer frequency %u Hz",
            static_cast<unsigned int>(pin),
            static_cast<unsigned int>(frequencyHz),
            static_cast<unsigned int>(timerFrequencyHz)
        );
        return -1;
    }

    const uint8_t assignedChannel = nextChannel;
    ledc_channel_config_t channelConfig {};
    channelConfig.gpio_num = pin;
    channelConfig.speed_mode = SPEED_MODE;
    channelConfig.channel = static_cast<ledc_channel_t>(assignedChannel);
    channelConfig.timer_sel = TIMER;
    channelConfig.duty = 0;
    channelConfig.hpoint = 0;
    channelConfig.sleep_mode = LEDC_SLEEP_MODE_NO_ALIVE_NO_PD;

    const esp_err_t result = ledc_channel_config(&channelConfig);
    if (result != ESP_OK) {
        ESP_LOGE(
            TAG,
            "GPIO%u: LEDC channel setup failed: %s",
            static_cast<unsigned int>(pin),
            esp_err_to_name(result)
        );
        return -1;
    }

    channel = assignedChannel;
    attachedPin = pin;
    minPulseUs = minimumUs;
    maxPulseUs = maximumUs;
    isAttached = true;
    ++nextChannel;

    ESP_LOGI(
        TAG,
        "GPIO%u: LEDC channel %u",
        static_cast<unsigned int>(pin),
        static_cast<unsigned int>(channel)
    );
    return channel;
}

bool ServoOutput::attached() const {
    return isAttached;
}

bool ServoOutput::write(int angle) {
    if (!isAttached) {
        return false;
    }

    int minimumAngle = 0;
    int maximumAngle = AppConfig::SERVO_MAX_ANGLE;
    if (attachedPin == AppConfig::LEFT_ARM_PIN) {
        minimumAngle = AppConfig::LEFT_ARM_SERVO_MIN_ANGLE;
        maximumAngle = AppConfig::LEFT_ARM_SERVO_MAX_ANGLE;
    } else if (attachedPin == AppConfig::RIGHT_ARM_PIN) {
        minimumAngle = AppConfig::RIGHT_ARM_SERVO_MIN_ANGLE;
        maximumAngle = AppConfig::RIGHT_ARM_SERVO_MAX_ANGLE;
    } else if (attachedPin == AppConfig::HEAD_PITCH_PIN) {
        minimumAngle = static_cast<int>(AppConfig::HEAD_PITCH_CENTER_ANGLE) +
            static_cast<int>(AppConfig::HEAD_PITCH_MIN_OFFSET);
        maximumAngle = static_cast<int>(AppConfig::HEAD_PITCH_CENTER_ANGLE) +
            static_cast<int>(AppConfig::HEAD_PITCH_MAX_OFFSET);
    }
    const int safeAngle = std::clamp(
        angle,
        minimumAngle,
        maximumAngle
    );
    const uint32_t pulseUs = minPulseUs +
        (static_cast<uint32_t>(maxPulseUs - minPulseUs) * safeAngle + 90) / 180;
    const uint32_t duty =
        (static_cast<uint64_t>(pulseUs) * frequencyHz *
            (1UL << RESOLUTION_BITS) + 500000) / 1000000;

    const ledc_channel_t ledcChannel = static_cast<ledc_channel_t>(channel);
    // 키프레임에서 duty를 직접 갱신하므로 Fade 서비스 없이 출력합니다.
    esp_err_t result = ledc_set_duty(SPEED_MODE, ledcChannel, duty);
    if (result == ESP_OK) {
        result = ledc_update_duty(SPEED_MODE, ledcChannel);
    }
    if (result == ESP_OK) isReleased = false;
    if (result != ESP_OK) {
        ESP_LOGE(
            TAG,
            "GPIO%u: duty update failed: %s",
            static_cast<unsigned int>(attachedPin),
            esp_err_to_name(result)
        );
    }
    return result == ESP_OK;
}

void ServoOutput::release() {
    if (!isAttached) return;
    const auto result = ledc_stop(SPEED_MODE, static_cast<ledc_channel_t>(channel), 0);
    if (result == ESP_OK) isReleased = true;
    else ESP_LOGE(TAG, "PWM release failed: %s", esp_err_to_name(result));
}
