# 양파카네 iPhone FE

`YangpacaHome.xcodeproj` → **YangpacaHome** scheme. SwiftUI iPhone prototype; bundle ID `com.yangpaca.home`.

## 실행 범위

홈, 위시리스트 팝업, 구슬 수납장 A/B, 구슬 상세 팝업, 환경설정과 온보딩을 구현합니다. 스플래시는 제거했습니다. 실제 Attach 감지·AI·미션 판정·기억 생성은 호스트 앱 담당입니다. `HomeView`의 `store`, 기기 연결·설정 콜백으로 연결합니다. 샘플 기억 6개는 예시이며, 실제 완료 상태나 기억을 만들어 내지 않습니다.

## 파일 구성

- `YangpacaHome/App`: 앱 진입, 스플래시, 온보딩, 화면 방향
- `YangpacaHome/Home`: 홈 배경/수납장, 메뉴, 말풍선, 캐릭터 행동·GIF 재생
- `YangpacaHome/Wishlist`: 위시리스트 팝업과 홈 미션 말풍선
- `YangpacaHome/Memories`: 구슬 수납장, 상세, 날짜 계산, 데이터와 사진 저장
- `YangpacaHome/Settings`: 기기 연결·알림 설정
- `YangpacaHome/Components`: 공통 버튼·오버레이·일러스트 카드·폰트/간격·구슬
- `Assets.xcassets`: 현재 사용하는 이미지 13종
- `BehaviorAnimations`: 행동 GIF 6종과 정지 PNG
- 보관함 상단 제목은 번들 BM JUA 서체의 25pt 텍스트입니다. 최신 낮 배경은 평평한 연두색 언덕과 낮은 벽을 사용하며, 구슬 받침대는 장식 없는 아이보리 형태로 바꿨습니다. 최신 전달된 부착 가이드 GIF를 원본 그대로 교체했습니다.
- 구슬보관함은 단색 살구색 헤더와 흰색 콘텐츠 영역, 경계에 걸친 `CabinetBadge`를 사용합니다. 기본은 4열 그리드이며 Debug 전환으로 최근 기록·달력도 볼 수 있습니다. 우상단 도움말은 보관함 이용 방법을 표시합니다. 이전 일러스트 배경은 `SourceAssets/CabinetBackdrop-previous.png`에 보관합니다.
- 홈 말풍선은 `WishlistGuideView` 부착 안내 팝업을 엽니다. 전달된 배경 PNG와 `GuideAnimations/AttachGuide.gif`를 사용하며, 현재 미션을 표시합니다. `위시리스트 도우러가기`는 기존 위시리스트를 엽니다. 실제 기기 부착/미션 판정 알고리즘은 구현하지 않습니다. `--preview-wishlist-guide`로 확인할 수 있습니다.
- 기본 홈 배경은 하늘·낮은 벽입니다. Debug 좌하단 `배경 비교`로 주황 / 밝은 낮 두 가지를 전환합니다. 선택은 재실행 후에도 유지됩니다. 전달된 말풍선과 위시리스트·구슬 보관함 아이콘을 사용합니다. 승인된 주황 / 밝은 낮 두 배경만 앱에 포함합니다.
- `OrbAnimations`: 별·빛줄기를 줄인 빈 구슬 GIF와 정지 PNG. 기억 완성 말풍선에서는 최근 사진을 유리 뒤에 원형으로 합성하고, 미션 말풍선에서는 빈 구슬을 표시합니다.
- `Checks`: 데이터/행동/달력 및 에셋 검사
- `YangpacaHomeUITests`: 팝업 반복 열기·닫기, 화면 이동, 상세 내부 스크롤 검증

## 공통 레이아웃·팝업

`AppLayout`에서 페이지 여백·콘텐츠 여백·기본 간격·버튼 크기·제목 폰트를 정의합니다. `PageIconButton`은 뒤로가기와 닫기, `HomeMenuView`는 위시리스트·구슬 수납장·환경설정의 공통 여백을 담당합니다. 환경설정은 공통 `PageIconButton`의 SF Symbol `gearshape`를 사용합니다.

`appOverlay`는 고정된 어두운 배경과 카드의 짧은 opacity/offset 전환을 분리합니다. 화면 전체를 확대하지 않습니다. 팝업을 열면 홈의 접근성 항목은 가리고, 닫기 및 바깥 배경 탭으로 복귀합니다. 동작 줄이기 설정을 따릅니다. `WishlistCardLayout`에는 제공 PNG의 원본 좌표(574×811)를 기준으로 텍스트/닫기 위치를 모았습니다. 이미지 제목·설명·구분선·삼각형은 PNG에 포함되고, 위시 5개는 각 삼각형과 같은 높이에 별도 텍스트로 표시합니다. 위시리스트에는 스크롤 뷰가 없습니다.

`ArtworkCache`는 위시리스트 PNG를 홈 진입 시 미리 디코딩합니다. 캐릭터의 상태/타이머는 `CharacterStageView`만 관찰하므로 움직이는 동안 홈 전체를 갱신하지 않습니다. 홈이 가려지면 타이머와 재생을 중단하고 현재 GIF 프레임을 유지합니다. GIF는 백그라운드에서 640px로 디코딩하고, UIKit에서 원본 프레임 간격대로 재생합니다. 모든 동작은 기존 공통 크기·발 기준을 유지합니다.

