# sim2real — rocking gait verified in MuJoCo, on hardware

`tilt_rock`은 그대로 두고 새로 만든 독립 테스트 앱이다. 보행 알고리즘은
`tests/tilt_rock/sim/rocking_gait.py`(MuJoCo + BAM STS3215 + 40ms 지연 + 상보필터로 검증)의
`RockingGait`/`leg_ik`/`BASE`를 C++로 1:1 옮긴 `include/locomotion/RockingStepper.h`·`src/locomotion/RockingStepper.cpp`이고,
하드웨어 수명주기·IMU·서보 I/O·안전은 `lower_body` 컴포넌트(`LowerBodyRuntime`)를 쓴다. `WalkSupervisor`가 보행·안전 판단을, `LocomotionRuntime`이 기존 runtime과의 연결을, `LocomotionConsole`이 키·출력을 담당한다. 앱에는 USB·기동·제어/로그 태스크만 남는다(추가 I2C 읽기 없음).

## IMU 방향 확인·수평 보정

1. `SPACE`로 토크를 끄고, `i`를 눌러 실시간 값을 켠다. 다시 `i`를 누르면 출력이 멈춘다.
2. 로봇을 손으로 천천히 약 15° 기울여 아래 부호를 확인한다.
3. 방향이 다르면 대문자 `X/Y/Z`로 해당 로봇 축 부호를 반전하거나 `W`로 X/Y를 교환한 뒤 다시 확인한다.
4. 로봇을 수평으로 받쳐 움직이지 않게 두고 `L`을 누른다. 약 1초 후 `Level calibrated`가 나온다.
5. `k`로 매핑을 확인한다. `P`로 출력한 코드 블록을 `../../include/config/ImuMountingConfig.h`에 붙여 넣으면 다음 빌드에 반영된다.

| 손으로 기울이는 방향 | roll | pitch |
|---|---|---|
| 왼쪽이 내려감 | 음수 | 약 0 |
| 오른쪽이 내려감 | 양수 | 약 0 |
| 앞으로 숙임 | 약 0 | 양수 |
| 뒤로 젖힘 | 약 0 | 음수 |

좌우로 움직이는 동안 `gyro x`도 roll과 같은 부호로 변한다.
수평 보정 후 정지 상태에서 roll/pitch·gyro가 0 부근이고 `|g|`가 1 부근인지 확인한다.
`X/Y/Z/W/L/k/P`는 정지 상태에서만 허용한다. 매핑 수정·보정 후에는 `k`를 다시 누른다.

출력은 매핑·장착 보정·bias 제거 후의 로봇 좌표계 값이다.

```text
IMU roll= +0.12 pitch= -0.05 deg | gyro[dps] x=  +0.1 y=  -0.1 z=  +0.0 | acc[g] x=+0.00 y=+0.00 z=+1.00 |g|=1.000
```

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
| `w` | STANDING에서 보행 시작(첫 지지발 L). 유효 IMU·verified 매핑·이번 부팅의 `k` 확인 필수 |
| `x` | 이번 걸음 뒤 보폭 0 한 걸음으로 정지 → 서기. 한 번 더 누르면 즉시 중단 후 서기로 복귀 |
| `+` / `-` | 보폭 ±5mm (0–30, 다음 스윙부터 적용) |
| `t` / `y` | roll 목표 ±0.5° |
| `[` / `]` | 착지 rate 문턱 ∓5°/s |
| `u` / `j` | 들기 ±2mm |
| `c` | CSV 로그(`S2R,...`, 10ms마다) |
| `i` | 읽기 쉬운 IMU 실시간 값(10Hz) 켜기/끄기. 켜면 CSV 출력 끔 |
| `X` / `Y` / `Z` | 해당 로봇 축 부호 반전(`flipAxis`) |
| `W` | x↔y 교환(`swapXY`) |
| `L` | IMU 수평 보정: 100회 성공 샘플(100Hz에서 약 1초), 완료 시 장착 roll/pitch·gyro bias·\|g\| 출력 |
| `k` | 손 기울이기 부호표를 확인한 뒤 매핑 확인(`confirmMapping`) |
| `P` | 현재 `config/ImuMountingConfig.h`용 C++ 코드 출력(바로 복사 가능) |
| `p` / `v` / `?` | 상태 / 파라미터 / 도움말 |

## 안전

- 60° 넘게 기울면 runtime과 같이 즉시 torque off.
- 보행 중 25° 넘게 기울면 보행을 중단하고 400°/s로 서기 자세로 돌아간다.
- 관절 명령은 매 주기 `pose::withinLimits`로 검사, 실패 시 torque off.
- 쓰기 실패, IMU 무효, 제어 주기 50ms 초과 시 torque off.
- `X/Y/Z/W/L/k/P`는 UNARMED/ARMED_HOLD/STANDING에서만 허용한다. MOVING_TO_STAND·보행·복귀 중에는 거부한다.
- `kRequireImuCheckEachBoot = true`가 기본이다. 저장된 `kImuVerified=true`만으로는 보행할 수 없다. `X/Y/Z/W/L` 뒤에는 다시 `k`가 필요하다.
- 수평 보정 중에는 arm/서기/보행·추가 매핑 수정을 거부한다. SPACE torque off는 항상 가능하다.
- `config/ImuMountingConfig.h`의 기존 수치는 **머리 장착 설계 변경 전인 2026-10-08 측정값**이다. 이번 변경에서 실측 없이 새 값을 추정하지 않았다.

