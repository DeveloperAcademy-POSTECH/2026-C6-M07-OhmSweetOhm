# Lower body

양파카 하체의 실물 제어와 전용 테스트·개발 도구를 모은 단일 ESP-IDF 컴포넌트입니다.
상위 디렉토리는 src, include, tests, tools 네 개로 유지합니다.

## 코드 위치

| 영역 | 역할 |
|---|---|
| include/config | 핀, 관절 순서, 영점, 부호, 제한 등 공통 설정 |
| leg_actuator | STS3215 통신과 JointActuatorGroup 다축 관절 입출력 |
| motor_driver | TB6612 바퀴 모터 출력, 가감속, 정지 |
| imu | MPU6050 읽기, ImuProcessor 장착 보정·수평 캘리브레이션, 상보 필터 |
| runtime | LowerBodyRuntime 장치 수명주기·1회 실행과 LowerBodyController 상태·보행 계산 |
| diagnostics | 호출자가 제공한 저장소에 제어 시각·추종 데이터를 기록 |
| kinematics | 다리 FK/IK와 기구 모델 |
| pose | 자세 보간, 관절 변환, 몸통 위치 제어 |
| gait | Rocking 및 DCM 보행 알고리즘 |
| estimation | 무게중심과 DCM 추정 |

각 기능의 구현은 src 아래에, 공유 헤더는 include 아래에 둡니다.
파일명·C++ 네임스페이스·제어 계산·캘리브레이션 값은 기존 TILT 코드를 유지합니다.
헤더는 imu/tilt_mpu6050.h처럼 역할 디렉토리부터 포함합니다.
PosePlayer, PoseTable, JointMap과 BodyPoseController는 테스트에서 꺼낸 공용 코드입니다.
JointActuatorGroup도 src/leg_actuator와 include/leg_actuator에서 관리합니다.
하체 제어 구현과 하드웨어 의존성은 src/include가 담당하고, tests는 공용 API를 호출합니다.

JointActuatorGroup은 호출자가 소유한 Sts3215Bus를 참조하며 UART나 태스크를 추가 생성하지 않습니다.
관절 변환·제한은 기존 JointMap과 tilt_config를 사용하고, 유효한 8축 목표를 한 SYNC_WRITE로 보냅니다.
readPositions는 축별 오류·응답 완료 시각을 반환하며 실패 각도는 NaN입니다. 실제 측정 시각은
서보 내부에서 제공되지 않으므로 완료 시각을 동시 샘플링 시각으로 해석하지 않습니다.
holdMeasured는 모든 읽기가 성공했을 때만 측정된 raw tick을 그대로 보내며 torque를 켜지 않습니다.
측정 실패 시 추정값을 사용할지, 정지할지는 호출자의 정책입니다. tilt_rock은 기존 fallback을 유지합니다.
lowerBodyBusConfig는 HardwareConfig의 UART 설정을 공유합니다.

