# lower_body tilt_rock — 역방향 stand / rocking 캘리브레이션

TILT mk.2의 `firmware/tests/tilt_rock`을 공동 펌웨어의 독립 ESP-IDF 테스트로 이관했다.
원본의 USB 단일 키 조작, IMU/추정기, open-loop/DCM, CSV, 서보 진단을 유지한다.
`lower_body` 컴포넌트의 드라이버·보행·기구학을 재사용한다.

## 자세와 원본 대비 변경

| 항목 | 원본 코드 | 이 테스트 |
|---|---|---|
| stand (roll, hip, knee, ankle) | `[0,-20,+40,-20]°` | **`[0,+20,-40,+20]°`**, 양쪽 동일 |
| flash lift L | `[-L,+L,0]` | `[+L,-L,0]`, pitch 순서 |
| vertical lift L | `[-L,+2L,-L]` | `[+L,-2L,+L]` |
| 기본 lift | 15° | **4°**, flash |
| 상승/하강 | 120/120 ms | 120/120 ms, 키로 조절 |
| hold / lift 시작 간격 | 150/300 ms | 150/300 ms |
| trim / amplitude | ON | **OFF**, damping·phase sync·start ramp도 OFF |
| in-place stride | −2 mm (이전 형상의 drift 보정) | **0 mm** |
| phase 기준 | 고정 10.5 rad/s | full cycle 600 ms → `2π/T`, 키로 조절 |

stand와 두 lift 모두 `hip + knee + ankle = 0`을 유지한다.
공유 `ZERO_POSE_RAD`, `ZERO_TICK`, `JOINT_SIGN`, 관절 제한·핀·IMU 축은 바꾸지 않는다.
`reverse_pitch=true`를 이 테스트에서만 선택하며, 기존 API의 기본 동작은 그대로다.
WalkStride는 역방향 stand에서 음의 무릎 IK branch를 사용해 전후 stride의 방향을 유지한다.
몸통 자세 trim과 damping은 실제 로봇 좌표계 기준이므로 부호를 반전하지 않는다.

공유 모델로 CoM은 현재 관절각에서 다시 계산된다. 다만 기존 RobotModel의 발목 서보 질량 누락 등
질량 모델 근사는 그대로다. `e`의 `w`는 DCM 모델의 `sqrt(g/h)`이며, 실측 rocking 진동수나
phase sync의 `2π/T`와 구분해야 한다. 정적 자세 반전만으로 새 진동 주기를 확정할 수 없다.

## 빌드

```sh
source ~/esp/esp-idf/export.sh
# 이 README가 있는 components/lower_body/tests/tilt_rock에서 실행
idf.py build
# 보드를 연결하고 실제 시험을 시작할 때:
idf.py -p /dev/cu.usbmodemXXXX flash monitor
```

`../../sdkconfig.defaults`의 공동 ESP32-S3-N16R8 설정(16MB QIO flash, Octal PSRAM,
native USB Serial/JTAG 콘솔)을 사용한다. 다른 보드 프로필은 기존 테스트와 동일하게
`idf.py -D SDKCONFIG_DEFAULTS=/absolute/path/to/board.defaults build`로 선택한다.
운영 앱이나 BLE를 함께 실행하지 않는다.

## 조작 키

대문자와 소문자를 구분한다. `?` 또는 `h`로 전체 도움말을 볼 수 있다.

| 키 | 조작 | 적용 |
|---|---|---|
| `o` → `s` | 현재 각도에서 torque ON → 2초 동안 역방향 stand로 이동 | 정지 상태 |
| **Space** | E-STOP, torque OFF | 즉시 |
| `x` | rocking 중지, stand 복귀. stride가 있으면 첫 `x`는 감속, 두 번째는 정지 | 동작 중 |
| `r` / `l` | 오른발 / 왼발 단발 lift 후 착지 | stand에서 |
| `f` / `d` | open-loop / DCM rocking | stand에서 |
| `V` | flash / vertical lift 전환 | 정지 후 |
| `-` / `+` | lift −/+1° | 정지 후, 관절 제한 검사 |
| `,` / `.` | lift 시작 간격 −/+10 ms | 정지 후 |
| `{` / `}` | hold −/+10 ms, DCM 최초 lift 시간도 함께 변경 | 정지 후 |
| `(` / `)` | 상승 시간 −/+10 ms | 정지 후 |
| `<` / `>` | 하강 시간 −/+10 ms | 정지 후 |
| `O` / `P` | phase 기준 full cycle −/+20 ms | 정지 후 |
| `R` | phase 기준 full cycle을 현재 `2 × period`에 맞춤 | 정지 후 |
| `1` / `5` | 공통 trim / pitch trim ON·OFF, pitch에는 둘 다 ON 필요 | 실시간, 제한 검사 |
| `u` / `j` | 목표 pitch +/−0.5° | 실시간 |
| `2`, `t` / `y` | 진폭 보정 ON·OFF, 목표 roll 진폭 +/−0.5° | 실시간, 제한 검사 |
| `3` | damping ON·OFF | 실시간, 제한 검사 |
| `Q` / `z`, `q` / `a` | roll damping 게인 +/−0.005, pitch +/−0.01 | 실시간 |
| `6`, `w` | phase sync ON·OFF, 보정 창 20/30/40/60 ms 순환 | `6` 실시간, `w` 정지 후 |
| `4` | 시작 lift ramp 0/3 steps 전환 | 실시간 |
| `[` / `]` | DCM touchdown_inside −/+1 mm. 증가하면 착지 조건을 더 쉽게 충족 | 정지 후 |
| `;` / `'` | DCM lift_past_inner −/+1 mm. 증가하면 다음 lift 조건이 더 엄격해짐 | 정지 후 |
| `n` / `m` | 최대 steps −/+2, 0은 무제한 | 정지 후 |
| `F` / `B` | 전후 stride +/−2 mm, 4 mm/s로 변화 | 실시간, 매 실행 시작은 0 mm |
| `i` / `e` / `c` | IMU / 추정기 모니터, CSV 100 Hz ON·OFF | 실시간 |
| `v` / `g` / `p` | 파라미터·IMU 설정 / 피드백 상태 / 상태 출력 | 실시간 |
| `0` | 학습된 trim·lift·phase 초기화 | 정지 후 |
| `L` | IMU mounting tilt·gyro bias 보정, 1초간 수평·정지 필요 | 정지 후 |
| `X/Y/Z`, `W`, `k` | IMU 축 부호 / XY 교환 / 축 검증 확인 | 축 변경은 정지 후 |
| `T` | 오른발 pitch chain 상승·하강 진단, t50/t90 출력 | stand에서, 매단 상태 |
| `A` / `S` | 가속도 254/150/100/50 / 속도 0/3400/2000/1000 순환 | 정지 후 |
| `U` | 현재 서보 가속도 제한 reg85를 EEPROM에 저장 | 정지 후, 영구 변경 |

