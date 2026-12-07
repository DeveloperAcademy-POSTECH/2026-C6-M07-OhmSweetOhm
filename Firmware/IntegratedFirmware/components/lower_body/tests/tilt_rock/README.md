# lower_body tilt_rock — 역방향 stand와 발끝 궤적 보행

TILT mk.2의 `firmware/tests/tilt_rock`을 이관한 독립 ESP-IDF 테스트다.
USB 단일 키, IMU/추정기, open-loop/DCM, CSV, 서보 진단을 유지하고 공용 lower_body를 사용한다.

## 이번 보행 방식

기존 `joint-delta` 방식은 lift 관절각 위에 stand 기준 IK 각도 차이를 더했다.
역방향 flash에는 lift 자체의 후방 이동이 있고, swing 시작에 수평 위치가 바뀌며,
하강 중에도 stance sweep이 시작되어 실제 착지 위치와 F/B 보정이 섞였다.

기본값을 **foot-space** 방식으로 변경했다. 발끝 목표를 정한 뒤 양쪽 다리 IK를 직접 푼다.

1. **lift**: 발이 올라가는 동안 양쪽 발의 수평 위치를 유지한다.
2. **advance**: 공중의 발을 목표 방향으로 옮기고, 지지발은 반대 방향으로 보내 몸통을 이동시킨다.
3. **lower**: 두 발의 수평 위치를 고정한 채 스윙 발을 내려놓는다.
4. **settle**: 양발을 내린 명령을 50 ms 유지한 뒤 반대발을 든다.

양의 stride는 스윙 발이 앞으로, 지지발이 뒤로 이동하는 명령이며 음수는 반대다.
수평 이동은 5차 smoothstep으로 보간한다. 한 스텝의 목표는 시작 시 고정하므로
도중 F/B를 바꿔도 현재 착지점은 갑자기 바뀌지 않고 다음 스텝부터 반영된다.

수직 높이는 기존 lift와 IMU amplitude 보정으로 계산하되, lift 자체의 앞뒤 이동을 제거한다.
따라서 stride 0이면 flash/vertical 어느 모드에서도 발끝 x는 posture 기준점에 유지된다.
몸통 trim/damping은 같은 기준 자세에 포함하며, sole pitch와 음의 무릎 IK branch를 유지한다.
`C`로 기존 joint-delta 방식과 비교할 수 있다. 다른 테스트의 API 기본값은 기존 방식 그대로다.

실제 접지는 센서로 확인하지 않는다. lower/settle은 명령 타이밍이며, 좌우 균형은 기존 rocking에
의존한다. 이 변경은 실물 전진 성공·미끄럼 방지·동적 안정성을 보장하지 않으므로 실물 검증이 필요하다.

## 기본값

| 항목 | 값 |
|---|---|
| stand (roll, hip, knee, ankle) | 양쪽 `[0,+20,-40,+20]°` |
| walk path | **foot-space** |
| lift | **vertical 8°**, 현재 모델 기준 약 7.9 mm 상승 |
| rise / advance / lower / settle | **150 / 100 / 150 / 50 ms** |
| hold / lift 시작 간격 | 250 / 450 ms (한 주기 약 900 ms) |
| 전후 stride | 0 mm, `F/B` 목표는 실행 사이에 유지, 4 mm/s로 ramp |
| trim / amplitude / damping / phase sync / start ramp | OFF |

`hold`는 rise와 advance를 합친 시간이다. `period`는 다음 발의 lift 시작까지의 간격이다.
stand와 원래 pitch fold는 `hip + knee + ankle = 0`을 유지한다. 몸통 pitch 보정을 켜면
그 보정에 해당하는 sole pitch도 유지한다. `reverse_pitch=true`는 이 테스트만 선택한다.
서보 영점·부호·관절 제한·핀·질량 모델·IMU 축은 이 보행 변경에서 수정하지 않는다.
사용자가 실측해 갱신한 JOINT_LIMIT도 그대로 사용한다.

