# IntegratedFirmware ↔ MuJoCo SIL

실물 `IntegratedFirmware`의 main·하체·감정·폰 장착 센서 소스를 **원본 경로에서 그대로 컴파일**하는 macOS SIL이다.
Python 3.12 / MuJoCo 3.17.0 / BAM 1.0.3, 2ms 물리 루프와 실제 시간으로 실행되는 펌웨어 태스크를 연결한다.
BLE는 터미널 명령 입력만 대체하고 NFC는 실행하지 않는다.

현재 검증 기준은 `6db6aa0`이다. **부팅/감정·보행 왕복은 통과했지만, 자유 물리에서 두 재기립 시나리오는 실패한다.**
이 실패를 허용으로 바꾸거나 펌웨어를 수정하지 않았다. 결과와 제한은 [REPORT.md](REPORT.md)를 참고한다.
기본 보행 파라미터의 stride는 펌웨어 그대로 0mm다. 전진 보행 개발 때는 `+++`로 15mm를 설정한 뒤 `w`를 사용한다.

팔 PWM→MJCF 변환은 네 팔 관절 모두 `sign=-1`을 사용한다. 초기 `+1` 설정에서는 팔 들기/벌리기가
모델 관절 범위 반대쪽으로 변환되어 0°로 잘렸다. 수정 후 Happy/Surprised의 실제 관절 움직임과
Neutral 복귀를 `python3 tools/run_scenarios.py --scenario arm_emotion`으로 확인할 수 있다.
실행 중인 시뮬레이터에는 YAML이 다시 로드되지 않으므로 수정 후 재시작해야 한다.

후속 펌웨어 수정에는 보행 후 감정 다리 재동기화와 첫 구간의 안전한 시간 보정이 포함돼 있다.
실기 로그에서 확인된 UART 공유 초기화 실패도 수정했다. SIL의 중복 `uart_driver_install()`은 실제 ESP-IDF와
동일하게 `ESP_FAIL`을 반환하며, 펌웨어는 `uart_is_driver_installed()`로 기존 드라이버를 빌려 쓴다.
SIL은 수정된 현재 체크아웃 소스를 그대로 컴파일한다. 최초 `config/baseline.json`은 초기 기준 기록으로 보존한다.
정상 전환 검사는 `python3 tools/run_scenarios.py --scenario walk_then_emotion`,
부팅 엔코더 오류 후 복구 검사는 `.venv/bin/python tests/run_leg_startup_fault.py --scale .5`로 실행한다.
후자는 부팅의 5.0~5.5초에만 LKP 측정값에 +4°를 주는 명시적 SIL 테스트다. ModeConfig의 부팅 시간을 바꾸면
오류 주입 시간 창도 검토해야 한다. 결과와 실측 관절 검증은 REPORT의 후속 펌웨어 수정 항목을 참고한다.

## 바로 실행

작업 폴더의 SIL 전용 `.venv`와 `build`를 준비해 두었다. 일반 터미널에서:

```sh
python3 tools/run.py
python3 tools/run.py --headless --duration 15 --csv
python3 tools/run_scenarios.py --scenario walk_cycle
```

`tools/run.py`는 `.venv/bin/python`으로 mjpython 스크립트를 실행하므로 공백이 있는 저장소 경로에서도 동작한다.
`SIL_PYTHON=/다른/venv/bin/python`으로 실행 환경을 바꿀 수 있다.

## 설치와 빌드

현재 폴더는 `Firmware/Simulation/firmware_sil`이다. 가상환경은 **공백 없는 경로**를 권장한다.
이 저장소 경로에는 공백이 있어 Python entry-point의 shebang으로 `mjpython`을 직접 실행하면 실패할 수 있다.

```sh
python3.12 -m venv ~/.venvs/yangpaca-sil
source ~/.venvs/yangpaca-sil/bin/activate
python -m pip install -r requirements.txt
cmake -S . -B build -DCMAKE_BUILD_TYPE=Debug
cmake --build build -j 8
ctest --test-dir build --output-on-failure
python tests/test_python.py
python tools/check_sources.py
```

