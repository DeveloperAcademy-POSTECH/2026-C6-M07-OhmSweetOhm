#include "ear/EarController.h"
#include "core/SystemTime.h"
#include "esp_timer.h"
#include "esp_log.h"
#include "esp_random.h"

using SystemTime::millis;

namespace {

constexpr char TAG[] = "EarController";

long random(long min, long max) {
    if (min >= max) {
        return min;
    }

    const uint32_t range = static_cast<uint32_t>(max - min);
    return min + static_cast<long>(esp_random() % range);
}

uint8_t clampLeftServoAngle(int angle) {
    if (angle < AppConfig::LEFT_EAR_SERVO_MIN_ANGLE) {
        return AppConfig::LEFT_EAR_SERVO_MIN_ANGLE;
    }

    if (angle > AppConfig::LEFT_EAR_SERVO_MAX_ANGLE) {
        return AppConfig::LEFT_EAR_SERVO_MAX_ANGLE;
    }

    return static_cast<uint8_t>(angle);
}

uint8_t clampRightServoAngle(int angle) {
    if (angle < AppConfig::RIGHT_EAR_SERVO_MIN_ANGLE) {
        return AppConfig::RIGHT_EAR_SERVO_MIN_ANGLE;
    }

    if (angle > AppConfig::RIGHT_EAR_SERVO_MAX_ANGLE) {
        return AppConfig::RIGHT_EAR_SERVO_MAX_ANGLE;
    }

    return static_cast<uint8_t>(angle);
}

uint8_t clampLogicalAngle(int angle) {
    if (angle < AppConfig::EAR_LOGICAL_MIN_ANGLE) {
        return AppConfig::EAR_LOGICAL_MIN_ANGLE;
    }
    if (angle > AppConfig::EAR_LOGICAL_MAX_ANGLE) {
        return AppConfig::EAR_LOGICAL_MAX_ANGLE;
    }
    return static_cast<uint8_t>(angle);
}

unsigned long randomIdleInterval() {
    return static_cast<unsigned long>(
        random(
            static_cast<long>(
                AppConfig::EAR_IDLE_MIN_INTERVAL_MS
            ),
            static_cast<long>(
                AppConfig::EAR_IDLE_MAX_INTERVAL_MS + 1
            )
        )
    );
}

}  // namespace

void EarController::begin() {
    leftServo.setPeriodHertz(50);
    rightServo.setPeriodHertz(50);

    leftServo.attach(
        AppConfig::LEFT_EAR_PIN,
        AppConfig::SERVO_MIN_US,
        AppConfig::SERVO_MAX_US
    );

    rightServo.attach(
        AppConfig::RIGHT_EAR_PIN,
        AppConfig::SERVO_MIN_US,
        AppConfig::SERVO_MAX_US
    );

    // 실제 각도를 직접 지정하지 않고 Neutral 포즈를 Calibration을 통해 출력
    writePose(
        bothEars(EarPose::Neutral)
    );

    currentMotion = nullptr;
    currentFrameIndex = 0;

    playing = false;
    holding = false;

    nextIdleMoveAt =
        millis() + randomIdleInterval();

    ESP_LOGI(TAG, "EarController started");
}

void EarController::update(
    unsigned long now
) {
    if (playing) {
        updateMotion(now);
    } else if (idleEnabled) {
        updateIdle(now);
    }
}

void EarController::play(
    Emotion emotion,
    unsigned long startedAt
) {
    playMotion(getEarMotion(emotion), startedAt);
    ESP_LOGI(TAG, "Playing emotion: %u", static_cast<unsigned>(emotion));
}

void EarController::play(CharacterAction action, unsigned long startedAt) {
    if (!isValidCharacterAction(static_cast<uint8_t>(action))) {
        return;
    }

    playMotion(getEarActionMotion(action), startedAt);
    ESP_LOGI(TAG, "Playing ear action: %u", static_cast<unsigned>(action));
}

void EarController::playMotion(const EarMotion& motion, unsigned long startedAt) {
    currentMotion = &motion;

    currentFrameIndex = 0;
    holding = false;

    if (
        currentMotion == nullptr ||
        currentMotion->frameCount == 0
    ) {
        stop();
        return;
    }

    playing = true;

    startFrame(startedAt);
}

void EarController::stop() {
    playing = false;
    holding = false;

    currentMotion = nullptr;
    currentFrameIndex = 0;

    // 감정 모션 종료 직후 랜덤 Idle 움직임이 끼어들지 않도록 대기
    nextIdleMoveAt = millis() + randomIdleInterval();

    ESP_LOGI(TAG, "Ear motion stopped");
}

void EarController::startFrame(
    unsigned long now
) {
    if (
        currentMotion == nullptr ||
        currentFrameIndex >=
            currentMotion->frameCount
    ) {
        stop();
        return;
    }

    // 현재 실제 서보 각도를 이번 이동의 시작점으로 저장
    frameStartLeft = leftAngle;
    frameStartRight = rightAngle;

    frameStartedAt = now;
    holding = false;
}

