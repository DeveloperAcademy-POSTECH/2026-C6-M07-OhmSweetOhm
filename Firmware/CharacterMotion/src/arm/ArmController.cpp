#include "arm/ArmController.h"
#include "config/AppConfig.h"

#include "arm/ArmCalibration.h"
#include "core/MotionEasing.h"

namespace {

// 모션 포즈의 논리 각도 범위. 실제 포즈는 ArmMotion의 키프레임에서 정한다.
bool isWithinAutomaticRange(const ArmPose& pose) {
    return pose.leftShoulder <= 180 && pose.leftArm <= 180 &&
        pose.rightShoulder <= 180 && pose.rightArm <= 180;
}

}  // namespace

void ArmController::begin(
    ServoOutput& leftShoulder,
    ServoOutput& leftArm,
    ServoOutput& rightShoulder,
    ServoOutput& rightArm
) {
    leftShoulderServo = &leftShoulder;
    leftArmServo = &leftArm;
    rightShoulderServo = &rightShoulder;
    rightArmServo = &rightArm;
    currentEmotion = Emotion::Idle;
    currentMotion = nullptr;
    currentFrameIndex = 0;

    currentPose = ArmPoses::Neutral;
    frameStartPose = ArmPoses::Neutral;

    playing = false;
    holding = false;
    motionStartedAt = 0;
    frameStartedAt = 0;
    lastLogAt = 0;
    idleMoving = false;
    idleReturning = false;
    nextIdleMoveAt = millis() + static_cast<unsigned long>(random(6000, 11001));

    Serial.println(
        "ArmController started"
    );

    if (!ArmCalibration::areLeftJointsConfirmed()) {
        Serial.println(
            "Left arm calibration is not confirmed; automatic motion disabled"
        );
    }
    if (!ArmCalibration::areAllConfirmed()) {
        Serial.println(
            "Right arm automatic motion disabled until both joints are confirmed"
        );
    }
}

bool ArmController::ensureServosAttached() {
    if (leftShoulderServo == nullptr || leftArmServo == nullptr ||
        rightShoulderServo == nullptr || rightArmServo == nullptr) {
        return false;
    }
    if (!leftShoulderServo->attached()) {
        leftShoulderServo->setPeriodHertz(50);
        leftShoulderServo->attach(
            AppConfig::LEFT_SHOULDER_PIN,
            AppConfig::SHOULDER_SERVO_MIN_US,
            AppConfig::SHOULDER_SERVO_MAX_US
        );
    }
    if (!leftArmServo->attached()) {
        leftArmServo->setPeriodHertz(50);
        leftArmServo->attach(
            AppConfig::LEFT_ARM_PIN,
            AppConfig::SERVO_MIN_US,
            AppConfig::SERVO_MAX_US
        );
    }
    if (!ArmCalibration::areAllConfirmed()) {
        return leftShoulderServo->attached() && leftArmServo->attached();
    }
    if (!rightShoulderServo->attached()) {
        rightShoulderServo->setPeriodHertz(50);
        rightShoulderServo->attach(
            AppConfig::RIGHT_SHOULDER_PIN,
            AppConfig::SHOULDER_SERVO_MIN_US,
            AppConfig::SHOULDER_SERVO_MAX_US
        );
    }
    if (!rightArmServo->attached()) {
        rightArmServo->setPeriodHertz(50);
        rightArmServo->attach(
            AppConfig::RIGHT_ARM_PIN,
            AppConfig::SERVO_MIN_US,
            AppConfig::SERVO_MAX_US
        );
    }
    return leftShoulderServo->attached() && leftArmServo->attached() &&
        rightShoulderServo->attached() && rightArmServo->attached();
}

void ArmController::update(
    unsigned long now
) {
    if (!playing) {
        updateIdle(now);
        return;
    }

    updateMotion(now);
}

void ArmController::play(
    Emotion emotion
) {
    play(
        emotion,
        millis()
    );
}

void ArmController::play(
    Emotion emotion,
    unsigned long startedAt
) {
    if (!ArmCalibration::areLeftJointsConfirmed()) {
        Serial.println("Arm motion skipped: confirm GPIO 6 and 7 limits first");
        return;
    }
    if (!AppConfig::ARM_AUTO_MOTION_ENABLED) {
        Serial.println("Arm motion skipped: combined paths need physical verification");
        return;
    }
    const ArmMotion& motion = getArmMotion(emotion);
    if (!isWithinAutomaticRange(currentPose)) {
        Serial.println("Arm motion skipped: current pose exceeds allowed range");
        return;
    }
    for (size_t index = 0; index < motion.frameCount; ++index) {
        if (!isWithinAutomaticRange(motion.frames[index].pose)) {
            Serial.println("Arm motion skipped: pose exceeds tested range");
            return;
        }
    }
    if (!ensureServosAttached()) {
        Serial.println("Arm motion skipped: servo attach failed");
        return;
    }

    currentEmotion = emotion;
    idleMoving = false;
    idleReturning = false;
    currentMotion = &motion;

    motionStartedAt = startedAt;

    currentFrameIndex = 0;
    playing = true;
    holding = false;

    if (
        currentMotion == nullptr ||
        currentMotion->frameCount == 0
    ) {
        finishMotion(startedAt);
        return;
    }

    Serial.printf(
        "[Arm] play emotion=%u\n",
        static_cast<unsigned int>(
            emotion
        )
    );

    startFrame(startedAt);
}

