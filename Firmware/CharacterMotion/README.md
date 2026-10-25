# CharacterMotion 펌웨어 빌드

팀 공통 빌드 버전은 **ESP-IDF v6.1**입니다. 기존 동작을 유지하기 위한 과도기 구성으로 Arduino-ESP32 **4.0.0-RC1**을 ESP-IDF 컴포넌트로 사용합니다. 최종 목표는 Arduino 의존성을 제거하고 순수 ESP-IDF로 이전하는 것입니다. 프로젝트 루트는 이 `CharacterMotion` 디렉터리입니다.

Arduino-ESP32 4.0.0-RC1은 ESP-IDF v6.1 기반의 시험 출시 버전입니다. 팀에서 Arduino 의존성을 제거하기 전까지 컴포넌트 버전을 동일하게 고정합니다.

## 개발 환경 준비

[Espressif 설치 안내](https://docs.espressif.com/projects/esp-idf/en/v6.1/esp32s3/get-started/index.html)에 따라 ESP32-S3용 ESP-IDF **v6.1**을 설치합니다. 이미 다른 버전이 있으면 병렬로 설치하고 v6.1을 활성화합니다. 다음 명령은 Espressif Installation Manager(EIM)의 기본 설치 경로를 사용한 예입니다.

```sh
eim install -i v6.1 -t esp32s3
source ~/.espressif/tools/activate_idf_v6.1.sh
idf.py --version
```

## 빌드와 업로드

저장소 루트에서 시작합니다.

```sh
cd Firmware/CharacterMotion
./scripts/setup-arduino.sh
idf.py build
idf.py -p <PORT> -b 460800 flash monitor
```

`<PORT>`는 연결된 보드의 시리얼 포트입니다(macOS 예: `/dev/cu.*`). `flash`는 필요하면 빌드도 실행합니다. 모니터 종료 키는 `Ctrl+]`입니다. 실제 보드 업로드와 동작은 별도로 확인해야 합니다.

VS Code에서는 `Firmware/CharacterMotion` 폴더를 열고 ESP-IDF 확장에서 **v6.1** 환경과 포트를 선택한 뒤 Build, Flash, Monitor 버튼을 사용합니다. 기존 PlatformIO 상태 표시줄 버튼은 `platformio.ini`를 사용하는 별도 빌드 경로입니다.

## 공유 설정

- `CMakeLists.txt`와 `src/CMakeLists.txt`가 기존 소스 파일을 컴포넌트로 등록합니다. `.cpp` 파일을 추가하면 `src/CMakeLists.txt`의 `SRCS`에도 추가합니다.
- `scripts/setup-arduino.sh`가 Arduino-ESP32 4.0.0-RC1 태그를 얕게 복제하고, 이 프로젝트에 필요한 BLE만 빌드하도록 컴포넌트 의존성 선언을 적용합니다.
- `sdkconfig.defaults`가 ESP32-S3, 16 MB QIO 플래시, 8 MB 옥탈 PSRAM, Arduino 자동 시작, BLE 기능을 설정합니다.
- `partitions.csv`는 기존 Arduino `default_16MB.csv` 파티션 배치를 사용합니다.
- `build/`, `sdkconfig`, 내려받은 `components/arduino/`는 각 개발자 PC에서 생성되며 Git에 올리지 않습니다.

BLE와 LEDC의 Arduino 2.x/4.x API 차이는 현재 소스에 호환 코드로 분리했습니다. 순수 ESP-IDF로 이전할 때 이 코드와 Arduino 컴포넌트를 제거할 수 있습니다.