CoM은 현재 관절각에서 계산하지만 발목 서보 질량 누락 등 기존 모델 근사는 남아 있다.
`e`의 `w=sqrt(g/h)`는 DCM 모델 계수이며 phase sync의 `2π/T`와 구분한다.

## 빌드

```sh
source ~/esp/esp-idf/export.sh
# 이 README가 있는 components/lower_body/tests/tilt_rock에서 실행
idf.py build
# 실제 보드 시험을 시작할 때:
idf.py -p /dev/cu.usbmodemXXXX flash monitor
```

`../../sdkconfig.defaults`의 ESP32-S3-N16R8 설정(16MB flash, Octal PSRAM, USB Serial/JTAG)을
사용한다. 다른 보드 프로필은 `idf.py -D SDKCONFIG_DEFAULTS=/absolute/path/to/board.defaults build`로
선택한다. 운영 앱이나 BLE를 함께 실행하지 않는다.

## 첫 시험

1. 첫 실행은 몸통을 지지하거나 매단 상태에서 `o` → `s`, `i`로 자세와 IMU를 확인한다.
   필요하면 **몸통을 실제 수평·정지로 고정한 상태에서만** `L`을 수행한다.
2. `v`에서 `path=foot-space`, vertical 8°, period 450 ms를 확인한다.
3. `r/l`로 단발 상승·하강을 확인한다. 이 두 명령은 저장된 stride와 무관하게 제자리 진단을 한다.
4. `f`로 stride 0에서 몇 스텝만 시험한다. 첫 스텝 이후 `EVT … SWING`의 간격은 약
   450 ms다. `g`로 PATH phase·foot_x·명령/엔코더 FK를 확인한다.
   비교가 필요하면 정지 후 기본값에서 `}`를 15번 눌러 hold 400 ms, period 600 ms로 되돌린다.
5. `F` 두 번으로 +4 mm를 요청하고 몇 주기 관찰한다. 이후 `B`를 네 번 누르면 −4 mm가 된다.
   숫자의 부호와 cmd/meas x 움직임이 함께 바뀌는지 확인한다. `F/B`는 실행 전에도 설정할 수 있다.
6. `x`는 stride를 0으로 줄이고 발을 가운데로 모아 내린 뒤 stand를 유지한다.
   두 번째 `x`는 즉시 stand 복귀, **Space는 즉시 torque OFF**다.
7. 동일 조건에서 비교하려면 정지 후 `C`로 legacy joint-delta를 선택한다.
   lift나 주기를 조절할 때는 한 항목씩 바꾸며 CSV로 실제 응답을 확인한다.

`g`의 `SOLE cmd/meas x/z`는 torso 기준 명령과 엔코더로 계산한 위치이며 세계 좌표 이동량은 아니다.
CSV 끝에 `walk_path,foot_stage,stride_target`이 추가된다. 기존 `foot_x_L/R`은 posture 기준 수평 목표다.
IK가 도달 불가이거나 관절 제한 밖이면 해당 다리와 원인을 출력하고 E-STOP한다.
한쪽 다리만 이전 출력으로 남기거나 F/B를 조용히 무시하지 않는다.

## 조작 키

대소문자를 구분한다. `?` 또는 `h`로 전체 도움말을 볼 수 있다.

