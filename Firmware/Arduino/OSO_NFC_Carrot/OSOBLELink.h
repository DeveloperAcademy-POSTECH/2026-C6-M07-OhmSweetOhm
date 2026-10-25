#pragma once
#include <Arduino.h>
#include <atomic>

class BLECharacteristic;
class BLEDescriptor;
class OSOBLELink {
public:
    void begin();
    void poll();
    bool notify(const uint8_t* bytes, size_t length);
    bool pollEmotion(uint8_t& emotion);

    // Forwarders for the BLE callback classes; application code normally uses poll().
    void onConnect();
    void onDisconnect();
    void onSubscription(BLEDescriptor* descriptor);
    void onCommand(BLECharacteristic* characteristic);

private:
    BLECharacteristic* message_ = nullptr;
    std::atomic<bool> connected_{false};
    std::atomic<bool> subscribed_{false};
    std::atomic<bool> ready_{false};
    std::atomic<bool> pingPending_{false};
    std::atomic<bool> restartAdvertising_{false};
    std::atomic<int> pendingEmotion_{-1};
};