LowerBodyRuntime은 하나의 Sts3215Bus와 JointActuatorGroup, ImuProcessor를 소유합니다.
initialize는 UART 초기화 → 8축 ping → torque OFF 요청 → 선택적 IMU 초기화를 수행합니다.
UART·ping·torque OFF 요청 중 하나라도 실패하면 Fault로 남고 arm을 허용하지 않습니다.
IMU 초기화 실패는 서보 arm과 stand를 막지 않으며, 보행 시작 제한은 실행 앱에서 적용합니다.
arm은 전체 관절 측정 → 측정 tick hold → torque ON 순서로 실행합니다. hold 또는 torque ON이
실패하면 torque OFF를 요청하고 원래 오류와 cleanup 오류를 각각 반환합니다. cleanup 요청이
실패한 Fault에서는 시작 점검을 다시 통과하기 전까지 재arm할 수 없습니다. 송신 성공이 실제
서보의 torque 상태 확인을 뜻하지는 않습니다.
beginStand/advanceStand는 주어진 시작·목표 자세 사이를 기존 5차 보간으로 계산합니다.
advanceStand는 명령을 자동 송신하지 않으며, 실행 앱이 피드백을 적용한 뒤 writePositions를 호출합니다.
IMU 장착 값은 호출자가 주입합니다. ImuProcessor는 축 변환·bias·장착 회전·필터·100표본 수평
캘리브레이션을 담당하며 ESP-IDF나 콘솔에 의존하지 않습니다.
LowerBodyController는 명령·측정 상태, 추정기, gait·feedback·walk 조합, arm 후 초기화,
보행 중단과 정지 정책을 담당하며 ESP-IDF·UART·콘솔에 의존하지 않습니다. 읽기 실패는
횟수가 아닌 누적 시간(기본 50ms)으로 판단합니다. 추정기의 기존 목표각 fallback은 유지하지만,
측정 기록에는 raw 값과 축별 valid mask를 따로 남깁니다.
LowerBodyRuntime::step(dt_ms)는 외부 호출 시 IMU → 읽기 → 계산 → 송신을 한 번 수행하고
단계별 소프트웨어 시각과 결과를 반환합니다. 스케줄러나 태스크를 생성하지 않습니다.
시스템 전체의 BLE·NFC·상체·센서·액추에이터 실행 순서와 주기는 상위 앱의 책임입니다.
독립 테스트의 TimingExperiment는 tests/tilt_rock/main에만 있고 공용 컴포넌트 소스에 등록하지 않습니다.
모든 하체 제어 로직은 src/include에 두고, 테스트는 입력·출력과 측정용 실행 시계만 연결합니다.

## 빌드

루트 CMakeLists.txt는 운영 소스만 명시적으로 등록합니다.
테스트·도구의 main.cpp는 운영 소스에 포함하지 않습니다.
상위 통합 펌웨어의 하체 초기화와 BLE 명령 연결은 아직 추가하지 않았습니다.

### PC 테스트

이 디렉토리에서 실행합니다.

~~~sh
cmake -S tests/host_test -B build/host_test
cmake --build build/host_test
ctest --test-dir build/host_test --output-on-failure
~~~

기존 테스트 7개, 역방향 rocking·발끝 궤적 회귀 테스트 2개, 관절 입출력·runtime·IMU 처리 테스트 3개, 제어기·분석기 테스트 2개를 사용합니다.
관절 입출력 테스트는 해당 타깃 전용 SDK 헤더 stub과 버스 fake로 실제 JointActuatorGroup.cpp를
컴파일해 관절 매핑, 부분 읽기 실패, 잘못된 목표의 송신 차단과 측정 자세 hold를 검증합니다.
runtime 테스트는 시작 점검 실패, arm 순서, 실패 cleanup, Fault 재arm 차단과 기존 stand 보간을
확인합니다. IMU 처리 테스트는 축·bias·장착 회전·캘리브레이션·포화를 확인합니다.
제어기는 기존 10ms foot-space 경로와의 목표각·위상 회귀, 주기별 50ms 실패 정책과 정지를 검증합니다.
분석기 테스트는 누락된 덤프 거부·알려진 추종 지연과 실제 TimingExperiment 출력의 스키마를 검증합니다.
실행 시계 adapter의 테스트는 알림이 여러 개 쌓였을 때의 경과 시간과 주기 변경도 검증합니다.
시뮬레이션 비교용 두 테스트와 참조 데이터는 제외했습니다.

### 독립 ESP-IDF 프로젝트

ESP-IDF 환경에서 해당 디렉토리로 이동해 idf.py build를 실행합니다.

- tests/pose_test: 하체 자세 확인과 튜닝
- tests/wheel_base: 바퀴 주행과 하체 자세 제어
- tests/imu_test: IMU 읽기·필터 확인
- tests/tilt_rock: 역방향 stand와 발끝 궤적 보행·타이밍 캘리브레이션 ([조작·절차](tests/tilt_rock/README.md))
- tools/servo_calibration: 서보 영점·부호·관절 제한 캘리브레이션

다섯 프로젝트는 이 컴포넌트 루트의 `sdkconfig.defaults`를 함께 사용합니다.
공동 펌웨어와 동일한 ESP32-S3-N16R8 보드를 기준으로 16MB 플래시(QIO, 80MHz),
Octal PSRAM(80MHz, malloc 사용)을 설정하고 native USB Serial/JTAG 콘솔을 사용합니다.
BLE는 독립 테스트의 기본 설정에 포함하지 않습니다.

