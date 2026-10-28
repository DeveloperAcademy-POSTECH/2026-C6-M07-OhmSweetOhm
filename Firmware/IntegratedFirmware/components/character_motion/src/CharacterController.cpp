#include "CharacterController.h"

#include "arm/ArmController.h"
#include "core/SystemTime.h"
#include "ear/EarController.h"
#include "head_pitch/HeadPitchController.h"

using SystemTime::millis;

CharacterController::CharacterController(
    EarController& ears,
    ArmController& arms,
    HeadPitchController& headPitch
)
    : ears(ears), arms(arms), headPitch(headPitch) {
}

void CharacterController::play(Emotion emotion) {
    const unsigned long startedAt = millis();
    ears.play(emotion, startedAt);
    arms.play(emotion, startedAt);
    headPitch.play(emotion, startedAt);
}

void CharacterController::update(unsigned long now) {
    ears.update(now);
    arms.update(now);
    headPitch.update(now);
}