CMake는 Apple clang, C++17을 사용한다. 원본 폰 장착 센서의 designated initializer는 clang의 기존 확장으로 컴파일한다.
펌웨어를 복사하거나 `SIM` 분기를 추가하지 않는다. 실제 컴파일 입력은 `build/compile_commands.json`에 남는다.
추가 소스가 누락되지 않도록 `config/sources.json`과 원본 컴포넌트의 `SRCS`·실제 `src/*.cpp`를 비교한다.
새 소스가 생기면 configure를 실패시키므로 검토 후 manifest를 갱신한다.
다른 체크아웃을 검증할 때는 `-DFIRMWARE_ROOT=/절대경로/IntegratedFirmware`를 사용한다.

## 실행

```sh
mjpython python/run_sil.py
# 공백 있는 가상환경 경로의 entry-point 실행 문제가 있을 때:
python "$(command -v mjpython)" python/run_sil.py
# 뷰어 없이 실행하거나, 처음부터 서 있는 상태를 선택:
python python/run_sil.py --headless --duration 15 --csv
python python/run_sil.py --headless --initial stand --duration 15
# PC가 물리 계산을 따라가지 못하면 펌웨어와 물리를 함께 느리게:
python python/run_sil.py --headless --scale 0.5 --duration 15
```

기본 초기 자세는 힘 빠진 앉은 자세다. 모델의 pitch 체인을 `[0,40,-80,40]°`씩 접어 바닥에 정렬하고,
토크는 원본 펌웨어가 arm할 때까지 꺼 둔다. 자동 균형 보정이나 숨겨진 지지대는 없다.
기존 `Yangpaca/scene.xml`, `yangpaca.xml`, STL은 읽기만 한다. 충돌 제외·BAM motor 변환·명시적 들어 올리기용
비활성 mocap weld만 임시 XML에 적용하며 기존 파일에는 저장하지 않는다.

뷰어는 몸통을 따라가는 카메라와 시각·RTF·BUS_VIOLATION·마지막 `mode=` 로그를 표시한다.
시작과 뷰어 준비 중에는 공유 시계를 멈추고, 실행 직전에 펌웨어와 물리를 함께 시작한다.
Mac GUI 앱 실행 권한이 없는 환경은 `--headless`를 사용한다.

## 터미널

일반 키는 펌웨어 USB 콘솔로 그대로 전달한다: `w/x/r/SPACE/i/p/c/?`, 보행 파라미터 `+ - t y [ ] u j`,
IMU `X Y Z W L k P` 등이다. `:`로 시작하면 Enter까지 시뮬레이터 명령을 입력한다.
폰 장착은 원본 코드의 **GPIO3 active-low**를 그대로 따른다.

1초 주기 로그(`REALTIME ... BUS_VIOLATION=0`, `[UART] UART_WRITES`)는 터미널에 표시하지 않고 `.log` 파일에만 기록한다.
`BUS_VIOLATION`이 0이 아니거나 `RT_LAG`가 발생하면 그대로 표시된다. 전부 보려면 `--show-periodic`을 붙인다.

| 명령 | 의미 |
|---|---|
| `:emotion N` | 가짜 BLE 감정 0–6 |
| `:action N` | 행동 10 OfferHand / 11 Dizzy / 12 Nod / 14 유한 보행 / 15 팔 neutral 유한 보행 |
| `:attach 0/1` | 분리/장착. 1일 때 GPIO3=0 |
| `:lift [m] [roll pitch]` | 명시적 mocap 지지대로 들어 올림. 기본 0.35m, roll=70°, pitch=0° |
| `:shake` | 들어 올린 몸통을 움직임. 정지 해제 조건을 시험 |
| `:place [sit\|keep]` | 기본은 사용자가 수평으로 앉혀 놓는 물리 조작: 수동 다리를 접고 모든 속도를 지운 뒤 지지대를 해제. `keep`은 관절각을 유지한 채 몸통만 수평·바닥 정렬 후 해제 |
| `:push fx fy [ms]` | 세계 좌표 x/y 힘[N], 기본 200ms |
| `:reset [sit\|stand]` | 물리 상태만 초기화. 펌웨어·모드·레지스터·시계는 유지 |
| `:pause` / `:resume` | 물리와 펌웨어 시계·타이머를 함께 멈춤/재개 |
| `:scale x` | 두 시계를 함께 배율 변경. 0.01–4, 기본 1 |
| `:log csv on/off` | CSV 기록 시작/중지. 다시 켜면 기존 파일에 이어 기록 |
| `:quit` | 태스크를 종료하고 터미널 상태 복구 |

