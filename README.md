# 양파카네 iPhone FE

`YangpacaHome.xcodeproj` → **YangpacaHome** scheme. SwiftUI iPhone prototype; bundle ID `com.yangpaca.home`.

## 실행 범위

홈, 위시리스트 팝업, 구슬 수납장 A/B, 구슬 상세, 환경설정, 스플래시와 온보딩을 구현합니다. 실제 Attach 감지·AI·미션 판정·기억 생성은 호스트 앱 담당입니다. `HomeView`의 `store`, 기기 연결·설정 콜백으로 연결합니다. 샘플 기억 6개는 예시이며, 실제 완료 상태나 기억을 만들어 내지 않습니다.

## 파일 구성

- `YangpacaHome/App`: 앱 진입, 스플래시, 온보딩, 화면 방향
- `YangpacaHome/Home`: 홈 배경/수납장, 메뉴, 말풍선, 캐릭터 행동·GIF 재생
- `YangpacaHome/Wishlist`: 위시리스트 팝업과 홈 미션 말풍선
- `YangpacaHome/Memories`: 구슬 수납장, 상세, 날짜 계산, 데이터와 사진 저장
- `YangpacaHome/Settings`: 기기 연결·알림 설정
- `YangpacaHome/Components`: 공통 버튼·오버레이·일러스트 카드·폰트/간격·구슬
- `Assets.xcassets`: 현재 사용하는 이미지 13종
- `BehaviorAnimations`: 행동 GIF 6종과 정지 PNG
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
- 상세 제목 ‘양파카의 구슬’은 수납장과 같은 실제 텍스트 폰트. 구슬/제목/노트 외곽은 고정되고 내부만 스크롤. 성공 표시는 제공 `CompletedWishlist` 이미지와 ‘성공한 위시리스트’ 문구.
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

Debug 미리보기 인자: `--skip-splash --skip-onboarding`, `--preview-wishlist`, `--preview-settings`, `--preview-collection --cabinet-grid`, `--preview-journal`, `--preview-journal-notes`, `--journal-ordinary`, `--preview-memory-bubble`, `--behavior-preview=walking`.

## 에셋·정리 기록

현재 생성 이미지의 원본 프롬프트/모드는 `AnimationSource`에 보존합니다. 사용자 제공 원본 구슬 PNG는 `SourceAssets`에 유지합니다. 삭제한 구버전 이미지·미리보기 목록은 [Cleanup.md](Cleanup.md)에 기록합니다. 다른 작업공간 프로젝트와 Xcode 개인 상태 파일은 건드리지 않습니다.

2026-11-09 검증: Debug/Release 빌드 성공, UI 검사 3개 및 기존 행동/달력/사진 검사 통과, 에셋 누락 없음. 미사용 이미지 세트 17종과 구버전 자료 총 약 116MiB를 삭제했습니다. 동일 Debug 구성의 앱 번들은 42.4MiB→27.2MiB로 줄었습니다. 이는 파일 용량 비교이며 프레임 속도 측정값은 아닙니다. 현재 홈: `Previews/home-refactored.png`, 팝업: `Previews/wishlist-fixed-rows.png`.

후속 위시리스트 변경: 제공한 574×811 PNG 원본의 파일 일치를 확인했고, 텍스트는 원본 x=110부터 각 삼각형의 중심 y=327.5+64×행 번호에 맞췄습니다. 기존 5개 위시를 유지하며 스크롤·별도 큰 헤드라인·첫 항목의 부연 문구를 제거했습니다. 최신 Debug 빌드 및 팝업 반복 열기/닫기, 스크롤 뷰 0개, 첫/마지막 항목 위치 검증 통과.
