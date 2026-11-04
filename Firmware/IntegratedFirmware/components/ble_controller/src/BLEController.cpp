#include "ble/BLEController.h"
#include "../../NFC/include/NFCBridge.h"
#include "../../NFC/include/NFCIntegration.h"


#include <array>
#include <cstring>

#include "ble/BinaryProtocolV1.h"
#include "ble/BluetoothGATT.h"
#include "esp_err.h"
#include "esp_log.h"
#include "host/ble_hs.h"
#include "host/ble_uuid.h"
#include "host/util/util.h"
#include "nimble/nimble_port.h"
#include "nimble/nimble_port_freertos.h"
#include "nvs_flash.h"
#include "os/os_mbuf.h"
#include "services/gap/ble_svc_gap.h"
#include "services/gatt/ble_svc_gatt.h"

namespace {

constexpr char tag[] = "BLEController";
constexpr uint16_t invalidConnectionHandle = 0xffff;
struct NFCTag { NFCBridge::Tag event; uint32_t generation; };
QueueHandle_t nfcTags = nullptr;
QueueHandle_t nfcMotions = nullptr;
ble_npl_event nfcEvent{};
NFCIntegration nfcIntegration;
std::atomic<uint32_t> nfcGeneration{0};
uint32_t nextNFCGeneration = 0;
uint16_t nfcConnection = invalidConnectionHandle, nfcAttribute = 0;

bool notifyNFC(const uint8_t* data, size_t size) {
    if (nfcGeneration.load() == 0 || nfcConnection == invalidConnectionHandle || !nfcAttribute) return false;
    os_mbuf* packet = ble_hs_mbuf_from_flat(data, size);
    return packet && ble_gatts_notify_custom(nfcConnection, nfcAttribute, packet) == 0;
}
void setNFCReady(bool ready, uint16_t connection = invalidConnectionHandle, uint16_t attribute = 0) {
    nfcGeneration.store(0);
    nfcIntegration.connected(false);
    nfcConnection = connection; nfcAttribute = attribute;
    if (nfcTags) xQueueReset(nfcTags);
    if (ready) {
        if (++nextNFCGeneration == 0) ++nextNFCGeneration;
        nfcIntegration.connected(true);
        nfcGeneration.store(nextNFCGeneration);
    }
}
void handleNFCEvent(ble_npl_event*) {
    const auto now = NFCBridge::nowMs();
    // Expire before accepting any new work.
    nfcIntegration.update(now, notifyNFC);
    NFCTag tagEvent{};
    while (nfcTags && xQueueReceive(nfcTags, &tagEvent, 0) == pdTRUE) {
        if (tagEvent.generation != nfcGeneration.load() || tagEvent.generation == 0) continue;
        nfcIntegration.tag(tagEvent.event.sequence, tagEvent.event.uid.data(), 7, now, notifyNFC);
    }
}


// BLE_UUID128_INIT expects the canonical UUID bytes in little-endian order.
const ble_uuid128_t serviceUuid = BLE_UUID128_INIT(
    0xd5, 0xd1, 0xbe, 0x09, 0xed, 0xb6, 0x02, 0xbb,
    0xd7, 0x4c, 0x96, 0x0e, 0x8e, 0x2e, 0x4a, 0xb0
);

const ble_uuid128_t commandCharacteristicUuid = BLE_UUID128_INIT(
    0xde, 0xec, 0x9c, 0xa3, 0xe6, 0x79, 0xb4, 0x8f,
    0x25, 0x45, 0x1e, 0xb0, 0xac, 0x72, 0xf4, 0x26
);

const ble_uuid128_t deviceMessageCharacteristicUuid = BLE_UUID128_INIT(
    0x3f, 0xc7, 0x59, 0x27, 0xbe, 0x8b, 0x9e, 0xb4,
    0xdf, 0x42, 0xe9, 0x81, 0x11, 0x34, 0x57, 0x25
);

}  // namespace

BLEController* BLEController::activeController = nullptr;

