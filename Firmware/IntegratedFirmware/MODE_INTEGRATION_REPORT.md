# 보행 모드 통합 구현 보고서

2026-11-10 (Asia/Seoul) · `feat/#107/leg-locomotion-features` · 기준 HEAD `9ec6af8`

## 결과

본 앱에 BOOT / EMOTION / TRANSITION / WALK / E-STOP을 연결했다.
메인 소유 RobotModeMachine, core 1의 LowerBodyService, 토큰이 있는 사용권 반납 응답,
NFC 일시정지 응답, IMU 자동 확인과 복구, 네이티브 USB 콘솔을 구현했다.
동료의 감정/행동 키프레임·타이밍과 기존 보행 알고리즘은 보존했다.

## 검증 근거

| 검증 | 결과 |
|---|---|
| lower_body 호스트 | 기존 23개 + 상태 머신 + 서비스 = **25/25 통과** |
| character_motion 호스트 | **1/1 통과**, 32회 PWM 해제/복구·지연 attach·Idle 차단·busy 종료 |
| NFC 호스트 | **3/3 통과**, 기존 프로토콜·Reader 및 실제 Bridge pause/resume 루프 |
| IntegratedFirmware | ESP-IDF **6.1.0** `idf.py build size` 성공, 컴파일러 warning/error 없음 |
| sim2real | ESP-IDF `idf.py build` 성공, 컴파일러 warning/error 없음 |
| 보호 파일 비교 | 알고리즘·모션·LegController·sim2real 소스 15개 원본과 바이트 동일 |
| LocomotionRuntime::cycle | 본문 원본과 바이트 동일; IMU-only 어댑터는 별도 추가 |

상태 머신 테스트에는 부팅 성공/실패, IMU 미확인 거부, 정상 인계·복귀, busy/NFC timeout,
자세 불일치, 오래된 응답 무시, 각 사용권의 E-STOP, 자동/수동 복구 시간 경계,
흔들림·추가 장애 시 자동 복구 차단, heartbeat·legs.ready·IMU 연속 무효,
비감정 모드 명령 버림, 복구 재초기화, SPACE 배치 우선순위를 포함했다.
추가로 메인 표본 사이의 IMU 실패가 자동 확인 구간을 초기화하는지도 확인했다.
서비스 테스트는 EMOTION의 UART 완전 무접근, o/s/w 직접 구동 금지, 실제 큐 인계와 E-STOP 동기화를 검증했다.

실물 플래시·모터 구동·EEPROM 쓰기·커밋·푸시는 수행하지 않았다.
macOS 샌드박스의 psutil 프로세스 조회 제한으로 manifest가 없는 빌드의 component manager를
`IDF_COMPONENT_MANAGER=0`으로 껐다. 의존성이나 시스템 Python을 바꾸지 않았다.
IDF 자체의 NimBLE/FATFS Kconfig bool 기본값 NOTE는 표시되지만 프로젝트 컴파일러 경고는 없다.

## 동료 코드 추가 API와 holding 의미

| 대상 | 추가 API/판단 |
|---|---|
| EarController | isPlaying, setIdleEnabled, release, restoreNeutral |
| ArmController | isPlaying, release, restoreNeutral |
| HeadPitchController | isPlaying, release, restoreNeutral |
| CharacterController | isBusy, releaseUpperBody, restoreUpperBody |
| ServoOutput | release, released; 정상 write 성공 시 released=false |
| NFCBridge | setSuspended, isSuspended |

세 컨트롤러는 모션 시작 때 playing=true, 프레임 유지 때 holding=true를 사용한다.
유지 구간도 playing=true 안에서 updateMotion으로 진행되며, 완료/stop은 playing과 holding을 함께 false로 만든다.
따라서 isPlaying은 **playing만 반환해도 hold 시간을 포함**한다.
귀는 stop, 팔/머리는 finishMotion과 updateMotion의 기존 코드로 이 의미를 확인했다.
기존 LegController, BLEController, PhoneAttachmentSensor에는 변경을 추가하지 않았다.

## LEDC 복구 방식

로컬 ESP-IDF `components/esp_driver_ledc/src/ledc.c`에서
`ledc_stop`이 sig_out_en=false, `ledc_update_duty`가 sig_out_en=true로 설정하는 것을 확인했다.
따라서 채널과 핀을 보존하고 기존 write의 set_duty/update_duty로 재개한다.
새 attach를 반복하지 않으며 별도 resume API는 필요하지 않다.
귀는 같은 각도 중복 출력 억제 캐시 때문에 복구 때 UNKNOWN_ANGLE로 초기화하여 첫 펄스를 강제한다.
이 누락을 32회 복구 테스트가 잡았으며 수정 후 통과했다.
팔은 이미 붙은 채널을 재사용하고 아직 붙지 않은 서보는 최초 복구에서만 붙인다.

## 메모리와 설정

- `idf.py size`: DIRAM **133,866 / 341,760 bytes**, 링크 시 남은 영역 **207,894 bytes (약 203 KiB)**.
- 위 값은 링크 시 영역 여유이며 실행 중 free heap을 측정한 값이 아니다.
- DiagnosticLog 약 32KB는 내부 DRAM에 포함했다. main stack은 8192, 서비스 stack은 8192,
  로그 task stack은 4096 bytes이고 큐/USB/BLE는 실행 중 메모리를 추가 사용한다.