void ArmController::stop() {
    const unsigned long now = millis();

    playing = false;
    holding = false;
    idleMoving = false;
    idleReturning = false;
    nextIdleMoveAt = now + static_cast<unsigned long>(random(6000, 11001));

    currentEmotion = Emotion::Idle;
    currentMotion = nullptr;
    currentFrameIndex = 0;

    writePose(
        ArmPoses::Neutral,
        now,
        true
    );

    Serial.println(
        "[Arm] motion stopped"
    );
}

bool ArmController::isPlaying() const {
    return playing;
}

Emotion ArmController::getCurrentEmotion() const {
    return currentEmotion;
}

void ArmController::startFrame(
    unsigned long now
) {
    if (
        currentMotion == nullptr ||
        currentFrameIndex >=
            currentMotion->frameCount
    ) {
        finishMotion(now);
        return;
    }

    // 현재 위치에서 다음 목표 자세까지 이동
    frameStartPose = currentPose;

    frameStartedAt = now;
    holding = false;

    const ArmKeyFrame& frame =
        currentMotion->frames[
            currentFrameIndex
        ];

    logFrameStart(frame);
}

void ArmController::updateMotion(
    unsigned long now
) {
    if (
        currentMotion == nullptr ||
        currentFrameIndex >=
            currentMotion->frameCount
    ) {
        finishMotion(now);
        return;
    }

    const ArmKeyFrame& frame =
        currentMotion->frames[
            currentFrameIndex
        ];

    const unsigned long elapsed =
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

        const float easedProgress =
            applyMotionEasing(
                progress,
                frame.easing
            );

        const ArmPose interpolatedPose =
            interpolatePose(
                frameStartPose,
                frame.pose,
                easedProgress
            );

        writePose(
            interpolatedPose,
            now
        );

        if (progress >= 1.0f) {
            // 마지막 값은 목표 Pose로 정확하게 지정
            writePose(
                frame.pose,
                now,
                true
            );

            holding = true;
            frameStartedAt = now;

            if (frame.holdDurationMs == 0) {
                advanceFrame(now);
            }
        }

        return;
    }

    // 목표 자세 유지 시간이 끝났는지 확인
    if (
        elapsed >=
        frame.holdDurationMs
    ) {
        advanceFrame(now);
    }
}

void ArmController::advanceFrame(
    unsigned long now
) {
    currentFrameIndex++;

    if (
        currentMotion == nullptr ||
        currentFrameIndex >=
            currentMotion->frameCount
    ) {
        finishMotion(now);
        return;
    }

    startFrame(now);
}

void ArmController::finishMotion(
    unsigned long now
) {
    const unsigned long elapsed = now - motionStartedAt;

    playing = false;
    holding = false;
    idleMoving = false;
    idleReturning = false;
    nextIdleMoveAt = now + static_cast<unsigned long>(random(6000, 11001));

    currentEmotion = Emotion::Idle;
    currentMotion = nullptr;
    currentFrameIndex = 0;

    Serial.printf(
        "[Arm] motion completed "
        "at %lu ms, elapsed=%lu ms\n",
        now,
        elapsed
    );
}

void ArmController::updateIdle(unsigned long now) {
    // Keep all existing calibration/automatic-motion gates in force.
    if (!AppConfig::ARM_AUTO_MOTION_ENABLED || !ArmCalibration::areLeftJointsConfirmed() ||
        !isWithinAutomaticRange(currentPose)) {
        return;
    }
    if (idleMoving) {
        const float progress = applyMotionEasing(
            static_cast<float>(now - idleStartedAt) / 900.0f, MotionEasing::EaseInOut);
        writePose(interpolatePose(frameStartPose, idleTargetPose, progress), now);
        if (now - idleStartedAt >= 900) {
            idleMoving = false;
            nextIdleMoveAt = now + (idleReturning ? static_cast<unsigned long>(random(6000, 11001)) : 800);
            idleReturning = !idleReturning;
        }
        return;
    }
    if (static_cast<long>(now - nextIdleMoveAt) < 0 || !ensureServosAttached()) { return; }
    // Stay within the existing Neutral -> Drooped path; elbow positions stay put.
    idleTargetPose = ArmPoses::Neutral;
    if (!idleReturning) {
        idleTargetPose.leftShoulder = static_cast<uint8_t>(random(3, 8));
        idleTargetPose.rightShoulder = static_cast<uint8_t>(random(3, 8));
    }
    frameStartPose = currentPose;
    idleStartedAt = now;
    idleMoving = true;
}