| 키 | 기능 |
|---|---|
| `o` → `s` | 현재 위치에서 torque ON → 2초 stand 이동 |
| **Space** | 즉시 torque OFF |
| `x` | 감속·발 중심 복귀·착지 후 stand 유지, 다시 누르면 즉시 복귀 |
| `f` / `d` | open-loop / DCM 시작. DCM도 수평 이동이 끝난 뒤 착지 조건을 적용 |
| `r` / `l` | 오른발 / 왼발 단발 lift, stride 0 진단 |
| `F` / `B` | 목표 stride +/−2 mm, 실행 전·실행 중 설정 가능, 다음 실행에도 유지 |
| `C` | foot-space / legacy joint-delta 전환, 정지 후 |
| `V` | 높이 계산에 사용할 flash / vertical fold 전환, 정지 후 |
| `-` / `+` | lift −/+1°, 정지 후 |
| `,` / `.` | lift 시작 간격 −/+10 ms, 정지 후 |
| `{` / `}` | hold −/+10 ms (rise + advance), 정지 후 |
| `(` / `)` | rise −/+10 ms, 정지 후 |
| `<` / `>` | lower −/+10 ms, 정지 후 |
| `O` / `P`, `R` | phase 기준 full cycle −/+20 ms / `2 × period`로 동기화, 정지 후 |
| `1` / `5`, `u` / `j` | 공통 trim / pitch trim ON·OFF, 목표 pitch +/−0.5° |
| `2`, `t` / `y` | amplitude ON·OFF, 목표 roll 진폭 +/−0.5° |
| `3`, `Q` / `z`, `q` / `a` | damping ON·OFF, roll gain +/−0.005, pitch +/−0.01 |
| `6`, `w` | phase sync ON·OFF, 창 20/30/40/60 ms (창 변경은 정지 후) |
| `4` | 시작 lift ramp 0/3 steps |
| `[` / `]`, `;` / `'` | DCM touchdown_inside −/+1 mm / lift_past_inner −/+1 mm, 정지 후 |
| `n` / `m` | max_steps −/+2, 0은 무제한, 정지 후. 유한 보행은 마지막 스텝에 발 중심 복귀 |
| `i` / `e` / `c` | IMU / 추정기 / CSV ON·OFF |
| `v` / `g` / `p` | 설정 / PATH·피드백·발 위치 / 상태 |
| `0` | 학습 trim·lift·phase 초기화, 정지 후 |
| `L` | 수평·정지 상태에서 IMU mounting/gyro bias 보정 |
| `X/Y/Z`, `W`, `k` | IMU 축 부호 / XY 교환 / 축 검증 확인 |
| `T` | 매단 상태에서 pitch chain t50/t90 진단. foot-space 재구성 전 원래 fold를 측정 |
| `A` / `S` | **legacy I/O 전용** 가속도(0 → 254 → 150 → 100 → 50) / 속도 순환 |
| `G` | ARMED_HOLD/STANDING에서 reg85 임시 선택 50 → 254 → 0 → 50. 모든 lock=1 확인 후 실행 |
| `H` | 정지 상태에서 8개 서보 설정 덤프. 부팅 성공 시 한 번 자동 출력 |
| `J` | 정지 상태에서 modern(기본: 위치 2B + SYNC_READ) / legacy(7B 또는 6B + 순차 읽기) 전환 |
| `U` | 정지 상태에서 서보의 reg41(가속도), reg85(한도), reg86(배율) 읽기 |

기본 I/O는 **modern**입니다. arm과 제어 루프에서 reg42의 위치 2바이트만 쓰고,
위치·속도는 reg56–59의 SYNC_READ 한 번으로 읽습니다. `A/S`와 JointMotionOptions는
modern 경로에 적용되지 않습니다. `J`의 I/O 전환은 보행 `C`(foot-space/joint-delta),
`K`(standard/legacy-rocking preset)와 독립입니다.

legacy I/O는 기존 가속도·시간·속도 패킷을 유지합니다. standard preset은 선택한
가속도(초기 0)를 매 쓰기에 포함하는 7B 경로, legacy-rocking preset은 arm에서만
가속도를 쓰고 루프에서는 6B 경로를 사용합니다. legacy-rocking의 arm 전용 가속도를 비교할 때는
Space 후 J로 legacy I/O를 먼저 선택하고 다시 arm합니다. `U`는 두 I/O 경로 모두에서 실제
reg41/85/86을 확인합니다. 읽기 실패는 값 대신 `READ_ERROR`로 표시합니다.

