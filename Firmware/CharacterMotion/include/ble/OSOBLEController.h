#pragma once

#include <Arduino.h>
#include <esp_arduino_version.h>
#include <freertos/FreeRTOS.h>
#include <freertos/queue.h>

#if ESP_ARDUINO_VERSION_MAJOR >= 4
#include <BLE.h>
#else
class BLECharacteristic;
class BLEDescriptor;
class BLEServer;

class OSOBLECommandCallbacks;
class OSOBLEConnectionCallbacks;
class OSOBLESubscriptionCallbacks;
#endif

class OSOBLEController {
public:
    OSOBLEController() = default;

    bool begin();

    // Arduino loop에서 호출합니다. 수신 대기 중인 최신 감정 하나를 반환합니다.
    bool pollEmotion(uint8_t& emotion);

    OSOBLEController(const OSOBLEController&) = delete;
    OSOBLEController& operator=(const OSOBLEController&) = delete;

private:
#if ESP_ARDUINO_VERSION_MAJOR < 4
    friend class OSOBLECommandCallbacks;
    friend class OSOBLEConnectionCallbacks;
    friend class OSOBLESubscriptionCallbacks;

    void handleCommandWrite(BLECharacteristic* characteristic);
#else
    void handleCommandWrite(const BLECharacteristic& characteristic);
#endif
    void handleConnect();
    void handleDisconnect();
#if ESP_ARDUINO_VERSION_MAJOR < 4
    void handleSubscriptionWrite(BLEDescriptor* descriptor);
#endif
    void enqueueEmotion(uint8_t emotion);
    void sendReadyIfSubscribed();

    QueueHandle_t emotionQueue = nullptr;
#if ESP_ARDUINO_VERSION_MAJOR >= 4
    BLEServer server;
    BLECharacteristic deviceMessageCharacteristic;
#else
    BLEServer* server = nullptr;
    BLECharacteristic* deviceMessageCharacteristic = nullptr;
#endif
    bool connected = false;
    bool notificationSubscribed = false;
};