ArmPose ArmController::interpolatePose(
    const ArmPose& start,
    const ArmPose& target,
    float progress
) const {
    return {
        interpolatePosition(
            start.leftShoulder,
            target.leftShoulder,
            progress
        ),
        interpolatePosition(
            start.leftArm,
            target.leftArm,
            progress
        ),
        interpolatePosition(
            start.rightShoulder,
            target.rightShoulder,
            progress
        ),
        interpolatePosition(
            start.rightArm,
            target.rightArm,
            progress
        )
    };
}

uint8_t ArmController::interpolatePosition(
    uint8_t start,
    uint8_t target,
    float progress
) const {
    if (progress < 0.0f) {
        progress = 0.0f;
    }

    if (progress > 1.0f) {
        progress = 1.0f;
    }

    const float value =
        static_cast<float>(start) +
        (
            static_cast<float>(target) -
            static_cast<float>(start)
        ) * progress;

    return static_cast<uint8_t>(constrain(static_cast<int>(value + 0.5f), 0, 180));
}

void ArmController::writePose(
    const ArmPose& pose,
    unsigned long now,
    bool forceLog
) {
    ArmPose commandedPose = pose;
    if (!ArmCalibration::areAllConfirmed()) {
        // 오른팔 실물 확인 전에는 감정 모션이 수동으로 맞춘 자세를 바꾸지 않는다.
        commandedPose.rightShoulder = currentPose.rightShoulder;
        commandedPose.rightArm = currentPose.rightArm;
    }
    currentPose = commandedPose;

    // 논리 관절 각도를 캘리브레이션을 통해 서보 각도로 변환
    const uint8_t leftShoulderAngle =
        ArmCalibration::toServoAngle(
            commandedPose.leftShoulder,
            ArmJoint::LeftShoulder
        );

    const uint8_t leftArmAngle =
        ArmCalibration::toServoAngle(
            commandedPose.leftArm,
            ArmJoint::LeftArm
        );

    const uint8_t rightShoulderAngle =
        ArmCalibration::toServoAngle(
            commandedPose.rightShoulder,
            ArmJoint::RightShoulder
        );

    const uint8_t rightArmAngle =
        ArmCalibration::toServoAngle(
            commandedPose.rightArm,
            ArmJoint::RightArm
        );

    if (leftShoulderServo != nullptr && leftShoulderServo->attached()) {
        leftShoulderServo->write(leftShoulderAngle);
    }
    if (leftArmServo != nullptr && leftArmServo->attached()) {
        leftArmServo->write(leftArmAngle);
    }
    if (ArmCalibration::areAllConfirmed() && rightShoulderServo != nullptr &&
        rightShoulderServo->attached()) {
        rightShoulderServo->write(rightShoulderAngle);
    }
    if (ArmCalibration::areAllConfirmed() && rightArmServo != nullptr &&
        rightArmServo->attached()) {
        rightArmServo->write(rightArmAngle);
    }

    if (!forceLog && now - lastLogAt < LOG_INTERVAL_MS) {
        return;
    }

    lastLogAt = now;

    Serial.printf(
        "[Arm] "
        "app=(%u,%u,%u,%u) "
        "servo=(%u,%u,%u,%u)\n",
        static_cast<unsigned int>(
            commandedPose.leftShoulder
        ),
        static_cast<unsigned int>(
            commandedPose.leftArm
        ),
        static_cast<unsigned int>(
            commandedPose.rightShoulder
        ),
        static_cast<unsigned int>(
            commandedPose.rightArm
        ),
        static_cast<unsigned int>(
            leftShoulderAngle
        ),
        static_cast<unsigned int>(
            leftArmAngle
        ),
        static_cast<unsigned int>(
            rightShoulderAngle
        ),
        static_cast<unsigned int>(
            rightArmAngle
        )
    );
}

void ArmController::logFrameStart(
    const ArmKeyFrame& frame
) const {
    Serial.printf(
        "[Arm] "
        "frame=%u "
        "target=(%u,%u,%u,%u) "
        "move=%u hold=%u\n",
        static_cast<unsigned int>(
            currentFrameIndex
        ),
        static_cast<unsigned int>(
            frame.pose.leftShoulder
        ),
        static_cast<unsigned int>(
            frame.pose.leftArm
        ),
        static_cast<unsigned int>(
            frame.pose.rightShoulder
        ),
        static_cast<unsigned int>(
            frame.pose.rightArm
        ),
        static_cast<unsigned int>(
            frame.moveDurationMs
        ),
        static_cast<unsigned int>(
            frame.holdDurationMs
        )
    );
}
