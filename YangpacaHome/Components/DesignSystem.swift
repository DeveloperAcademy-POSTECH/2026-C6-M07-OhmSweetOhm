import SwiftUI

enum Palette {
    static let logoIvory = Color(red: 248 / 255, green: 235 / 255, blue: 217 / 255)
    static let ink = Color(red: 0.30, green: 0.25, blue: 0.23)
    static let orange = Color(red: 249 / 255, green: 115 / 255, blue: 26 / 255)
    static let cream = Color(red: 0.98, green: 0.96, blue: 0.92)
}

struct OrangeButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
            .background(Palette.orange.opacity(configuration.isPressed ? 0.75 : 1), in: Capsule())
    }
}
