import SwiftUI

struct OSOHomeDoorInteractionView: View {
    let title: String
    let accessibilityLabel: String
    let accessibilityHint: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Color.clear

                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 128, height: 45)
                    .background(
                        OSOColors.Background.button,
                        in: RoundedRectangle(
                            cornerRadius: 22.5,
                            style: .continuous
                        )
                    )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
    }
}
