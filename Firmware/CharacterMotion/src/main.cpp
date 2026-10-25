#include <Arduino.h>

#include "CharacterController.h"
#include "ble/OSOBLEController.h"
#include "arm/ArmController.h"
#include "config/AppConfig.h"
#include "core/Emotion.h"
#include "ear/EarController.h"
#include "hardware/ServoOutput.h"

EarController ears;
ArmController arms;
CharacterController character(ears, arms);
ServoOutput leftShoulder;
ServoOutput leftArm;
ServoOutput rightShoulder;
ServoOutput rightArm;
OSOBLEController bleController;

void setup() {
    Serial.begin(115200);
    delay(500);

    randomSeed(esp_random());

    // GPIO 6의 PWM 채널을 먼저 확보합니다. 실제 각도는 감정 모션 시작 시 출력합니다.
    leftShoulder.setPeriodHertz(50);
    leftShoulder.attach(
        AppConfig::LEFT_SHOULDER_PIN,
        AppConfig::SHOULDER_SERVO_MIN_US,
        AppConfig::SHOULDER_SERVO_MAX_US
    );

    ears.begin();
    arms.begin(leftShoulder, leftArm, rightShoulder, rightArm);

    if (!bleController.begin()) {
        Serial.println("BLE initialization failed");
    }
}

void loop() {
    uint8_t rawEmotion = 0;
    if (
        bleController.pollEmotion(rawEmotion) &&
        isValidEmotion(rawEmotion)
    ) {
        character.play(
            static_cast<Emotion>(rawEmotion)
        );
    }

    character.update(millis());
    delay(1);
}
