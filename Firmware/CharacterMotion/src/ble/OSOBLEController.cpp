#include "ble/OSOBLEController.h"

#if ESP_ARDUINO_VERSION_MAJOR < 4

#include <BLE2902.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>

#include <cstring>
#include <string>

#include "ble/OSOBinaryProtocolV1.h"
#include "ble/OSOBluetoothGATT.h"

class OSOBLECommandCallbacks : public BLECharacteristicCallbacks {
public:
    explicit OSOBLECommandCallbacks(OSOBLEController& controller)
        : controller(controller) {}

    void onWrite(BLECharacteristic* characteristic) override {
        controller.handleCommandWrite(characteristic);
    }

private:
    OSOBLEController& controller;
};

class OSOBLEConnectionCallbacks : public BLEServerCallbacks {
public:
    explicit OSOBLEConnectionCallbacks(OSOBLEController& controller)
        : controller(controller) {}

    void onConnect(BLEServer*) override {
        controller.handleConnect();
    }

    void onDisconnect(BLEServer*) override {
        controller.handleDisconnect();
    }

private:
    OSOBLEController& controller;
};

class OSOBLESubscriptionCallbacks : public BLEDescriptorCallbacks {
public:
    explicit OSOBLESubscriptionCallbacks(OSOBLEController& controller)
        : controller(controller) {}

    void onWrite(BLEDescriptor* descriptor) override {
        controller.handleSubscriptionWrite(descriptor);
    }

private:
    OSOBLEController& controller;
};

bool OSOBLEController::begin() {
    if (emotionQueue != nullptr) {
        return true;
    }

    emotionQueue = xQueueCreate(1, sizeof(uint8_t));
    if (emotionQueue == nullptr) {
        Serial.println("BLE: failed to create emotion queue");
        return false;
    }

    BLEDevice::init(OSOBluetoothGATT::deviceName);

    server = BLEDevice::createServer();
    server->setCallbacks(new OSOBLEConnectionCallbacks(*this));

    BLEService* service = server->createService(OSOBluetoothGATT::serviceUUID);

    BLECharacteristic* commandCharacteristic = service->createCharacteristic(
        OSOBluetoothGATT::commandCharacteristicUUID,
        BLECharacteristic::PROPERTY_WRITE
    );
    commandCharacteristic->setCallbacks(new OSOBLECommandCallbacks(*this));

    deviceMessageCharacteristic = service->createCharacteristic(
        OSOBluetoothGATT::deviceMessageCharacteristicUUID,
        BLECharacteristic::PROPERTY_NOTIFY
    );

    BLE2902* notificationDescriptor = new BLE2902();
    notificationDescriptor->setCallbacks(
        new OSOBLESubscriptionCallbacks(*this)
    );
    deviceMessageCharacteristic->addDescriptor(notificationDescriptor);

    service->start();

    BLEAdvertising* advertising = BLEDevice::getAdvertising();
    advertising->addServiceUUID(OSOBluetoothGATT::serviceUUID);
    advertising->setScanResponse(true);
    advertising->start();

    Serial.printf("BLE: advertising as %s\n", OSOBluetoothGATT::deviceName);
    return true;
}

bool OSOBLEController::pollEmotion(uint8_t& emotion) {
    if (emotionQueue == nullptr) {
        return false;
    }

    return xQueueReceive(emotionQueue, &emotion, 0) == pdTRUE;
}

void OSOBLEController::handleCommandWrite(
    BLECharacteristic* characteristic
) {
    const std::string value = characteristic->getValue();
    const auto* data = reinterpret_cast<const uint8_t*>(value.data());

    if (
        value.size() == OSOBluetoothGATT::pingSize &&
        std::memcmp(
            data,
            OSOBluetoothGATT::ping,
            OSOBluetoothGATT::pingSize
        ) == 0
    ) {
        sendReadyIfSubscribed();
        return;
    }

    uint8_t emotion = 0;
    if (!OSOBinaryProtocolV1::decodeSetEmotion(data, value.size(), emotion)) {
        Serial.printf("BLE: invalid command packet (%u bytes)\n",
            static_cast<unsigned>(value.size()));
        return;
    }

    enqueueEmotion(emotion);
}

void OSOBLEController::handleConnect() {
    connected = true;
    notificationSubscribed = false;
    Serial.println("BLE: iPhone connected; waiting for NOTIFY subscription");
}

void OSOBLEController::handleDisconnect() {
    connected = false;
    notificationSubscribed = false;

    Serial.println("BLE: iPhone disconnected");
    BLEDevice::startAdvertising();
    Serial.println("BLE: advertising restarted");
}

void OSOBLEController::handleSubscriptionWrite(BLEDescriptor* descriptor) {
    const size_t valueSize = descriptor->getLength();
    const uint8_t* value = descriptor->getValue();
    notificationSubscribed =
        connected &&
        value != nullptr &&
        valueSize >= 2 &&
        (value[0] & 0x01U) != 0;

    Serial.printf(
        "BLE: notifications %s\n",
        notificationSubscribed ? "subscribed" : "unsubscribed"
    );
}

void OSOBLEController::enqueueEmotion(uint8_t emotion) {
    if (emotionQueue == nullptr) {
        return;
    }

    // 현재 모션의 완료를 기다리지 않고 가장 최근 명령으로 교체합니다.
    xQueueOverwrite(emotionQueue, &emotion);
}

void OSOBLEController::sendReadyIfSubscribed() {
    if (
        !connected ||
        !notificationSubscribed ||
        deviceMessageCharacteristic == nullptr
    ) {
        Serial.println("BLE: PING ignored until NOTIFY is subscribed");
        return;
    }

    deviceMessageCharacteristic->setValue(
        const_cast<uint8_t*>(OSOBluetoothGATT::ready),
        OSOBluetoothGATT::readySize
    );
    deviceMessageCharacteristic->notify();
    Serial.println("BLE: READY notified");
}

#endif
