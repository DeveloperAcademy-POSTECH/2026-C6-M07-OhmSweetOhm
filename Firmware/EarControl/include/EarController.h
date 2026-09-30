#pragma once

#include <Arduino.h>
#include <ESP32Servo.h>

#include "AppConfig.h"
#include "EarEmotion.h"
#include "EarMotion.h"

class EarController {
public:
    void begin();
    void update(unsigned long now);

    void play(EarEmotion emotion);
    void stop();

    void alignToZero();

    bool isPlaying() const;

private:
    Servo leftServo;
    Servo rightServo;

    EarEmotion currentEmotion =
        EarEmotion::Idle;

    const EarMotion* currentMotion =
        nullptr;

    size_t currentFrameIndex = 0;

    uint8_t leftAngle =
        AppConfig::LEFT_NEUTRAL_ANGLE;

    uint8_t rightAngle =
        AppConfig::RIGHT_NEUTRAL_ANGLE;

    uint8_t frameStartLeft =
        AppConfig::LEFT_NEUTRAL_ANGLE;

    uint8_t frameStartRight =
        AppConfig::RIGHT_NEUTRAL_ANGLE;

    unsigned long frameStartedAt = 0;
    unsigned long nextIdleMoveAt = 0;

    bool playing = false;
    bool holding = false;
    // 0도 정렬 중에는  Idle 랜덤 움직임 멈춤
    bool alignmentMode = false;

    void startFrame(unsigned long now);
    void updateMotion(unsigned long now);
    void updateIdle(unsigned long now);

    void writePose(
        uint8_t left,
        uint8_t right
    );

    float applyEasing(
        float progress,
        EarEasing easing
    );
};