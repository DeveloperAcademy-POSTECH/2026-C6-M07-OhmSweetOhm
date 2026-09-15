# 별자리 친밀도 기술 검증

## 기준과 변경 범위

- 기준: 로컬 `origin/feature/initial-implementation` (`934721e`). `main`에는 README만 있고 실행 프로젝트가 없어 기존 FeatureListTest 앱을 기준으로 삼았다.
- 작업 브랜치: `codex/constellation-affinity`. PR 기준 브랜치는 `feature/initial-implementation`으로 설정한다. 기준 앱이 main에 병합되었다면 최신 원격 상태를 확인한 뒤 PR base를 main으로 바꾼다.
- 기존 홈: `ContentView`의 NavigationStack → 6개 기능 화면. `RelationshipView`만 친밀도 프로토타입으로 교체한다.
- 기존 캐릭터: `Resources/Sheep.usdz`가 앱 리소스에 등록되어 있지만 렌더링 코드는 없었다. `RelationshipPetView`가 해당 모델만 SceneKit으로 표시한다. 방/목장 배경은 사용하지 않는다.
- 기존 기능 브랜치에 공용 상호작용 서비스와 persistence가 없어 앱 수명의 `AffinityStore`와 독립 JSON 파일을 추가했다. 다른 PoC 브랜치의 IntimacyManager는 별도 앱에 속하므로 가져오지 않았다.
- 외부 패키지와 프로젝트 리팩터링 없음. 앱 상태 주입, 친밀도 뷰, Xcode 소스 등록 외 기존 기능 코드는 유지한다.

## 데이터 흐름

`AffinityEvent → AffinityEngine + AffinityRules → AffinityMemory → ConstellationState → AffinityPersistence → AffinityStore → SwiftUI`

- 실제 연결: 친밀도 화면에서 양을 탭하면 `petTouched`를 기록한다.
- 대화/집중/호출/응답/특별한 경험은 아직 실제 기능 완료 훅이 없어 DEBUG 이벤트로 검증한다. 향후 완료 시 `store.record(.conversationCompleted)` 같은 API를 호출한다.
- 모든 고유 이벤트를 저장하고 UUID가 같은 중복 전달은 무시한다.
- MVP 내부 규칙: 터치·호출·응답 가중치 1, 대화·집중 3, 특별한 경험 5. 누적 5 이상에서 별을 생성하고 해당 누적 묶음을 소모한다. 이 수치는 제품 화면에 표시하지 않는다.
- 같은 유형의 이벤트가 직전 같은 유형의 이벤트로부터 20초 이내이면 기록만 하고 가중치는 더하지 않는다. 연속 터치가 계속되면 쉬었다가 다시 시도해야 한다.
- DEBUG 이벤트는 같은 엔진에 cooldown 0을 주입해 대기 없이 검증한다. 가상의 미래 날짜를 사용하지 않는다. 테스트 기록도 저장되므로 실제 상호작용 테스트 전 초기화한다.
- 기억 문구는 누적 기준을 넘긴 이벤트 유형의 고정 문구이며, 원인이 된 이벤트 ID 목록도 저장한다. 실제 AI 요약은 범위 밖이다.
- 별은 10개마다 새 하늘 영역에 배치한다. `page`와 0~1 좌표를 저장하고 320pt 폭/480pt 높이에서도 44pt 탭 영역이 겹치지 않는 슬롯을 사용한다. 상한 없이 아래로 확장하며 이전 별은 이동하지 않는다.
- 이전 별 → 새 별의 연결을 데이터에 저장한다. 페이지 경계도 같은 관계를 유지한다.
- 새 별은 밝아진 후 연결선이 나타난다. Reduce Motion에서는 지연과 애니메이션을 생략한다. 화면 재진입 시에도 가벼운 등장 애니메이션을 재생한다.
- Application Support/Constellation/affinity-v1.json에 이벤트, 부분 누적, 기억, 위치, 연결을 원자적으로 저장한다. 저장 성공 후 UI에 반영한다.
- 읽기 실패/지원하지 않는 버전이면 기존 파일을 덮어쓰지 않고 기록을 중단한다. DEBUG 초기화는 명시적 확인 후 저장 파일을 교체한다.

## 실행

1. `FeatureListTest.xcodeproj`를 연다.
2. FeatureListTest scheme, Debug, iPhone 시뮬레이터 또는 서명 가능한 실기기를 선택한다.
3. 홈의 **2. 친밀도 표현 방법**을 연다.
4. 흰 화면에서 양을 터치하거나 우측 DEBUG 메뉴를 사용한다.
5. **우리의 별자리 보기**를 연다. 별자리 화면에서도 DEBUG 메뉴를 사용할 수 있다.

