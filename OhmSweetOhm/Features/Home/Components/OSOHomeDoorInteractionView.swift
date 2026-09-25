import SwiftUI

struct OSOHomeDoorInteractionView: View {
    let onEnterARMode: () -> Void

    var body: some View {
        Button(action: onEnterARMode) {
            Color.clear
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("AR 공간으로 이동")
        .accessibilityHint("두 번 탭하면 카메라를 이용한 AR 화면을 엽니다.")
    }
}
