import SwiftUI
import CoreText

enum Palette {
    static let logoIvory = Color(red: 248 / 255, green: 235 / 255, blue: 217 / 255)
    static let ink = Color(red: 0.30, green: 0.25, blue: 0.23)
    static let orange = Color(red: 249 / 255, green: 115 / 255, blue: 26 / 255)
    static let cream = Color(red: 0.98, green: 0.96, blue: 0.92)
    static let setting = Color(red: 255 / 255, green: 246 / 255, blue: 240 / 255)
    static let navigationIcon = Color(red: 230 / 255, green: 126 / 255, blue: 57 / 255) // #E67E39
    static let settingsIcon = Color(red: 251 / 255, green: 151 / 255, blue: 99 / 255)
    static let cabinetPeach = Color(red: 255 / 255, green: 183 / 255, blue: 125 / 255)
}

struct OrangeButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
            .background(Palette.orange.opacity(configuration.isPressed ? 0.75 : 1), in: Capsule())
    }
}

/// One bundled typeface for all product copy. SF Symbols keep their system font.
enum AppTypography {
    private static let registration: Void = {
        guard let url = Bundle.main.url(forResource: "BMJUA_ttf", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()
    static func register() { _ = registration }
}
extension Font {
    static func jua(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        AppTypography.register()
        return .custom("BMJUA", size: size)
    }
}
