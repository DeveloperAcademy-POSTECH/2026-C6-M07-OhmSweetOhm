# Firmware SIL 구현·검증 보고서

2026-11-10 (Asia/Seoul) · `feat/#107/leg-locomotion-features`

기준 커밋: **`6db6aa0abc0b809d56dc9cb9d88b54ad68c397b4`** (`6db6aa0`, IntegratedFirmware 모드 통합 초안).
선행 통합 커밋과 깨끗한 작업 트리를 확인한 뒤 시작했다. 이 작업에서는 커밋·푸시하지 않았다.

## 결과와 완료 범위

**SIL 브리지와 실행 도구를 구현했고, 펌웨어를 수정하지 않은 상태로 부팅·감정·보행을 물리엔진에서 실행했다.**
요구된 기본 시나리오는 **2/4 통과**다. 자유 물리에서 두 복구 시나리오는 EMOTION 복귀에 실패한다.
따라서 인계서 P6의 “기본 4개 모두 통과”는 달성하지 않았으며, 이를 합격으로 처리하지 않았다.
원본 수정 금지 조건 때문에 펌웨어나 원본 MJCF를 바꾸어 실패를 없애지 않았다.

추가 15mm 전진 시험은 통과했다. 약 11.4초·34스텝, 약 0.68m 전진 후 정지·EMOTION 복귀,
보행 중 BLE 감정 명령 버림, UART 충돌 0을 확인했다. 이는 현재 모델에서의 관측이며 실물 성능 보장은 아니다.

## 2026-11-10 팔 무동작 수정

초기 결과의 boot_emotion PASS는 감정 로그와 다리 동작을 검사했으며 **실제 팔 움직임을 검사하지 않았다**.
이전 CSV에서 네 팔 관절의 목표/실측은 사실상 0°였다. 초기 sign=+1을 그대로 둔 것은 SIL 매핑 오류였다.
예를 들어 LeftRaised(논리 150°)는 원본 캘리브레이션에서 서보 30°이고 Neutral은 180°다.
이 차이 −150°가 왼쪽 MJCF 범위 [0°,180°] 밖이라 0°로 잘렸다. 오른쪽 어깨와 양팔 roll도 방향이 반대였다.

- 네 팔 관절의 YAML sign만 −1로 수정했다. 원본 펌웨어·MJCF와 귀/목 매핑은 바꾸지 않았다.
- MJCF 범위에 실제 펌웨어 자세가 들어가는지 확인하는 회귀 검사를 추가했다. Python **5/5** 통과.
- 새 [arm_emotion](results/reference/arm_emotion.json) 시나리오는 실제 qpos를 검사한다. **8/8 PASS**.
  Happy(2)의 왼쪽/오른쪽 어깨 약 +149.92°/−149.67°, Surprised(3)의 팔 roll 약 +38.22°/−38.19°
  (떨림 포함), 종료 시 네 팔 Neutral 오차 최대 0.046°를 관측했다.
- 18초 동안 E-STOP 없음, UART 충돌 0, 최대 몸통 roll/pitch 약 0.62°/3.11°였다.
- 아래 기존 시나리오 표와 재기립 분석은 초기 실행 기록이다. 팔 회귀 결과는 별도 파일로 보존했다.

## 실기 로그로 확정된 UART 공유 초기화 실패

실기의 `WalkRelease → UART driver already installed → Servo bus initialization failed: ESP_FAIL` 로그로
감정 다리의 직접 실패 원인이 확인됐다. 설치된 ESP-IDF의 `esp_driver_uart/src/uart.c`에서도 중복 설치는
`ESP_FAIL`을 반환한다. 기존 Sts3215Bus는 `ESP_ERR_INVALID_STATE`만 허용했고 SIL도 같은 값을 반환하도록
잘못 가정했으므로, 앞선 SIL 검사는 이 실기 실패를 포착하지 못했다. 초기 자세 오차 시험은 별도의 재현 조건이다.

- Sts3215Bus는 `uart_is_driver_installed()`로 확인한 뒤 새 드라이버가 필요할 때만 설치한다.
  직접 설치한 인스턴스만 삭제하며 기존 드라이버를 빌린 인스턴스의 실패/종료는 소유자의 UART를 유지한다.
  일반 `ESP_FAIL`을 성공으로 바꾸지 않으므로 실제 설치/설정 실패는 계속 전달된다.
