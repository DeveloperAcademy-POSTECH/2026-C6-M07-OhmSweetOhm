# 양파카 NFC 당근 → ESP32 → iPhone 통합 패키지

2026-10-25 / Arduino IDE용 C++ / iPhone 앱 브랜치 `feature/iOS`

## 전달받은 개발자가 먼저 볼 내용

`OSO_NFC_Carrot/OSO_NFC_Carrot.ino`를 Arduino IDE로 열면 같은 폴더의 `.h`/`.cpp`도 함께 빌드됩니다.
이 스케치는 PN532 판독, BLE 연결/당근 전송, iPhone에서 돌아오는 감정 명령까지 포함합니다.
귀·팔 서보의 실제 각도/모션은 기존 코드의 `character.play()`와 `character.update()`에 연결합니다.
구체적인 합치는 위치는 [INTEGRATION_KO.md](INTEGRATION_KO.md)를 참고하세요.

1. `OSOCarrotConfig.h`에서 **리더 핀과 당근 UID**를 실제 하드웨어에 맞춥니다.
2. 기존 ESP32에 BLE 서버가 있으면 **통합 방법 A**를 따릅니다. BLE 서버가 없으면 제공된 `OSOBLELink`를 사용합니다.
3. `onEmotion(2)`를 기존 Happy 귀·팔 모션에 연결합니다. iPhone이 당근 신호를 받아 행복한 눈을 표시하면서 기존 `SET_EMOTION(2)`를 보냅니다.

## 사용자 동작

PN532가 당근 UID를 읽음 → ESP32가 `01:C:00000001` Notify →
iPhone이 활성 부착 모드에서 당근을 인식 → 행복한 눈 → ESP32에 `01 01 02` Write → 기존 Happy 귀·팔 모션.

현재 iOS 프로젝트의 부착 모드는 **가로 눈 화면**, 분리 모드는 **세로 농장 화면**입니다.
이 패키지는 별도의 부착 감지 센서 패킷을 추가하지 않습니다.
농장 화면이나 백그라운드에서 받은 당근 이벤트는 나중에 재생하지 않습니다.
당근은 기쁨 반응만 발생시키며, 건초 수량·배고픔·밭 성장 수치를 바꾸지 않습니다.

## 리더/보드 설정

이전 NFC 구현(커밋 `2e1696c`)에서 PN532 I²C와 다음 UID를 확인해 재사용했습니다.

| 설정 | 값 |
|---|---|
| 당근 UID | `04 DD 95 82 49 24 90` (7바이트, 표시 순서 그대로) |
| NFC 리더 | PN532, I²C 모드 |
| 예제 SDA | ESP32 GPIO **8** |
| 예제 SCL | ESP32 GPIO **9** |
| 시리얼 | 115200 baud |
| 검증 보드 패키지 | **esp32 by Espressif Systems 3.3.12** |
| 검증 FQBN | `esp32:esp32:esp32s3` (ESP32S3 Dev Module) |

예제 8/9는 현재 리더 배선으로 확인된 값이 아닙니다. 보드의 실제 배선을 먼저 확인하세요.
이전 PN532 단독 스케치는 **D4/D5** 보드 별칭을 썼습니다. D4/D5는 보드마다 실제 GPIO가 다릅니다.
현재 CharacterMotion의 서보 GPIO는 `4,5,6,7,15,16`이므로 I²C와 겹치지 않도록 정해야 합니다.
PN532 보드의 I²C 모드 스위치와 전원·GND는 해당 모듈 규격에 맞춥니다.
N16R8 보드를 쓰면 IDE의 Flash/PSRAM 옵션은 실제 모듈에 맞추세요. 이 예제는 PSRAM을 필수로 쓰지 않습니다.

라이브러리는 기존과 같은 **Seeed-Studio PN532 / PN532_I2C** API를 사용합니다.
`PN532.h`, `PN532Interface.h`, `PN532_I2C.h`를 제공하는 라이브러리 폴더를 설치합니다.
`Adafruit_PN532.h`만 제공하는 Adafruit 드라이버는 API가 다릅니다.

