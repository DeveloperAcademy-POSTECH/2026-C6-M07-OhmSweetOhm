#pragma once

#include <cstddef>

#include "core/CharacterAction.h"
#include "core/Emotion.h"
#include "leg/LegMotion.h"
#include "leg_actuator/Sts3215Bus.h"

class LegController {
public:
    // 부팅 시 서기 자세로 이동을 마친 뒤에만 호출한다.
    bool begin();
    bool play(Emotion emotion, unsigned long startedAt);
    bool play(CharacterAction action, unsigned long startedAt);
    void update(unsigned long now);
    void stop();  // 마지막 명령 자세에서 토크를 유지하고 모션만 멈춘다.
    void emergencyStop();  // 출력 오류가 발생하면 서보 토크를 끈다.

    bool isReady() const { return ready; }
    bool isPlaying() const { return playing; }

private:
    tilt::sts3215::Sts3215Bus bus;
    const LegMotion* currentMotion = nullptr;
    std::size_t currentFrameIndex = 0;
    LegPose currentPose{};
    LegPose frameStartPose{};
    unsigned long frameStartedAt = 0;
    unsigned long lastUpdateAt = 0;
    bool ready = false;
    bool playing = false;

    bool readCurrentPose(LegPose& pose);
    bool playMotion(const LegMotion& motion, unsigned long startedAt);
    bool writePose(const LegPose& pose);
};
