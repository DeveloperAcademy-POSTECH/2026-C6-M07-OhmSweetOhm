> 이 문서는 제거된 세로 농장 기능의 과거 구현 기록입니다. 현재 앱 동작은 [README](../README.md)를 참고하세요.

# 농장 홈 구현

## 화면과 기존 기능

- `ContentView`: 세로는 새 홈, 가로는 기존 `EmotionControlView`. 방향 기반 진입을 유지한다.
- `Features/Detached`: 농장 홈, 밭 상태, 건초 보관함, 양파카 포만감, 설정·알림·하드웨어·앱 정보.
- `OSOSheepModelView`와 `Resources/Yangpaka.usdz`: 기존 커밋 `a7958a9`의 모델과 RealityKit 애니메이션을 복원. 이후 농장 이동·물주기 팔 동작·머리 리그의 목 늘리기를 연결했다. USDZ 원본은 변경하지 않았다.
- 주황 하늘·초록 농장 배경 위에 실제 모델, 버튼, 수량, 진행률을 각각 표시한다. 첨부 스크린샷 자체를 화면으로 띄우지 않는다.
- 밭과 보관함을 열면 해당 대상에 맞춘 장면을 표시한다. 작은 화면이나 큰 글씨에서는 패널 내부가 스크롤된다.
- 하드웨어 연결에서 기존 `ConnectionView`를 sheet로 연다. Bluetooth 전송·핸드셰이크·재연결 코드는 변경하지 않았다.
- 기존 마이크·카메라·손동작·흔들림·Gemini 로직을 유지하고, `onVoiceActivity` 콜백에 교감 측정만 연결했다.

## 적용한 규칙

최초 첨부 문서와 화면 시안의 규칙이 달라, 답변 대기 중에는 최초 문서 규칙을 적용했다. 모든 수치는 `OSOCareRules`에서 관리한다.

| 항목 | 현재 적용 |
| --- | --- |
| 교감 | 발화와 홈 쓰다듬기 각각 초 단위, 동시 구간 합산 |
| 확정 | 5초 간격 및 입력 종료·모드 전환·비활성화 시 잔여 구간 확정 |
| 파종 | 사용 가능 교감 30초마다 씨앗 1개, 씨앗당 밭 1개, 한 번에 최대 6밭, 나머지는 이월 |
| 성장·건조 | 심은 뒤 성장 6시간, 수확하면 건조 시작, 건조 1시간 |
| 보관 | 식사 공간 최대 6개, 완성 후 2시간까지 먹기 가능, 상한 건초는 수동 폐기 |
| 먹이기 | 신선한 건초 1개 차감·포만감 15% 증가, 배고프면 자동 식사 |
| 배고픔 | 0=배부름, 100=매우 배고픔, 초기 30, 10분마다 1 증가 |
| 포만감 UI | `100 - hunger.value`, 단계는 원래 배고픔 임계값에서 계산 |
| 당근 | 기쁨 반응만, 영양 변화 없음. 부착 모드에서 BLE 당근 이벤트를 받아 Store → Happy 눈/귀/팔 경로로 연결 |

시안의 자정 리셋·하루치 건초 제한·자동 급식·손목 3회 회전 건조는 적용하지 않았다. 따라서 리셋 타이머·실패 리셋 화면·회전 안내/진행 화면·리셋 알림 대신 실제 수확/건조 남은 시간을 표시한다. 변경이 확정되면 시간 규칙과 저장 모델, 센서 처리를 함께 변경해야 한다.

## 공통 상태와 저장

- App에서 `OSOAlpacaStateStore`, `OSOInteractionService`, `OSOCareNotificationService`를 한 번 생성한다.
- `OSOAlpacaState`는 생활 상태, 누적/사용 가능 교감, 처리 이벤트 ID를 가진다. 표정 enum이나 표현 상태를 중복 생성하지 않는다.
- Store는 MainActor에서 후보 상태를 검증한 뒤 SwiftData 저장 성공 시에만 화면에 발행한다. 상태와 처리 ID는 하나의 payload로 같은 트랜잭션에 저장한다.
- 실패한 요청은 재고·교감과 처리 ID에 반영되지 않는다. 교감 서비스는 저장 실패 이벤트를 같은 ID로 보관해 재시도한다.
- 초기 상태도 즉시 저장한다. 시작/활성화 시 복원하고, Root의 활성 타이머에서 갱신하므로 농장에 진입하지 않아도 생활 시간이 흐른다.
- 배고픔의 마지막 계산 시각은 10분 미만 나머지 시간을 보존한다. 백그라운드에서 녹음하거나 계속 타이머를 실행하지 않는다.
- 현재 애니메이션, 카메라 프레임, 마이크 원본은 이 저장소에 기록하지 않는다. 기존 이름·설정과 알림 선택은 UserDefaults를 사용한다.
- 저장소 열기/복원 실패 시 새 기록으로 덮어쓰지 않고 오류를 표시하고 변경을 차단한다.

## 입력과 표현 연결

- 발화는 기존 VAD 콜백을 사용한다. 시간 측정은 monotonic uptime을 사용해 벽시계 변경에 영향을 받지 않는다.
- 홈 양파카를 드래그하면 쓰다듬기 시간이 기록된다. 단순 탭은 상태 패널을 연다.
- BLE 쓰다듬기 메시지는 아직 미연결이다. NFC 당근은 이전 커밋의 `CARROT`/`01:C:XXXXXXXX` 형식을 복원해 현재 공통 GATT에 연결했다. 쓰다듬기 연결 지점은 `setPettingActive(_:)`다.
- 현재 Root는 방향 기반 전환이다. 센서 기반 Attach/Detach 완료 구현은 현재 체크아웃에서 확인되지 않아 자동 전환이 된다고 UI에 표시하지 않는다.
- 기존 표현기에 기본 생활 표정만 확장했다: full→happy, normal→idle, hungry→disappointed. 일반 반응이 끝나면 최신 기본 표정으로 복귀하며 자연스러운 blink loop를 유지한다.
- 직접 먹이기/당근 반응은 기존 표정 길이 동안 하위 입력으로 덮이지 않는다. 같은 돌봄 우선순위에서는 최신 요청을 반영한다. 기본 표정 갱신은 진행 중 반응을 중단하지 않는다.
- 홈의 먹이기는 기존 3D 모델의 즐거운 동작과 말풍선으로도 표현한다.

## 알림과 앱 정보

