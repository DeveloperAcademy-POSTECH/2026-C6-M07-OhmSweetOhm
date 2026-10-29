#pragma once

#include <stdint.h>
#include <stddef.h>

#include "hardware/ServoOutput.h"
#include "config/AppConfig.h"
#include "core/Emotion.h"
#include "ear/EarMotion.h"
#include "EarPose.h"
#include "EarCalibration.h"

class EarController {
public:
    void begin();
    void update(unsigned long now);

    void play(Emotion emotion);
    void play(Emotion emotion, unsigned long startedAt);
    void play(CharacterAction action, unsigned long startedAt);
    void stop();

    bool isPlaying() const;

private:
    ServoOutput leftServo;
    ServoOutput rightServo;

    Emotion currentEmotion = Emotion::Idle;

    const EarMotion* currentMotion = nullptr;

    size_t currentFrameIndex = 0;

    static constexpr uint8_t UNKNOWN_ANGLE = 255;

    // 아직 실제 서보 각도를 알 수 없는 초기 상태
    uint8_t leftAngle = UNKNOWN_ANGLE;
    uint8_t rightAngle = UNKNOWN_ANGLE;

    // 현재 키프레임이 시작될 때의 실제 서보 각도 (변수 선언 초기값 -> startFrame()이 현재 각도로 덮어씀)
    uint8_t frameStartLeft = 0;
    uint8_t frameStartRight = 0;

    unsigned long frameStartedAt = 0;
    unsigned long nextIdleMoveAt = 0;

    bool playing = false;
    bool holding = false;

    void playMotion(const EarMotion& motion, unsigned long startedAt);

    void startFrame(unsigned long now);
    void updateMotion(unsigned long now);
    void updateTremble(const EarKeyFrame& frame, unsigned long elapsed);
    void updateIdle(unsigned long now);

    // 실제 좌우 서보 각도를 출력
    // 일반 움직임에서는 안전 각도 범위가 적용됨
    void writeServoAngles(
        uint8_t left,
        uint8_t right
    );

    // 의미 단위의 포즈를 실제 좌우 각도로 변환하여 출력
    void writePose(
        const EarPosePair& pose
    );

    // Idle처럼 정해진 포즈 사이의 작은 위치를 출력할 때 사용함
    void writeLogicalPositions(
        int8_t leftPosition,
        int8_t rightPosition
    );

    // EarPosePair를 실제 좌우 서보 각도로 변환
    void resolvePose(
        const EarPosePair& pose,
        uint8_t& left,
        uint8_t& right
    ) const;

    float applyEasing(
        float progress,
        EarEasing easing
    );
};
