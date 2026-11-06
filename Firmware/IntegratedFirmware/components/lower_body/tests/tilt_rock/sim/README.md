# tilt_rock CSV replay in MuJoCo with BAM

양산 펌웨어와 별도로 Mac에서 실행한다. 기존 Yangpaca 씬을 불러와 하체의 Hip Roll,
Hip Pitch, Knee Pitch, Ankle Pitch 좌우 8개를 토크 모터로 변환한 뒤 BAM의
`feetech_sts3215_7_4V` / `m6`로 구동한다. 변환은 임시 XML에서 이뤄진다.
공용 MJCF의 상체 액추에이터와 바닥 접촉 형상을 사용한다. CAD에서 겹치는
충돌 메시가 자세를 밀어내는 것을 막기 위해, 재생용 씬은 링크 간 충돌을 제외한다.
발과 몸통의 바닥 접촉은 계산한다.
[BAM의 STS3215 MuJoCo CPU 가이드](https://bam.readthedocs.io/en/stable/usage/mujoco_cpu.html?motor=feetech_sts3215_7_4V)

## 설치와 실행

이 README가 있는 `tilt_rock/sim`에서 실행한다. `python3.12`와 PyPI 패키지를 사용한다.

```sh
python3.12 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python run.py --check-model
```

1. 실물의 ESP-IDF Monitor 출력을 파일로 저장한다. `o` → `s`로 `STANDING`에 도달한 뒤,
   `c`를 눌러 CSV 헤더와 정지 구간을 포함해 캡처한다. 엔코더 비교에는 `readback=on`이 필요하다.
2. `f`로 몇 스텝 움직이고 `x`로 정지한 뒤 `c`를 눌러 CSV 출력을 끈다.
   한 번의 연속 캡처를 입력으로 사용한다. 같은 파일에 섞인 `EVT`와 일반 출력은 건너뛴다.
3. 캡처 파일 경로를 넘겨 재생한다.

```sh
.venv/bin/python run.py --replay /path/to/monitor.log --output results/450ms_8deg.csv
.venv/bin/python .venv/bin/mjpython run.py --replay /path/to/monitor.log --viewer
```

기본 씬은 저장소의 `Firmware/Simulation/Yangpaca`다. 다른 Yangpaca 모델은
`--model-dir`로 지정할 수 있다. `--output`을 생략하면 `results/replay.csv`에 저장한다.

## 비교 기준

- 입력의 최종 목표각 `cmd_*`를 다음 CSV 시각까지 유지한다. 펌웨어는 통상 10ms마다 목표를
  보낸다. 시뮬레이터는 그 사이 2ms마다 BAM을 갱신하고 물리를 진행한다. CSV 시각이 2ms
  격자에 맞지 않으면 다음 물리 스텝에 맞춰 샘플링한다.
- 첫 샘플의 실측 관절각과 몸통 roll/pitch를 펌웨어 좌표계 기준으로 맞춰 초기화한다. 빠진 엔코더각은 같은 샘플의
  명령각을 사용한다. 최저 발 패드를 바닥에 맞추며 초기 속도는 0으로 둔다.
- 결과의 원래 `cmd_*`, `meas_*`, `roll`, `pitch` 옆에 `sim_*`를 기록한다. 관절각과
  roll/pitch는 도, `sim_normal_L_N`·`sim_normal_R_N`은 각 발 패드와 바닥 접촉의
  법선력 합이다. 터미널에는 관절별 실측 대비 평균 절대 오차와 시뮬레이션의
  20°·35° 기울기 초과 시점이 표시된다.
- 재생은 기록된 명령과 토크 해제 시점을 따른다. 시뮬레이션 기울기 초과는 비교 지표로
  기록한다. BAM의 7.4V 프리셋을 사용하며, 실물의 레지스터별 가속도 동작과 부하 응답은
  재생 결과로 대조해야 한다.

## 관절 토크 추정

`torque.py`는 원본 MJCF와 펌웨어를 변경하지 않고, 지면에서 자체 지지하는 조건을
별도로 계산한다. 기존 CSV와 측정용 `TIMING` 로그를 읽고 2ms마다 관절 토크(N·m,
kgf·cm), 각속도, 기계 출력, 목표 추종 오차, 발 접촉력을 CSV로 저장한다.
인접한 JSON에는 관절별 절댓값 peak, RMS, 정격/스톨 기준 초과 시간과 가정을 기록한다.

```sh
# 기존 CSV 캡처: BAM이 실제로 출력한 모델 토크
.venv/bin/python torque.py --replay /path/to/monitor.log --mode bam --output results/torque_bam.csv

# 같은 목표 궤적을 이상적 위치 서보로 추종할 때의 조건부 요구 토크 추정
.venv/bin/python torque.py --replay /path/to/monitor.log --mode ideal --output results/torque_ideal.csv

# 11월 5일 로그의 두 번째(10ms) TIMING 캡처, 총 3kg의 가정 시나리오
.venv/bin/python torque.py --replay ../log.lower_body_tilt_rock.20261105231807.txt \
  --capture-index 1 --initial-roll 0 --initial-pitch 0 --total-mass 3 \
  --mode ideal --output results/torque_3kg.csv

# 전체 궤적의 시간을 2배: rise/fall뿐 아니라 hold/settle/명령 간격도 함께 늘어남
.venv/bin/python torque.py --replay ../log.lower_body_tilt_rock.20261105231807.txt \
  --capture-index 1 --initial-roll 0 --initial-pitch 0 --total-mass 3 \
  --mode ideal --time-scale 2 --output results/torque_3kg_slow2.csv

# 회전관성 민감도: 기존 MJCF의 0.005kg·m²를 사용하는 비교 조건
.venv/bin/python torque.py --replay ../log.lower_body_tilt_rock.20261105231807.txt \
  --capture-index 1 --initial-roll 0 --initial-pitch 0 --total-mass 3 \
  --mode ideal --armature-kg-m2 0.005 --output results/torque_3kg_inertia005.csv

.venv/bin/python -m unittest -v test_torque
```

### 해석 조건

- **BAM 출력 토크와 필요 토크는 다르다.** `bam`은 BAM 구동 모델의 출력이다.
  `ideal`은 토크 제한 없는 위치 서보(kp=200, kv=2)를 사용한 추종 동작의 구동 토크다.
  원래 궤적을 정확히 강제한 역동역학 해나 최소 필요 토크는 아니다. `--kp`, `--kv`로
  게인 민감도를 확인하고, 추종 오차를 함께 판단한다. `ideal`은 명령을 선형 보간하고
  `bam`은 마지막 송신 목표를 유지하므로 두 모드의 피크를 직접 차감해 해석하지 않는다.
- `qfrc_actuator`의 해당 hinge 자유도를 사용하므로 액추에이터 `ctrl`과 혼동하지 않는다.
  물리 적분 전 `mj_forward` 후 위치/속도/접촉력/토크를 같은 시점에서 기록한다.
  두 모드 모두 implicitfast, 2ms, 접촉 반복 100회를 사용한다.
- 기본 회전관성은 기존 BAM 프리셋이다. 이번 환경의 `m6` 값은 약 **0.0215643kg·m²**다.
  ideal 모드는 BAM의 마찰 갱신 대신 MJCF의 고정 frictionloss를 사용한다.
  `--armature-kg-m2`는 관성 비교용이며 실측값으로 취급하지 않는다.
- 현재 모델 총질량은 약 **2.37521kg**다. `--total-mass 3`은 모든 링크의 질량과 관성을
  같은 비율로 확대한다. 상체 2kg이나 실제 누락 부품의 질량·CoM 위치를 보정한 모델은 아니다.
- TIMING에는 몸통 roll/pitch가 없어 초기 자세를 명시해야 한다. 위 예시의 0°는 **가정**이다.
  어떤 입력이든 첫 목표각, 초기 속도 0에서 시작한다. 매달거나 손으로 지지한 힘은 모델링하지 않는다.
  접지/지지 조건이 섞인 하드웨어 로그와의 일대일 검증에는 사용할 수 없다.
- 상태 4(stepping)만 요약한다. 몸통 기울기 20° 초과나 발 이외 부위의 바닥 접촉 이후는
  제외하고, 발 접촉력이 체중의 5% 이하인 샘플도 제외한다. ideal은 추가로 모든 하체 관절의
  오차가 3° 이내인 샘플만 사용한다. `--tilt-limit-deg`, `--max-error-deg`로 조절할 수 있다.
  유효 샘플 비율이 낮으면 `insufficient_valid_coverage`, 없으면 `no_valid_stepping_samples`다.
  이 검사는 보행 실현 가능성이나 올바른 접촉 시퀀스를 보증하지 않는다.
- 정격 5kgf·cm(0.4903N·m), 스톨 19.5kgf·cm(1.9123N·m)는 7.4V의 비교 기준이다.
  BAM 프리셋은 이 스톨 값을 하드 상한으로 강제하지 않는다. 정격 초과 시간이나 RMS만으로
  열적 허용 여부를 판정할 수 없고, 스톨 이하라도 고속에서 출력 가능하다는 뜻은 아니다.
- `--start-ms`, `--duration-ms`는 원본 캡처 시간 기준이다. 잘라낸 첫 상태에서 초기화하므로
  완전한 재생과 다른 시나리오다. ideal 모드는 torque-off 이전 구간까지만 입력한다.

MuJoCo의 [액추에이터 힘과 관절 힘 설명](https://mujoco.readthedocs.io/en/stable/computation/index.html#actuation-model),
[FEETECH 공식 사양서](https://www.feetech.cn/Data/feetechrc/upload/file/20200611/6372749961523760249976542.pdf)를 참고한다.
