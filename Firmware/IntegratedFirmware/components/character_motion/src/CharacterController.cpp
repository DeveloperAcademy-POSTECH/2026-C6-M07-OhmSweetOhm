#include "CharacterController.h"

#include "arm/ArmController.h"
#include "core/SystemTime.h"
#include "ear/EarController.h"
#include "head_pitch/HeadPitchController.h"
#include "leg/LegController.h"

using SystemTime::millis;

CharacterController::CharacterController(
    EarController& ears,
    ArmController& arms,
    HeadPitchController& headPitch,
    LegController& legs
)
    : ears(ears), arms(arms), headPitch(headPitch), legs(legs) {
}

void CharacterController::play(Emotion emotion) {
    const unsigned long startedAt = millis();
    ears.play(emotion, startedAt);
    arms.play(emotion, startedAt);
    headPitch.play(emotion, startedAt);
    legs.play(emotion, startedAt);
}

void CharacterController::play(CharacterAction action) {
    if (!isValidCharacterAction(static_cast<uint8_t>(action))) {
        return;
    }

    const unsigned long startedAt = millis();
    if (action == CharacterAction::Nod) {
        headPitch.playNodding(startedAt);
        legs.play(action, startedAt);
        return;
    }
    ears.play(action, startedAt);
    arms.play(action, startedAt);
    headPitch.play(action, startedAt);
    legs.play(action, startedAt);
}

void CharacterController::update(unsigned long now) {
    ears.update(now);
    arms.update(now);
    headPitch.update(now);
    legs.update(now);
}

bool CharacterController::isBusy() const {
    return ears.isPlaying() || arms.isPlaying() || headPitch.isPlaying() || legs.isPlaying();
}
void CharacterController::releaseUpperBody() { ears.release(); arms.release(); headPitch.release(); }
void CharacterController::restoreUpperBody() { ears.restoreNeutral(); arms.restoreNeutral(); headPitch.restoreNeutral(); }
