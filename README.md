# 피처리스트 테스트

6개의 기능 화면으로 이동할 수 있는 간단한 SwiftUI 테스트 앱입니다.

4번 `잠깐 봐줘`에서는 ActivityKit 기반 Live Activity를 시작할 수 있습니다. Dynamic Island가 있는 iPhone에서는 펫의 얼굴과 호출 메시지가 섬에 유지되고, 탭하면 앱의 돌봄 화면으로 돌아옵니다. Dynamic Island가 없는 기기에서는 잠금 화면 Live Activity로 표시됩니다.

## 실행

1. `FeatureListTest.xcodeproj`를 Xcode로 엽니다.
2. 실행할 iPhone 시뮬레이터를 선택합니다.
3. Run 버튼을 누릅니다.

홈 화면에서 기능 그리드를 누르면 해당 번호와 기능명이 표시되는 흰색 테스트 화면으로 이동합니다.

## Dynamic Island 테스트

1. Dynamic Island를 지원하는 실제 iPhone 또는 시뮬레이터에서 앱을 실행합니다.
2. 4번 `잠깐 봐줘 (Dynamic Island)`를 엽니다.
3. iOS 26 이상에서는 `10초 뒤에 불러줘`를 누르고 홈 화면으로 이동합니다. 예약 시간이 되면 시스템이 앱의 실행 여부와 관계없이 Live Activity를 시작하고 경고를 표시합니다.
4. 즉시 확인하려면 `지금 바로 미리보기`를 누릅니다.
5. Live Activity를 탭하면 앱의 4번 화면으로 복귀합니다.

iOS 17~18에서는 Live Activity 예약 API가 없어 `지금 바로 미리보기`만 제공합니다. 이 버전에서도 서버가 앱 미실행 상태의 사용자를 먼저 호출해야 한다면 APNs의 push-to-start Live Activity가 필요합니다.
