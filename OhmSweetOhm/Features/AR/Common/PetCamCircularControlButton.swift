import SwiftUI

struct PetCamCircularControlButton: View {
    let systemName: String
    let accessibilityLabel: String
    var foreground = Color.secondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(foreground)
                .frame(width: 44, height: 44)
                .background(OSOColors.Background.icon, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.78), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .accessibilityLabel(accessibilityLabel)
    }
}

struct PetCamCircularTextControlButton: View {
    let title: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Color.secondary)
                .frame(width: 44, height: 44)
                .background(OSOColors.Background.icon, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.78), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .accessibilityLabel(accessibilityLabel)
    }
}