- 알림은 기본 꺼짐이다. 사용자가 알림 허용을 선택하면 iOS 시스템 권한을 요청한다.
- 선택에 따라 성장 완료와 배고픔 70 도달 시점에 local notification을 예약한다. 상태·설정 변경 시 예약을 갱신한다. 비동기 예약은 한 worker에서 직렬 처리한다.
- 앱 버전은 번들 값을 표시한다. 확인되지 않은 개인정보처리방침/약관 URL을 만들지 않고 현재 저장·전송 동작 안내를 제공한다. 정식 법률 문서/외부 에셋 라이선스는 배포 전 연결이 필요하다.

## 검증

Apple Silicon Mac + Xcode에서 실행:

```sh
bash Support/Tests/run_care_checks.sh
```

- 교감 동시 합산, 30초 환산/나머지, 성장·건조 경계, 수확/보관/먹이기 중복 방지, 저장 실패 후 동일 ID 재시도, SwiftData round trip을 검증한다.
- 직렬화 후 농장 미진입 상태의 수일 경과에도 수확량이 유지되는지 검증한다.
- 기본 표정 초기화/반응 후 복귀, 반응 중 배고픔 갱신, 직접 돌봄의 우선순위를 검증한다.
- 기존 `EyeTransitionChecks`를 함께 실행해 닫힌 눈 뒤의 표정 교체와 중단 처리를 회귀 검증한다.
- 시뮬레이터 Debug 빌드와 화면 캡처로 안전 영역·모델 렌더링·패널 배치를 점검한다. 실제 BLE 센서, 마이크 측정 정확도, 알림 도착과 실제 기기 회전은 실기기 검증이 필요하다. 외부 Gemini API를 호출하는 테스트는 실행하지 않았다.

Debug launch argument `-oso-care-preview <scenario>`로 별도 in-memory 상태를 열 수 있다. `home`, `growing`, `harvest`, `drying`, `ready`, `hay`, `emptyHay`, `hungry`, `full`, `settings`, `notifications`, `hardware`, `information`을 지원한다. 실사용 저장소를 seed하거나 덮어쓰지 않으며 Release에서는 무시한다.

## 배경 에셋

기본 제공 imagegen 도구로 첨부 홈의 환경을 바탕으로 배경을 제작했다. 양파카는 기존 Yangpaka 에셋을 유지하며, 건초만 별도로 Meshy에서 생성했다. 최종 이미지와 프롬프트는 `Assets.xcassets/FarmLandscape.imageset` 및 이 문서 아래 기록을 참고한다.

현재 배경 경로: `OhmSweetOhm/Assets.xcassets/FarmLandscape.imageset/farm-landscape-empty-storage.png`. 아래 최초 프롬프트로 만든 v2 배경에서 고정 건초를 제거해 교체했다. 원본 생성물은 Codex generated_images에 남겨두고 프로젝트 안으로 복사했다. 기본 제공 도구를 사용했으며 CLI/API fallback은 사용하지 않았다.

최종 프롬프트:

```text
Use case: precise-object-edit. Edit target: attached portrait farm iOS screenshot. Produce only the clean game environment background, high resolution portrait aspect 402:874. Preserve EXACT original soft rounded miniature 3D clay toy style, saturated tangerine orange sky, rounded orange clouds, lime green rolling hills, round trees, ivory little cottage with green tiled roof on left and wooden fence with golden hay bales on right. Keep the same camera and scene placement. REMOVE ALL UI and all text: status bar, title, gear, all progress controls, bottom rounded white cards and cutlery tab. REMOVE the alpaca character completely, its shadow, and its floating thought bubble. REMOVE all six garden plots and their crops in the foreground, filling naturally with smooth uninterrupted lime green ground. Preserve the house, trees, fence and hay on the edges at existing positions. Reconstruct seamlessly with no ghost text, no UI, no mascot, no garden beds, no animals. Maintain the flat simple soft clay shading and sparse grass tufts of this exact image; do not add realistic textures, cobblestones, detailed foliage, a sun or new buildings. Bottom 40% is softly shaded clear green grass for live app UI and interactive plots. Upper 30% is orange sky for live app title. This background will have a real separately rendered 3D alpaca and live SwiftUI UI overlaid.
```

풀 성장 3단계 아이콘도 기본 제공 imagegen 도구로 제작했다. 투명 sprite sheet 경로는 `OhmSweetOhm/Assets.xcassets/FarmCropStages.imageset/farm-crop-stages.png`이며, 앱에서 세 칸을 나누어 현재 성장 단계에 맞춰 표시한다.

풀 아이콘 프롬프트:

```text
Use case: precise-object-edit. Use attached screenshot as ART STYLE reference only. Create a game asset SPRITE SHEET on a genuinely transparent background, exactly three equally sized square cells in one horizontal row, canvas aspect ratio 3:1. Each cell contains ONE isolated miniature square grass garden tile, in the same soft round clay 3D style and isometric camera as the small three icons at the bottom of the reference screenshot. Cell 1: green square raised planter with brown soil and two tiny green seedling sprouts. Cell 2: identical planter with a small tuft of growing grass, medium height. Cell 3: identical planter with a full lush tuft of ripe tall grass and subtle warm golden orange edging. Warm sunlight top left, rounded tactile clay surfaces, soft ambient shadows, bright lime and rich green leaves, brown soil. The complete tile with all leaves and its subtle ground shadow must fit entirely within each equal square cell, with generous 10% empty transparent padding. Center each tile exactly in its cell. Keep the SAME camera and scale for all three planters. No text, no UI, no labels, no numbers, no alpaca, no landscape, no connecting background. No sharp polygonal paper leaves; rounded organic curved sculpted blades like the reference. Output clean transparent image only, three icons aligned horizontally.
```

## 미리보기

시뮬레이터에서 렌더링한 [홈](Previews/home.png)과 [수확 화면](Previews/harvest.png)을 첨부했다. Debug의 별도 Mock 상태로 촬영했다.

2026-10-25 검증 결과: iOS Simulator Debug 빌드와 iPhone 대상 Debug 빌드(`CODE_SIGNING_ALLOWED=NO`) 성공. `CareStateChecks`, `CareExpressionChecks`, 기존 `EyeTransitionChecks` 통과. iPhone 17 Pro / iOS 26.4의 402×874pt 화면에서 3D 에셋 표시와 홈·수확·설정 패널을 확인했다. 실제 기기에 설치·서명하거나 외부 서버에 배포하지 않았다.

## 농장 활동과 장면 상태 보정

