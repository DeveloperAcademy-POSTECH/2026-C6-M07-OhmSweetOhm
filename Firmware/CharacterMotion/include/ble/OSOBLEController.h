#pragma once

#include <Arduino.h>
#include <freertos/FreeRTOS.h>
#include <freertos/queue.h>

class BLECharacteristic;
class BLEDescriptor;
class BLEServer;

class OSOBLECommandCallbacks;
class OSOBLEConnectionCallbacks;
class OSOBLESubscriptionCallbacks;

class OSOBLEController {
public:
    OSOBLEController() = default;

    bool begin();

    // Arduino loop에서 호출합니다. 수신 대기 중인 최신 감정 하나를 반환합니다.
    bool pollEmotion(uint8_t& emotion);

    OSOBLEController(const OSOBLEController&) = delete;
    OSOBLEController& operator=(const OSOBLEController&) = delete;

private:
    friend class OSOBLECommandCallbacks;
    friend class OSOBLEConnectionCallbacks;
    friend class OSOBLESubscriptionCallbacks;

    void handleCommandWrite(BLECharacteristic* characteristic);
    void handleConnect();
    void handleDisconnect();
    void handleSubscriptionWrite(BLEDescriptor* descriptor);
    void enqueueEmotion(uint8_t emotion);
    void sendReadyIfSubscribed();

    QueueHandle_t emotionQueue = nullptr;
    BLEServer* server = nullptr;
    BLECharacteristic* deviceMessageCharacteristic = nullptr;
    bool connected = false;
    bool notificationSubscribed = false;
};
