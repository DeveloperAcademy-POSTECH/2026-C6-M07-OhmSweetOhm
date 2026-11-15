#pragma once

#include <cstddef>
#include <stdint.h>

#include "core/Emotion.h"
#include "hardware/ServoOutput.h"
#include "head_pitch/HeadPitchMotion.h"
#include "head_pitch/HeadPitchPose.h"

class HeadPitchController {
public:
    void begin();
    void update(unsigned long now);

    void play(Emotion emotion, unsigned long startedAt);
    void play(CharacterAction action, unsigned long startedAt);
    void playNodding(unsigned long startedAt);

    bool isPlaying() const { return playing; }
    void release();
    void restoreNeutral();
    // Cancel the current motion and write a clamped offset immediately.
    void driveExternal(int8_t offsetDegrees);

private:
    ServoOutput servo;
    const HeadPitchMotion* currentMotion = nullptr;

    size_t currentFrameIndex = 0;
    int8_t currentOffset = 0;
    int8_t frameStartOffset = 0;

    unsigned long motionStartedAt = 0;
    unsigned long frameStartedAt = 0;

    bool playing = false;
    bool holding = false;

    void playMotion(const HeadPitchMotion& motion, unsigned long startedAt);

    void startFrame(unsigned long now);
    void updateMotion(unsigned long now);
    void advanceFrame(unsigned long now);
    void finishMotion(unsigned long now);

    void writePose(const HeadPitchPose& pose);
    void writeOffset(int offsetDegrees);
};
