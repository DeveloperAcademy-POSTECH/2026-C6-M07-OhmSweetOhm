#include <Arduino.h>

#include "OSOBLEController.h"

namespace {

OSOBLEController bleController;

const char* emotionName(uint8_t emotion) {
    switch (emotion) {
        case 0:
            return "Idle";
        case 1:
            return "Greeting";
        case 2:
            return "Happy";
        case 3:
            return "Surprised";
        case 4:
            return "Questioned";
        case 5:
            return "Disappointed";
        case 6:
            return "Angry";
        default:
            return "Invalid";
    }
}

}  // namespace

void setup() {
    Serial.begin(115200);
    delay(500);

    if (!bleController.begin()) {
        Serial.println("BLE initialization failed");
    }
}

void loop() {
    uint8_t emotion = 0;
    if (bleController.pollEmotion(emotion)) {
        Serial.printf(
            "SET_EMOTION received: %s (%u)\n",
            emotionName(emotion),
            emotion
        );
    }

    delay(1);
}
