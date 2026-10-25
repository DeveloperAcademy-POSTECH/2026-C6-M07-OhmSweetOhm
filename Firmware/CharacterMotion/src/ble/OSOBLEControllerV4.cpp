#include "ble/OSOBLEController.h"

#if ESP_ARDUINO_VERSION_MAJOR >= 4

#include <BLE.h>
#include <cstring>

#include "ble/OSOBinaryProtocolV1.h"
#include "ble/OSOBluetoothGATT.h"

bool OSOBLEController::begin() {
    if (emotionQueue != nullptr) {
        return true;
    }

    emotionQueue = xQueueCreate(1, sizeof(uint8_t));
    if (emotionQueue == nullptr) {
        Serial.println("BLE: failed to create emotion queue");
        return false;
    }

    const auto fail = [this](const char* message) {
        Serial.println(message);
        BLE.end();
        vQueueDelete(emotionQueue);
        emotionQueue = nullptr;
        return false;
    };

    if (!BLE.begin(OSOBluetoothGATT::deviceName)) {
        return fail("BLE: initialization failed");
    }

    server = BLE.createServer();
    if (!server) {
        return fail("BLE: failed to create server");
    }
    server.onConnect([this](const BLEServer&, const BLEConnInfo&) {
        handleConnect();
    });
    server.onDisconnect([this](const BLEServer&, const BLEConnInfo&, uint8_t) {
        handleDisconnect();
    });

    BLEService service = server.createService(OSOBluetoothGATT::serviceUUID);
    if (!service) {
        return fail("BLE: failed to create service");
    }

    BLECharacteristic commandCharacteristic = service.createCharacteristic(
        OSOBluetoothGATT::commandCharacteristicUUID,
        BLEProperty::Write,
        BLEPermission::WriteOpen
    );
    if (!commandCharacteristic) {
        return fail("BLE: failed to create command characteristic");
    }
    commandCharacteristic.onWrite(
        [this](const BLECharacteristic& characteristic, const BLEConnInfo&) {
            handleCommandWrite(characteristic);
        }
    );

    deviceMessageCharacteristic = service.createCharacteristic(
        OSOBluetoothGATT::deviceMessageCharacteristicUUID,
        BLEProperty::Notify,
        BLEPermission::None
    );
    if (!deviceMessageCharacteristic) {
        return fail("BLE: failed to create notification characteristic");
    }
    // The new BLE API creates the CCCD for Notify automatically.
    deviceMessageCharacteristic.onSubscribe(
        [this](const BLECharacteristic&, const BLEConnInfo&, uint16_t value) {
            notificationSubscribed = connected && (value & 0x01U) != 0;
            Serial.printf("BLE: notifications %s\n",
                notificationSubscribed ? "subscribed" : "unsubscribed");
        }
    );

    if (!server.start()) {
        return fail("BLE: failed to start server");
    }

    BLEAdvertising advertising = BLE.getAdvertising();
    advertising.addServiceUUID(OSOBluetoothGATT::serviceUUID);
    advertising.setScanResponse(true);
    if (!advertising.start()) {
        return fail("BLE: failed to start advertising");
    }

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
    const BLECharacteristic& characteristic
) {
    size_t valueSize = 0;
    const uint8_t* data = characteristic.getValue(&valueSize);
    if (
        valueSize == OSOBluetoothGATT::pingSize &&
        data != nullptr &&
        std::memcmp(data, OSOBluetoothGATT::ping, valueSize) == 0
    ) {
        sendReadyIfSubscribed();
        return;
    }

    uint8_t emotion = 0;
    if (!OSOBinaryProtocolV1::decodeSetEmotion(data, valueSize, emotion)) {
        Serial.printf("BLE: invalid command packet (%u bytes)\n",
            static_cast<unsigned>(valueSize));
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
    if (!server.startAdvertising()) {
        Serial.println("BLE: failed to restart advertising");
        return;
    }
    Serial.println("BLE: advertising restarted");
}

void OSOBLEController::enqueueEmotion(uint8_t emotion) {
    if (emotionQueue != nullptr) {
        xQueueOverwrite(emotionQueue, &emotion);
    }
}

void OSOBLEController::sendReadyIfSubscribed() {
    if (!connected || !notificationSubscribed || !deviceMessageCharacteristic) {
        Serial.println("BLE: PING ignored until NOTIFY is subscribed");
        return;
    }

    deviceMessageCharacteristic.setValue(
        OSOBluetoothGATT::ready,
        OSOBluetoothGATT::readySize
    );
    if (deviceMessageCharacteristic.notify()) {
        Serial.println("BLE: READY notified");
    } else {
        Serial.println("BLE: READY notification failed");
    }
}

#endif