- SIL의 중복 설치 반환값을 실제 SDK와 같은 `ESP_FAIL`로 수정하고 설치 상태 조회를 구현했다.
- 호스트 검사에 반복 borrowed 초기화/종료, borrowed 설정 실패, 실제 설치 실패, owned 설정 실패 시 롤백을 추가했다.
  하체 호스트 25/25 및 SIL 네이티브 3/3 통과, ESP-IDF 실기용 build 성공.
- 수정된 SIL로 [walk_then_emotion](results/reference/walk_then_emotion-uartfix.json)을 다시 실행해 PASS했다.
  25초(scale=.5), UART 실제 설치 1회·충돌 0, WALK→x→재동기화→감정 3/5를 확인했다.
  CSV의 좌우 무릎은 Surprised에서 −2°보다 펴지고 Disappointed에서 −78°보다 굽혀지며 −40°±1°로 복귀했다.
- 실물의 새 바이너리 업로드 후 동일 명령 순서 확인은 아직 필요하다.

## 후속 펌웨어 수정: 보행 후 감정 다리 복구

**이 항목은 초기 무수정 SIL 검증 이후의 펌웨어 변경이다. 아래 초기 기준·338개 무변경 기록은 과거 실행에 해당한다.**
현재 체크아웃에서는 LegController와 RobotModeMachine을 수정했으며 `build/provenance.json`에 변경 경로가 기록된다.
최초 `config/baseline.json`을 새 값으로 덮어쓰지 않았다.

- 서비스가 UART를 반납한 뒤 보행 종료/취소에서도 `legs.begin()`을 실행한다. 이미 ready여도 8개 실측 위치로
  내부 보간 시작점을 다시 동기화한다. 부팅 실패 후 정상 보행을 마치면 감정 다리 준비 상태를 재검증한다.
- 서기 오차 3°·관절 범위는 유지한다. 재생 중 재초기화는 거부하고, 읽기/서보 상태/자세 검증에 실패하면 ready를 해제한다.
- Disappointed에서 허용된 시작 자세 오차 때문에 첫 구간이 35°/s를 넘으면 이동 시간만 늘린다.
  LKP 측정 −37.53°→−80°의 경우 1800→1822ms였다. hold·이후 키프레임은 유지한다.
- 준비 상태, 통신/서보 상태, 서기 오차, 위치·속도 제한을 로그로 분리하고 관절·측정값·문턱을 출력한다.
- ESP-IDF 실기용 **build 성공**, 바이너리 0xa02b0 bytes, 앱 파티션 여유 37%. 실기 업로드/구동 검증은 아직 수행하지 않았다.
- 하체 호스트 **25/25**, SIL 네이티브 **3/3**, Python **5/5** 통과.
- 정상 [walk_then_emotion](results/reference/walk_then_emotion-fixed.json): 25초, WALK→x→EMOTION→3→5 **PASS**.
- 부팅 LKP 엔코더에 5.0~5.5초 동안만 +4°를 준 [leg_init_retry_after_walk](results/reference/leg_init_retry_after_walk-fixed.json):
  초기 stand mismatch/감정 다리 비활성화 확인 → 보행 정상 → 약 11.53초 재동기화 성공 → 3·5 **PASS**.
- 두 실행 모두 scale=.5, E-STOP 및 UART 충돌 없음. CSV에서 좌우 무릎은 Surprised 때 −2°보다 크게 펴지고,
  Disappointed 때 −78°보다 깊게 굽혀지며 종료 시 −40°±1°로 복귀한 것을 별도로 검사했다.

오류 주입 재현: `.venv/bin/python tests/run_leg_startup_fault.py --scale .5`.
이 시험은 엔코더 측정 경계만 일시적으로 바꾼다. 실제 물리 자세나 펌웨어에 지원 힘·훅을 추가하지 않는다.
이 결과는 감정 다리 준비 상태 복구의 검증이며, 아래 초기 재기립 실패 두 건의 해결을 의미하지 않는다.

## 원본 그대로 컴파일했는가

