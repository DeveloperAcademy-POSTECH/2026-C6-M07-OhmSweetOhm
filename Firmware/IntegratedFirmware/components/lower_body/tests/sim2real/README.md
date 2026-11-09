# sim2real — rocking gait verified in MuJoCo, on hardware

`tilt_rock`은 그대로 두고 새로 만든 독립 테스트 앱이다. 보행 알고리즘은
`tests/tilt_rock/sim/rocking_gait.py`(MuJoCo + BAM STS3215 + 40ms 지연 + 상보필터로 검증)의
`RockingGait`/`leg_ik`/`BASE`를 C++로 1:1 옮긴 `main/RockingStepper.*`이고,
하드웨어 수명주기·IMU·서보 I/O·안전은 `lower_body` 컴포넌트(`LowerBodyRuntime`)를 수정 없이 쓴다.

## 보행 알고리즘 (요약)

한 걸음(한쪽) = `PUSH → SWING → LAND → DSP`. 시간은 timeout으로만 쓰고 전환은 IMU 이벤트로 한다.

| phase | 동작 | 다음 조건 |
|---|---|---|
| SETTLE | 서기 자세 유지 500ms | 시간 |
| PUSH | 스윙 쪽 다리를 `push_now` mm 늘림(60ms) → 몸이 지지발 바깥 모서리로 기욺 | 지지발 쪽 roll > 1.0° (또는 600ms) |
| SWING | 스윙 다리 10mm 접고 +stride/2, 지지 다리 −stride/2 (80ms) | 지지발 쪽 roll rate < −15°/s (최고점 직후) |
| LAND | 스윙 다리 펴기(60ms) | 60ms |
| DSP | 지지발 교대, `push_now += 0.5×(4.5° − 직전 최고 roll)` (0–8mm) | 즉시 |

- 입력 부호는 시뮬레이션과 같다: **왼쪽이 내려가면 +**. 펌웨어 `ImuSample.roll_rad`(왼쪽이 올라가면 +)와
  `gyro_rad_s[0]`을 부호 반전해서 넣는다.
- 관절 명령은 400°/s로 속도 제한한다(시뮬레이션의 상위 limiter와 동일).
- 보행 중 10ms 주기는 시뮬레이션 `Sim.control()`과 같은 순서다:
  IMU 갱신 → 관절 읽기(로그용) → 보행 갱신 → 속도 제한 → SYNC_WRITE.
  보행이 아닐 때(arm, 서기)는 `LowerBodyRuntime::step()`을 그대로 쓴다.

## 실행

```sh
cd Firmware/IntegratedFirmware/components/lower_body/tests/sim2real
idf.py build flash monitor
```

| 키 | 동작 |
|---|---|
| `SPACE` | torque off (E-stop) |
| `o` | arm + **reg85=0, reg41=0 자동 적용**(volatile, lock=1 확인). BAM 모델 전제 조건 |
| `s` | 서기 |
| `w` | 보행 시작(첫 지지발 L) |
| `x` | 이번 걸음 뒤 보폭 0 한 걸음으로 정지 → 서기. 한 번 더 누르면 즉시 중단 후 서기로 복귀 |
| `+` / `-` | 보폭 ±5mm (0–30, 다음 스윙부터 적용) |
| `t` / `y` | roll 목표 ±0.5° |
| `[` / `]` | 착지 rate 문턱 ∓5°/s |
| `u` / `j` | 들기 ±2mm |
| `c` | CSV 로그(`S2R,...`, 10ms마다) |
| `i` | IMU 모니터(10Hz) |
| `L` | IMU 수평 보정(정지 상태) |
| `p` / `v` / `?` | 상태 / 파라미터 / 도움말 |

## 안전

- 60° 넘게 기울면 runtime과 같이 즉시 torque off.
- 보행 중 25° 넘게 기울면 보행을 중단하고 400°/s로 서기 자세로 돌아간다.
- 관절 명령은 매 주기 `pose::withinLimits`로 검사, 실패 시 torque off.
- 쓰기 실패, IMU 무효, 제어 주기 50ms 초과 시 torque off.
- CSV를 켠 채 시리얼 모니터가 읽지 않으면 출력이 막혀 주기 초과로 멈출 수 있다.

## 첫 실물 시험 순서(권장)

1. **보폭 0 제자리 rocking**(`w`, 매달 수 있으면 먼저 낮게 매단 상태에서 동작 확인) → `c`로 CSV 캡처.
   시뮬레이션 기준값: 최고 roll 약 7°, 걸음 주기 약 330ms, 발 들림 13–15mm.
2. CSV의 roll 주기·진폭을 시뮬레이션과 비교해 접촉·마찰 모델을 보정한다.
3. 보폭 15mm → 30mm 순으로 늘린다(30mm는 시뮬레이션에서 pitch ±10–15°).

## 호스트 테스트 (Python 기준과 동일성)

`host_test/golden_*.csv`는 BAM 시뮬레이션에서 Python 보행이 받은 입력(roll, rate)과 낸 출력
(목표 관절, 속도 제한 명령, phase, push)을 그대로 기록한 것이다. C++에 같은 입력을 넣어 비교한다.

```sh
cd host_test
g++ -std=c++17 -O1 -I../main -I../../../include test_rocking_stepper.cpp \
    ../main/RockingStepper.cpp ../../../src/kinematics/kinematics.cpp -o test_rocking_stepper
./test_rocking_stepper golden_stride0.csv golden_stride15.csv
```

golden 재생성: `tests/tilt_rock/sim`에서 `python make_golden_sim2real.py`.

## Python 기준과 다른 점

- 정지(`x`)와 중단(abort)은 Python에 없는 기능이다(보폭 0 마지막 걸음 → 서기 자세).
- 보행 중 서보 읽기는 로그용이며 보행 결정에 쓰지 않는다(시뮬레이션과 동일).
