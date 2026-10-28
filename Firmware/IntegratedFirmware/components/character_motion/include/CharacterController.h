#pragma once

#include "core/Emotion.h"

class EarController;
class ArmController;
class HeadPitchController;

class CharacterController {
public:
    CharacterController(
        EarController& ears,
        ArmController& arms,
        HeadPitchController& headPitch
    );

    void play(Emotion emotion);
    void update(unsigned long now);

private:
    EarController& ears;
    ArmController& arms;
    HeadPitchController& headPitch;
};