- 이미지 합계 **653,936 bytes**, app .bin `0x9fae0`, 1MB app partition **38% 여유**.
- 콘솔은 USB Serial/JTAG, secondary console 없음. **팀원의 ESP_LOG도 UART0에서 네이티브 USB로 이동**한다.
- 로컬 sdkconfig를 재생성했다(기존 gitignore 대상). 변경하는 기본값은 sdkconfig.defaults에 보존했다.

## 명세를 구체화한 점과 남은 위험

- 서비스 사용권 반납을 확인할 수 없는 timeout에는 이전 writer를 재개하지 않고 E-STOP한다.
  단순 busy/NFC timeout과 자세 불일치는 안전하게 EMOTION으로 취소한다.
- 부팅/복구와 보행 종료는 명령 완료뿐 아니라 실측 서기 자세를 확인한다.
- 동기 arm/레지스터 읽기는 정규 10ms 작업보다 길 수 있으므로 전용 heartbeat 한도(2000ms)를 두고,
  steady 감시는 100ms, 보행 gap 기준은 기존 50ms를 유지한다. 실물 시간 측정 후 조정해야 한다.
- **감정 모드에서 메인이 완전히 멎으면** 서비스가 heartbeat를 보고해도, 동시 UART 접근 금지 규칙상
  즉시 독립 torque off는 보장하지 못한다. 물리 전원 스위치가 필요하며 별도 하드웨어 차단 또는
  강제 사용권 회수 정책은 후속 설계 대상이다. 메인이 살아 있는 일반 E-STOP은 규정된 큐 인계로 처리한다.
- 자동 매핑 확인은 수평·정지 검사를 자동화한 것이며 새 장착 축 방향을 실물로 증명하지 않는다.
  기존 장착 상수는 그대로 두었으므로 README의 부호/실물 회귀 확인이 필요하다.
- 실물에서 특히 reg85=0의 Surprised 무릎 펴기, NFC 공유 I2C 지연, 케이블 없이 로그 출력,
  실제 태스크 stack high-water/내부 heap, 임계값을 검증해야 한다.
- 실물 회귀 9항목과 콘솔 키는 [README](README.md)에 기록했다. BLE 보행 프로토콜은 후속 범위다.

## 추가·변경 파일

모든 경로는 IntegratedFirmware 기준이다. sdkconfig는 로컬 생성 설정이다.

- `README.md`
- `components/NFC/include/NFCBridge.h`
- `components/NFC/src/NFCBridge.cpp`
- `components/NFC/tests/BridgeChecks.cpp`
- `components/NFC/tests/CMakeLists.txt`
- `components/NFC/tests/bridge_stubs/NFCReader.h`
- `components/NFC/tests/bridge_stubs/driver/i2c_master.h`
- `components/NFC/tests/bridge_stubs/esp_err.h`
- `components/NFC/tests/bridge_stubs/freertos/task.h`
- `components/character_motion/include/CharacterController.h`
- `components/character_motion/include/arm/ArmController.h`
- `components/character_motion/include/ear/EarController.h`
- `components/character_motion/include/hardware/ServoOutput.h`
- `components/character_motion/include/head_pitch/HeadPitchController.h`
- `components/character_motion/src/CharacterController.cpp`
- `components/character_motion/src/arm/ArmController.cpp`
- `components/character_motion/src/ear/EarController.cpp`
- `components/character_motion/src/hardware/ServoOutput.cpp`
- `components/character_motion/src/head_pitch/HeadPitchController.cpp`
- `components/character_motion/tests/CMakeLists.txt`
- `components/character_motion/tests/UpperBodyChecks.cpp`
- `components/character_motion/tests/stubs/driver/ledc.h`
- `components/character_motion/tests/stubs/esp_err.h`
- `components/character_motion/tests/stubs/esp_log.h`
- `components/character_motion/tests/stubs/esp_random.h`
- `components/character_motion/tests/stubs/esp_timer.h`
- `components/lower_body/CMakeLists.txt`
- `components/lower_body/README.md`
- `components/lower_body/include/locomotion/LocomotionConsole.h`
- `components/lower_body/include/locomotion/LocomotionRuntime.h`
- `components/lower_body/include/locomotion/LowerBodyService.h`
- `components/lower_body/include/locomotion/ModeConfig.h`
- `components/lower_body/include/locomotion/RobotModeMachine.h`
- `components/lower_body/src/locomotion/LocomotionConsole.cpp`
- `components/lower_body/src/locomotion/LocomotionRuntime.cpp`
- `components/lower_body/src/locomotion/LowerBodyService.cpp`
- `components/lower_body/src/locomotion/RobotModeMachine.cpp`
- `components/lower_body/src/pose/BootStand.cpp`
- `components/lower_body/tests/host_test/CMakeLists.txt`
- `components/lower_body/tests/host_test/service_stubs/freertos/FreeRTOS.h`
- `components/lower_body/tests/host_test/service_stubs/freertos/queue.h`
- `components/lower_body/tests/host_test/service_stubs/freertos/task.h`
- `components/lower_body/tests/host_test/test_lower_body_service.cpp`
- `components/lower_body/tests/host_test/test_robot_mode_machine.cpp`
- `main/CMakeLists.txt`
- `main/main.cpp`
- `sdkconfig`
- `sdkconfig.defaults`
- `MODE_INTEGRATION_REPORT.md` (본 보고서)