- 여섯 밭을 고유 index로 표시한다. 성장/수확 대기 단계에서 실제 파종 수량만큼만 작물이 나타나며, 수확 직후부터 밭은 빈 흙으로 표시한다. 수확한 양은 건조 batch에 유지되므로 보관 수량이 줄어들지 않는다.
- 파종은 최대 여섯 개만 차감한다. 예를 들어 씨앗 8개를 가지고 심으면 여섯 밭에 심고 2개는 다음 재배에 남는다. 저장 모델에는 계산 속성만 추가했으며 기존 기록을 초기화하지 않는다.
- `OSOFarmLife`는 밭 간 이동(4초), 물주기/돌보기(4초), 목 늘리기(4초)를 반복한다. 실제 작물이 자라는 밭에서만 물뿌리개와 물방울을 표시한다. 성장 5분 규칙은 유지하며 화면 애니메이션을 저장하지 않는다.
- 목 늘리기는 기존 3D 모델의 head joint 위치를 움직여 표현한다. 쓰다듬는 동안은 이동을 멈추며, 비활성 상태에는 렌더링/동작 루프를 멈춘다. 동작 줄이기 설정에서는 이동과 리그 애니메이션을 제한한다.
- 양파카 말풍선은 상시 문구를 제거했다. 물주기(💧🌱), 배고픔(🍽️), 쓰다듬기(🥰), 먹이기(🥰🌾), 재배 상태 변화 등에서 1.5~2.5초간 이모지만 표시한다.
- 배경에 고정돼 있던 건초를 제거했다. 홈, 보관함 장면, 보관함 카드에서 실제 재고가 있는 만큼만 건초를 표시하고, 재고 0이면 흐린 건초 placeholder도 표시하지 않는다.
- 외부 탭/아래로 드래그 닫기와 패널 내부 clipping은 유지한다.

`CareStateChecks`에 2개 파종 시 두 밭만 점유, 여섯 밭 상한과 씨앗 이월, 수확 후 점유 0/수량 보존, 실제 작물에만 물주기, 이동과 목 늘리기 주기 검증을 추가했다. Mock 시나리오는 `growingTwo`, `watering`, `neck`, `harvested`를 추가했다.

[두 밭 성장·물주기](Previews/watering-two-plots.png), [목 늘리기](Previews/neck-stretch.png), [수확 이후 빈 밭](Previews/harvested-empty-plots.png), [빈 보관함](Previews/empty-hay.png)을 시뮬레이터에서 확인했다. iPhone/Simulator Debug 빌드와 확장한 돌봄 상태·기존 눈 전환 검사 모두 통과했다.

이번에 기본 제공 imagegen으로 만든 최종 에셋:

- `OhmSweetOhm/Assets.xcassets/FarmLandscape.imageset/farm-landscape-empty-storage.png`
- `OhmSweetOhm/Assets.xcassets/FarmEmptyPlot.imageset/farm-empty-plot-matched.png` (투명 배경, 아래 첫 빈 밭 버전을 원본 테두리에 맞춰 교체)

빈 보관 구역 배경 프롬프트:

```text
Use case: precise-object-edit. Edit target is the attached game background. Change ONLY the right-side fenced hay storage area: REMOVE ALL golden hay bales completely and leave a visibly EMPTY wooden fenced storage pen with bare green ground / small wooden platform. Reconstruct the fence behind the removed hay. Keep every other part pixel-consistent: orange sky and clouds, cottage, trees, green hills, grass tufts, camera, colors, same portrait aspect 850:1850. No text, no UI, no animals, no new objects. This is the zero-inventory background; hay will be rendered as live game objects only when inventory is nonzero.
```

빈 밭 프롬프트:

```text
Use case: stylized-concept. Production transparent game icon: ONE EMPTY miniature square raised garden plot. Bright green thick rounded clay rim, dark brown bare soil with two tiny soil pebbles. Absolutely NO sprouts, NO seeds visible, NO grass, NO leaves. Soft warm toy 3D clay rendering, isometric front/top camera showing the front and right raised edges, bright lime-green rim matching cozy farming game garden tiles. Square canvas, center tile at y=.60 with about 10% left/right padding and 25% empty transparent space above. Genuinely transparent background, gentle ambient contact shadow only. No text, no landscape, no UI.
```

## 원본 밭 유지·Meshy 건초·홈 하단 정리

- 원본 풀 3단계 sprite sheet는 수정하지 않았다. 첨부 파일과 앱의 `FarmCropStages`는 SHA-256 `7065b15a80c621bc077ce18487f4ad73d6242b510f0b765306b674491d675a98`로 동일하다. 빈 밭만 첫 번째 원본 타일의 연속된 초록 벽·갈색 흙·카메라 각도에 맞춰 새로 제작했고, 실제 표시 크기도 기존 타일에 맞췄다.
- 기본 제공 imagegen으로 건초 참고 이미지를 제작한 뒤 사용자가 승인한 `meshy-7.1`으로 3D를 생성했다. Task `01a17287-64f0-751a-ac19-c42033a711f7`, 실제 사용 30크레딧. 표준 geometry·2K PBR texture·약 2,000폴리곤 목표이며 최종 GLB에서 2,067 triangles / 4,013 vertices를 확인했다.
- 앱에는 자체 텍스처가 포함된 `OhmSweetOhm/Resources/HayBale.usdz`를 사용한다. 편집 원본 `Documentation/Assets/HayBale.glb`, 생성 참고 이미지 `Documentation/Assets/hay-bale-single-reference.png`와 텍스처 원본은 문서 폴더에 보관했다. 앱의 별도 중복 텍스처 복사본은 제거했다.
- `OSOHayStorageView`가 재고 한 개당 실제 3D Entity를 복제한다. 두 개씩 세 층을 쌓은 뒤 다음 줄을 사용한다. 새 건초는 한 개씩 내려놓고, 먹이면 해당 개체를 제거한다. 최대 여섯 개만 그리던 제한과 보관함의 2D 건초 placeholder는 제거했다. 0개면 모델을 만들지 않는다. 모델 mesh/material 리소스는 clone 사이에 공유한다.
- `OSOHayStackLayout`의 0개/1개/37개 경계, 개별 위치 중복 방지, 층·줄 간격과 전체 bounds를 검증했다. 카메라는 재고 전체가 viewport에 들어오도록 맞춘다. 나무 받침은 앱의 간단한 RealityKit geometry이며 Meshy 추가 과금은 없다.
- 홈 맨 아래 포크·나이프 탭을 제거했다. 먹이기 동작은 양파카 상태/건초 보관함에서 계속 사용할 수 있다.

최종 이미지 경로와 imagegen 프롬프트, Meshy 생성 옵션은 [HayBaleGeneration.json](Assets/HayBaleGeneration.json)에 기록했다. 이미지 생성은 기본 제공 도구를 사용했으며 CLI fallback은 사용하지 않았다. `hayOne`, `hayMany` Debug Mock으로 1개와 37개 보관 상태를 확인할 수 있다.