## 현재 디자인

- 주황색 실험실 홈, 양파카 옆 고정 구슬, 수납장 사진 구슬 6개. 바닥 구슬 없음.
- 좌상단 위시리스트, 우상단 SF Symbol 환경설정, 좌하단 구슬 수납장. 스토리 버튼과 관련 콜백/이미지는 제거했습니다.
- 기본 미션 말풍선 및 Debug ‘기억 완성 말풍선 보기’ 전환. 기억 말풍선은 외계어 포함 최대 3줄.
- 위시리스트는 사용자가 제공한 `양파카 위시리스트.png` 원본을 `WishlistPopupFrame`에 적용하고, 5개 항목을 구분선 위 고정 위치에 표시합니다. 제목과 안내 문구는 중복 출력하지 않습니다.
- 수납장은 Debug A 최근+달력 / B 그리드 비교 유지. 구슬 영역은 흰색.
- 구슬 상세는 홈과 보관함이 공유하는 `memoryDetailPopup`입니다. 전달된 `MemoryDetailFrame` PNG 위에 제목·날짜·정사각형 구슬·기록·관련 위시리스트를 표시합니다. 좌우로 기억을 전환하고, 긴 기록만 내부에서 스크롤합니다. X나 바깥 영역을 누르면 이전 화면으로 돌아옵니다. 이전 상세 코드·이미지는 `SourceAssets/PreviousDetail`에 보존합니다.
- 환경설정은 일반 페이지, 기기 연결 및 알림만 제공. 연결은 콜백, 알림은 실제 OS 권한과 로컬 수신 선호도를 사용합니다.

## 데이터·사진

기억은 `MemoryStore(records:detachedAt:)`로 주입할 수 있습니다. `Memory`의 `completedWishTitle`, `missionPhotoFilename`, `heardPhrases`, `keywords`는 선택적 표시 데이터입니다. 사진은 Application Support/MemoryPhotos에 저장하며, 실제 사진을 원형으로 자른 뒤 `MemoryOrbGlass` PNG를 위에 표시합니다. 사용자 저장 데이터는 리팩토링에서 삭제하지 않았습니다.

## 검증

```sh
zsh Checks/run.sh
xcodebuild -project YangpacaHome.xcodeproj -scheme YangpacaHome \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -parallel-testing-enabled NO test
```

스플래시 없이 홈으로 바로 진입합니다. Debug 미리보기 인자: `--skip-onboarding`, `--preview-wishlist`, `--preview-settings`, `--preview-collection --cabinet-grid`, `--preview-journal`, `--preview-journal-notes`, `--journal-ordinary`, `--preview-memory-bubble`, `--behavior-preview=walking`.

## 에셋·정리 기록

현재 생성 이미지의 원본 프롬프트/모드는 `AnimationSource`에 보존합니다. 사용자 제공 원본 구슬 PNG는 `SourceAssets`에 유지합니다. 삭제한 구버전 이미지·미리보기 목록은 [Cleanup.md](Cleanup.md)에 기록합니다. 다른 작업공간 프로젝트와 Xcode 개인 상태 파일은 건드리지 않습니다.

2026-11-09 검증: Debug/Release 빌드 성공, UI 검사 3개 및 기존 행동/달력/사진 검사 통과, 에셋 누락 없음. 미사용 이미지 세트 17종과 구버전 자료 총 약 116MiB를 삭제했습니다. 동일 Debug 구성의 앱 번들은 42.4MiB→27.2MiB로 줄었습니다. 이는 파일 용량 비교이며 프레임 속도 측정값은 아닙니다. 현재 홈: `Previews/home-refactored.png`, 팝업: `Previews/wishlist-fixed-rows.png`.

후속 위시리스트 변경: 제공한 574×811 PNG 원본의 파일 일치를 확인했고, 텍스트는 원본 x=110부터 각 삼각형의 중심 y=327.5+64×행 번호에 맞췄습니다. 기존 5개 위시를 유지하며 스크롤·별도 큰 헤드라인·첫 항목의 부연 문구를 제거했습니다. 최신 Debug 빌드 및 팝업 반복 열기/닫기, 스크롤 뷰 0개, 첫/마지막 항목 위치 검증 통과.


## 확정 화면 반영 (2026-11-10)
- BMJUA_ttf.ttf를 번들에 포함하고 앱 시작 시 등록합니다. 제품 텍스트는 Font.jua, SF Symbol은 시스템 폰트를 사용합니다.
- 홈은 주황/밝은 낮 비교 버튼을 유지합니다. 구슬 상세는 홈과 보관함에서 같은 팝업을 사용하며 화살표로 이전·다음 기억을 전환합니다.
- 위시리스트 5개는 고정 배치이며 스크롤하지 않습니다. 오늘의 위시리스트는 비율을 보존한 부착 GIF를 사용합니다.
- 도우러가기 버튼은 팝업을 닫고 부착 안내를 표시합니다. 기기 연결 및 AI 처리 알고리즘은 구현하지 않습니다.
- 사용하지 않는 과거 에셋 6개를 제거했습니다. SourceAssets/AnimationSource는 제작 원본과 이력으로 앱 번들에 포함되지 않습니다.
