import SwiftUI
import UIKit

struct OSOOpenSettingsButton: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        Button("설정 열기") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
        .buttonStyle(.borderedProminent)
        .tint(OSOColors.Orange.main)
    }
}