void EarController::updateMotion(
    unsigned long now
) {
    if (
        currentMotion == nullptr ||
        currentFrameIndex >=
            currentMotion->frameCount
    ) {
        stop();
        return;
    }

    const EarKeyFrame& frame =
        currentMotion->frames[
            currentFrameIndex
        ];

    // 키프레임에는 각도가 아닌 포즈 들어있음
    // 해당 포즈를 좌우 실제 서보 각도로 변환
    uint8_t targetLeft;
    uint8_t targetRight;

    resolvePose(
        frame.pose,
        targetLeft,
        targetRight
    );

    unsigned long elapsed =
        now - frameStartedAt;

    if (!holding) {
        float progress;

        if (frame.moveDurationMs == 0) {
            progress = 1.0f;
        } else {
            progress =
                static_cast<float>(elapsed) /
                static_cast<float>(
                    frame.moveDurationMs
                );

            if (progress > 1.0f) {
                progress = 1.0f;
            }
        }

        float easedProgress =
            applyEasing(
                progress,
                frame.easing
            );

        float leftValue =
            static_cast<float>(
                frameStartLeft
            ) +
            (
                static_cast<float>(
                    targetLeft
                ) -
                static_cast<float>(
                    frameStartLeft
                )
            ) * easedProgress;

        float rightValue =
            static_cast<float>(
                frameStartRight
            ) +
            (
                static_cast<float>(
                    targetRight
                ) -
                static_cast<float>(
                    frameStartRight
                )
            ) * easedProgress;

        writeServoAngles(
            clampLeftServoAngle(
                static_cast<int>(
                    leftValue + 0.5f
                )
            ),
            clampRightServoAngle(
                static_cast<int>(
                    rightValue + 0.5f
                )
            )
        );

        if (progress >= 1.0f) {
            // 마지막 값은 정확히 목표 각도로 지정
            writeServoAngles(
                targetLeft,
                targetRight
            );

            holding = true;
            frameStartedAt = now;

            if (frame.holdDurationMs == 0) {
                currentFrameIndex++;

                if (
                    currentFrameIndex >=
                    currentMotion->frameCount
                ) {
                    stop();
                } else {
                    startFrame(now);
                }
            }
        }

        return;
    }

    // 목표 포즈 유지 시간이 끝났는지 확인
    if (
        elapsed >=
        frame.holdDurationMs
    ) {
        currentFrameIndex++;

        if (
            currentFrameIndex >=
            currentMotion->frameCount
        ) {
            stop();
            return;
        }

        startFrame(now);
        return;
    }

    updateTremble(frame, elapsed);
}

void EarController::updateTremble(
    const EarKeyFrame& frame,
    unsigned long elapsed
) {
    if (frame.tremble.amplitude == 0 ||
        frame.tremble.intervalMs == 0 ||
        elapsed < frame.tremble.delayMs) {
        return;
    }

    const unsigned long trembleElapsed = elapsed - frame.tremble.delayMs;
    const int offset =
        ((trembleElapsed / frame.tremble.intervalMs) % 2 == 0 ? -1 : 1) *
        static_cast<int>(frame.tremble.amplitude);

    writeLogicalAngles(
        clampLogicalAngle(getLogicalAngle(frame.pose.left) - offset),
        clampLogicalAngle(getLogicalAngle(frame.pose.right) - offset)
    );
}

void EarController::updateIdle(
    unsigned long now
) {
    // millis() 오버플로까지 고려한 시간 비교
    if (
        static_cast<long>(
            now - nextIdleMoveAt
        ) < 0
    ) {
        return;
    }

    const int leftOffset = static_cast<int>(random(-8, 9));
    const int rightOffset = static_cast<int>(random(-8, 9));
    writeLogicalAngles(
        clampLogicalAngle(AppConfig::EAR_LOGICAL_NEUTRAL_ANGLE + leftOffset),
        clampLogicalAngle(AppConfig::EAR_LOGICAL_NEUTRAL_ANGLE + rightOffset)
    );

    nextIdleMoveAt =
        now + randomIdleInterval();
}

void EarController::writeServoAngles(
    uint8_t left,
    uint8_t right
) {
    left = clampLeftServoAngle(left);
    right = clampRightServoAngle(right);

    // 같은 각도를 반복해서 출력하지 않기
    if (left != leftAngle) {
        leftServo.write(left);
        leftAngle = left;
    }

    if (right != rightAngle) {
        rightServo.write(right);
        rightAngle = right;
    }
}

void EarController::writePose(
    const EarPosePair& pose
) {
    uint8_t left;
    uint8_t right;

    resolvePose(
        pose,
        left,
        right
    );

    writeServoAngles(
        left,
        right
    );
}

void EarController::writeLogicalAngles(
    uint8_t leftAngle,
    uint8_t rightAngle
) {
    uint8_t left =
        EarCalibration::toServoAngle(
            leftAngle,
            AppConfig::LEFT_EAR_MIRRORED
        );

    uint8_t right =
        EarCalibration::toServoAngle(
            rightAngle,
            AppConfig::RIGHT_EAR_MIRRORED
        );

    writeServoAngles(
        left,
        right
    );
}

void EarController::resolvePose(
    const EarPosePair& pose,
    uint8_t& left,
    uint8_t& right
) const {
    uint8_t leftPosition =
        getLogicalAngle(
            pose.left
        );

    uint8_t rightPosition =
        getLogicalAngle(
            pose.right
        );

    left = EarCalibration::toServoAngle(
            leftPosition,
            AppConfig::LEFT_EAR_MIRRORED
    );

    right = EarCalibration::toServoAngle(
            rightPosition,
            AppConfig::RIGHT_EAR_MIRRORED
    );
}


float EarController::applyEasing(
    float progress,
    EarEasing easing
) {
    if (progress < 0.0f) {
        progress = 0.0f;
    }

    if (progress > 1.0f) {
        progress = 1.0f;
    }

    switch (easing) {
        case EarEasing::EaseInOut:
            // Smoothstep:
            // 천천히 시작하고 천천히 정지
            return
                progress *
                progress *
                (3.0f - 2.0f * progress);

        case EarEasing::Linear:
        default:
            return progress;
    }
}

void EarController::release() {
    stop(); leftServo.release(); rightServo.release();
}
void EarController::restoreNeutral() {
    stop();
    // The normal write path suppresses equal angles; force the first post-release pulse.
    leftAngle = rightAngle = UNKNOWN_ANGLE;
    writePose(bothEars(EarPose::Neutral));
}
