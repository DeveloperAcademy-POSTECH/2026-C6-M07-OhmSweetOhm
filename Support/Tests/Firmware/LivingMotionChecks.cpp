#include <cassert>
#include <cmath>
#include <cstdio>
#include <map>
#include <vector>
#include "CharacterController.h"
#include "arm/ArmController.h"
#include "ear/EarController.h"
#include "config/AppConfig.h"

unsigned long testNow = 0;
TestSerial Serial;
struct Command { unsigned long time; uint8_t pin; int angle; };
std::vector<Command> commands;
uint8_t ServoOutput::nextChannel = 0;

// Capture controller output instead of attaching PWM or physical servos.
void ServoOutput::setPeriodHertz(uint16_t frequency) { frequencyHz = frequency; }
int ServoOutput::attach(uint8_t pin, int, int) {
    attachedPin = pin;
    isAttached = true;
    return 0;
}
bool ServoOutput::attached() const { return isAttached; }
void ServoOutput::write(int angle) { commands.push_back({testNow, attachedPin, angle}); }

int main() {
    EarController ears;
    ArmController arms;
    ServoOutput leftShoulder, leftArm, rightShoulder, rightArm;
    ears.begin();
    arms.begin(leftShoulder, leftArm, rightShoulder, rightArm);
    CharacterController character(ears, arms);
    for (testNow = 0; testNow <= 13000; ++testNow) { character.update(testNow); }

    std::map<uint8_t, int> last;
    bool earMoved = false, armMoved = false;
    for (const auto& command : commands) {
        assert(command.angle >= 0 && command.angle <= 180);
        if (last.count(command.pin)) {
            assert(std::abs(command.angle - last[command.pin]) <= 1 && "Idle must interpolate instead of jumping");
        }
        if (command.pin == AppConfig::LEFT_EAR_PIN) {
            assert(command.angle >= 115 && command.angle <= 125);
            earMoved |= command.angle != 120;
        }
        if (command.pin == AppConfig::LEFT_SHOULDER_PIN) {
            assert(command.angle >= 173 && command.angle <= 180);
            armMoved |= command.angle != 180;
        }
        last[command.pin] = command.angle;
    }
    assert(earMoved && armMoved);
    assert(last[AppConfig::LEFT_EAR_PIN] == 120 && last[AppConfig::RIGHT_EAR_PIN] == 60);
    assert(last[AppConfig::LEFT_SHOULDER_PIN] == 180 && last[AppConfig::RIGHT_SHOULDER_PIN] == 0);

    // Interrupt an idle excursion, then interrupt a semantic reaction.
    for (; testNow <= 15200; ++testNow) { character.update(testNow); }
    character.play(Emotion::Angry);
    for (; testNow <= 15500; ++testNow) { character.update(testNow); }
    character.play(Emotion::Happy);
    const auto began = testNow;
    for (; testNow <= began + 2340; ++testNow) { character.update(testNow); }
    assert(!ears.isPlaying() && !arms.isPlaying());
    last.clear();
    for (const auto& command : commands) { last[command.pin] = command.angle; }
    assert(last[AppConfig::LEFT_EAR_PIN] == 120 && last[AppConfig::RIGHT_EAR_PIN] == 60);
    assert(last[AppConfig::LEFT_SHOULDER_PIN] == 180 && last[AppConfig::RIGHT_SHOULDER_PIN] == 0);
    std::puts("PASS: bounded smooth ear/arm idle gestures, neutral returns, interruption and shared reaction completion");
}
