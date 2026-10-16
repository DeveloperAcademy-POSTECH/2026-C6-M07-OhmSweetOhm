#include <Arduino.h>

#include "CharacterController.h"
#include "arm/ArmController.h"
#include "config/AppConfig.h"
#include "ear/EarController.h"
#include "hardware/ServoOutput.h"

EarController ears;
ArmController arms;
CharacterController character(ears, arms);
ServoOutput leftShoulder;
ServoOutput leftArm;
ServoOutput rightShoulder;
ServoOutput rightArm;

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
}

void loop() {
    character.update(millis());
    delay(1);
}