검증: iPhone/Simulator Debug 빌드 성공, 기존 돌봄 상태·눈 전환 검사와 37개 건초 배치 검사 통과. 시뮬레이터에서 [홈](Previews/home.png), [건초 3개](Previews/mesh-hay-three.png), [건초 37개](Previews/mesh-hay-many.png)를 확인했다.

## 집 옆 식사 공간·모달 장면 고정·감정 표현 (2026-10-25)

- 현재 브랜치: `feature/iOS`. 기존 풀 스프라이트와 Yangpaka USDZ, 눈 화면의 인식·감정 결정 로직은 유지한다.
- 배경의 좌우 나무 바리케이드를 제거한 `farm-landscape-no-fences.png`를 사용한다. 기존 배경 파일은 보존했다.
- 건초 보관함 UI를 **식사 공간**으로 바꿨다. 집 오른쪽의 낮은 빈 먹이대는 0개일 때도 남고, 건초는 수확·건조 완료 후 기존 `storeHayRequested` 트랜잭션으로 실제 수량만큼 쌓인다. 6개를 넘겨도 수량을 생략하지 않는다.
- `OSOFarmMeal`: 3초 이동 → 5초 씹기 → 기존 돌봄 명령으로 1개 차감 → 3초 복귀. 배고픔 상태에서 건초가 있으면 자동으로 시작하고, 식사 공간/상태 패널에서도 식사를 시작할 수 있다. 씹기 완료 때만 수량을 차감하며 UUID로 중복 차감을 막는다. 비활성 상태에서는 식사 시간을 진행하지 않는다. 쓰다듬기와 식사는 동시에 시작하지 않는다.
- 고개 숙이기·머리의 짧은 씹기·팔 동작과 작은 건초 조각으로 식사를 표현한다. 움직임 줄이기에서는 위치 이동·조각 효과를 제한하고 정적인 표정을 표시한다.
- 모달 여부로 밭/양파카/먹이대의 위치·크기·표시를 바꾸던 분기를 모두 제거했다. 설정을 포함한 모든 패널이 동일한 농장 장면 위에 올라온다. 밭 산책과 식사 동작은 자연스럽게 계속된다.
- 부착 화면의 `EmotionPresentationController.displayedEmotion`을 홈에서도 공유한다. 원본 Yangpaka의 Happy/Sad/Sulky/Angry/Wide/Blink morph 및 귀·팔·머리 리그를 사용한다. 기쁨·인사·기대·실망·화남·놀람·갸우뚱·어지러움·감은 눈을 홈에 맞게 연결했다. 쓰다듬기와 식사 중에는 기쁜 표정을 우선한다.
- 먹이대 Meshy용 참조 이미지는 `Documentation/Assets/feeding-trough-reference.png`. 새 유료 생성에 필요한 모델·비용 승인을 요청했으며, 아직 생성하지 않았다. USDZ 이름은 `Resources/FeedingTrough.usdz`로 연결해 두었다. 승인 전 또는 USDZ 로드 실패 시에는 RealityKit으로 만든 임시 3D 먹이대를 표시한다. 이전 건초 생성의 30크레딧 승인을 이번 생성에 재사용하지 않았다.

검증:
- 식사 이동/씹기/복귀 경계와 1개 차감·중복 차감 방지 검증을 기존 돌봄 테스트에 추가했다. 상태·저장·눈 감정 전환 테스트 통과.
- 시뮬레이터에서 자동 식사와 1개→0개 변경, 빈 먹이대가 남는 것을 확인했다. `Previews/feeding-in-progress.png`, `Previews/feeding-finished.png`는 임시 3D 먹이대 버전이다.
- 이미지 생성 방식과 정확한 프롬프트는 `Assets/FeedingSpaceGeneration.json`에 기록했다.
- 최종 iPhone/시뮬레이터 빌드 성공. `Previews/fixed-scene-field-panel.png`에서 패널이 올라와도 동일한 높이의 양파카·먹이대·밭을 확인했다. 자동 식사는 열려 있는 패널을 닫지 않는다.

## NFC 당근 수신 복원 (2026-10-25)

- 이전 `feat/NFC` 커밋 `2e1696c`에서 PN532/I²C, UID `04:DD:95:82:49:24:90`, 이벤트 형식을 확인했다. 현재 BLE GATT/PING/READY/감정 이진 명령은 유지한다. 이전 NFC 전용 별도 서비스 UUID는 이번 패키지에서 사용하지 않는다.
- `HardwareSnackEvent.swift`: 엄격한 13바이트 번호 이벤트 및 레거시 CARROT 파싱, 연결별 최근 256개 번호 중복 억제, 레거시 1초 반복 억제. `DeviceConnectionManager`가 READY 이후 Notify를 받으면 재생되지 않는 Combine 이벤트로 전달한다. 연결 초기화 때 gate를 초기화한다.
- `ContentView`에서 활성·연결됨·현재 부착(가로 눈 화면) 조건을 검사한 뒤 `OSOHardwareSnackReaction` → `store.send(.carrotProvided, id:)` → 기존 `careReactionID` → `presentCareEmotion(.happy)` 경로로 연결한다. 농장/백그라운드 이벤트는 버리고 이후 모드 전환 시 재생하지 않는다. 별도 부착 감지 패킷은 만들지 않았다.
- Happy는 기존 명령 `01 01 02`로 ESP32에도 전달된다. 당근은 농장 영양 수치/건초 재고를 바꾸지 않는다.
- `Firmware/Arduino`에 Arduino IDE 스케치, 독립적인 UID/중복/패킷 Reporter, BLE 링크, PN532 판독 태스크/큐, 기존 BLE·서보에 합치는 설명서를 추가했다. 기본 SDA/SCL 8/9는 예제이며 실제 배선 확인이 필요하다. 과거 D4/D5와 현재 서보 GPIO의 충돌 여부를 설명서에 적었다.
- 전달 파일: `Documentation/Deliverables/OSO_NFC_Carrot_Arduino.zip`. 새 ESP32-S3 스케치 컴파일, C++ Reporter 검사, iOS 파싱/상태 조건/중복 억제 및 기존 눈 표정 검사, iOS 시뮬레이터/기기 빌드 통과. 실제 리더·보드 업로드·iPhone BLE 실물 검증은 미수행.

## 사용자 제공 home.usdz·문 개폐·입출입 (2026-10-25)

