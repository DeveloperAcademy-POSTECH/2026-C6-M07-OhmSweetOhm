# IntegratedFirmware 모드 통합

2026-11-10 · `feat/#107/leg-locomotion-features`

본 앱의 모드는 **BOOT(1회) → EMOTION(기본) / WALK / TRANSITION / E-STOP**이다.
모드·전환·사용권·해제 판단은 메인 루프가 소유하는 `RobotModeMachine`에서 결정한다.
core 1의 `LowerBodyService`는 큐 요청을 실행하고 사건과 IMU 요약을 돌려준다.
기존 보행 알고리즘과 감정 모션 키프레임을 사용한다. 감정 다리의 첫 구간은 실측 시작 자세에 따라
속도 제한을 지킬 수 있도록 이동 시간을 연장할 수 있다.

| 상태 | 다리 UART | 메인 루프 | lower_body 서비스 | NFC |
|---|---|---|---|---|
| BOOT | 서비스 | 동기 대기 | 초기화·arm·서기·IMU 확인 | 시작 전 |
| EMOTION | LegController | 기존 감정/행동 play·update | IMU·안전·콘솔, UART 접근 없음 | 실행 |
| TRANSITION | 응답 후 이전 | 기존 모션 완료 대기 후 새 명령 차단 | 자세·reg85/41 확인 또는 복구 | WALK 진입 전 정지 응답 |
| WALK | 서비스 | 감시, 명령 버림 | 기존 LocomotionRuntime::cycle | 일시정지 |
| E-STOP | 반납 후 없음 | 다리 정지·상체 PWM 해제 | IMU·해제 조건·콘솔 | 실행 |

사용권 이전에는 상대의 반납 응답이 필요하다. EMOTION에서는 `runtime.step()`을 호출하지 않는다.
서비스가 UART 드라이버를 먼저 설치하며 `LegController`는 빌려 쓴다.
`Sts3215Bus::initialize()`는 `uart_is_driver_installed()`로 설치 여부를 먼저 확인하고 이미 설치돼 있으면
설치를 건너뛴다. ESP-IDF의 중복 설치 반환값은 `ESP_FAIL`이므로 오류 코드로 빌려 쓰기 여부를 판정하지 않는다.
직접 설치한 인스턴스만 드라이버를 삭제한다. 실제 설치·설정 오류는 그대로 실패로 반환한다.
`standOnBoot()`는 독립 앱용으로 남겨 두고 본 앱에서는 호출하지 않는다.

## 콘솔과 로그 변경

**기존 팀원 코드의 `ESP_LOG`도 UART0 대신 네이티브 USB Serial/JTAG 포트(GPIO19/20)로 나온다.**
USB-UART 브리지 포트와 구분한다. 개발 시에만 USB 케이블을 연결한다.
USB 드라이버는 main이 만들고, lower_body에는 비블로킹 바이트 읽기 콜백만 전달한다.
주 제어 태스크는 DiagnosticLog(내부 DRAM 약 32KB)에 기록하고 별도 로그 태스크가 출력한다.

| 키 | 본 앱에서의 동작 |
|---|---|
| `w` | EMOTION → 모션 종료 대기 → 상체 중립 → NFC 정지 응답 → 다리 인계·서기/프로파일 검사 → WALK |
| `1`–`9` | 현재 stride로 N걸음 → 0mm 마무리 1걸음 → 실측 서기 확인 → EMOTION |
| `a` | 액션 14 실행. 첫 스텝에 맞춰 양팔을 뻗는다. |
| `x` | WALK에서 정상 정지. 이미 정지가 요청된 상태에서 누르면 abort. 실제 서기 도달을 확인한 뒤 EMOTION |
| SPACE | 배치 내 다른 키보다 우선하는 수동 E-STOP |
| `r` | E-STOP 수동 해제 요청. 수평·정지 조건이 맞지 않으면 거부 |
| `o`, `s` | 거부: arm/stand는 모드 관리자가 담당 |
| `i` | IMU 실시간 값과 통계 켜기/끄기 |
| `X Y Z W` | 정지 상태에서 축 부호/XY 매핑 변경 |
| `L`, `k`, `P` | 수동 수평 보정, 매핑 확인, 상수 출력. **L은 자동 실행하지 않는다** |
| `+ - t y [ ] u j` | 기존 보행 파라미터 편집 |
| `c`, `p`, `v`, `?` | CSV, 상태(로봇 모드·단계·원인·사용권 포함), 파라미터, 도움말 |

