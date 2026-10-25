#include "OSOBLELink.h"
#include "OSOCarrotConfig.h"
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <cstring>

namespace {
class ConnectionCallbacks : public BLEServerCallbacks {
public:
    explicit ConnectionCallbacks(OSOBLELink& link) : link_(link) {}
    void onConnect(BLEServer*) override { link_.onConnect(); }
    void onDisconnect(BLEServer*) override { link_.onDisconnect(); }
private:
    OSOBLELink& link_;
};
class CommandCallbacks : public BLECharacteristicCallbacks {
public:
    explicit CommandCallbacks(OSOBLELink& link) : link_(link) {}
    void onWrite(BLECharacteristic* value) override { link_.onCommand(value); }
private:
    OSOBLELink& link_;
};
class SubscriptionCallbacks : public BLEDescriptorCallbacks {
public:
    explicit SubscriptionCallbacks(OSOBLELink& link) : link_(link) {}
    void onWrite(BLEDescriptor* value) override { link_.onSubscription(value); }
private:
    OSOBLELink& link_;
};
}

void OSOBLELink::begin() {
    BLEDevice::init(OSOCarrotConfig::DEVICE_NAME);
    auto* server = BLEDevice::createServer();
    server->setCallbacks(new ConnectionCallbacks(*this));
    auto* service = server->createService(OSOCarrotConfig::SERVICE_UUID);
    auto* command = service->createCharacteristic(OSOCarrotConfig::COMMAND_UUID, BLECharacteristic::PROPERTY_WRITE);
    command->setCallbacks(new CommandCallbacks(*this));
    message_ = service->createCharacteristic(OSOCarrotConfig::MESSAGE_UUID, BLECharacteristic::PROPERTY_NOTIFY);
    auto* descriptor = new BLE2902();
    descriptor->setCallbacks(new SubscriptionCallbacks(*this));
    message_->addDescriptor(descriptor);
    service->start();
    auto* advertising = BLEDevice::getAdvertising();
    advertising->addServiceUUID(OSOCarrotConfig::SERVICE_UUID);
    advertising->setScanResponse(true);
    advertising->start();
    Serial.println("BLE advertising; subscribe then send PING");
}

void OSOBLELink::onConnect() {
    connected_ = true;
    subscribed_ = false;
    ready_ = false;
    pingPending_ = false;
    pendingEmotion_ = -1;
    restartAdvertising_ = false;
}

void OSOBLELink::onDisconnect() {
    connected_ = false;
    subscribed_ = false;
    ready_ = false;
    pingPending_ = false;
    pendingEmotion_ = -1;
    restartAdvertising_ = true;
}

void OSOBLELink::onSubscription(BLEDescriptor* descriptor) {
    const auto* value = descriptor->getValue();
    const bool enabled = value != nullptr && descriptor->getLength() >= 2 && (value[0] & 1U) != 0;
    subscribed_ = connected_ && enabled;
    if (!subscribed_) { ready_ = false; }
}

void OSOBLELink::onCommand(BLECharacteristic* characteristic) {
    const auto value = characteristic->getValue(); // Arduino ESP32 2.x std::string / 3.x String
    const auto* bytes = reinterpret_cast<const uint8_t*>(value.c_str());
    if (value.length() == 4 && memcmp(bytes, "PING", 4) == 0) {
        if (connected_ && subscribed_) { pingPending_ = true; }
        return;
    }
    if (connected_ && ready_ && value.length() == 3 && bytes[0] == 1 && bytes[1] == 1 && bytes[2] <= 6) {
        // Most recent emotion wins. Servo updates stay in loop(), never in the BLE callback.
        pendingEmotion_ = bytes[2];
    }
}

void OSOBLELink::poll() {
    if (restartAdvertising_.exchange(false) && !connected_) { BLEDevice::startAdvertising(); }
    if (pingPending_.exchange(false) && connected_ && subscribed_ && message_ != nullptr) {
        message_->setValue(reinterpret_cast<const uint8_t*>("READY"), 5);
        message_->notify();
        ready_ = connected_ && subscribed_;
        Serial.println("READY notified");
    }
}

bool OSOBLELink::notify(const uint8_t* bytes, size_t length) {
    if (!connected_ || !subscribed_ || !ready_ || message_ == nullptr || bytes == nullptr || length == 0) { return false; }
    message_->setValue(bytes, length);
    message_->notify();
    Serial.printf("Notify: %.*s\n", static_cast<int>(length), reinterpret_cast<const char*>(bytes));
    return true; // Submitted to BLE, NOT an application acknowledgement.
}

bool OSOBLELink::pollEmotion(uint8_t& emotion) {
    const int pending = pendingEmotion_.exchange(-1);
    if (pending < 0 || !connected_ || !ready_) { return false; }
    emotion = static_cast<uint8_t>(pending);
    return true;
}
