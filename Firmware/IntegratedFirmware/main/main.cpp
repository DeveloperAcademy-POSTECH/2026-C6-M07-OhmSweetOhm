#include "CharacterController.h"
#include "NFCBridge.h"
#include "PhoneAttachmentSensor.h"
#include "arm/ArmController.h"
#include "ble/BLEController.h"
#include "config/AppConfig.h"
#include "core/CharacterAction.h"
#include "core/Emotion.h"
#include "core/SystemTime.h"
#include "ear/EarController.h"
#include "hardware/ServoOutput.h"
#include "head_pitch/HeadPitchController.h"
#include "leg/LegController.h"
#include "pose/BootStand.h"

#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

using SystemTime::millis;

namespace {

constexpr char TAG[] = "IntegratedFirmware";

EarController ears;
ArmController arms;
HeadPitchController headPitch;
LegController legs;
CharacterController character(ears, arms, headPitch, legs);
BLEController bleController;
PhoneAttachmentSensor phoneAttachmentSensor;

ServoOutput leftShoulder;
ServoOutput leftArm;
ServoOutput rightShoulder;
ServoOutput rightArm;

}  // namespace

extern "C" void app_main() {
    // 서보 전원이 안정화될 때까지 기다립니다.
    vTaskDelay(pdMS_TO_TICKS(500));

    const esp_err_t standResult = tilt::pose::standOnBoot();
    if (standResult != ESP_OK) {
        ESP_LOGW(TAG, "Boot stand skipped or aborted: %s", esp_err_to_name(standResult));
    } else if (!legs.begin()) {
        ESP_LOGW(TAG, "Leg emotion motion unavailable; continuing with upper body");
    }

    // 왼쪽 어깨 채널을 먼저 확보합니다. 실제 각도는 모션 시작 시 출력합니다.
    leftShoulder.setPeriodHertz(50);
    leftShoulder.attach(
        AppConfig::LEFT_SHOULDER_PIN,
        AppConfig::SHOULDER_SERVO_MIN_US,
        AppConfig::SHOULDER_SERVO_MAX_US
    );

    ears.begin();
    arms.begin(leftShoulder, leftArm, rightShoulder, rightArm);
    headPitch.begin();

    const bool phoneAttachmentSensorReady = phoneAttachmentSensor.begin();
    if (!phoneAttachmentSensorReady) {
        ESP_LOGE(TAG, "Phone attachment sensor initialization failed; continuing without it");
    }

    PhoneAttachmentSensor::State lastPhoneAttachmentState =
        phoneAttachmentSensor.getState();
    if (phoneAttachmentSensorReady) {
        bleController.updatePhoneAttachmentState(
            lastPhoneAttachmentState == PhoneAttachmentSensor::State::ATTACHED
        );
    }

    if (!bleController.begin()) {
        ESP_LOGE(TAG, "BLE initialization failed");
    }

    if (!NFCBridge::start()) {
        ESP_LOGE(TAG, "NFC task creation failed");
    }

    while (true) {
        phoneAttachmentSensor.update();
        const PhoneAttachmentSensor::State phoneAttachmentState =
            phoneAttachmentSensor.getState();
        if (
            phoneAttachmentSensorReady &&
            phoneAttachmentState != lastPhoneAttachmentState
        ) {
            lastPhoneAttachmentState = phoneAttachmentState;
            bleController.updatePhoneAttachmentState(
                phoneAttachmentState == PhoneAttachmentSensor::State::ATTACHED
            );
        }

        CharacterCommand command{};
        uint8_t nfcEmotion = 0;
        if (NFCBridge::pollEmotion(nfcEmotion)) {
            character.play(static_cast<Emotion>(nfcEmotion));
        } else if (bleController.pollCommand(command)) {
            if (command.type == CharacterCommandType::Emotion && isValidEmotion(command.value)) {
                character.play(static_cast<Emotion>(command.value));
            } else if (
                command.type == CharacterCommandType::Action &&
                isValidCharacterAction(command.value)
            ) {
                character.play(static_cast<CharacterAction>(command.value));
            }
        }

        character.update(millis());

        // CONFIG_FREERTOS_HZ=100에서 한 tick은 10ms입니다.
        vTaskDelay(1);
    }
}