`G`는 reg55에 쓰지 않으며, 쓰기 전 **8개 모두 lock=1인지** 확인합니다. 각 쓰기 직전에도
lock을 확인하고, reg85 읽기값이 요청값과 다르면 중단합니다. reg85 적용 후와 reg41 정책
적용 후의 lock/85/86/41을 각각 출력합니다. modern의 reg41 정책은 0, legacy는 선택한 A 값입니다.
일부 적용 후 실패하면 전체 원복을 가정하지 말고 `H`로 관절별 값을 확인합니다.
**lock=0을 쓰는 영구 설정 기능은 없습니다.** reg85 쓰기 허용과 전원 차단 후 원복은 아직
실물에서 확인하지 않았습니다. [하위 제어 검증 절차](LOWER_LEVEL_VALIDATION.md)를 따릅니다.

rise/lower는 20–400 ms, hold는 `rise + 100` 이상–500 ms,
period는 `hold + lower + 50` 이상–1200 ms다. 큰 설정을 넣으면 hold/period도 필요한 만큼 늘어난다.
타이밍 변경은 학습값을 초기화하며 period 변경은 phase 기준도 `2 × period`에 맞춘다.
phase sync는 안정된 좌우 위상을 학습해 정해진 창 안에서 lift 시점을 보정한다.
전체 주기를 자동 탐색하지 않는다. Foot-space는 순차 착지로 사용하며 crossfade는 켜지 않는다.

**런타임 gait·IMU·학습값은 재부팅하면 사라진다.** 확정값은 `main/TestConfig.h`,
IMU 보정은 `main/ImuMounting.h`에 반영한다.

## MuJoCo 재생

실물의 `c` 로그를 Yangpaca와 BAM STS3215 모델로 재생하려면 [시뮬레이션 사용법](sim/README.md)을 참고한다.

## 검증

lower_body 루트에서:

```sh
cmake -S tests/host_test -B build/host_test
cmake --build build/host_test
ctest --test-dir build/host_test --output-on-failure
```

`test_foot_space_walk`은 양방향 stride, flash/vertical, feedback 조합의 실제 FK 목표 추종,
상승·착지 중 x 고정, 수평 궤적 연속성, 실행 중 방향 전환, 착지 dwell,
유한 보행·정지 시 중심 복귀, IK 실패 시 양쪽 출력의 원자적 거부를 확인한다.
기존 기본 경로의 회귀 테스트도 유지한다. 실물 보행 안정성은 별도 검증 대상이다.

## 공용 실행 모듈

서보 시작 점검과 arm, torque 해제, stand 보간 및 IMU 처리는 lower_body의
src/runtime·include/runtime와 src/imu·include/imu에서 구현합니다.
main.cpp는 LowerBodyRuntime을 통해 이를 호출하며 UART 버스 객체를 직접 만들지 않습니다.
시작 점검에서 UART·서보 ping·torque OFF 요청이 실패하면 원인을 출력하고 테스트 시작을 중단합니다.
arm 중 hold·선택적 저P 설정·torque ON 또는 루프 쓰기가 실패하면 torque OFF를 요청하고
Fault로 남습니다. torque SYNC_WRITE가 실패하면 기존 ID별 WRITE 경로로 한 번 재시도하지만,
첫 전송 실패는 보존하여 Fault 판정을 유지합니다. 쓰기 성공은 UART 전송 완료를 뜻하며
서보 ACK나 실제 torque OFF를 보장하지 않습니다. 통신·전원을 확인한 뒤 재시작해야 합니다.

`LowerBodyRuntime::setSoftStart({true, 2})`를 disarmed 상태에서 설정하면 실측 hold 뒤 원래 P와
lock을 읽고 임시 저P → torque ON → stand 도달 시 원래 P 복원·검증을 수행합니다.
기본은 **OFF**이며 이 콘솔에서 켜는 키는 제공하지 않습니다. P 읽기·쓰기 실패는 arm 실패로,
복원 실패는 Fault로 처리합니다. stand 전에 disarm해도 원래 P 복원을 시도합니다.

## 제어주기 측정 준비