- 제공 파일 `Meshy_AI_이거_뒷면이랑_바_1025110115_generate.usdz`의 원본은 `Documentation/Assets/home-source.usdz`에 보존했다. SHA-256은 `61a9a15875514783825fb7015f3bbc1aa3c030ef38bcdd50e2a4376fcbb1c86b`다.
- 앱 적용 에셋 이름은 **`OhmSweetOhm/Resources/home.usdz`**. 원본이 텍스처/문 리그 없는 단일 흰색 메쉬여서, 원래 형상을 바탕으로 문을 분리하고 왼쪽 경첩(`DoorHinge`), 문의 뒷면·두께, 어두운 내부/바닥을 추가했다. 벽은 크림색, 지붕은 녹색, 문은 목재, 손잡이는 황동색으로 기존 농장에 맞췄다.
- Blender/Usd로 약 34.5만 삼각형 원본을 약 6.7만 삼각형·1.1MB 런타임 에셋으로 준비했다. 지붕/벽의 공유 경계를 보존한다. 재현 스크립트는 `Support/Assets/prepare_home_asset.py`, 메타데이터는 `Documentation/Assets/home-preparation.json`.
- 기존 이미지에 그려진 집을 제거한 `farm-landscape-no-house.png`를 적용했다. 이전 배경은 보존했다. 기본 제공 image_gen 편집 프롬프트와 경로는 `Documentation/Assets/HomeScenePreparation.json`에 기록했다. 추가 Meshy 유료 생성은 하지 않았다.
- `OSOHomeModelView`: 집과 기존 Yangpaka를 같은 RealityKit 장면·카메라·깊이 버퍼에서 렌더링한다. 문에 들어가면 실제 앞벽/닫힌 문에 가려진다. 기존 `OSOSheepModelView.Coordinator`의 걷기·눈·귀·팔·목 늘리기·물주기·식사 리그를 재사용했다. 양파카 USDZ 원본은 그대로다.
- 집을 탭하면 접근 → 문 열기 → 몸을 낮추며 입장 → 문 닫기 → 잠깐 쉬기 → 문 열기 → 퇴장 → 문 닫기 → 밭으로 복귀한다. 20초 주기이며, 모달은 열지 않는다. 평소에는 농장 활동 시간 72초마다 자동 방문한다. 방문 중 농장 활동의 위상을 잠시 보관했다 복귀하므로, 갑자기 다른 밭으로 순간 이동하지 않는다.
- 집/양파카 모델이 모두 로드된 뒤 방문·식사를 시작한다. 방문·식사·쓰다듬기는 겹치지 않는다. 앱 비활성 중 방문 시간은 멈춘다. 동작 줄이기에서는 공간 이동을 제한한다. 밭 성장·건초·배고픔 수치에는 집 방문이 영향을 주지 않는다.
- 모달 상태가 집·양파카의 크기/좌표를 변경하지 않는다. 문 위상 검사 및 기존 돌봄·NFC·눈 표정 검사 통과. `usdchecker` 검증 성공. 시뮬레이터/기기 빌드 및 시뮬레이터의 입장·퇴장·문 뒤 가림을 확인했다.
- 미리보기: `Previews/home-house-enter.png`, `Previews/home-house-inside.png`, `Previews/home-house-exit.png`, 단계별 고정 장면으로 검증했다. 시뮬레이터 연속 캡처가 같은 프레임을 반복하여 영상은 최종 산출물에서 제외했다.

집 방문 최종 검증 보완:
- 활성 시간의 지연 구간을 임의로 2초까지만 합산하던 처리를 제거했다. 느린 프레임 뒤에도 방문 위상이 이전 단계로 돌아가지 않게 실제 활성 경과 시간을 반영한다. 비활성 전환 때는 기존 Task 취소/복귀 시각 초기화로 일시 정지한다.
- DEBUG `houseVisit` 시나리오 로그에서 openingToEnter 3.03s → entering 4.06s → closingInside 7.11s → resting 8.12s → openingToExit 12.21s → exiting 13.21s → closingOutside 16.26s → returning 17.29s → finished 20.37s를 확인했다.
- 연속 화면 캡처가 정지하는 환경 제약으로 부드러운 실시간 렌더링은 실기기에서 확인해야 한다. 고정 시점 장면과 순수 상태 검사, 시뮬레이터/기기 빌드 및 USDZ 형식 검증은 통과했다.


2026-10-25 홈 시각·동선 보완:
- 중앙 진행 표시를 단계별 문장으로 바꿨다. 성장 중에는 “풀이 자라고 있어요”, 수확 시점에는 “풀이 다 자랐어요”를 표시한다. 패널의 간단한 상태 배지는 유지한다.
- 집은 직전 크기의 0.9배로 축소했다. 식사 공간 프레임을 화면 너비 43%·높이 16%로 넓히고, 0~2개일 때 같은 카메라 범위를 사용하여 빈 식사 공간도 충분히 보이게 했다. 건초는 실제 수량만큼 유지한다.
- 문 앞 대기 거리를 집 좌표 기준 0.38에서 1.15로 늘렸다. 들어갈 때에는 문이 완전히 열린 후 이동하고, 나올 때에는 회전 범위 밖까지 나온 후 닫힌다. 집 방문 중 모델 크기를 출입구에 맞춰 높이 0.78로 조정했다.
- 원본 문 조각을 제거하고 두께가 있는 베벨 아치형 문과 손잡이를 재생성했다. 출입구는 안쪽까지 절삭해 막힌 뒷면을 제거했다. 원본 집·지붕 형상은 재사용하고 지붕과 처마는 따뜻한 테라코타색으로 바꿨다. 경량화를 먼저 수행하고 그 후 재질 경계 면을 나눠 색이 삼각형으로 번지던 문제를 제거했다.
- 과거 커밋 `2e1696c`의 `SnackCarrot` 이미지를 그대로 복원했다. 걷는 동안 실제 3D 머리 위치를 화면에 투영해 당근과 생각 방울을 표시한다. 물 주기·목 늘리기·씹기 중에는 숨기며, 식사/집으로 걸어가는 중에도 같은 규칙을 사용한다. 출입구 안쪽에서는 말풍선을 숨긴다.
- 검증: 문 회전 전체 각도에서 양파카 대기 영역과 거리 검사, 기존 농장/NFC/표정 회귀 검사, `check_home_asset.py`의 닫힌 문 메시·출입구 관통·지붕 재질 경계 검사, USDZ 형식 검사, iPhone/시뮬레이터 빌드. 실시간 애니메이션은 위에 기록한 시뮬레이터 캡처 제약으로 실기기 확인이 남아 있다.
- 최종 고정 장면: `Previews/home-updated-walking.png`(성장 문구·기존 당근 생각 말풍선·집/식사 공간 비율·지붕), `Previews/home-updated-exit.png`(수리된 문과 출입구).