`tests/sim2real`에는 모드 싱크를 설치하지 않는다. 기존 `o/s/w/x/SPACE` 의미와 출력 형식은 유지된다.
BLE/NFC 감정·행동 명령은 EMOTION에서만 실행하고 다른 모드에서는 읽어서 버리며 로그를 남긴다.
콘솔로 시작한 WALK에서는 보행 위상에 맞춰 스윙 다리 반대쪽 팔을 움직인다. 정상 종료 시 팔은 중립으로 돌아온다.
`ear_idle_in_walk=true`이면 WALK에서 귀 Idle도 동작한다. E-STOP에서는 항상 PWM을 끈다.

숫자 키는 현재 stride를 사용한다. 기본 stride는 0mm이며 `+++`를 입력하면 15mm가 된다.
걸음 수 계획은 기본 20초가 지나면 정상 정지를 요청한다. `w`는 시간 가드 없이 계속 걷는다.
USB 콘솔의 `a` 키와 BLE 액션 14(16진수 `01 02 0E`)는 `AppConfig.h`의 `WALK_ACTION_STEPS`와 `WALK_ACTION_STRIDE_MM`을 사용한다.
액션 14는 첫 스텝과 함께 양쪽 어깨를 120°까지 올리고 팔을 각각 20° 벌린다. 목표 자세에 도달하면 보행이 끝날 때까지 유지한다.
각도는 `AppConfig.h`의 `WALK_ACTION_SHOULDER_DEG`와 `WALK_ACTION_ARM_SPREAD_DEG`에서 조정한다.
정상 종료 시 0mm 마무리 걸음이 추가된다. MuJoCo 터미널에서는 `:action 14` 후 Enter로 실행한다.
계획에 stride가 지정된 경우 종료 또는 중단 시 시작 전 stride를 복원하므로 보행 중 `+/-` 편집은 사라진다.

## 보행 후 감정 다리 재동기화

정상 보행 종료 및 취소 전환에서는 서비스의 UART 반납 응답을 받은 뒤 `legs.begin()`을 다시 실행한다.
이미 ready여도 8개 엔코더를 읽어 서기 자세를 검증하고 내부 보간 시작점을 실측값으로 갱신한다.
부팅 때 일시적인 읽기/자세 오류로 감정 다리가 비활성화됐어도, 정상 보행 후 검증에 성공하면 다시 활성화된다.
모션 재생 중인 `begin()`은 거부한다. 서기 오차 3°·관절 범위·토크/사용권 정책은 유지한다.

Disappointed의 첫 구간은 서기 오차 때문에 최대 35°/s를 넘으면 필요한 시간만큼 늘린다.
예: LKP≈−37.5°에서 −80°로 이동할 때 1800ms 대신 약 1823ms를 사용한다(틱 양자화에 따라 달라짐).
키프레임 목표·hold 시간·이후 구간은 유지하며, 재생 완료/다음 프레임 계산에도 늘어난 시간을 적용한다.

확인할 로그:

- 성공: `Leg emotion ready: synchronized measured stand pose`
- 준비 실패: `Leg motion skipped: not ready ...`
- 서기 오차: `Leg initialization rejected: stand mismatch joint=... measured=... neutral=... error=... tolerance=...`
- 위치 제한: `Leg initialization rejected: position limit ...` 또는 `Leg motion rejected: position limit ...`
- 속도 보정/거부: `Leg first frame extended ...` / `Leg motion rejected: speed limit ...`
- 통신/서보 오류: `Position read failed: joint=... id=... error=... status=...`