시스템 전체 스케줄러는 이 테스트에서 정의하지 않습니다. LowerBodyController는 시간과 관측값을
받아 계산하고, LowerBodyRuntime::step(dt_ms)는 하체의 한 번의 입출력·계산을 수행합니다.
통합 앱의 NFC·BLE·상체 루프는 변경하지 않습니다. 여기서 얻은 결과는 단독 하체 시험 결과이며,
통합 펌웨어의 동시 부하에 대한 주기 보장은 별도 측정해야 합니다.

TimingExperiment는 테스트 전용 ESP Timer 알림으로 10/20/5ms를 실행합니다. ESP-IDF 6.1의
esp_timer_start_periodic_at를 사용하며 FreeRTOS tick 설정은 바꾸지 않습니다. 타이머 callback은
태스크에 알림만 보냅니다. 쌓인 알림은 한 번에 합쳐 최신 release에 한 번 실행하며, 이전 목표를
연속 재전송하지 않습니다. dt는 지난 release 수 × 선택 주기입니다. 동작 중 release 간격이
50ms를 넘으면 torque 해제를 요청하고 측정 fault로 기록합니다.

| 키 | 동작 |
|---|---|
| `8` | 정지 상태에서 10 → 20 → 5 → 10ms 선택. 화면에 실제 선택값 표시 |
| `7` | STANDING + readback ON에서 다음 주기부터 약 8초 저장. 다시 누르면 저장 중단 |
| `9` | 저장 종료 후 Space로 unarmed 상태를 만든 다음 TIMING 덤프 출력 |

저장소는 PSRAM에 최대 2048행을 한 번 할당합니다. 저장 중에는 CSV·모니터·이벤트 출력을
중단하고, 설정 변경 키는 받지 않습니다. `r/l/f/d/T`, `x`, Space, 저장 종료 `7`은 사용할 수 있습니다.
새 `7` 시험은 이전 메모리 기록을 덮어쓰므로 다음 시험 전에 `9`로 덤프를 보존합니다.
버퍼가 꽉 차면 full=1로 종료하고 순환 덮어쓰기를 하지 않습니다.

### 첫 측정 순서

1. 다리를 자유롭게 움직일 수 있도록 로봇을 지지하고, 동일한 전원·lift·rise/fall·stride·서보 설정을 유지합니다.
2. IDF monitor에서 `o`, `s`로 STANDING에 도달합니다. `g`로 피드백 설정을 확인합니다.
3. `8`을 필요한 만큼 눌러 먼저 20ms를 선택합니다. 기본 가속도 0, sync speed 0을 기준으로 고정합니다.
4. monitor의 Ctrl+T, Ctrl+L로 파일 로깅을 켭니다.
5. `7`로 저장을 시작하고 `r`/`l`을 번갈아 시험합니다. 각 lift가 끝나 STANDING으로 돌아온 뒤 다음 lift를 요청합니다.
6. 약 8초 후 저장이 끝나면 Space로 torque 해제를 요청하고 `9`로 덤프합니다. `f`를 썼다면 `x`로 착지를 마친 뒤 진행합니다.
7. 같은 조건으로 10ms, 5ms를 선택해 반복합니다. 지면 부하 시험은 매달린 시험과 별도로 기록합니다.

`T`는 **10샘플마다 한 번** RKP voltage를 추가로 읽으므로 해당 행의 작업 시간에 비용이 포함됩니다.
나머지 행의 voltage는 NaN이며 최저값은 실제 성공한 읽기에서만 계산합니다.
보고서는 명령 t50/t90, 실측 t50/t90과 명령의 차이를 함께 출력합니다. 같은 행의 meas는
cmd 전송 전에 읽은 값이므로 **한 주기 차이**가 포함됩니다. 주기 비교의 첫 기준에는
`r/l`을 권장합니다. rise/fall과 보행 타이밍은 ms로 유지되며, 거친 주기의 phase 전환에는 샘플링
양자화가 생깁니다. 분석 결과의 실제 swing 시작 간격도 함께 비교합니다.

### 분석