- main/main.cpp와 lower_body, character_motion, phone_attachment의 **원본 절대 경로를 CMake 입력으로 사용**한다.
- 펌웨어 복사, `#ifdef SIM`, 원본 훅, 원본 알고리즘/타이밍 변경은 없다.
- 제외: 사용하지 않는 Tb6612/MCPWM 드라이버, 실제 BLE/NimBLE 전송, 실제 NFC 센서 코드.
- BLEController는 원본 헤더에 대해 가짜 구현을 링크하고, NFCBridge API는 무동작/즉시 suspend 응답으로 대체한다.
- `compile_commands.json`에 실제 원본 경로가 남고 `tools/check_sources.py`가 CMake SRCS와 실제 cpp 목록의 이탈을 막는다.
- `config/baseline.json`에는 펌웨어·원본 Yangpaca의 **338개 보호 파일 SHA-256**을 저장했다.
  적용 완료 시 같은 해시와 `git diff HEAD -- Firmware/IntegratedFirmware Firmware/Simulation/Yangpaca`로 변경 없음을 확인한다.
- C++17 / Apple clang. 원본 PhoneAttachmentSensor의 designated initializer는 clang의 확장으로 허용했다.
  소스 자체를 C++17용으로 고치지 않았다. ESP32 바이너리/ISA를 에뮬레이션하는 방식은 아니다.

## 검사 결과

- CTest **2/2**: 원본 STS 프로토콜 벡터, 실제 Sts3215Bus↔에뮬레이터 왕복을 포함한 장치 검사.
- Python **4/4**: Neutral PWM 각도, 좌표 회전, ABI, 시나리오 시간 창 검사.
- UART: 중복 설치 실패·빌려 쓰기 보존, 8개 ID PING/READ/SYNC_READ, 목표 지연·reg85 제한·P 비율·torque off.
  의도적 다른 스레드 충돌에서는 BUS_VIOLATION이 실제로 증가한다. 일반 시나리오는 모두 0이다.
- IMU: 로봇 벡터→역장착 변환→MPU 레지스터→실제 mpu6050/ImuProcessor의 roll/pitch·gyro 왕복.
- LEDC: 8개 제한·9번째 실패·stop/update_duty 출력 재개. GPIO3의 실제 active-low/debounce도 검사한다.
- 실제 PTY: 일반 키 `p`, `:attach`, `:pause/:resume`, `:scale .5`, CSV off/on, `:push`, `:quit`을 실행했다.
  pause 때 시계와 태스크가 멈추고 resume 후 상태 출력·폰 장착 이벤트가 나왔으며 scale .5의 RTF는 약 .5였다.
- 네이티브 mjpython 뷰어: 12초 실행, set_texts 오버레이 갱신·부팅·EMOTION·정상 종료를 실행 로그로 확인했다.
  화면을 읽는 macOS 자동화 도구는 시간 초과하여 스크린샷의 시각 검수는 완료하지 못했다.

## 시나리오 판정과 실제 근거

| 시나리오 | 판정 | 근거 |
|---|---|---|
| [boot_emotion](results/reference/boot_emotion.json) | PASS | 앉은 자세 → arm/reg85=0 → 서기·매핑 확인 → 감정 5/3 및 다리 목표 변화 |
| [walk_cycle](results/reference/walk_cycle.json) | PASS | 기본 0mm 제자리 보행 → 약 10초 → x → EMOTION, 보행 중 감정 버림 |
| [lift_recover](results/reference/lift_recover.json) | FAIL | 기울기 E-STOP·PWM off·흔드는 동안 복구 차단은 성공. 수평 배치 후 재기립 중 다시 tilt E-STOP |
| [console_estop](results/reference/console_estop.json) | FAIL | SPACE 수동 E-STOP·자동 해제 차단·r로 복구 시작은 성공. 재기립 중 다시 tilt E-STOP |
| [walk_forward15](results/reference/walk_forward15.json) | PASS | +++로 15mm → 34스텝·약 0.68m 전진 → 정상 정지/복귀 |
| [fallen_rejects_recovery](results/reference/fallen_rejects_recovery.json) | PASS | 쓰러진 채 r를 눌러도 수평 조건 때문에 복구 거부 |
| [imu_fault](results/reference/imu_fault.json) | PASS | Z 축 오류 주입 → 매핑 미확인 → w 거부 |
| [reg85_fault](results/reference/reg85_fault.json) | PASS | reg85 쓰기 무시 → 프로파일 검증 실패 → 부팅 E-STOP |
| [supported_recovery](results/reference/supported_recovery.json) | FAIL | 지지대가 있어도 매달린 Hip Roll이 소프트웨어 범위 밖이어서 초기 복구에서 servo fault. 자유 재기립 합격을 대신하지 않음 |

