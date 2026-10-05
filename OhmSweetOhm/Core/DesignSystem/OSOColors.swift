import SwiftUI

enum OSOColors {
    enum Orange {
        static let tint = Color(osoHex: 0xFFF6F1)
        static let light = Color(osoHex: 0xFB9763)
        static let main = Color(osoHex: 0xF9731A)
        static let deep = Color(osoHex: 0xCC590C)
        static let deeper = Color(osoHex: 0xA44200)
        static let deepest = Color(osoHex: 0x7B2D00)
    }

    enum Character {
        static let wool = Color(osoHex: 0xF5EDDF)
        static let face = Color(osoHex: 0x1C1719)
    }

    enum Gradient {
        static let start = Color(osoHex: 0xF9731A)
        static let end = Color(osoHex: 0xF8912B)
        static let listeningStart = Color(osoHex: 0xFAC491)
        static let listeningEnd = Color(osoHex: 0xEEB177)
    }

    enum Text {
        static let primary = Color(osoHex: 0x1C1719)
        static let secondary = Color(osoHex: 0x57504C)
        static let tertiary = Color(osoHex: 0x6B625E)
        static let disabled = Color(osoHex: 0xB8AFAB)
        static let accent = Color(osoHex: 0xA44200)
        static let onColor = Color(osoHex: 0xFFFFFF)
    }

    enum Icon {
        static let primary = Color(osoHex: 0x000000)
        static let secondary = Color(osoHex: 0x3C3C43).opacity(0.60)
        static let disabled = Color(osoHex: 0x3C3C43).opacity(0.30)
        static let accent = Color(osoHex: 0xA44200)
        static let onAccent = Color(osoHex: 0xFFFFFF)
    }

    enum Background {
        static let speech = Color.white.opacity(0.75)
        static let hint = Color.white
        static let icon = Color.white.opacity(0.70)
        static let button = Color.white.opacity(0.35)
    }
}

private extension Color {
    init(osoHex: UInt32) {
        self.init(
            red: Double((osoHex >> 16) & 0xFF) / 255,
            green: Double((osoHex >> 8) & 0xFF) / 255,
            blue: Double(osoHex & 0xFF) / 255
        )
    }
}