`period`는 **양발을 합친 한 주기가 아니라 다음 발의 lift 시작까지의 간격**이다.
기본 300 ms이면 한 주기는 약 600 ms(약 1.67 Hz)다. phase sync OFF, 순차 착지 기준이다.
`hold`는 상승 시간을 포함한다. 예를 들어 150 ms hold에 120 ms 상승이면 정상 높이의 유지 구간은
30 ms이며, 하강 120 ms 후 period 경계까지 30 ms가 남는다.

상승·하강은 20–400 ms, hold는 상승 이상–500 ms, period는 `max(120, hold + 하강)` 이상–1200 ms다.
상승/hold/하강을 늘리면 필요한 만큼 hold·period도 늘어난다. `v`로 실제 적용값을 확인한다.
타이밍을 바꾸면 이전 학습을 초기화한다. period가 바뀌면 phase 기준도 자동으로 `2 × period`에 맞춘다.
실측 full cycle을 따로 적용하려면 마지막에 `O/P`를 사용한다. `R`은 타이머 기준으로 되돌린다.
phase sync는 안정된 리듬에서 좌우 lift 위상을 학습하고 보정 창 안에서 타이밍을 이동한다.
전체 주기를 자동 탐색하거나 계속 재학습하는 기능은 아니다.

역방향 hip의 양의 가동 여유는 stand 이후 약 9°뿐이다. 15° lift를 그대로 쓰지 않는다.
이 테스트의 보정 상한은 pitch trim ±2°, 추가 lift ±1°, damping ±1°다.
lift/모드/피드백 변경과 실행 시작 시 **활성화된 보정의 최대 범위까지** 검사해
관절 제한을 넘는 설정은 거부한다. stride 포함 최종 출력도 매 주기 검사하며 초과하면 E-STOP한다.

`T`는 현재 stand 출력(적용 중인 trim 포함)을 500 ms 유지한 뒤 측정한다. 상승 시간에 맞춰
측정 hold·전체 구간을 늘리고, 실제 생성한 역방향 목표각으로 t50/t90을 계산한다.

## 첫 캘리브레이션 순서

1. 첫 실행은 몸통을 지지하거나 매단 상태로 시작하고 Space 및 전원 차단을 준비한다.
   서보 캘리브레이션과 다리 간섭을 확인한 뒤 `o` → `s`, `i`로 IMU 축과 기울기를 확인한다.
2. 필요하면 **몸통을 실제 수평으로 고정**하고 `L`을 실행한다. 기울어진 자세를 수평으로 간주하지 않는다.
3. 기본 lift 4°에서 `r/l`, 필요하면 `T`로 두 pitch chain의 방향·발바닥 평행·착지를 확인한다.
4. `g`에서 보정 OFF, `v`에서 설정을 확인한다. `c`를 켜고 짧은 `f` 시험을 시작한다.
5. 정지 후 `,/.`로 period만 바꾸어 비교한다. 동일 lift·hold·바닥·상체/iPhone 장착 상태를 유지한다.
   CSV의 같은 방향 roll peak 간격, 좌우 진폭, 평균 pitch, 착지 시점, 실행 종료 요약을 기록한다.
6. 기본 리듬이 안정되면 trim → amplitude → phase sync → damping 순서로 하나씩 비교한다.
   `g`의 stable, excursion, cycle mean, saturation/frozen을 확인한다. 큰 변경 뒤에는 `0`으로 다시 학습한다.
7. 전후 이동과 `d`의 DCM 조건 튜닝은 기본 rocking 이후 수행한다.

**실행 중 바꾼 gait·IMU·학습값은 재부팅하면 사라진다.** `v/g` 결과와 CSV를 기록하고,
확정된 gait 기본값은 `main/TestConfig.h`, IMU 보정값은 `main/ImuMounting.h`에 반영한다.
`U`는 gait 저장 키가 아니며 서보 EEPROM의 가속도 제한만 저장한다.

## PC 검증

`lower_body` 루트에서:

```sh
cmake -S tests/host_test -B build/host_test
cmake --build build/host_test
ctest --test-dir build/host_test --output-on-failure
```

`test_reverse_rock`은 양쪽 발·두 lift mode의 상승/발바닥 평행/관절 제한, 유한 stepping 후
역방향 stand 복귀, feedback lift 방향, 음의 무릎 IK 및 양방향 stride, 타이밍 제한을 확인한다.
이는 실물 보행 안정성이나 적정 주기를 보장하는 검증은 아니다.