이미 생성된 `sdkconfig`는 기본값보다 우선합니다. 기존 프로젝트를 재사용한다면
`idf.py menuconfig`에서 플래시·PSRAM·콘솔 설정을 확인해야 합니다.
다른 보드에서는 `idf.py -D SDKCONFIG_DEFAULTS=/absolute/path/to/board.defaults build`로
기본 설정 파일을 지정할 수 있습니다. 이 경우에도 기존 `sdkconfig`가 우선합니다.

각 프로젝트는 EXTRA_COMPONENT_DIRS로 공용 lower_body를 참조합니다.
`tilt_rock`은 foot-space 경로, `reverse_pitch` 옵션과 음의 무릎 IK branch를 선택하며, 기존 테스트의 기본 자세와
캘리브레이션 값은 유지합니다. 타이밍·phase 기준·보정 설정은 해당 테스트의 TestConfig.h에서 관리합니다.
tools/servo_setup은 PC용 초기 서보 설정 도구입니다.

## 모델과 원본

원본은 TILT mk.2의 firmware/components, 선택한 firmware/tests, tools입니다.
RobotModel.h는 원본 URDF에서 생성된 실물 FK/IK·질량 모델의 현재 스냅샷입니다.
이번 이관에서는 이 헤더의 수치를 변경하지 않으며 URDF·시뮬레이션·생성 도구는 포함하지 않습니다.
최종 URDF가 확정되면 모델 갱신과 실물 검증을 별도 작업으로 진행합니다.

## 통합 시 확인할 자원

| 기능 | 현재 설정 | 확인 결과 |
|---|---|---|
| 다리 STS3215 | UART1, TX GPIO17 / RX GPIO18 | RX가 휴대폰 부착 감지와 중복 |
| 휴대폰 부착 감지 | GPIO18 | 다리와 함께 초기화하기 전에 배선 확정 필요 |
| 바퀴 TB6612 | MCPWM group 0, GPIO1/2/11/12/13/14/21 | 현재 상체 핀·LEDC와 직접 중복 없음 |
| IMU MPU6050 | I2C0, SDA GPIO8 / SCL GPIO9 | 현재 상체 핀과 직접 중복 없음 |
| 귀·팔·목 | LEDC timer 0, GPIO4/5/6/7/10/15/16 | 바퀴 MCPWM과 별도 주변장치 사용 |
| USB 콘솔 | GPIO19/20 | 현재 모터·센서 핀과 직접 중복 없음 |

위 결과는 현재 코드의 기본 설정을 비교한 것이며 실제 배선 검증은 별도입니다.
GPIO18은 배선이 확정될 때까지 기존 값을 유지합니다. 이관 PR에도 이 충돌과
통합 전 핀 배치 확정이 필요하다는 점을 명시해야 합니다.
UART 설정은 `include/config/HardwareConfig.h`, `include/config/tilt_config.h`,
`include/leg_actuator/Sts3215Bus.h`의 기본값에 있고, 휴대폰 센서는 형제 컴포넌트의
`phone_attachment/include/PhoneAttachmentSensor.h`에 있습니다.
배선을 바꿀 때는 이 경로들을 함께 확인해야 합니다.

현재 통합 앱은 하체를 초기화하지 않습니다. 팔·귀·목 코드와의 명령 연결 및
실제 보드 구동 검증도 후속 작업입니다.

## 검증 결과

- 기존 PC 테스트 7개 빌드 및 CTest 통과(헤더 구조 변경 시 확인)
- ESP-IDF v6.0.1에서 네 독립 프로젝트 모두 새 설정으로 빌드 통과
- 기존 IntegratedFirmware도 별도의 새 빌드 디렉토리에서 빌드 통과
- 네 독립 프로젝트의 생성 설정에서 16MB 플래시·Octal PSRAM·USB 콘솔 적용 확인
- PC 서보 설정 도구의 Python 문법 검사 통과
- RobotModel.h와 제어 계산·캘리브레이션 값 유지
- 보드 플래시·실물 동작·BLE 하체 명령 연결은 아직 수행하지 않음


## locomotion 컴포넌트