2026-10-25 테스트 조작·나무문·밭 정렬:
- DEBUG 홈 상단에 버튼 두 개만 추가했다. `씨앗 +1`로 원하는 수만큼 모으고, 다른 버튼은 심기 → 성장 60% → 성장 완료 → 수확 → 건조 완료 → 건초 쌓기 순서로 역할과 이름이 바뀐다. 씨앗이 없으면 심기 버튼은 비활성화된다. Release에서는 UI와 상태 변경 API 모두 컴파일에서 제외된다.
- DEBUG 변경도 정상 명령과 동일하게 후보 상태를 저장한 뒤 게시한다. 씨앗 두 개로 시작해 밭 두 개만 심고 건초 두 개를 얻는 전체 주기, 저장 실패 시 변경이 반영되지 않는 동작을 회귀 검사에 추가했다.
- `home.usdz` 문에는 아치에 맞춘 여섯 장의 나무판, 색상 차이, 얇은 나뭇결과 Z형 보강대를 추가했다. 전부 DoorHinge 자식이므로 문과 함께 움직인다. 기존 출입구와 지붕 수리는 유지한다.
- 밭 크기가 변한 이유는 단계별 원본 PNG의 받침 크기·위치와 투명 여백 차이였다. 이미지 전체를 같은 사각형에 맞추던 처리를 받침 영역 기준으로 변경했다. 빈 밭·새싹·성장 중·수확 가능 모두 받침 폭 0.80×뷰 너비, 높이 0.41×뷰 너비, 동일 바닥선을 사용한다. 원본 PNG는 수정하지 않았다. 풀은 기존 단계별 모양을 그대로 사용한다.
- DEBUG `plotSizes` 고정 장면으로 네 종류를 한 화면에서 비교할 수 있다.
- 검증: 농장 디버그 전체 주기·저장 실패 검사와 기존 NFC/표정 검사 통과, 시뮬레이터 Debug 및 iPhone Release 빌드 통과, USDZ·출입구·지붕 검사 통과. 비교 캡처: `Previews/home-plot-size-comparison.png`.


2026-10-25 하단 밭 배치:
- 3×2 밭을 하단 상태창 바로 위로 이동했다. 상태창 실제 상단 위치를 측정해 아래 줄 받침 끝과 12pt 간격을 유지하고, 두 줄 사이 간격은 기존 0.065 화면 높이를 유지한다.
- `OSOFarmLife.plotPosition`과 `sample`이 같은 아래 줄 기준점을 사용한다. 걷기·물 주기·목 늘리기, 식사/집 방문 출발 및 복귀, 동작 줄이기 대기 위치를 모두 새 좌표에 맞췄다.
- 패널을 열 때에는 마지막 밭 좌표를 유지하여 농장 요소가 패널을 따라 이동하지 않는다.
- 서로 다른 세 가지 아래 줄 위치에서 여섯 밭 모두에 양파카가 정확히 도착하는 검사를 추가했다.
- 시뮬레이터 빌드와 기존 농장·NFC·표정 검사 통과. 화면 확인: `Previews/home-lowered-plots.png`.


2026-10-25 건초 규칙 변경(이전 수량 무제한·25%·짧은 테스트 타이머 설명을 대체):
- 풀 성장 6시간(21,600초), 수확 후 건조 1시간(3,600초). 기존 두 디버그 버튼은 시간을 기다리지 않고 각 단계를 진행할 수 있다.
- 식사 공간 최대 6개. 새 건초는 빈자리만큼만 옮기며 남은 수량은 밭의 완성된 건초 묶음에 유지한다. 상한 건초도 치우기 전까지 자리를 차지한다.
- 건초 한 개마다 완성 시각·ID를 저장한다. 만료는 건조가 끝난 시각 + 7,200초이며 식사 공간으로 옮긴 시각이나 앱 재실행 시각으로 갱신하지 않는다. 정확히 만료 시각부터 먹이기를 거절한다. 같은 규칙을 아직 옮기지 않은 완성 건초에도 적용한다.
- 식사는 가장 오래된 신선한 건초부터 한 개씩 소비한다. 포만감 +15%, 최대 100%. 식사 도중 전부 상하면 식사 연출을 끝내고 포만감과 수량을 바꾸지 않는다.
- 상한 건초는 탁한 색으로 표시하고, 식사 공간과 밭에서 버릴 수 있다. 신선한 건초가 없으면 수동·자동 먹이기를 모두 막는다. 패널에 사용 가능/상한 수량, 6개 용량, 가장 빠른 유효기간을 표시한다.
- 저장 형식 v2: 기존 v1의 진행 중 성장·건조 종료 시각은 시작 시각과 새 기간으로 이행한다. 기존 수량뿐인 건초 기록은 완성 시각을 알 수 없으므로 최대 6개를 상한 상태로 이행하여 명시적으로 버리게 한다. 새 건초는 개별 완성 시각을 JSON/SwiftData로 보존한다.
- 검증: 6시간/1시간 전후 경계, 6개 용량·일부 수령·가득 참 거절, 완성 후 정확히 2시간의 먹이기 거절, 늦은 수령·앱 종료 중 건조/부패, 혼합 재고, 포만감 상한, 폐기, 직렬화·SwiftData 이행, 기존 농장/디버그/NFC/표정 검사 통과. 시뮬레이터 Debug 및 iPhone Release 빌드 통과.


