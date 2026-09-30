#pragma once

#include <Arduino.h>

#include <freertos/FreeRTOS.h>
#include <freertos/queue.h>

#include "EarEmotion.h"

class BLEServer;
class BLECharacteristic;
class EarController;

// BLEController.cpp에서 정의할 콜백 클래스
class BLEEmotionCallbacks;
class BLEConnectionCallbacks;

class BLEController {
public:
    BLEController() = default;

    // BLE 서버를 초기화하고 귀 컨트롤러를 연결
    void begin(EarController* earController);

    // BLE에서 받은 감정 명령을 실제 귀 컨트롤러에 전달
    // Arduino loop()에서 반복 호출해야 함
    void update();

    // BLEController는 복사하지 않도록 제한
    BLEController(const BLEController&) = delete;
    BLEController& operator=(const BLEController&) = delete;

private:
    // 콜백 클래스가 private 함수에 접근할 수 있도록 허용
    friend class BLEEmotionCallbacks;
    friend class BLEConnectionCallbacks;

    // 감정 characteristic에 데이터가 들어왔을 때 호출
    void handleEmotionWrite(
        BLECharacteristic* characteristic
    );

    // iPhone 등의 BLE 클라이언트가 연결됐을 때 호출
    void handleConnect();

    // BLE 클라이언트 연결이 끊겼을 때 호출
    void handleDisconnect();

    // BLE 콜백에서 받은 감정을 큐에 저장
    // void enqueueEmotion(EarEmotion emotion);
    void enqueueCommand(uint8_t command);

    EarController* earController = nullptr;

    BLEServer* server = nullptr;

    BLECharacteristic* emotionCharacteristic = nullptr;

    // BLE 콜백과 Arduino loop 사이에서
    // 감정 또는 정렬 명령을 안전하게 전달하기 위한 FreeRTOS 큐
    // QueueHandle_t emotionQueue = nullptr;
    QueueHandle_t commandQueue = nullptr;
};