## 내일 테스트 체크리스트

| 순서 | 조작 | 기대 결과 |
|---|---|---|
| 1 | 친밀도 화면 진입 | 흰 배경과 기존 양, 방/카드 UI 없음 |
| 2 | 초기화 → 양 1회 터치 | 반응 애니메이션, 별은 아직 없음 |
| 3 | 빠르게 연속 터치 | 이벤트는 기록되지만 별이 매번 생성되지 않음 |
| 4 | DEBUG 초기화 → 쓰다듬기 4회 → 별자리 보기 → 쓰다듬기 1회 | 네 번까지 빈 하늘, 다섯 번째에 별 생성 |
| 5 | 초기화 → 대화 → 불러주기 → 응답하기 | 마지막 이벤트에서 별 생성 |
| 6 | 초기화 → 1개 추가 | 별 하나, 연결선 없음, 별 탭 시 기억/날짜/유형 |
| 7 | 각각 초기화 후 5/10/30개 추가 | 정확한 개수, 이전 별과 연결, 30개는 아래로 스크롤 가능 |
| 8 | 별자리에서 특별한 경험 추가 | 새 별 밝아짐 → 선 연결, 새 영역으로 스크롤 |
| 9 | 화면 나갔다 돌아오기, 앱 강제 종료 후 재실행 | 기억과 별 위치/연결 유지 |
| 10 | 이벤트 2회만 누적 → 재실행 → 추가 3회 | 부분 누적도 유지되어 별 생성 |
| 11 | 세로/가로 회전, iPad, 큰 글자, VoiceOver, Reduce Motion | 별을 선택할 수 있고 기억 시트 확인 가능 |
| 12 | 초기화 취소 → 확인 | 취소는 유지, 확인 시 별/기억/누적 모두 제거; 재실행에도 빈 상태 |
| 13 | 다른 5개 기능 화면 이동 | 기존 화면 유지 |
| 14 | Release 실행 | 홈/별자리 어디에도 DEBUG 이벤트·초기화 메뉴 없음 |

## 자동 검증

```sh
bash Tests/run-affinity-tests.sh
xcodebuild -project FeatureListTest.xcodeproj -scheme FeatureListTest -configuration Debug -sdk iphonesimulator -derivedDataPath /tmp/oso-affinity-build CODE_SIGNING_ALLOWED=NO build
xcodebuild -project FeatureListTest.xcodeproj -scheme FeatureListTest -configuration Release -sdk iphonesimulator -derivedDataPath /tmp/oso-affinity-build CODE_SIGNING_ALLOWED=NO build
```

macOS의 SwiftUI/Combine을 사용하여 앱과 같은 모델·엔진·저장소·Store 소스를 직접 컴파일한다. 테스트는 임시 파일만 사용한다. 별 1/5/10/30/101개, 실제 누적/반복 제한, 중복 이벤트, 연결, 좌표 간격, 저장 복원, 부분 누적, 손상된 파일 보호, 초기화를 검증한다. UI 테스트를 대신하지 않으므로 위 수동 시나리오도 수행한다.

## 이번 작업에서 확인한 결과

- Xcode 26.6 Debug/Release 시뮬레이터 빌드 통과.
- 자동 테스트 통과.
- iPhone 17 Pro, iOS 26.5에서 캐릭터 표시와 터치, 빈 하늘, 30개 추가와 확장, 기억 sheet, 앱 종료 후 별 복원 확인.
- 실기기, iPad, 가로 회전, VoiceOver 사용자 조작은 체크리스트에 따라 추가 검증 필요.
- GitHub CLI 인증 복구 후 원격 브랜치를 갱신해 기준 커밋 `934721e`가 유지됨을 확인했다. PR 기준은 `feature/initial-implementation`이며 PR 본문은 `constellation-affinity-pr.md`에 정리했다.

## 한계

- 규칙은 검증용이며 기간·루틴·AI 기반 기억·서버 동기화는 구현하지 않는다.
- 별 개수 제한은 없으나 이벤트와 별은 메모리/단일 JSON에 보관한다. 장기간 대용량 운영에는 저장소 분할과 이벤트 집계가 필요하다.
- 캐릭터는 기존 정적 모델이며 움직임 에셋을 새로 추가하지 않는다.
- 기기 서명과 실제 사용자 경험 검증은 팀 실기기에서 별도로 진행한다.