`:place`는 힘이나 센서 값을 위조하는 명령이 아니다. 사용자가 잡아서 다시 놓는 **물리 상태 변경**이며
직후부터 자유 동역학으로 돌아간다. 동작을 바꾸지 않는 순수 낙하/붕괴 시험은 이 명령을 넣지 않는다.
`:lift` 지지 중 성공은 자유 재기립 성공과 구분해야 한다.

## 상체 보정

`config/upper_body_map.yaml` 한 곳에서 GPIO·관절·펄스 범위·Neutral·부호·비율·서보 속도를 편집한다.
펄스 변환은 `pulse_us=duty/16384/frequency*1e6`, `servo_deg=(pulse_us-min_us)*180/(max_us-min_us)`이며,
`joint_rad=sign*scale*(servo_deg-neutral_servo_deg)*π/180`이다.

초기 Neutral은 원본 코드의 실제 출력으로 추적했다:
귀 58°/122°(미러 적용), 왼 어깨/팔 180°/90°, 오른 어깨/팔 0°/90°, 머리 95°.
MJCF q=0은 이 Neutral이다. 팔 네 관절의 `sign`은 −1, 귀/목은 +1이다.
**팔 들기/벌리기의 방향 충돌을 수정했다.** 귀/목 범위 초과와 PWM 양자화 경계는 `PWM_CLIPPED`로 기록될 수 있다.
범위를 넓혀 숨기지 않는다. 실물과 각 관절을 하나씩 대조하여 방향이 반대면 sign만 -1로 바꾸고,
동작 크기를 비교해 scale을 조정한다. Neutral을 바꿔 반대 방향을 보상하지 않는다.
SG90 600°/s, MG996R 350°/s를 초기 속도로 사용하며, 출력이 멈추면 해당 position actuator의 gain과 bias를 0으로 한다.
LEDC는 8채널까지 할당하고 stop/write 재개는 기존 채널을 재사용한다.

## 장치 모델

- UART1은 실제 STS3215 요청 바이트·체크섬을 처리한다. PING, READ, WRITE, SYNC_WRITE, SYNC_READ와
  상태 오류 바이트를 지원한다. 중복 드라이버 설치는 INVALID_STATE, 빌린 객체의 해제는 소유 드라이버를 보존한다.
- 1Mbps 10µs/byte 전송과 reg7×2µs 반환 지연을 예약하고, 응답을 준비 시각 이후에만 읽게 한다.
  reg7 단위는 이 에뮬레이터의 모델 가정이며 실물 통신 측정으로 보정해야 한다.
- ID 11–14/21–24와 tick 변환은 **원본 RobotConfig/tilt_config를 include**한다.
- reg85=50, reg86=1, lock=1, P=32, torque=0, reg41=0에서 시작한다.
  lock을 풀거나 EEPROM을 쓰지 않는다. goal은 기본 40ms 뒤 BAM 목표로 전달한다.
  reg85≠0이면 reg85×8.79°/s²의 목표 가속도 제한을 적용한다.
- P(21)는 BAM의 실제 `kp`에 비례 적용한다. 저P 기동의 물리 응답은 **근사**이며 실물 보정 전에는 일치한다고 주장할 수 없다.
- torque off는 BAM 출력 0. 7.4V·25°C 고정이며 load/current 피드백은 0 자리값이다.
- 다른 이름의 태스크가 아직 끝나지 않은 UART 요청/응답 중 쓰면 BUS_VIOLATION을 경고·계수한다.
  1초마다 쓰기 개수(0 포함)를 기록한다. 자체 검사는 의도적 충돌을 넣어 계수가 늘어나는지도 검증한다.