## IMU·E-STOP·복구

- 부팅/복구 arm은 모든 관절의 **휘발성 reg85=0, reg41=0**을 설정하고 결과를 확인한다.
- 서기 후 1500ms 대기, 1000ms 연속으로 IMU 정상·gyro≤2°/s(3축 최대)·roll/pitch≤5°·|g|=0.95–1.05·Z 위를 확인한다.
  **보행 준비는 BOOT(감정 모션이 없는 구간)에서 끝낸다**: 확인이 통과할 때까지 BOOT 서기 상태에서 계속 재시도하고,
  통과하는 즉시 EMOTION으로 넘어간다. 최대 대기는 `boot_check_timeout_ms`(8000ms)이며 복구(RecoverySettle)도 같다.
- 확인 구간 안의 단발성 IMU 읽기 실패(공유 I2C의 NFC 등)는 `check_max_misses`(3회)까지 허용한다.
  기울기·각속도·중력 조건 위반(실제 움직임)은 구간을 처음부터 다시 센다.
- 그래도 실패하면 `IMU automatic check pending` 로그를 남기고 EMOTION에서 재시도한다. 확인 전 `w`/액션 14는 거부한다.
- 기울기 >60°는 서비스가 감지한다. 서비스 사용권이면 즉시 torque off 후 반납 사건을 보낸다.
  감정 사용권이면 메인이 LegController를 멈춘 뒤 서비스에 torque off 동기화를 요청한다.
- 보행 IMU 무효 1회·쓰기 실패·관절 제한·50ms 주기 초과는 기존 감독 기준을 유지한다.
  감정/전환 중 IMU 무효는 200ms 연속일 때 E-STOP한다.
- **기울기 원인만 자동 해제**한다: 진입 후 2000ms 경과, roll/pitch≤10° 및 gyro≤3°/s가 2000ms 연속, IMU 정상.
  흔들리거나 IMU가 무효하면 연속 시간을 다시 센다.
- 콘솔 SPACE, 서보/IMU 실패, heartbeat, 부팅/복구 실패와 인계 오류는 자동 해제하지 않는다.
  `r`도 같은 수평·정지 조건을 요구한다. 기울기 E-STOP 뒤 SPACE를 누르면 수동 원인으로 바뀐다.
- 복구는 칩 재시작 대신 **저P 기동 → 서기 → 프로파일 확인 → IMU 재확인 → legs.begin → 상체 중립/PWM 재개**다.
  BLE는 재시작하지 않는다. PWM 채널/핀은 유지하며 다시 attach하지 않는다.
- 문턱과 시간은 `components/lower_body/include/locomotion/ModeConfig.h`에 모았다.
  steady heartbeat는 100ms, 동기 arm/프로파일/자세 읽기 구간은 별도 2000ms 한도를 사용한다.
  서비스 요청/응답이 불확실하면 사용권을 추측해 돌려주지 않고 E-STOP으로 정지한다.

**안전상의 구현 한계:** 감정 모드에서 메인 태스크 자체가 완전히 멎으면, 서비스는 heartbeat 장애를
감지·보고할 수 있지만 UART 사용권 규칙상 메인과 동시 접근하여 torque off하지 않는다.
이 경우 소프트웨어 보고만으로 독립적인 물리 정지를 보장할 수 없다. 실물에서는 전원 스위치를 사용한다.
별도 하드웨어 차단 회로나 합의된 watchdog/강제 사용권 회수는 후속 설계 대상이다.

## 빌드와 호스트 검증