bool BLEController::begin() {
    if (initialized) {
        return true;
    }

    nfcTags = xQueueCreate(4, sizeof(NFCTag));
    nfcMotions = xQueueCreate(4, sizeof(uint8_t));
    if (!nfcTags || !nfcMotions) {
        if (nfcTags) vQueueDelete(nfcTags);
        if (nfcMotions) vQueueDelete(nfcMotions);
        nfcTags = nfcMotions = nullptr;
        return false;
    }
    commandQueue = xQueueCreate(1, sizeof(CharacterCommand));
    if (commandQueue == nullptr) {
        ESP_LOGE(tag, "Failed to create character command queue");
        return false;
    }

    if (!initializeNvs()) {
        vQueueDelete(commandQueue);
        commandQueue = nullptr;
        return false;
    }

    const esp_err_t initResult = nimble_port_init();
    if (initResult != ESP_OK) {
        ESP_LOGE(tag, "Failed to initialize NimBLE: %s", esp_err_to_name(initResult));
        vQueueDelete(commandQueue);
        commandQueue = nullptr;
        return false;
    }

    activeController = this;
    ble_hs_cfg.reset_cb = handleHostReset;
    ble_hs_cfg.sync_cb = handleHostSync;
    ble_hs_cfg.gatts_register_cb = handleGattRegistration;

    if (!registerGattService()) {
        activeController = nullptr;
        nimble_port_deinit();
        vQueueDelete(commandQueue);
        commandQueue = nullptr;
        return false;
    }

    const int nameResult = ble_svc_gap_device_name_set(BluetoothGATT::deviceName);
    if (nameResult != 0) {
        ESP_LOGE(tag, "Failed to set BLE device name: %d", nameResult);
        activeController = nullptr;
        nimble_port_deinit();
        vQueueDelete(commandQueue);
        commandQueue = nullptr;
        return false;
    }

    // NimBLE installs the NPL functions during nimble_port_init().
    ble_npl_event_init(&nfcEvent, handleNFCEvent, nullptr);
    ble_npl_event_init(
        &phoneAttachmentEvent,
        handlePhoneAttachmentEvent,
        this
    );
    initialized = true;
    nimble_port_freertos_init(hostTask);
    return true;
}

bool BLEController::pollCommand(CharacterCommand& command) {
    if (commandQueue == nullptr) {
        return false;
    }

    return xQueueReceive(commandQueue, &command, 0) == pdTRUE;
}

void BLEController::updatePhoneAttachmentState(bool attached) {
    phoneAttached.store(attached);
    phoneAttachmentStateKnown.store(true);

    if (!initialized) {
        return;
    }

    ble_npl_eventq* eventQueue = nimble_port_get_dflt_eventq();
    if (eventQueue == nullptr) {
        ESP_LOGE(tag, "Failed to schedule phone attachment notification");
        return;
    }

    // NimBLE coalesces duplicate submissions of the same event. The callback
    // reads the latest atomic sensor state, so rapid changes cannot queue stale
    // snapshots or race the host callbacks.
    ble_npl_eventq_put(eventQueue, &phoneAttachmentEvent);
}

bool BLEController::initializeNvs() {
    esp_err_t result = nvs_flash_init();
    if (
        result == ESP_ERR_NVS_NO_FREE_PAGES ||
        result == ESP_ERR_NVS_NEW_VERSION_FOUND
    ) {
        result = nvs_flash_erase();
        if (result == ESP_OK) {
            result = nvs_flash_init();
        }
    }

    if (result != ESP_OK) {
        ESP_LOGE(tag, "Failed to initialize NVS: %s", esp_err_to_name(result));
        return false;
    }

    return true;
}

