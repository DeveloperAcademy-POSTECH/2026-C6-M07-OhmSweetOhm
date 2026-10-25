#include "CharacterController.h"
#include "arm/ArmController.h"
#include "config/AppConfig.h"
#include "core/SystemTime.h"
#include "ear/EarController.h"
#include "hardware/ServoOutput.h"

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

using SystemTime::millis;

namespace {

EarController ears;
ArmController arms;
CharacterController character(ears, arms);

ServoOutput leftShoulder;
ServoOutput leftArm;
ServoOutput rightShoulder;
ServoOutput rightArm;

}  // namespace

extern "C" void app_main() {
    // 서보 전원이 안정화될 때까지 기다립니다.
    vTaskDelay(pdMS_TO_TICKS(500));

    // 왼쪽 어깨 채널을 먼저 확보합니다. 실제 각도는 모션 시작 시 출력합니다.
    leftShoulder.setPeriodHertz(50);
    leftShoulder.attach(
        AppConfig::LEFT_SHOULDER_PIN,
        AppConfig::SHOULDER_SERVO_MIN_US,
        AppConfig::SHOULDER_SERVO_MAX_US
    );

    ears.begin();
    arms.begin(leftShoulder, leftArm, rightShoulder, rightArm);

    while (true) {
        character.update(millis());

        // CONFIG_FREERTOS_HZ=100에서 한 tick은 10ms입니다.
        vTaskDelay(1);
    }
}
