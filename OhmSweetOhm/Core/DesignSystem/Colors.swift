// Colors.swift
// 여러 화면에서 쓰는 공통 색상을 정의합니다.
// 배경·텍스트·오렌지 그라데이션 색상과 투명도를 관리합니다.

import SwiftUI

enum Colors {
    /// 가이딩 백그라운드 — #FEF7EC
    static let guidingBackground = color(hex: 0xFEF7EC)

    /// #FFFFFF, opacity 75%
    static let speechBackground = color(hex: 0xFFFFFF, opacity: 0.75)
    /// #FFFFFF, opacity 100%
    static let hintBackground = color(hex: 0xFFFFFF)
    /// #FFFFFF, opacity 70%
    static let iconBackground = color(hex: 0xFFFFFF, opacity: 0.70)
    /// #FFFFFF, opacity 35%
    static let buttonBackground = color(hex: 0xFFFFFF, opacity: 0.35)

    enum Orange {
        /// Gradient start — #F9731A
        static let start = Colors.color(hex: 0xF9731A)
        /// Gradient end — #F8912B
        static let end = Colors.color(hex: 0xF8912B)
        static let main = start
    }

    enum Text {
        /// #1C1719
        static let primary = Colors.color(hex: 0x1C1719)
        /// #57504C
        static let secondary = Colors.color(hex: 0x57504C)
        /// #6B625E
        static let tertiary = Colors.color(hex: 0x6B625E)
        /// #B8AFAB
        static let disabled = Colors.color(hex: 0xB8AFAB)
        /// #A44200
        static let accent = Colors.color(hex: 0xA44200)
        /// #FFFFFF
        static let onColor = Colors.color(hex: 0xFFFFFF)
    }

    private static func color(hex: UInt32, opacity: Double = 1) -> Color {
        Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
