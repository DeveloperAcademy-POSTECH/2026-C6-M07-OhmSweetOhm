#pragma once

#include "core/Emotion.h"
#include "core/CharacterAction.h"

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
    void play(CharacterAction action);
    void update(unsigned long now);

private:
    EarController& ears;
    ArmController& arms;
    HeadPitchController& headPitch;
};