bool BLEController::registerGattService() {
    ESP_LOGD(
        tag,
        "Registering service %s (WRITE %s, NOTIFY %s)",
        BluetoothGATT::serviceUUID,
        BluetoothGATT::commandCharacteristicUUID,
        BluetoothGATT::deviceMessageCharacteristicUUID
    );

    ble_svc_gap_init();
    ble_svc_gatt_init();

    static ble_gatt_chr_def characteristics[3] = {};
    static ble_gatt_svc_def services[2] = {};

    characteristics[0] = {};
    characteristics[0].uuid = &commandCharacteristicUuid.u;
    characteristics[0].access_cb = handleCommandAccess;
    characteristics[0].arg = this;
    characteristics[0].flags = BLE_GATT_CHR_F_WRITE;

    characteristics[1] = {};
    characteristics[1].uuid = &deviceMessageCharacteristicUuid.u;
    characteristics[1].access_cb = handleCommandAccess;
    characteristics[1].arg = this;
    characteristics[1].flags = BLE_GATT_CHR_F_NOTIFY;
    characteristics[1].val_handle = &deviceMessageValueHandle;

    characteristics[2] = {};

    services[0] = {};
    services[0].type = BLE_GATT_SVC_TYPE_PRIMARY;
    services[0].uuid = &serviceUuid.u;
    services[0].characteristics = characteristics;
    services[1] = {};

    int result = ble_gatts_count_cfg(services);
    if (result == 0) {
        result = ble_gatts_add_svcs(services);
    }

    if (result != 0) {
        ESP_LOGE(tag, "Failed to register GATT service: %d", result);
        return false;
    }

    ESP_LOGI(tag, "GATT service definition accepted");
    return true;
}

void BLEController::handleGattRegistration(
    ble_gatt_register_ctxt* context,
    void*
) {
    if (context == nullptr) {
        return;
    }

    char uuid[BLE_UUID_STR_LEN] = {};
    switch (context->op) {
        case BLE_GATT_REGISTER_OP_SVC:
            ESP_LOGI(
                tag,
                "GATT service registered: uuid=%s handle=%u",
                ble_uuid_to_str(context->svc.svc_def->uuid, uuid),
                static_cast<unsigned>(context->svc.handle)
            );
            break;

        case BLE_GATT_REGISTER_OP_CHR:
            ESP_LOGI(
                tag,
                "GATT characteristic registered: uuid=%s def_handle=%u value_handle=%u",
                ble_uuid_to_str(context->chr.chr_def->uuid, uuid),
                static_cast<unsigned>(context->chr.def_handle),
                static_cast<unsigned>(context->chr.val_handle)
            );
            break;

        case BLE_GATT_REGISTER_OP_DSC:
            ESP_LOGI(
                tag,
                "GATT descriptor registered: uuid=%s handle=%u",
                ble_uuid_to_str(context->dsc.dsc_def->uuid, uuid),
                static_cast<unsigned>(context->dsc.handle)
            );
            break;

        default:
            ESP_LOGW(tag, "Unknown GATT registration operation: %u", context->op);
            break;
    }
}

void BLEController::handleHostReset(int reason) {
    setNFCReady(false);
    if (activeController != nullptr) {
        activeController->connectionHandle = invalidConnectionHandle;
        activeController->connected = false;
        activeController->notificationSubscribed = false;
        activeController->handshakeReady = false;
        activeController->phoneAttachmentSyncEnabled = false;
        activeController->lastNotifiedPhoneAttachmentState = -1;
    }

    ESP_LOGE(tag, "NimBLE host reset: %d", reason);
}

void BLEController::handleHostSync() {
    if (activeController == nullptr) {
        return;
    }

    int result = ble_hs_util_ensure_addr(0);
    if (result == 0) {
        result = ble_hs_id_infer_auto(0, &activeController->ownAddressType);
    }

    if (result != 0) {
        ESP_LOGE(tag, "Failed to configure BLE identity address: %d", result);
        return;
    }

    uint8_t address[6] = {};
    result = ble_hs_id_copy_addr(activeController->ownAddressType, address, nullptr);
    if (result == 0) {
        ESP_LOGI(
            tag,
            "NimBLE host synced: address_type=%u address=%02x:%02x:%02x:%02x:%02x:%02x",
            static_cast<unsigned>(activeController->ownAddressType),
            address[5],
            address[4],
            address[3],
            address[2],
            address[1],
            address[0]
        );
    } else {
        ESP_LOGW(tag, "Failed to read BLE identity address: %d", result);
    }

    activeController->startAdvertising();
}

void BLEController::handlePhoneAttachmentEvent(ble_npl_event* event) {
    if (event == nullptr) {
        return;
    }

    auto* controller = static_cast<BLEController*>(
        ble_npl_event_get_arg(event)
    );
    if (controller != nullptr) {
        controller->processPhoneAttachmentState();
    }
}

void BLEController::hostTask(void*) {
    ESP_LOGI(tag, "NimBLE host task started");
    nimble_port_run();
    nimble_port_freertos_deinit();
}