- MPU6050은 원본 장착 상수의 역변환, gyro bias, ±4g/500dps 정수 레지스터를 만들고 실제 mpu6050/ImuProcessor를 통과한다.
  site-local 센서 값을 site→model→robot으로 변환한다. 이미 회전한 IMU site에 MODEL_TO_ROBOT을 중복 적용하지 않는다.
  센서 좌표 규약은 [MuJoCo 공식 XML reference](https://mujoco.readthedocs.io/en/stable/XMLreference.html#sensor-accelerometer)를 따른다.
- 44Hz DLPF 1차 근사·노이즈·에코·지연은 `config/defaults.json`에서 바꾼다.
  `imu_invert_x/z`, `ignore_reg85_write`, `drop_servo_id`로 실패를 주입할 수 있다.
- **수평·정지만으로 X 부호 반전을 식별할 수는 없다.** Z 반전은 z-up 검사에서 막히지만 X 부호는 기울이기/회전 시험으로 검증해야 한다.

## 시나리오와 기록

```sh
python tools/run_scenarios.py
python tools/run_scenarios.py --scenario walk_cycle
python python/run_sil.py --headless --scenario scenarios/lift_recover.yaml
```

기본 실행은 4개 시나리오를 각각 새 프로세스에서 실행하며 실패가 있으면 **종료 코드 1**을 반환한다.
검증 실패를 소프트웨어 실행 오류와 구분해 보고한다. 실행 오류는 코드 2다.
`results/<Asia-Seoul 시각>-<이름>.log/.csv/.json`에 펌웨어 원문 로그·물리 표본·판정 근거를 남긴다.
CSV에는 다리/상체 목표·실측·속도·모터 상태·IMU 참값·몸통 위치/쿼터니언·발 접촉력이 들어간다.
진행이 20ms 이상 뒤처지면 RT_LAG를 표시한다. RTF는 물리 초/벽시계 초이며 scale=.5라면 약 .5가 정상이다.

YAML의 `events`는 `{at: 8, key: 'w'}` 또는 `{at: 8, command: ':emotion 5'}` 형식이다.
기본 시간은 펌웨어 가상 초다. pause 중 resume를 자동화할 때는 `{at: 12, clock: wall, command: ':resume'}`처럼 벽시계 사건을 사용한다.
`expect`에는 `log` 정규식, `between: [시작,종료]`, 부재 확인 `absent: true`를 둔다.
`metric`은 equals/at_least/at_most와 모든 표본(기본) 또는 `any: true`를 지원한다.
각 판정은 실제 로그 줄/물리 표본을 JSON에 포함한다.

추가 진단은 `fallen_rejects_recovery`, `supported_recovery`, `imu_fault`, `reg85_fault`다.
`supported_recovery`는 지지대 진단이며 자유 재기립 합격을 대신하지 않는다.
새로운 보행은 `walk_cycle`을 복제해 w 전에 `+++`를 넣고, CSV의 x/y·접촉·기울기를 함께 검사한다.

## 보행 실험 비교

콘솔에서 e/E (gyro 감쇠/Kd), f/F (각도 피드백/Kp), g/G (스윙 발 수평/게인),
m (lean), n (soft start), q (설정 확인), 0 (초기화)을 사용할 수 있다.
통합 펌웨어에서 `b`는 `:action 15`와 같은 5 mm 유한 보행이며 팔을 neutral에 둔다.

```sh
run_dir="results/walk_experiments/$(TZ=Asia/Seoul date +%Y%m%d-%H%M%S)"
python3 tools/run_scenarios.py --repeat 5 --results "$run_dir/raw" \
  --scenario exp_w0 --scenario exp_w5 --scenario exp_a14 --scenario exp_a15 \
  --scenario exp_a14_d --scenario exp_a14_dps --scenario exp_a14_soft \
  --scenario exp_a14_all --scenario exp_lean_sign
.venv/bin/python -m pip install matplotlib
.venv/bin/python tools/compare_walk_experiments.py "$run_dir/raw"
```

SIL runner는 실행마다 CSV·로그·JSON을 보존한다. RT_LAG가 반복되는 경우
`--scale 0.5`를 사용하고, 재실행 경로는 분석 스크립트의 `--retries`에 전달한다.

## 재현 한계

실물의 듀얼코어 우선순위 선점·ISR·무선/NimBLE·NFC 지연은 호스트 스레드로 재현되지 않는다.
태스크의 이름/우선순위/코어는 기록만 한다. UART timing도 OS sleep granularity 영향을 받는다.
물리는 벽시계 동기이며 lockstep이 아니다. RT_LAG 중 센서는 가장 최근 완료한 물리 표본을 재사용하므로
평상시 2ms보다 오래된 상태를 반영할 수 있다. scale을 낮추고 지연 로그를 함께 해석해야 한다.
질량·마찰·접촉·상체 영점·저P 게인은 실물과 대조되지 않았다. 시뮬레이션 합격은 실물 안전 보장이 아니다.

펌웨어에 필요한 수정이 발견돼도 이 도구 작업에서는 적용하지 않는다. Debug 빌드에서 원본 소스에
LLDB breakpoint를 걸거나 REPORT의 제안 사항을 다음 펌웨어 작업으로 넘긴다.
