#include "EarController.h"

namespace {

uint8_t clampServoAngle(int angle) {
    if (angle < AppConfig::MIN_SAFE_ANGLE) {
        return AppConfig::MIN_SAFE_ANGLE;
    }

    if (angle > AppConfig::MAX_SAFE_ANGLE) {
        return AppConfig::MAX_SAFE_ANGLE;
    }

    return static_cast<uint8_t>(angle);
}

unsigned long randomIdleInterval() {
    return static_cast<unsigned long>(
        random(
            static_cast<long>(
                AppConfig::IDLE_MIN_INTERVAL_MS
            ),
            static_cast<long>(
                AppConfig::IDLE_MAX_INTERVAL_MS
            )
        )
    );
}

}  // namespace

void EarController::begin() {
    leftServo.setPeriodHertz(50);
    rightServo.setPeriodHertz(50);

    leftServo.attach(
        AppConfig::LEFT_SERVO_PIN,
        AppConfig::SERVO_MIN_US,
        AppConfig::SERVO_MAX_US
    );

    rightServo.attach(
        AppConfig::RIGHT_SERVO_PIN,
        AppConfig::SERVO_MIN_US,
        AppConfig::SERVO_MAX_US
    );

    writePose(
        AppConfig::LEFT_NEUTRAL_ANGLE,
        AppConfig::RIGHT_NEUTRAL_ANGLE
    );

    currentEmotion = EarEmotion::Idle;
    currentMotion = nullptr;

    currentFrameIndex = 0;

    playing = false;
    holding = false;

    nextIdleMoveAt =
        millis() + randomIdleInterval();

    Serial.println("EarController started");
}

void EarController::update(
    unsigned long now
) {

    if (alignmentMode) {
        return;
    }

    if (playing) {
        updateMotion(now);
    } else {
        updateIdle(now);
    }
}

void EarController::play(
    EarEmotion emotion
) {
    // 새로운 감정이 들어오면 정렬 모드 종료
    alignmentMode = false;

    if (emotion == EarEmotion::Idle) {
        stop();
        return;
    }

    currentEmotion = emotion;
    currentMotion = &getEarMotion(emotion);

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

    startFrame(millis());

    Serial.printf(
        "Playing emotion: %u\n",
        static_cast<uint8_t>(emotion)
    );
}

void EarController::alignToZero() {
    playing = false;
    holding = false;

    currentEmotion = EarEmotion::Idle;
    currentMotion = nullptr;
    currentFrameIndex = 0;

    // 정렬 이후 Idle 랜덤 움직임이 실행되지 않도록 고정
    alignmentMode = true;

    // writePose()는 MIN_SAFE_ANGLE로 제한하므로
    // 정렬할 때만 서보에 직접 0도를 전달
    leftServo.write(0);
    rightServo.write(0);

    leftAngle = 0;
    rightAngle = 0;

    Serial.println("Both ear servos aligned to 0 degrees");
}

void EarController::stop() {
    playing = false;
    holding = false;

    currentEmotion = EarEmotion::Idle;
    currentMotion = nullptr;
    currentFrameIndex = 0;

    // 다음 update()에서 바로 Idle 자세로 이동
    nextIdleMoveAt = millis();

    Serial.println("Ear motion stopped");
}

bool EarController::isPlaying() const {
    return playing;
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
                    frame.leftAngle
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
                    frame.rightAngle
                ) -
                static_cast<float>(
                    frameStartRight
                )
            ) * easedProgress;

        writePose(
            clampServoAngle(
                static_cast<int>(
                    leftValue + 0.5f
                )
            ),
            clampServoAngle(
                static_cast<int>(
                    rightValue + 0.5f
                )
            )
        );

        if (progress >= 1.0f) {
            // 마지막 값은 정확히 목표 각도로 지정
            writePose(
                frame.leftAngle,
                frame.rightAngle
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
    }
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

    int leftOffset = random(-5, 6);
    int rightOffset = random(-5, 6);

    uint8_t targetLeft =
        clampServoAngle(
            static_cast<int>(
                AppConfig::LEFT_NEUTRAL_ANGLE
            ) + leftOffset
        );

    uint8_t targetRight =
        clampServoAngle(
            static_cast<int>(
                AppConfig::RIGHT_NEUTRAL_ANGLE
            ) + rightOffset
        );

    writePose(
        targetLeft,
        targetRight
    );

    nextIdleMoveAt =
        now + randomIdleInterval();
}

void EarController::writePose(
    uint8_t left,
    uint8_t right
) {
    left = clampServoAngle(left);
    right = clampServoAngle(right);

    if (left != leftAngle) {
        leftServo.write(left);
        leftAngle = left;
    }

    if (right != rightAngle) {
        rightServo.write(right);
        rightAngle = right;
    }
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