`tilt::locomotion`은 sim2real에서 검증한 보행을 재사용하는 추가 계층이다.
기존 `gait/RockingGait`와 별도 알고리즘이며, 기존 `runtime`·`gait`·서보 API와 기본 동작은 변경하지 않는다.
위의 이전 PC 테스트 목록과 별도로, 현재 `tests/host_test`는 기존 16개 + 아래 7개를 함께 실행한다.

| 파일 | 책임 |
|---|---|
| `include/locomotion/RockingStepper.h` | Python 참조의 평면 IK·phase·속도 제한, 기존 수치 유지 |
| `include/locomotion/WalkSupervisor.h` | 순수 안전 판단·보행/복귀/정지 상태, 하드웨어 호출 없음 |
| `include/locomotion/LocomotionRuntime.h` | 빌린 `LowerBodyRuntime&`를 사용한 cycle·arm profile·IMU 매핑 세션 |
| `include/locomotion/LocomotionConsole.h` | 바이트 입력·이벤트/CSV 출력, USB·stdout에 의존하지 않음 |
| `include/diagnostics/DiagnosticLog.h`, `TaggedLog.h` | DRAM SPSC 큐·주입 시계·태그별 seq |
| `include/diagnostics/ImuReadStats.h` | 실제 기존 IMU 읽기만 관찰하는 통계 |
| `include/config/ImuMountingConfig.h` | 이전 sim2real 장착 상수·`defaultImuMounting()` |

사용 순서는 `LowerBodyRuntime` 생성 → 명시적인
`runtime.controller().configure(LocomotionRuntime::defaultControllerConfig())` → `runtime.initialize()`이다.
`LocomotionRuntime` 생성 자체는 기존 runtime을 설정하거나 장치를 초기화하지 않는다.
호출자가 10ms마다 `cycle(dt_ms)`을 호출하며, idle일 때는 기존 `runtime.step()`으로 위임한다.
보행 중 순서는 **gap 검사 → IMU → 안전 검사 → 서보 읽기(로그용) → 보행/속도 제한/관절 검사 → 쓰기 → 완료**다.
`WalkSupervisor::prepare/advance` 분리는 안전 검사와 읽기/시각 측정의 기존 순서를 보존한다.
`kFinished` 결정에도 마지막 명령이 있으므로 해당 명령 쓰기 성공 뒤에만 `finish()`한다.

`LocomotionRuntime`·`LocomotionConsole`·빌린 runtime은 한 제어 태스크에서만 호출한다.
UART·I2C·태스크·USB·stdout의 생성은 기존 소유자와 앱 책임이다.
큐는 ESP32-S3 내부 DRAM(`DRAM_ATTR`)에 두고, 부팅 로그 생산 후 제어 태스크 하나로 생산자를 넘긴다.
일반 텍스트에는 접두를 붙이지 않으며 CSV만 `S2R,seq,t_ms,...` 형식을 유지한다.
콘솔 입력 후 `cycleSuppressed()`가 참이면 해당 cycle을 생략해 SPACE 우선 처리를 보존한다.
`afterCycle(report, task_release_us)`를 호출하면 IMU 모니터 10Hz를 포함한 기존 출력을 얻는다.

추가 호스트 테스트는 golden 재생, 감독 로직 8개 시나리오, 큐, 태그/시계, 읽기 통계,
실제 runtime에 연결한 버스 fake와 콘솔 회귀다. golden 데이터는 `tests/host_test/data`에 있으며
재생성 스크립트는 `tests/tilt_rock/sim/make_golden_sim2real.py`다.
[독립 sim2real 앱](tests/sim2real/README.md)에 조작법과 사용자 실물 회귀 체크리스트가 있다.

2026-11-09 컴포넌트화 시점에는 IntegratedFirmware의 시작 코드에 연결하지 않았다.
2026-11-10 통합 모드 구조와 현재 검증은 [본 앱 README](../../README.md)를 따른다.
NFC/IMU I2C0 공유, `LegController`와 보행의 UART 사용권 이전, 보행 중 상체 정책은 본 앱에 구현했다.
BLE에서 보행을 요청하는 프로토콜은 후속 범위이며 현재 시작/정지는 USB 콘솔을 사용한다.