원문 로그와 판정의 근거 줄은 같은 이름의 `.log/.json`에, 주요 물리 표본은 `.csv.gz`에 보존했다.
`python tools/run_scenarios.py`는 실패가 있으면 종료 코드 1을 반환한다. 실패한 기대를 제거하지 않았다.

## 실패 분석: 펌웨어 수정 제안과 실물 대조 필요

1. **재기립 저P 단계의 안정성**: 기본 P=32에서는 부팅 서기가 성공한다. 복구에서는 실제 레지스터 P=2가
   BAM kp=2에 반영된다. 수평으로 다시 앉힌 뒤 복구는 시작하지만, 무릎이 약 −80°에 남은 채 몸통 pitch가 커진다.
   console_estop의 약 19.0초에는 pitch≈62.2°, 양쪽 무릎≈−79.8°였고 tilt E-STOP으로 끝난다.
   lift_recover에서도 복구 시작 약 1.9초 후 pitch가 60°를 넘는다.
   현재 근사 모델에서 저P→서기 완료→원래 P 복원의 순서를 검토할 근거이며, 실물 결함이라고 단정하지 않는다.
   실물 P=2 응답·관절 마찰을 먼저 보정하고, 필요하면 저P hold/게인 복원 시점을 펌웨어의 별도 변경으로 검토해야 한다.
2. **토크 해제 후 관절 범위**: 지지대 진단에서 매달린 다리 Hip Roll은 L≈−20°, R≈+19.9°에 도달했다.
   MJCF 기계 범위는 이를 허용하지만 펌웨어 소프트웨어 범위는 더 좁다(L 최소−18.8°, R 최대+14.6°).
   arm은 실측 자세를 잡을 수 있어도 첫 서기 보간 출력이 범위를 벗어나면서 servo fault가 난 것으로 추론한다.
   복구 시작 자세가 제한 밖일 때의 정책과 ControlFault 세부 로그를 다음 펌웨어 작업에서 검토할 필요가 있다.
3. **상체 부호**: 초기 sign=+1은 팔 동작을 막았다. 위 팔 무동작 수정에서 네 팔 관절을 −1로 고쳤다.
   귀/목 목표의 범위 및 실물 sign/scale 보정은 여전히 필요하다. 원본 범위는 늘리지 않았다.
4. **해제 조건의 관측 한계**: 정지·수평인 채 손으로 들고 있는 상태는 현재 IMU 조건만으로 바닥과 구분하지 못한다.
   수평·정지 검사만으로 X 축 부호도 판정할 수 없다. Z 오류는 자동 확인에서 잡지만 X는 움직여 대조해야 한다.

이 작업에서는 펌웨어 훅을 추가하지 않았다. 향후 선택 사항은 읽기 전용 ControlFault 상세/모드 스냅샷 제공,
센서 표본 나이 표시다. 현재도 원본 로그와 UART/IMU 경계, CSV로 위 경로를 추적할 수 있다.

## Mac 실시간 비율

격리된 10초 headless 기준(time_scale=1.0):
평균 **0.999955**, 최저 1초 창 **0.999393**, 최대 lag **0.252ms**.

전체 검증 중 창/초기화·물리 reset·동시 작업이 겹친 실행에는 수백 ms RT_LAG도 기록됐다.
그 값을 삭제하지 않았다. 데이터가 늦어지면 scale을 낮추고 각 실행의 JSON·로그를 확인해야 한다.

| 실행 | 평균 RTF | 최저 창 RTF | 최대 lag(ms) |
|---|---:|---:|---:|
| boot_emotion | 0.999978 | 0.999097 | 0.257 |
| walk_cycle | 1.002317 | 0.722477 | 342.282 |
| lift_recover | 0.999978 | 0.996529 | 0.323 |
| console_estop | 0.999946 | 0.999138 | 0.271 |
| walk_forward15 | 0.999982 | 0.998539 | 0.818 |
| fallen_rejects_recovery | 1.003799 | 0.733745 | 341.245 |
| imu_fault | 0.999885 | 0.998939 | 0.256 |
| reg85_fault | 0.999870 | 0.999352 | 0.256 |
| supported_recovery | 1.000053 | 0.949052 | 41.542 |

