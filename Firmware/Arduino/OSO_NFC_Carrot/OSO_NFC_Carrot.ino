#include <Arduino.h>
#include <Wire.h>
#include <PN532_I2C.h>
#include <PN532.h>
#include <freertos/FreeRTOS.h>
#include <freertos/queue.h>
#include <freertos/task.h>
#include "OSOCarrotConfig.h"
#include "OSOCarrotReporter.h"
#include "OSOBLELink.h"

PN532_I2C pn532Interface(Wire);
PN532 nfc(pn532Interface);
OSOBLELink ble;
OSOCarrotReporter carrot;

struct NFCSample {
    uint8_t uid[10]; // ISO14443A supports 4/7/10-byte UIDs; only the configured 7-byte carrot matches.
    uint8_t length;
    uint32_t at;
};
QueueHandle_t nfcQueue = nullptr;

bool sendToPhone(const uint8_t* bytes, size_t size, void*) {
    return ble.notify(bytes, size);
}

// The synchronous NFC driver runs off the servo/BLE loop. This task alone owns Wire/nfc.
void readNFC(void*) {
    for (;;) {
        NFCSample sample{};
        const bool found = nfc.readPassiveTargetID(PN532_MIFARE_ISO14443A, sample.uid, &sample.length,
                                                  OSOCarrotConfig::READER_TIMEOUT_MS);
        if (!found) { sample.length = 0; }
        sample.at = millis();
        xQueueOverwrite(nfcQueue, &sample);
        vTaskDelay(pdMS_TO_TICKS(OSOCarrotConfig::READER_POLL_MS));
    }
}

// MERGE POINT: replace the log with existing character.play(static_cast<Emotion>(emotion)).
// Firmware emotion values remain 0..6. NFC starts Happy (2) locally; no iPhone echo is needed.
void onEmotion(uint8_t emotion) {
    Serial.printf("SET_EMOTION: %u%s\n", emotion, emotion == 2 ? " HAPPY (ears/arms/neck hook)" : "");
}

void onNFCHappy(uint8_t emotion, void*) {
    // MERGE POINT: start existing happy ears/arms/neck motion here.
    // Connect the neck to its existing safe motion driver; no new servo angles are assumed.
    onEmotion(emotion);
}

void setup() {
    Serial.begin(115200);
    ble.begin();
    Wire.begin(OSOCarrotConfig::SDA_PIN, OSOCarrotConfig::SCL_PIN);
    Wire.setClock(100000);
    Wire.setTimeOut(50);
    nfc.begin();
    if (!nfc.getFirmwareVersion() || !nfc.SAMConfig()) {
        Serial.println("PN532 not ready: check I2C mode/pins/power; BLE serial c test still available.");
        return;
    }
    nfc.setPassiveActivationRetries(0x01);
    nfcQueue = xQueueCreate(1, sizeof(NFCSample));
    if (nfcQueue == nullptr || xTaskCreate(readNFC, "OSO_NFC", 4096, nullptr, 1, nullptr) != pdPASS) {
        Serial.println("NFC task creation failed; BLE serial c test still available.");
        return;
    }
    Serial.println("PN532 ready; carrot UID 04:DD:95:82:49:24:90");
    Serial.println("Connect iPhone, open attached eye mode; present carrot or type c for BLE-only test.");
}

void loop() {
    ble.poll();
    uint8_t emotion = 0;
    if (ble.pollEmotion(emotion)) { onEmotion(emotion); }
    NFCSample sample{};
    if (nfcQueue != nullptr && xQueueReceive(nfcQueue, &sample, 0) == pdTRUE) {
        if (sample.length > 0) {
            Serial.print("NFC UID:");
            for (uint8_t i = 0; i < sample.length && i < sizeof(sample.uid); ++i) { Serial.printf(" %02X", sample.uid[i]); }
            Serial.println();
        }
        carrot.reportUID(sample.length > 0 ? sample.uid : nullptr, sample.length, sample.at, sendToPhone, nullptr, onNFCHappy);
    }
    if (Serial.available() && Serial.read() == 'c') {
        if (!carrot.sendTestCarrot(sendToPhone, nullptr, onNFCHappy)) { Serial.println("No READY subscriber; test was not queued."); }
    }
    // MERGE POINT: existing character.update(millis()) belongs here.
    delay(1);
}