2026-10-25 농장 행동 효과음:
- 먹기: 과거 `2e1696c`의 `YampacaSnackEating.wav`를 변경 없이 복원했다. 씹는 동안 반복하고, 식사 완료·취소·건초 만료 시 즉시 중단한다.
- 기분 좋음: 기존 `YampacaPettingHappy.wav`. 쓰다듬기 시작 또는 먹이기 후 기쁜 반응에 한 번 재생한다. 기본 포만감 표정이 행복이라고 상시 울지는 않는다.
- 수면: 현재 눈 화면의 졸린 표정 음성 `YampacaVoice_closed-down-slow_1.wav`를 재사용한다. 집 방문의 resting 구간에만 2.2초 간격으로 작게 재생하고 나올 때 중단한다. 별도 수면 녹음은 새로 만들지 않았다.
- 목 늘리기: `Support/Audio/generate_neck_creak.py`로 부드러운 3.6초 두 번의 끼익 소리를 생성했다. 늘어남·복귀에 맞춰 두 구간으로 구성하고, 해당 동작에만 재생한다. 새 WAV는 44.1kHz/16bit/mono, peak 0.196이다.
- 하나의 홈 플레이어에서 행동 전환 때만 소리를 바꿔 프레임마다 재시작하거나 여러 행동음이 겹치지 않게 한다. 홈 이탈·백그라운드·오디오 인터럽트 때 중단한다. 기존 홈 효과음처럼 ambient/mixWithOthers를 사용해 무음 설정과 다른 앱 오디오를 존중한다. 부착 눈 화면의 기존 플레이어는 변경하지 않았다.
- 검증: 행동 우선순위/비활성 무음 및 리소스 존재 검사, WAV 읽기·클리핑 없음·원본 먹기 파일 일치 검사, 기존 농장/NFC/표정 회귀 검사, 시뮬레이터 Debug 및 iPhone Release 빌드 통과. 시뮬레이터에서 목 늘리기·수면·먹기·식사 후 행복 소리의 재생 성공 로그를 모두 확인했다. 확인 후 테스트 앱을 종료했다. 실제 스피커에서의 음색·체감 음량은 실기기 확인이 남아 있다.


2026-10-25 전달받은 3D 물뿌리개 적용:
- 사용자 USDZ를 `Resources/WateringCan.usdz`로 이름을 바꿔 넣었다. 원본 파일과 SHA-256이 동일하며 추가 Meshy 생성이나 에셋 재질 수정은 하지 않았다. 출처·크기·손잡이/주둥이 좌표는 `Assets/WateringCanPreparation.json`에 기록했다.
- 양파카의 `arm_R` 애니메이션 관절 체인을 누적하고 모델 축·단위 변환을 적용하여 손 위치를 얻는다. 이 위치에 손잡이를 맞추고, 물 주기 자세에서 팔을 앞으로 든다. 기존 리그 프레임 갱신 콜백을 따라 물뿌리개도 함께 이동한다.
- 물뿌리개를 앞으로 기울이고 주둥이 끝의 실제 3D 위치에서 물방울 10개를 낙하시킨다. 물방울은 양파카의 지면 높이에 도착하며 원래 2D 물뿌리개/물방울 그림은 제거했다. 다른 밭으로 이동하거나 식사·집 방문·쓰다듬기 중에는 보이지 않는다. 동작 줄이기에서는 고정된 자세/물방울을 표시한다.
- 원본 USD 검증은 통과했다(기존 재질의 occlusion 상수 경고 하나, 화면상 주황색과 텍스처 정상). 시뮬레이터 Debug/iPhone Release 빌드와 기존 돌봄/표정/NFC 회귀 검사 통과. 고정 물 주기 장면에서 손잡이/물줄기 위치를 확인했다. 실기기 연속 모션 확인은 남아 있다.
- 최종 화면: `Previews/home-3d-watering-can.png` — 손잡이를 잡은 손, 기울어진 물뿌리개, 밭으로 흐르는 물을 확인했다.


2026-10-25 물뿌리개 뚜껑·하단 아이콘:
- 물통 입구를 덮는 둥근 주황색 뚜껑과 작은 손잡이를 실제 3D geometry로 추가했다. 원본 물뿌리개의 자식으로 부착해 팔 움직임·기울임·표시 전환을 함께 따른다. 원본 USDZ 파일은 변경하지 않았다.
- 하단 식사 공간의 건초 그림/일반 트레이 심벌을 농장과 동일한 `OSOHayStorageView`로 교체했다. 빈 먹이대와 건초/상한 건초 수량을 그대로 반영한다. 작은 아이콘에서는 쌓이는 애니메이션과 터치 처리를 끄고 기존 버튼이 패널을 연다.
- 하트 심벌은 기존 `YangpacaEyesView`의 기본 눈 모양으로 교체했다. 검은 캡슐 배경 위에 눈을 표시하며 카메라/표정 감지 기능을 실행하지 않는다.
- 시뮬레이터 Debug 및 iPhone Release 빌드 통과. `Previews/home-lid-and-dock-icons.png`에서 물통 내부가 가려진 것과 식사 공간·눈 아이콘 표시를 확인했다.


농장 앞뒤 깊이와 두 이동 공간:
- 카메라 가까운 순서를 아래 3개 밭 → 두 줄 사이 이동 공간 → 위 3개 밭 → 집 앞 이동 공간 → 집으로 정리했다.
- 밭 원본 그림은 바꾸지 않고, 동일한 footprint 정렬 값을 이용한 카메라 정면의 투명 컷아웃 평면으로 옮겼다. 밭/집/양파카/물뿌리개/물방울이 같은 RealityKit 장면과 깊이 버퍼를 사용한다. 투명 픽셀은 주변을 가리지 않으며, 풀과 받침이 있는 부분만 앞뒤를 가린다. 별도 3D 밭 생성이나 재과금은 없다.
- 밭 줄별 깊이와 양파카의 두 이동 공간을 `OSOFarmLife.plotDepthY`/`walkingGroundY`에서 함께 관리한다. 원래 밭 위치·크기·성장 모양과 상태창 위 간격은 유지한다. 이동 중 두 공간을 오갈 때도 양파카 모델을 교체하지 않고 실제 위치에 따라 가림이 바뀐다.
- 밭과 양파카 버튼의 터치 우선순위도 앞뒤 순서에 맞췄다. 하단 밭이 가린 영역에서 양파카 버튼이 먼저 반응하지 않도록 했다. 모달을 열어도 장면 좌표를 올리지 않는다.
- 서로 다른 화면 배치 세 가지에서 집 → 뒤 이동 공간 → 위 밭 → 가운데 이동 공간 → 아래 밭의 깊이 순서를 검사했다. 기존 농장/건초/효과음 선택/NFC/표정 검사와 시뮬레이터 Debug/iPhone Release 빌드가 통과했다. DEBUG `depthRear`와 `depthMiddle`에서 두 이동 공간의 앞뒤 가림을 비교한다.
- 확인 화면: `Previews/home-depth-rear.png`(위 밭 뒤), `Previews/home-depth-middle.png`(두 밭 사이). 고정 장면에서 가림 순서를 확인했으며 연속 이동은 실기기 확인이 남아 있다.