RTF는 물리 초/벽시계 초다. pause가 포함된 창이나 scale 변경을 섞은 평균은 격리 성능 측정과 다르다.

## shim 목록과 재현하지 않는 것

- RTOS: thread 태스크, 10ms tick, virtual-clock sleep, 큐/overwrite/reset, semaphore/mutex/critical section,
  notification, timer, 취소·종료. 우선순위·코어는 메타데이터다.
- ESP: monotonic timer·ROM delay·로그·random·heap caps/attributes, 최소 NVS flash 성공 반환.
  실제 NVS 저장은 사용하지 않으며 BLE fake가 실제 NVS를 호출하지 않는다.
- 장치: UART1 wire packet/시간 예약/에코/소유 감시, I2C0/MPU6050, LEDC 8채널, GPIO3, USB 바이트 큐.
- host OS 스케줄링은 ESP 듀얼코어 선점·ISR·무선/NFC 경합을 재현하지 않는다.
  UART µs timing은 OS sleep granularity의 영향을 받으며 SIL은 lockstep이 아니다.
- reset·lag 중 최근 물리 표본이 2ms보다 오래될 수 있다. 센서 값 위조나 자동 lockstep 보정은 하지 않는다.
- 질량·접촉·마찰·상체 PWM 영점과 속도·reg85/P 응답은 실물 보정 전 근사다.
  load/current는 0, 전압·온도는 고정이다. Mach-O/host ABI는 ESP32와 다르며 장기간 unsigned-long wrap도 동일하지 않다.
- 초기 sit/stand, lift/shake/place는 명시적 물리 조작이다. 기본 동작에는 숨겨진 균형/지지 제약이 없다.

## 생성 파일

모든 생성 파일은 Firmware/Simulation/firmware_sil 아래에 있다.
실행 환경 `.venv`, 빌드 `build`, 기록 `results`는 gitignore 대상이다. 원본 펌웨어나 Yangpaca 아래에는 추가하지 않았다.

- `.gitignore`
- `CMakeLists.txt`
- `README.md`
- `bridge/sil_api.cpp`
- `bridge/sil_api.h`
- `bridge/sil_internal.h`
- `config/baseline.json`
- `config/defaults.json`
- `config/sources.json`
- `config/upper_body_map.yaml`
- `devices/devices.cpp`
- `fakes/BLEControllerSim.cpp`
- `fakes/NFCBridgeSim.cpp`
- `platform/driver/gpio.h`
- `platform/driver/i2c_master.h`
- `platform/driver/ledc.h`
- `platform/driver/uart.h`
- `platform/driver/usb_serial_jtag.h`
- `platform/driver/usb_serial_jtag_vfs.h`
- `platform/esp_attr.h`
- `platform/esp_err.h`
- `platform/esp_heap_caps.h`
- `platform/esp_log.h`
- `platform/esp_random.h`
- `platform/esp_rom_sys.h`
- `platform/esp_timer.h`
- `platform/freertos/FreeRTOS.h`
- `platform/freertos/queue.h`
- `platform/freertos/semphr.h`
- `platform/freertos/task.h`
- `platform/nimble/nimble_npl.h`
- `platform/nvs_flash.h`
- `platform/runtime.cpp`
- `platform/sdkconfig.h`
- `python/bridge.py`
- `python/physics.py`
- `python/run_sil.py`
- `python/runtime_io.py`
- `requirements.txt`
- `scenarios/arm_emotion.yaml`
- `scenarios/boot_emotion.yaml`
- `scenarios/console_estop.yaml`
- `scenarios/fallen_rejects_recovery.yaml`
- `scenarios/imu_fault.yaml`
- `scenarios/lift_recover.yaml`
- `scenarios/reg85_fault.yaml`
- `scenarios/supported_recovery.yaml`
- `scenarios/walk_cycle.yaml`
- `scenarios/walk_forward15.yaml`
- `tests/test_devices.cpp`
- `tests/test_python.py`
- `tools/check_sources.py`
- `tools/provenance.py`
- `tools/run.py`
- `tools/run_scenarios.py`
- `REPORT.md` (본 보고서)
- `results/reference/*` (판정 JSON·원문 로그·압축 CSV)
