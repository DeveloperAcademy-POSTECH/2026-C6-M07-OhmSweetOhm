# Lower body

양파카 하체의 실물 제어와 전용 테스트·개발 도구를 모은 단일 ESP-IDF 컴포넌트입니다.
상위 디렉토리는 src, include, tests, tools 네 개로 유지합니다.

## 코드 위치

| 영역 | 역할 |
|---|---|
| include/config | 핀, 관절 순서, 영점, 부호, 제한 등 공통 설정 |
| leg_actuator | STS3215 다리 서보 통신 |
| motor_driver | TB6612 바퀴 모터 출력, 가감속, 정지 |
| imu | MPU6050 읽기와 상보 필터 |
| kinematics | 다리 FK/IK와 기구 모델 |
| pose | 자세 보간, 관절 변환, 몸통 위치 제어 |
| gait | Rocking 및 DCM 보행 알고리즘 |
| estimation | 무게중심과 DCM 추정 |

각 기능의 구현은 src 아래에, 공유 헤더는 include 아래에 둡니다.
파일명·C++ 네임스페이스·제어 계산·캘리브레이션 값은 기존 TILT 코드를 유지합니다.
헤더는 imu/tilt_mpu6050.h처럼 역할 디렉토리부터 포함합니다.
PosePlayer, PoseTable, JointMap과 BodyPoseController는 테스트에서 꺼낸 공용 코드입니다.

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

기존 테스트 7개와 역방향 rocking·발끝 궤적 회귀 테스트 2개를 사용합니다.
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
