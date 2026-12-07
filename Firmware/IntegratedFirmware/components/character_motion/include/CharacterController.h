#pragma once

#include "core/Emotion.h"
#include "core/CharacterAction.h"

class EarController;
class ArmController;
class HeadPitchController;
class LegController;

class CharacterController {
public:
    CharacterController(
        EarController& ears,
        ArmController& arms,
        HeadPitchController& headPitch,
        LegController& legs
    );

    void play(Emotion emotion);
    void play(CharacterAction action);
    void update(unsigned long now);
    bool isBusy() const;
    void releaseUpperBody();
    void restoreUpperBody();

private:
    EarController& ears;
    ArmController& arms;
    HeadPitchController& headPitch;
    LegController& legs;
};
