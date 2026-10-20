#pragma once

#include <Arduino.h>

#include "core/Emotion.h"

class EarController;
class ArmController;

class CharacterController {
public:
    CharacterController(EarController& ears, ArmController& arms);

    void play(Emotion emotion);
    void update(unsigned long now);

private:
    EarController& ears;
    ArmController& arms;
};