ESP-IDF 6.1.0, ESP32-S3, NimBLE core 0, 100Hz FreeRTOS 설정이다.
기존 sdkconfig에는 defaults 변경이 자동 반영되지 않으므로 콘솔 선택을 바꿔 재생성한다.
확인할 값은 `CONFIG_ESP_CONSOLE_USB_SERIAL_JTAG=y`, `CONFIG_ESP_CONSOLE_SECONDARY_NONE=y`,
`CONFIG_ESP_MAIN_TASK_STACK_SIZE=8192`다. sdkconfig는 저장소에서 무시되는 로컬 생성 파일이다.

```sh
idf.py build
idf.py size
cmake -S components/lower_body/tests/host_test -B /tmp/yangpaca-lower-tests
cmake --build /tmp/yangpaca-lower-tests
ctest --test-dir /tmp/yangpaca-lower-tests --output-on-failure
cmake -S components/character_motion/tests -B /tmp/yangpaca-upper-tests
cmake --build /tmp/yangpaca-upper-tests
ctest --test-dir /tmp/yangpaca-upper-tests --output-on-failure
cmake -S components/NFC/tests -B /tmp/yangpaca-nfc-tests
cmake --build /tmp/yangpaca-nfc-tests
ctest --test-dir /tmp/yangpaca-nfc-tests --output-on-failure
(cd components/lower_body/tests/sim2real && idf.py build)
```

의존성 manifest가 없는 로컬 빌드에서는 `IDF_COMPONENT_MANAGER=0 idf.py build`도 가능하다.
이 작업의 macOS 샌드박스에서는 component manager의 psutil 프로세스 조회가 차단되어 이 옵션으로 검증했다.

## 실물 회귀 체크리스트 (사용자 수행)

1. 부팅 로그에서 `Created shared I2C0 bus` → UART 초기화 및 `[IMU] ready` → 관절별 reg85/41=0/0 → 서기 → 자동 IMU 확인 → legs.begin → 상체 → BLE → NFC 초기화 오류 유무를 확인한다. 등록된 태그를 인식하면 `NFC: Trigger recognized`가 한 줄 출력된다.
2. BLE 감정 7종과 OfferHand/Dizzy/Nod가 기존과 같은지 확인. 특히 Disappointed·Surprised 다리 모션과 reg85=0에서의 Surprised 무릎 펴기 구간.
3. `w` → 전환 → 보행, `x` → 실제 서기 도달 → EMOTION → 감정 정상.
4. 보행 중 BLE/NFC 감정 명령은 무시 로그만 남는지, `i`의 IMU 읽기 실패가 0인지 확인.
5. 감정 모션 중 `w`는 모션을 끝낸 뒤 전환하는지 확인.
6. 들어 올려 60° 초과 → 다리 torque off·상체 PWM off → 내려놓고 정지 조건 충족 → 자동 재기립 → 상체 중립 → 감정 정상.
7. 들고 흔들거나 수평이 아니면 복구되지 않는지 확인.
8. SPACE → 자동 해제 없음 → 수평·정지 후 `r` → 복구.
9. E-STOP·복구 반복 후 상체 채널 고갈·출력 누락이 없는지 확인. 케이블을 뽑아도 정상 제어가 계속되는지, 실제 태스크 stack high-water 및 내부 heap 여유도 확인.

10. stride를 15mm로 설정한 뒤 숫자 `3` → 3걸음과 0mm 마무리 1걸음 → 실측 서기 확인 → EMOTION. 이어서 감정 모션이 정상 실행되는지 확인한다.
11. 스윙 다리 반대쪽 팔이 앞으로 나오고 보행 종료 후 두 팔이 중립으로 돌아오는지 확인한다.
12. 보행 중 SPACE를 누른 뒤 팔 PWM이 꺼진 상태를 유지하는지 확인한다.
13. 전환의 `kBusy`에서 `requestStopWalk()`를 호출하면 EMOTION으로 복귀하고 NFC가 재개되는지 확인한다.

실물 플래시·모터 구동·EEPROM 쓰기는 수행하지 않았다.