void BLEController::startAdvertising() {
    ble_hs_adv_fields advertisingFields = {};
    advertisingFields.flags = BLE_HS_ADV_F_DISC_GEN | BLE_HS_ADV_F_BREDR_UNSUP;
    advertisingFields.uuids128 = &serviceUuid;
    advertisingFields.num_uuids128 = 1;
    advertisingFields.uuids128_is_complete = 1;

    int result = ble_gap_adv_set_fields(&advertisingFields);
    if (result != 0) {
        ESP_LOGE(tag, "Failed to set advertising data: %d", result);
        return;
    }

    ble_hs_adv_fields scanResponseFields = {};
    scanResponseFields.name = reinterpret_cast<const uint8_t*>(BluetoothGATT::deviceName);
    scanResponseFields.name_len = std::strlen(BluetoothGATT::deviceName);
    scanResponseFields.name_is_complete = 1;

    result = ble_gap_adv_rsp_set_fields(&scanResponseFields);
    if (result != 0) {
        ESP_LOGE(tag, "Failed to set scan response data: %d", result);
        return;
    }

    ble_gap_adv_params parameters = {};
    parameters.conn_mode = BLE_GAP_CONN_MODE_UND;
    parameters.disc_mode = BLE_GAP_DISC_MODE_GEN;

    result = ble_gap_adv_start(
        ownAddressType,
        nullptr,
        BLE_HS_FOREVER,
        &parameters,
        handleGapEvent,
        this
    );
    if (result != 0) {
        ESP_LOGE(tag, "Failed to start advertising: %d", result);
        return;
    }

    ESP_LOGI(
        tag,
        "Advertising started: name=%s service=%s address_type=%u",
        BluetoothGATT::deviceName,
        BluetoothGATT::serviceUUID,
        static_cast<unsigned>(ownAddressType)
    );
}

int BLEController::handleGapEvent(ble_gap_event* event, void* argument) {
    auto* controller = static_cast<BLEController*>(argument);
    if (controller == nullptr || event == nullptr) {
        return 0;
    }

    switch (event->type) {
        case BLE_GAP_EVENT_CONNECT:
            setNFCReady(false);
            if (event->connect.status == 0) {
                controller->connectionHandle = event->connect.conn_handle;
                controller->connected = true;
                controller->notificationSubscribed = false;
                controller->handshakeReady = false;
                controller->phoneAttachmentSyncEnabled = false;
                controller->lastNotifiedPhoneAttachmentState = -1;
                ESP_LOGI(
                    tag,
                    "GAP connected: conn_handle=%u; waiting for NOTIFY subscription",
                    static_cast<unsigned>(event->connect.conn_handle)
                );
            } else {
                ESP_LOGW(
                    tag,
                    "GAP connection failed: status=%d",
                    event->connect.status
                );
                controller->startAdvertising();
            }
            return 0;

        case BLE_GAP_EVENT_DISCONNECT:
            setNFCReady(false);
            controller->connectionHandle = invalidConnectionHandle;
            controller->connected = false;
            controller->notificationSubscribed = false;
            controller->handshakeReady = false;
            controller->phoneAttachmentSyncEnabled = false;
            controller->lastNotifiedPhoneAttachmentState = -1;
            ESP_LOGI(tag, "iPhone disconnected; reason=%d", event->disconnect.reason);
            controller->startAdvertising();
            return 0;

        case BLE_GAP_EVENT_SUBSCRIBE:
            ESP_LOGI(
                tag,
                "GAP subscribe: conn_handle=%u attr_handle=%u expected_handle=%u notify=%u indicate=%u",
                static_cast<unsigned>(event->subscribe.conn_handle),
                static_cast<unsigned>(event->subscribe.attr_handle),
                static_cast<unsigned>(controller->deviceMessageValueHandle),
                static_cast<unsigned>(event->subscribe.cur_notify),
                static_cast<unsigned>(event->subscribe.cur_indicate)
            );
            if (event->subscribe.attr_handle == controller->deviceMessageValueHandle) {
                controller->notificationSubscribed =
                    controller->connected && event->subscribe.cur_notify != 0;
                if (!controller->notificationSubscribed) {
                    setNFCReady(false);
                    controller->handshakeReady = false;
                    controller->phoneAttachmentSyncEnabled = false;
                    controller->lastNotifiedPhoneAttachmentState = -1;
                }
                ESP_LOGI(
                    tag,
                    "Notifications %s",
                    controller->notificationSubscribed ? "subscribed" : "unsubscribed"
                );
            }
            return 0;

        case BLE_GAP_EVENT_ADV_COMPLETE:
            ESP_LOGW(
                tag,
                "Advertising completed: reason=%d connected=%s",
                event->adv_complete.reason,
                controller->connected ? "true" : "false"
            );
            if (!controller->connected) {
                controller->startAdvertising();
            }
            return 0;

        case BLE_GAP_EVENT_NOTIFY_TX:
            if (event->notify_tx.status == 0) {
                ESP_LOGI(
                    tag,
                    "Notification transmitted: conn_handle=%u attr_handle=%u",
                    static_cast<unsigned>(event->notify_tx.conn_handle),
                    static_cast<unsigned>(event->notify_tx.attr_handle)
                );
            } else {
                ESP_LOGW(tag, "Notification failed: %d", event->notify_tx.status);
            }
            return 0;

        default:
            return 0;
    }
}

