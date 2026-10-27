# 기존 ESP32 코드에 합치는 위치

## A. 이미 BLE 서버와 서보 코드가 있는 경우

이 방법은 기존 `OSOBLEController`와 감정 수신·귀·팔 동작을 유지합니다.
추가할 모듈은 `OSOCarrotConfig.h`, `OSOCarrotReporter.h`입니다.
기존 리더 코드가 있으면 그 코드를 계속 사용합니다.

### 1. 기존 BLE 컨트롤러에 Notify 함수 추가

기존 public 인터페이스에 추가합니다:

```cpp
bool notifyDeviceMessage(const uint8_t* data, size_t size);
```

기존 private 상태에 `bool handshakeReady = false;`를 추가하고 아래처럼 구현합니다:

```cpp
bool OSOBLEController::notifyDeviceMessage(const uint8_t* data, size_t size) {
    if (!connected || !notificationSubscribed || !handshakeReady ||
        deviceMessageCharacteristic == nullptr || data == nullptr || size == 0) return false;
    deviceMessageCharacteristic->setValue(const_cast<uint8_t*>(data), size);
    deviceMessageCharacteristic->notify();
    return true;
}
```

- 기존 `sendReadyIfSubscribed()`가 READY를 Notify한 **직후** `handshakeReady = true;`.
- connect/disconnect 및 CCCD 구독 해제 때 `handshakeReady = false;`.
- BLE 콜백 태스크와 loop가 상태를 공유하면 `handshakeReady`와 연결/구독 상태는 `std::atomic<bool>` 또는 기존 동기화 방식을 사용합니다.
- 기존 iPhone 감정 명령 `01 01 <0..6>` 처리와 `pollEmotion()`은 그대로 둡니다.
- ESP32 Arduino 3.x에서 기존 `const std::string value = characteristic->getValue();`가 컴파일되지 않으면
  `const auto value = characteristic->getValue();`와 `value.c_str()/value.length()`를 사용합니다.

### 2. main/스케치에 Reporter 연결

```cpp
#include "OSOCarrotReporter.h"
OSOCarrotReporter carrotReporter;

bool sendCarrotToPhone(const uint8_t* packet, size_t length, void*) {
    return bleController.notifyDeviceMessage(packet, length);
}
void onNFCHappy(uint8_t emotion, void*) {
    character.play(static_cast<Emotion>(emotion)); // ESP32에서 즉시 Happy = 2 시작
    // 기존 목 드라이버의 안전한 행복 모션도 여기에서 호출합니다.
    // 현재 CharacterMotion에는 목 드라이버가 없어 실제 하드웨어 코드에 연결해야 합니다.
}
```

**기존 loop/리더 이벤트 처리 부분**에서 호출합니다. NFC 태그를 찾지 못한 판독도 전달합니다:

```cpp
// 리더가 UID를 읽었을 때:
carrotReporter.reportUID(uid, uidLength, millis(), sendCarrotToPhone, nullptr, onNFCHappy);
// 리더 판독 결과가 미검출일 때:
carrotReporter.reportUID(nullptr, 0, millis(), sendCarrotToPhone, nullptr, onNFCHappy);
```

둘 중 판독 결과에 맞는 한 줄을 호출합니다. 한 번 읽은 UID를 계속 재사용하지 않습니다.
`reportUID`는 BLE 콜백/인터럽트에서 호출하지 말고 하나의 loop/태스크에서만 호출합니다.
Reader가 별도 태스크라면 예제의 `NFCSample` + FreeRTOS queue처럼 loop로 전달합니다.

이미 같은 BLE 서버가 있으면 `OSOBLELink::begin()`이나 `BLEDevice::init()`을 추가로 호출하지 않습니다.
기존 GATT의 동일한 Device Message characteristic을 공유합니다.
이번 패키지의 BLE 서버 콜백으로 기존 모션 콜백을 덮어쓰지 않습니다.

### 3. 기존 모션 코드 유지

NFC 행복은 위의 `onNFCHappy`에서 바로 시작합니다. 아이폰 응답을 기다리지 않습니다.
아래 흐름은 일반 앱 감정 명령용으로 유지합니다:

```cpp
uint8_t rawEmotion = 0;
if (bleController.pollEmotion(rawEmotion) && isValidEmotion(rawEmotion)) {
    character.play(static_cast<Emotion>(rawEmotion)); // Happy = 2
}
character.update(millis());
```

## B. BLE 서버가 없거나 제공 스케치에서 시작하는 경우

`OSO_NFC_Carrot` 폴더 전체를 스케치로 사용합니다.
`OSOBLELink`가 서버·구독·PING/READY·당근 Notify·감정 수신을 제공합니다.

- 기존 `setup()`의 서보 초기화를 예제 setup에 합칩니다.
- 예제 `onEmotion(uint8_t emotion)`에서 로그 다음에
  `character.play(static_cast<Emotion>(emotion));`를 연결합니다.
- `onNFCHappy`가 로컬 `onEmotion(2)`를 먼저 호출한 뒤 행복 Notify를 보냅니다. 목 드라이버도 이 지점에 연결합니다.
- 예제 `loop()`의 `MERGE POINT`에 `character.update(millis());`를 연결합니다.
- 기존 드라이버가 PN532를 이미 읽고 있으면 예제의 추가 `readNFC` 태스크를 만들지 않고
  기존 판독 결과를 Reporter에 넣습니다. 같은 Wire/PN532를 두 태스크가 동시에 읽으면 안 됩니다.
- 합친 결과에는 `setup()`과 `loop()`가 각각 하나만 있어야 합니다.

## 파일 역할

| 파일 | 역할 |
|---|---|
| OSOCarrotConfig.h | 핀, UID, 재태그 시간, 공통 BLE UUID |
| OSOCarrotReporter.h | 리더/BLE 독립적인 UID 비교·태그 중복 억제·13바이트 이벤트 생성 |
| OSOBLELink.h/.cpp | 새 스케치에서 쓸 BLE 서버와 감정 수신 |
| OSO_NFC_Carrot.ino | PN532 I²C, 리더 태스크/큐, 통합 예제와 서보 연결 위치 |

iPhone은 NFC를 직접 스캔하지 않습니다. 따라서 iOS CoreNFC 권한/스캔 UI 추가는 필요하지 않습니다.

NFC 행복 패킷은 `01:H:번호`입니다. 아이폰은 행복한 눈과 기존 먹는 소리를 재생하며 이 반응과 기본 표정 복귀를 ESP32에 재전송하지 않습니다.