공식 소스:
- [Seeed-Studio PN532](https://github.com/Seeed-Studio/PN532) — 저장소의 PN532, PN532_I2C 라이브러리 폴더
- [PN532 읽기 API](https://github.com/Seeed-Studio/PN532/blob/master/PN532/PN532.h)
- [Espressif Arduino ESP32](https://github.com/espressif/arduino-esp32)

라이브러리 소스는 ZIP에 복제하지 않았습니다. BLE/Wire/FreeRTOS는 ESP32 보드 패키지에 포함됩니다.

## BLE 통신 규격 (기존 감정 채널 유지)

| 용도 | 값 |
|---|---|
| Service | `B04A2E8E-0E96-4CD7-BB02-B6ED09BED1D5` |
| Command, Write with response | `26F472AC-B01E-4525-8FB4-79E6A39CECDE` |
| Device Message, Notify | `25573411-81E9-42DF-B49E-8BBE2759C73F` |
| 준비 순서 | 연결 → Notify/CCCD 구독 → iPhone `PING` → ESP32 `READY` |
| 당근 이벤트 | ASCII `01:C:00000001` — **정확히 13바이트** |
| Happy 명령 | 이진 바이트 `01 01 02` — **정확히 3바이트** |

당근의 뒤 8자리는 증가하는 32비트 16진 이벤트 번호입니다. 한 이벤트를 한 Notify로 전송하고,
문자열의 NUL(`00`)이나 개행(`0A`/`0D`)은 보내지 않습니다.
같은 이벤트를 재전송하면 같은 번호를 사용해야 합니다. 이 예제는 자동 재전송하지 않습니다.
번호는 BLE 연결 안에서 식별되며 앱이 최근 256개 번호의 중복을 억제합니다.
기존 ASCII `CARROT`도 앱이 처리하지만 번호가 없으므로 1초 안의 반복을 억제합니다.
한 동작에 번호 패킷과 `CARROT`을 둘 다 보내지 마세요. 새 통합은 번호 패킷을 권장합니다.

예전 `OsO_Yangpaca` NFC 전용 펌웨어의 `7f5a0001.../7f5a0002...` 서비스 대신,
이번 ZIP은 위의 **현재 앱 공통 GATT**를 사용합니다. 예전 서비스 UUID만 가진 펌웨어는 이 앱의 연결 대상이 아닙니다.

ESP32가 태그를 계속 읽는 동안 한 번만 전송합니다. 400ms 이상 미검출된 뒤 다시 읽으면 새 이벤트입니다.
리더 판독 주기에 따라 실제 재태그 인식에는 추가 지연이 있을 수 있습니다.
연결·구독·READY 전의 태그는 큐에 쌓지 않습니다. 연결 완료 후 태그를 떼었다 다시 대세요.
BLE Notify에는 앱의 수신/재생 완료 ACK를 추가하지 않았습니다. `notify()` 성공은 전송 요청을 뜻합니다.

## 확인 순서

1. iOS 앱에서 ESP32를 연결하고 `연결됨`을 확인합니다.
2. 가로 눈 화면(부착 모드)을 엽니다.
3. 시리얼 `c`를 입력합니다. NFC 없이 당근 패킷 → 행복한 눈 → `SET_EMOTION: 2` 로그를 확인합니다.
4. 실제 당근 태그로 반복합니다. 다른 태그는 UID만 찍히고 당근 이벤트가 없어야 합니다.
5. 태그를 계속 대면 한 번, 400ms 이상 떼고 다시 대면 한 번씩 실행되는지 확인합니다.
6. 농장 화면/백그라운드에서는 행복 반응이 없어야 합니다. 다시 부착 모드에 들어갈 때 이전 이벤트가 재생되면 안 됩니다.
7. BLE 끊기/재연결 후 Notify 구독과 PING/READY가 다시 완료되는지 확인합니다.
8. 기존 감정 명령과 서보 모션을 확인합니다. NFC의 동기식 판독은 별도 FreeRTOS 태스크에 있어 `loop()`의 모션 갱신을 막지 않습니다.

## 검증 상태

- Arduino IDE 내장 arduino-cli 1.5.1 + ESP32 코어 3.3.12 + 로컬 PN532/PN532_I2C로 **ESP32-S3 전체 스케치 컴파일 성공**.
- C++ 단위 검사: UID 비교, 태그 유지/해제, 오프라인 이벤트 미재생, 13바이트 패킷, millis overflow 통과.
- iOS: 패킷 파싱, 연결별 중복 제거, 부착/활성/READY 조건, 행복 반응 경로 및 기존 돌봄·표정 검사.
- 실제 PN532·ESP32·iPhone을 함께 연결한 실물 검증과 보드 업로드는 수행하지 않았습니다.

빌드 로그는 `Validation/`을 참고하세요. 보드별 컴파일 산출물/바이너리는 넣지 않았습니다.