int BLEController::handleCommandAccess(
    uint16_t connectionHandle,
    uint16_t attributeHandle,
    ble_gatt_access_ctxt* context,
    void* argument
) {
    auto* controller = static_cast<BLEController*>(argument);
    if (
        controller == nullptr ||
        context == nullptr ||
        context->op != BLE_GATT_ACCESS_OP_WRITE_CHR
    ) {
        return BLE_ATT_ERR_UNLIKELY;
    }

    const uint16_t packetSize = OS_MBUF_PKTLEN(context->om);
    ESP_LOGI(
        tag,
        "Command write received: conn_handle=%u attr_handle=%u size=%u",
        static_cast<unsigned>(connectionHandle),
        static_cast<unsigned>(attributeHandle),
        static_cast<unsigned>(packetSize)
    );
    std::array<uint8_t, 7> packet = {};
    if (packetSize > packet.size()) {
        ESP_LOGW(
            tag,
            "Invalid command packet (%u bytes)",
            static_cast<unsigned>(packetSize)
        );
        return 0;
    }

    uint16_t copiedSize = 0;
    const int result = ble_hs_mbuf_to_flat(
        context->om,
        packet.data(),
        packet.size(),
        &copiedSize
    );
    if (result != 0) {
        ESP_LOGE(tag, "Failed to read command packet: %d", result);
        return BLE_ATT_ERR_UNLIKELY;
    }

    controller->handleCommand(packet.data(), copiedSize);
    return 0;
}

void BLEController::handleCommand(const uint8_t* data, size_t size) {
    if (size == 7 && data[0] == 1 && data[1] == NFCProtocol::feedType) {
        nfcIntegration.update(NFCBridge::nowMs(), notifyNFC);
        nfcIntegration.command(data, size, [](uint8_t emotion) {
            return nfcMotions && xQueueSend(nfcMotions, &emotion, 0) == pdTRUE;
        }, notifyNFC);
        return;
    }
    if (
        size == BluetoothGATT::pingSize &&
        std::memcmp(data, BluetoothGATT::ping, BluetoothGATT::pingSize) == 0
    ) {
        ESP_LOGI(tag, "PING received");
        sendReadyIfSubscribed();
        return;
    }

    if (BinaryProtocolV1::decodePhoneAttachmentStateRequest(data, size)) {
        if (!handshakeReady) {
            ESP_LOGW(tag, "Phone attachment state request ignored before READY");
            return;
        }

        ESP_LOGI(tag, "Phone attachment state requested");
        phoneAttachmentSyncEnabled = true;
        lastNotifiedPhoneAttachmentState = -1;
        notifyPhoneAttachmentState(true);
        return;
    }

    uint8_t emotion = 0;
    if (BinaryProtocolV1::decodeSetEmotion(data, size, emotion)) {
        enqueueCommand({CharacterCommandType::Emotion, emotion});
        ESP_LOGI(tag, "Emotion command queued: %u", static_cast<unsigned>(emotion));
        return;
    }

    uint8_t action = 0;
    if (BinaryProtocolV1::decodeSetAction(data, size, action)) {
        enqueueCommand({CharacterCommandType::Action, action});
        ESP_LOGI(tag, "Character action queued: %u", static_cast<unsigned>(action));
        return;
    }

    ESP_LOGW(tag, "Invalid command packet (%u bytes)", static_cast<unsigned>(size));
}

