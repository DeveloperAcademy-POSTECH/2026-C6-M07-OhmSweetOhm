# feat: 별자리로 경험을 쌓는 AI Pet 친밀도 프로토타입

Base: `feature/initial-implementation`
Head: `codex/constellation-affinity`

## What

친밀도 테스트 화면에서 양을 쓰다듬으면 경험을 로컬에 누적하고, 일정 조건에서 기억을 담은 별을 만든다. 별자리 화면에서 별과 연결을 확인하고 별을 탭해 기억/날짜/상호작용 유형을 볼 수 있다. 별은 10개마다 새 하늘 영역으로 확장되며 재실행해도 위치가 유지된다.

## Why

친밀도를 숫자나 레벨로 표시하지 않고 사용자와 Pet 사이에 쌓이는 경험으로 표현하는 흐름을 실제 iOS 앱에서 기술 검증하기 위함이다.

## Implemented

- Affinity event / memory / constellation 모델, 교체 가능한 생성 규칙
- 실제 캐릭터 터치 연결, 반복 이벤트 제한과 중복 전달 방지
- 기존 Sheep.usdz 재사용, 흰 배경 테스트 화면
- 고정 normalized 좌표와 확장 가능한 하늘, 데이터 계층의 별 연결
- 기억 선택 sheet, 별 등장과 연결 애니메이션, Reduce Motion
- 이벤트·부분 누적·별·연결의 원자적 로컬 저장 및 실패 처리
- DEBUG 전용 6종 이벤트, 1/5/10/30개 추가, 확인 후 초기화
- 엔진/저장소/Store 자동 테스트 및 수동 테스트 가이드

## Validation

- Xcode 26.6: iOS Simulator Debug / Release 빌드 통과
- `bash Tests/run-affinity-tests.sh` 통과: 누적, 반복 제한, 중복 방지, 혼합/특별 이벤트, 1/5/10/30/101개, 좌표/연결, 재실행 복원, 손상 파일 보존, 초기화
- iPhone 17 Pro / iOS 26.5 시뮬레이터: 기존 양 렌더링, 터치 후 빈 하늘, DEBUG 별 30개 생성·스크롤 확장, 별 선택 sheet 및 종료 후 별 복원 확인
- 구체적인 실행 순서와 수동 체크리스트: `Docs/constellation-affinity.md`

## Not included

최종 UI 디자인, 아이소메트릭 환경, 친밀도 알고리즘 고도화, 서버 동기화, AI 기반 memory generation. 실제 대화/집중 완료 기능 연결은 해당 기능이 구현되면 공용 Store API로 추가한다.