## 첫 실물 시험 순서(권장)

먼저 위의 IMU 방향 확인·수평 보정을 마치고 `k`로 확인한다.

1. **보폭 0 제자리 rocking**(`w`, 매달 수 있으면 먼저 낮게 매단 상태에서 동작 확인) → `c`로 CSV 캡처.
   시뮬레이션 기준값: 최고 roll 약 7°, 걸음 주기 약 330ms, 발 들림 13–15mm.
2. CSV의 roll 주기·진폭을 시뮬레이션과 비교해 접촉·마찰 모델을 보정한다.
3. 보폭 15mm → 30mm 순으로 늘린다(30mm는 시뮬레이션에서 pitch ±10–15°).

## 호스트 테스트 (Python 기준과 동일성)

`../host_test/data/golden_*.csv`는 BAM 시뮬레이션에서 Python 보행이 받은 입력(roll, rate)과 낸 출력
(목표 관절, 속도 제한 명령, phase, push)을 그대로 기록한 것이다. C++에 같은 입력을 넣어 비교한다.

```sh
# lower_body 컴포넌트 디렉토리에서
cmake -S tests/host_test -B /tmp/lower-body-host -DCMAKE_BUILD_TYPE=Debug
cmake --build /tmp/lower-body-host
ctest --test-dir /tmp/lower-body-host --output-on-failure
```

golden 재생성: `tests/tilt_rock/sim`에서 `python make_golden_sim2real.py`.

## Python 기준과 다른 점

- 정지(`x`)와 중단(abort)은 Python에 없는 기능이다(보폭 0 마지막 걸음 → 서기 자세).
- 보행 중 서보 읽기는 로그용이며 보행 결정에 쓰지 않는다(시뮬레이션과 동일).


## 콘솔 출력

부팅 안내 뒤에는 자동 주기 출력이 없다. HB는 제거했다.
`i`를 켜면 IMU 값만 10Hz로 표시하며, 다시 누르면 멈춘다.
켜져 있던 CSV 출력은 `i`를 켤 때 꺼진다. `c`로 CSV를 켜면 IMU 모니터가 꺼진다.
명령 응답·오류는 필요할 때 표시한다.

일반 화면에는 seq·시간 접두어·읽기 통계·칩 원시값을 출력하지 않는다.
`P`는 헤더에 바로 붙여 넣을 C++ 코드를 출력한다.
보행 기록용 CSV(`c`)만 기존 `S2R,seq,t_ms,walk_ms,...` 형식을 유지한다.

출력 지연이 제어를 막지 않도록 USB VFS 드라이버 전환(TX 4096B/RX 256B)과
로그 태스크(prio 1), 내부 DRAM의 512B × 64행 SPSC 큐는 유지한다.
제어 태스크(prio 5)는 큐에 넣기만 한다.
큐 포화·행 길이 초과 때만 `Log warning: N lines dropped`가 나온다.

## 호스트 검증

```sh
ctest --test-dir /tmp/lower-body-host -R 'diagnostic_log|tagged_log|imu_read_stats|walk_supervisor|locomotion' --output-on-failure
```

기본 텍스트·CSV 형식, 큐 포화·길이 초과·FIFO·100,000행 동시 처리를 검증한다.
로컬 SDK는 `v6.1-dev-4506-g88add2513f`(버전 매크로 6.1.0)다.
실물 확인·플래시·모터 구동은 사용자가 수행한다.

## 리팩토링 후 실물 회귀 체크리스트 (사용자가 수행)

컴파일·호스트 검증만 수행했으며 플래시·모터 구동·EEPROM 쓰기는 수행하지 않았다.
아래 순서로 리팩토링 전과 같은 동작과 출력인지 확인한다.

- [ ] 부팅 `[SERVO]` 8축·`[IMU]` 결과와 도움말
- [ ] `?`, `i` 10초: 10Hz IMU 출력, `i`로 정지 (일반 출력에는 seq 접두 없음)
- [ ] CSV의 `S2R`/`S2R_HEADER`만 태그별 seq·시각 유지; 포화가 없을 때 seq 연속
- [ ] `X` → `X`로 원복, `L` 완료, `k`, `P`로 새 헤더 형식 출력
- [ ] `o`: 관절별 `reg85/reg41=0/0 (volatile)`
- [ ] `s`: `reached STANDING (w = walk)`
- [ ] `c` → `w`: `S2R_HEADER`와 `S2R` 행, `x`: 보폭 0 마지막 걸음 뒤 `walk end (stop)`
- [ ] `w` → `x` `x`: `abort: slewing to stand` → `walk end (abort)`
- [ ] SPACE: 묶음 내 다른 키보다 먼저 처리, `STOP: operator request; torque-off ...`

IMU 장착 수치는 이전과 동일하며 실측 없이 바꾸지 않았다. 위 부호표·수평 보정은 매 부팅 확인한다.
컴포넌트 API·통합 시 자원 소유권은 [lower_body README](../../README.md#locomotion-컴포넌트)를 참고한다.
