#pragma once

#include <atomic>
#include <cstddef>
#include <cstdint>

#include "ble/CharacterCommand.h"
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#include "nimble/nimble_npl.h"

struct ble_gap_event;
struct ble_gatt_access_ctxt;
struct ble_gatt_register_ctxt;

class BLEController {
public:
    BLEController() = default;

    bool begin();
    bool pollCommand(CharacterCommand& command);
    void updatePhoneAttachmentState(bool attached);

    BLEController(const BLEController&) = delete;
    BLEController& operator=(const BLEController&) = delete;

private:
    static int handleGapEvent(ble_gap_event* event, void* argument);
    static int handleCommandAccess(
        uint16_t connectionHandle,
        uint16_t attributeHandle,
        ble_gatt_access_ctxt* context,
        void* argument
    );
    static void handleGattRegistration(
        ble_gatt_register_ctxt* context,
        void* argument
    );
    static void handleHostReset(int reason);
    static void handleHostSync();
    static void handlePhoneAttachmentEvent(ble_npl_event* event);
    static void hostTask(void* parameter);

    bool initializeNvs();
    bool registerGattService();
    void startAdvertising();
    void handleCommand(const uint8_t* data, size_t size);
    void enqueueCommand(CharacterCommand command);
    void sendReadyIfSubscribed();
    void processPhoneAttachmentState();
    bool notifyPhoneAttachmentState(bool force);

    static BLEController* activeController;

    QueueHandle_t commandQueue = nullptr;
    ble_npl_event phoneAttachmentEvent = {};
    uint16_t connectionHandle = 0xffff;
    uint16_t deviceMessageValueHandle = 0;
    uint8_t ownAddressType = 0;
    bool connected = false;
    bool notificationSubscribed = false;
    bool handshakeReady = false;
    bool phoneAttachmentSyncEnabled = false;
    int8_t lastNotifiedPhoneAttachmentState = -1;
    std::atomic<bool> phoneAttachmentStateKnown = false;
    std::atomic<bool> phoneAttached = false;
    bool initialized = false;
};
