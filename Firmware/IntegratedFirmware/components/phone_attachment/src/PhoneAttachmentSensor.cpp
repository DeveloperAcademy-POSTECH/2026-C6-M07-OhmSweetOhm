#include "PhoneAttachmentSensor.h"

#include "esp_err.h"
#include "esp_log.h"
#include "esp_timer.h"

namespace {

constexpr char TAG[] = "PhoneAttachment";

}  // namespace

PhoneAttachmentSensor::PhoneAttachmentSensor(gpio_num_t gpio) : gpio_(gpio) {}

bool PhoneAttachmentSensor::begin() {
    const gpio_config_t config = {
        .pin_bit_mask = 1ULL << gpio_,
        .mode = GPIO_MODE_INPUT,
        .pull_up_en = GPIO_PULLUP_ENABLE,
        .pull_down_en = GPIO_PULLDOWN_DISABLE,
        .intr_type = GPIO_INTR_DISABLE,
    };

    const esp_err_t result = gpio_config(&config);
    if (result != ESP_OK) {
        ESP_LOGE(
            TAG,
            "Failed to initialize GPIO%d: %s",
            static_cast<int>(gpio_),
            esp_err_to_name(result)
        );
        return false;
    }

    stableState_ = readState();
    candidateState_ = stableState_;
    candidateSinceUs_ = esp_timer_get_time();
    initialized_ = true;
    return true;
}

void PhoneAttachmentSensor::update() {
    if (!initialized_) {
        return;
    }

    const State currentState = readState();
    const int64_t nowUs = esp_timer_get_time();

    if (currentState != candidateState_) {
        candidateState_ = currentState;
        candidateSinceUs_ = nowUs;
        return;
    }

    if (
        candidateState_ != stableState_ &&
        nowUs - candidateSinceUs_ >= DEBOUNCE_TIME_US
    ) {
        stableState_ = candidateState_;
        ESP_LOGI(
            TAG,
            "Phone attachment state changed: %s",
            stableState_ == State::ATTACHED ? "ATTACHED" : "DETACHED"
        );
    }
}

PhoneAttachmentSensor::State PhoneAttachmentSensor::getState() const {
    return stableState_;
}

bool PhoneAttachmentSensor::isAttached() const {
    return stableState_ == State::ATTACHED;
}

bool PhoneAttachmentSensor::isInitialized() const {
    return initialized_;
}

PhoneAttachmentSensor::State PhoneAttachmentSensor::readState() const {
    return gpio_get_level(gpio_) == 0 ? State::ATTACHED : State::DETACHED;
}
