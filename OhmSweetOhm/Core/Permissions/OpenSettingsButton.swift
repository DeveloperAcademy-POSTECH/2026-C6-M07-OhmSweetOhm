// OpenSettingsButton.swift
// 권한이 필요한 화면에서 iPhone의 앱 설정으로 이동하는 버튼입니다.
// 카메라·마이크 권한을 직접 바꾸는 것이 아니라 사용자가 설정할 수 있는 화면을 엽니다.

import SwiftUI
import UIKit

struct OpenSettingsButton: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        Button("설정 열기") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
        .buttonStyle(.borderedProminent)
        .tint(Colors.Orange.main)
    }
}
