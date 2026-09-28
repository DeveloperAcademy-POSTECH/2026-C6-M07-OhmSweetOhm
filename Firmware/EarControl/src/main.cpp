#include <Arduino.h>

#include "BLEController.h"
#include "EarController.h"

EarController ears;
BLEController ble;

void setup() {
    Serial.begin(115200);
    delay(500);

    randomSeed(esp_random());

    ears.begin();
    ble.begin(&ears);
}

void loop() {
    ble.update();
    ears.update(millis());

    delay(1);
}