lower_body 디렉터리에서 실행합니다. monitor 로그는 일반 출력과 TIMING 덤프가 섞여 있어도 됩니다.
하나의 파일에 여러 시험 덤프가 있어도 순서대로 분석합니다.

```sh
log="$(ls -t tests/tilt_rock/log.*.txt | head -n 1)"
python3 tools/analyze_control_timing.py "$log" --output /tmp/tilt_timing_summary.json
```

지정한 각 파일에는 완전한 TIMING 덤프가 있어야 합니다. 과거 일반 CSV 로그가 섞이지 않도록
실제 측정 로그 파일만 지정합니다. TIMING_END가 없거나 행 수가 다르면 오류로 처리합니다.

분석기는 release 지연, 전체·하체 단계별 작업 시간, 송신 호출 간격의 median/p95/p99/max,
놓친 release와 deadline 초과, 관절별 MAE·최대 오차·추종 지연 적합값을 계산합니다.
추종 오차는 새로 보낼 목표가 아니라 엔코더 읽기 당시 적용 중인 직전 hold 목표와 비교합니다.
읽기 실패는 valid mask와 NaN으로 제외합니다. pitch 세 관절 오차 합도 좌우별로 제공합니다.
추종 지연 적합값은 0~300ms를 탐색한 근사치이며, 통신 지연만을 뜻하지 않습니다.

송신 시각은 UART 파형 시각이 아닌 write 호출 시작·완료입니다. 순차 읽기의 `read_at_*`는
관절별 응답 완료 시각이며 엔코더 내부 표본 시각은 아닙니다. modern에서는 `read_at_*`가 0이고,
`sync_read_start_us/end_us`가 전체 트랜잭션을 나타냅니다. 분석기는 sync 완료 시각을 근사
측정 시각으로 사용합니다. 동시 서보 표본을 보장하지 않습니다.

`servo_status_*`는 상태 패킷의 error 바이트입니다. checksum/ID/길이가 유효하면 상태가 0이
아니어도 위치를 사용하고 read failure에 넣지 않습니다. 누락/깨진 패킷만 해당 관절을 invalid로
표시하며 기존 `read_failure_ms` 정책을 유지합니다. `velocity_raw_*`는 bit15 부호를 포함한 원본,
`velocity_rad_s_*`는 읽은 phase bit2와 JOINT_SIGN을 반영한 관절 속도입니다. phase를 정상적으로
읽지 못했거나 legacy 읽기이면 환산 속도는 NaN입니다. 단위는 제조사의
[STS 메모리 표](https://ftservo.github.io/ftservo-wiki/reference/parameter/memory-sts/)를 따릅니다.

TIMING_META는 `io_path/read_mode/write_bytes/servo_timeout_us/reg85_set`과 실제 reg41/85/86/18을
기록합니다. 레지스터 요약은 JOINT_NAME 순서로 `값/status`를 콜론으로 연결하며 통신 실패는 ERR입니다.
`reg85_set=-1`은 이번 부팅에서 G 미시도, 그 외 값은 마지막 시도값이므로 실제 읽기와 구분합니다.
이 필드·속도·status 열이 없는 과거 TIMING 로그도 분석할 수 있습니다. 응답 상한은
`BusConfig::loop_timeout_us`(기본 HardwareConfig의 3000µs)로 설정하며 SYNC_READ는 전체 거래,
legacy는 관절별 READ에 적용합니다. probe/설정 READ는 기존 30ms 상한을 유지합니다. 수집 중 출력은 없으며 기록된 task_end에는 버퍼 복사 비용도 포함됩니다.
메타데이터의 설정 차이, full, fault, write 오류, 놓친 release를 먼저 확인한 뒤 추종 성능을 비교합니다.
5ms가 실제로 안정적인지는 측정 결과로 판단하며, 이 준비 작업만으로 최적 주기를 정하지 않습니다.

TIMING은 주기 평가용 형식입니다. 기존 MuJoCo replay용 CSV가 필요하면 별도 실행에서 `c`로 기록합니다.
