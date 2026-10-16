#include "CharacterController.h"

#include "arm/ArmController.h"
#include "ear/EarController.h"

CharacterController::CharacterController(EarController& ears, ArmController& arms)
    : ears(ears), arms(arms) {
}

void CharacterController::play(Emotion emotion) {
    const unsigned long startedAt = millis();
    ears.play(emotion, startedAt);
    arms.play(emotion, startedAt);
}

void CharacterController::update(unsigned long now) {
    ears.update(now);
    arms.update(now);
}