두 이동 공간 사이 사잇길 경로:
- 두 줄 사이와 집 앞 이동 공간을 오갈 때 밭 사이 두 통로(x 0.335/0.645) 중 이동 거리가 짧은 통로를 선택한다. 먼저 현재 공간을 따라 통로 입구로 걸어간 뒤 위아래로 건너고, 도착한 공간을 따라 목적지로 이동한다.
- 일상 순찰뿐 아니라 식사 공간 왕복과 집 방문·복귀에도 같은 경로 계산을 사용한다. 사잇길에서는 위로 걸을 때 뒷모습, 아래로 걸을 때 앞모습이 보이도록 방향을 바꾸고 모서리에서 회전을 보간한다.
- 서로 다른 밭 배치 세 가지에서 양방향 경로, 전체 순찰 주기, 식사 왕복, 집 방문 경로를 촘촘하게 표본 검사했다. 두 이동 공간 사이에 있는 동안 항상 사잇길 좌표를 유지하며 구간 연결에서 위치가 튀지 않는지 확인했다. 기존 돌봄/NFC/표정 검사와 시뮬레이터 Debug/iPhone Release 빌드도 통과했다.
- 고정 장면 `Previews/home-aisle-up.png`와 `home-aisle-down.png`에서 통로 위치와 앞뒤 방향을 확인했다. 실기기에서 연속 이동과 회전의 체감 확인은 남아 있다.

NFC 행복 신호 방향 수정:
- UID는 과거 `2e1696c`의 `04 DD 95 82 49 24 90`을 그대로 유지한다.
- ESP32가 NFC를 인식하면 로컬 Happy(2) 귀·팔·목 콜백을 먼저 호출하고 `01:H:번호`를 아이폰에 보낸다. 연결되지 않아도 몸 동작 콜백은 실행하고 아이폰 이벤트는 보관하지 않는다.
- 아이폰은 활성 부착 모드에서 행복한 눈과 기존 `YampacaSnackEating.wav`를 재생한다. 해당 반응과 기본 표정 복귀는 ESP32로 감정을 되돌려 보내지 않는다. 일반 앱 감정 전송은 유지한다.
- 기존 `01:C:번호`/`CARROT`도 호환한다. 실제 귀·팔·목 드라이버 연결과 실물 검증은 하드웨어 통합 담당 작업이며 서보 각도를 임의로 추가하지 않았다.
- 로컬 동작 선행·오프라인 동작·태그 중복 억제, 아이폰 감정 재전송 없음·기존 먹는 소리 선택 검사와 ESP32-S3 스케치 및 iOS 시뮬레이터 빌드 통과.

ESP32 기기 선택:
- 홈의 연결 관리 및 부착 눈 화면의 연결 버튼에서 같은 기기 목록을 연다. 서비스 UUID 필터 없이 주변 BLE 기기를 모두 검색하고 이름·아이폰이 부여한 식별자·신호 세기를 표시한다. 이름 없는 기기도 목록에서 제외하지 않는다. 양파카 규격은 사용자가 기기를 선택해 연결한 후 GATT와 READY 단계에서 확인한다.
- 먼저 발견한 기기나 이전에 기억한 기기에 바로 연결하지 않는다. 사용자가 목록에서 선택하면 기존 Notify 구독·PING/READY 절차로 연결한다.
- 검색은 10초 뒤 종료하며 발견한 목록은 선택할 수 있게 남긴다. 결과가 없으면 재검색을 안내한다. 검색 중 화면을 닫으면 검색을 중단한다. 이미 선택해 연결 중인 경우에는 화면을 닫아도 연결을 이어간다.
- 예기치 않은 연결 해제 시 재연결은 선택했던 식별자에만 허용한다. 다른 기기는 연결 해제 후 다시 검색하여 선택한다.
- 시뮬레이터 빌드 통과. 실제 여러 ESP32의 검색·선택 및 끊김 후 동일 기기 재연결은 실기기 확인이 필요하다.

구형 OsO_Yangpaca 연결 호환:
- 과거 PN532SnackBLE의 서비스 `7f5a0001...`와 알림 채널 `7f5a0002...`를 지원한다. 구형 서비스는 알림 구독이 완료되면 연결되며 Command/PING/READY 응답을 요구하지 않는다. 최신 서비스가 함께 있으면 최신 통합 규격을 우선한다. 기기 이름으로 규격을 추정하지 않고 실제 서비스로 선택한다.
- 구형 연결에서는 당근 수신 → 행복한 눈·기존 먹는 소리가 동작하며 앱의 감정 명령 전송은 생략한다. 화면에 NFC 전용 연결과 통합 펌웨어 필요 안내를 표시한다. 과거 NFC 스케치에는 귀·팔·목 모션이 없으므로 앱 연결만으로 하드웨어 모션이 추가되지는 않는다.
- 서비스/채널 불일치는 재시도하지 않고 실제 실패 원인을 표시한다. 앱이 설정 실패 뒤 연결을 정리할 때 발생한 disconnect가 원래 실패 메시지를 덮어쓰지 않게 했다.
- 구형 서비스 허용·최신 서비스 우선·무관한 서비스 거절 검사를 추가했다. 실물 OsO_Yangpaca의 실제 서비스와 연속 연결 상태 확인은 남아 있다.

가로 모드 당근 디버그 알림·기본 음량:
- DEBUG 가로 눈 화면에서 정상 수신한 당근 이벤트마다 초록색 알림을 4초 표시하고 수신 횟수·마지막 수신 시각을 디버그 영역에 남긴다. 중복 제거된 BLE 이벤트를 사용하며 비활성 상태는 표시하지 않는다. Release에는 알림 UI를 포함하지 않는다.
- 가로 모드의 22개 감정 음원과 기존 먹기 음원을 확인했다. 원본이 작은 데다 플레이어에서 0.48~0.62로 낮추던 음량을 1.0으로 올리고 믹서도 1.0으로 설정했다. 원본 파일을 바꾸지 않고 PCM을 최대 2.5배 증폭하며 피크 0.90 이하로 제한해 클리핑을 피한다. 음성 인식과 공유하는 playAndRecord 세션 및 기존 스피커 설정은 유지한다.
- 감정음·먹기 음원의 증폭 및 피크 여유 검사를 통과했다. 실제 아이폰 스피커에서의 체감 음량과 NFC 알림 표시 확인은 남아 있다.

가로 모드 수화부 출력 예방:
- 음성 인식과 감정음 재생이 같은 오디오 세션 준비 코드를 사용한다. 가로 모드 진입·음성 인식 시작/재시작·소리 재생 때 playAndRecord와 defaultToSpeaker를 적용한다.
- 현재 출력이 내장 수화부인 경우 내장 스피커로 전환한다. 출력 경로 변경 알림에도 같은 보호를 적용하되 외부 이어폰·Bluetooth·AirPlay 경로는 덮어쓰지 않는다.
- 사용자 요청에 따라 이 변경의 테스트·빌드는 실행하지 않았다.