void BLEController::enqueueCommand(CharacterCommand command) {
    if (commandQueue != nullptr) {
        xQueueOverwrite(commandQueue, &command);
    }
}

void BLEController::sendReadyIfSubscribed() {
    setNFCReady(false);
    handshakeReady = false;
    phoneAttachmentSyncEnabled = false;
    lastNotifiedPhoneAttachmentState = -1;

    if (
        !connected ||
        !notificationSubscribed ||
        connectionHandle == invalidConnectionHandle ||
        deviceMessageValueHandle == 0
    ) {
        ESP_LOGW(tag, "PING ignored until NOTIFY is subscribed");
        return;
    }

    os_mbuf* packet = ble_hs_mbuf_from_flat(
        BluetoothGATT::ready,
        BluetoothGATT::readySize
    );
    if (packet == nullptr) {
        ESP_LOGE(tag, "Failed to allocate READY notification");
        return;
    }

    const int result = ble_gatts_notify_custom(
        connectionHandle,
        deviceMessageValueHandle,
        packet
    );
    if (result != 0) {
        ESP_LOGE(tag, "Failed to notify READY: %d", result);
        return;
    }

    handshakeReady = true;
    setNFCReady(true, connectionHandle, deviceMessageValueHandle);
    ESP_LOGI(tag, "READY notified");
}

void BLEController::processPhoneAttachmentState() {
    if (!phoneAttachmentSyncEnabled) {
        return;
    }

    notifyPhoneAttachmentState(false);
}

bool BLEController::notifyPhoneAttachmentState(bool force) {
    if (
        !connected ||
        !notificationSubscribed ||
        !handshakeReady ||
        !phoneAttachmentSyncEnabled ||
        connectionHandle == invalidConnectionHandle ||
        deviceMessageValueHandle == 0
    ) {
        return false;
    }

    if (!phoneAttachmentStateKnown.load()) {
        ESP_LOGW(tag, "Phone attachment state is not available");
        return false;
    }

    const bool attached = phoneAttached.load();
    const int8_t encodedState = attached
        ? BinaryProtocolV1::phoneAttached
        : BinaryProtocolV1::phoneDetached;
    if (!force && lastNotifiedPhoneAttachmentState == encodedState) {
        return true;
    }

    const auto payload = BinaryProtocolV1::encodePhoneAttachmentState(attached);
    os_mbuf* packet = ble_hs_mbuf_from_flat(payload.data(), payload.size());
    if (packet == nullptr) {
        ESP_LOGE(tag, "Failed to allocate phone attachment notification");
        return false;
    }

    const int result = ble_gatts_notify_custom(
        connectionHandle,
        deviceMessageValueHandle,
        packet
    );
    if (result != 0) {
        ESP_LOGE(tag, "Failed to notify phone attachment state: %d", result);
        return false;
    }

    lastNotifiedPhoneAttachmentState = encodedState;
    ESP_LOGI(
        tag,
        "Phone attachment state notified: %s",
        attached ? "ATTACHED" : "DETACHED"
    );
    return true;
}

uint32_t NFCBridge::generation() { return nfcGeneration.load(); }
void NFCBridge::tick() {
    if (nfcTags && nfcGeneration.load() != 0) {
        ble_npl_eventq* queue = nimble_port_get_dflt_eventq();
        if (queue) ble_npl_eventq_put(queue, &nfcEvent);
    }
}
void NFCBridge::postTag(const NFCBridge::Tag& event, uint32_t generation) {
    NFCTag tagEvent{event, generation};
    if (nfcTags && generation != 0 && generation == nfcGeneration.load() &&
        xQueueSend(nfcTags, &tagEvent, 0) == pdTRUE) tick();
}
bool NFCBridge::pollEmotion(uint8_t& emotion) {
    return nfcMotions && xQueueReceive(nfcMotions, &emotion, 0) == pdTRUE;
}
