#include "BLEController.h"

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>

#include "EarController.h"

namespace {

constexpr char DEVICE_NAME[] =
    "OhmServo";

constexpr char SERVICE_UUID[] =
    "12345678-1234-1234-1234-1234567890AB";

constexpr char EMOTION_CHARACTERISTIC_UUID[] =
    "12345678-1234-1234-1234-1234567890AC";

// 0~6은 감정 명령이므로 255를 0도 정렬 명령으로 사용
constexpr uint8_t ALIGN_ZERO_COMMAND = 0xFF;

}  // namespace

class BLEEmotionCallbacks
    : public BLECharacteristicCallbacks {
public:
    explicit BLEEmotionCallbacks(
        BLEController& controller
    )
        : controller(controller) {
    }

    void onWrite(
        BLECharacteristic* characteristic
    ) override {
        controller.handleEmotionWrite(
            characteristic
        );
    }

private:
    BLEController& controller;
};

class BLEConnectionCallbacks
    : public BLEServerCallbacks {
public:
    explicit BLEConnectionCallbacks(
        BLEController& controller
    )
        : controller(controller) {
    }

    void onConnect(
        BLEServer* server
    ) override {
        controller.handleConnect();
    }

    void onDisconnect(
        BLEServer* server
    ) override {
        controller.handleDisconnect();
    }

private:
    BLEController& controller;
};

void BLEController::begin(
    EarController* controller
) {
    if (controller == nullptr) {
        Serial.println(
            "BLEController: EarController is null"
        );
        return;
    }

    earController = controller;

    // 가장 최근 명령 하나만 저장합니다.
    commandQueue = xQueueCreate(
        1,
        sizeof(uint8_t)
    );

    if (commandQueue == nullptr) {
        Serial.println(
            "Failed to create emotion queue"
        );
        return;
    }

    BLEDevice::init(DEVICE_NAME);

    server = BLEDevice::createServer();

    server->setCallbacks(
        new BLEConnectionCallbacks(*this)
    );

    BLEService* service =
        server->createService(
            SERVICE_UUID
        );

    emotionCharacteristic =
        service->createCharacteristic(
            EMOTION_CHARACTERISTIC_UUID,
            BLECharacteristic::PROPERTY_WRITE |
            BLECharacteristic::PROPERTY_WRITE_NR
        );

    emotionCharacteristic->setCallbacks(
        new BLEEmotionCallbacks(*this)
    );

    service->start();

    BLEAdvertising* advertising =
        BLEDevice::getAdvertising();

    advertising->addServiceUUID(
        SERVICE_UUID
    );

    advertising->setScanResponse(true);
    advertising->start();

    Serial.println(
        "Advertising as OhmServo"
    );
}

void BLEController::update() {
    if (
        commandQueue == nullptr ||
        earController == nullptr
    ) {
        return;
    }

    uint8_t requestedCommand = 0;

    // 새로운 명령이 없으면 아무것도 실행하지 않음
    if (
        xQueueReceive(
            commandQueue,
            &requestedCommand,
            0
        ) != pdTRUE
    ) {
        return;
    }

    if (requestedCommand == ALIGN_ZERO_COMMAND) {
        earController->alignToZero();
        return;
    }

    earController->play(
        static_cast<EarEmotion>(
            requestedCommand
        )
    );
}

void BLEController::handleEmotionWrite(
    BLECharacteristic* characteristic
) {
    std::string value =
        characteristic->getValue();

    // UInt8 하나만 허용
    if (value.size() != 1) {
        Serial.println(
            "Invalid emotion data size"
        );
        return;
    }

    uint8_t rawValue =
        static_cast<uint8_t>(
            value[0]
        );

    bool isAlignmentCommand = 
        rawValue == ALIGN_ZERO_COMMAND;

    if (!isAlignmentCommand && !isValidEmotion(rawValue)) {
        Serial.printf(
            "Invalid emotion value: %u\n",
            rawValue
        );
        return;
    }

    enqueueCommand(rawValue);

    Serial.printf(
        "Ear command received: %u\n",
        rawValue
    );
}

void BLEController::enqueueCommand(
    uint8_t command
) {
    if (commandQueue == nullptr) {
        return;
    }

    // 큐 길이가 1이므로 이전 대기 명령을
    // 가장 최근 명령으로 덮어씁니다.
    xQueueOverwrite(
        commandQueue,
        &command
    );
}

void BLEController::handleConnect() {
    Serial.println(
        "iPhone connected"
    );
}

void BLEController::handleDisconnect() {
    Serial.println(
        "iPhone disconnected"
    );

    delay(300);

    BLEDevice::startAdvertising();

    Serial.println(
        "Advertising restarted"
    );
}