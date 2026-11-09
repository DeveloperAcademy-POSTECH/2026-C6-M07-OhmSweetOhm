import SwiftUI

@main
struct YangpacaHomeApp: App {
    @UIApplicationDelegateAdaptor(YangpacaAppDelegate.self) private var appDelegate
    init() { AppTypography.register() }
    var body: some Scene { WindowGroup { HomeView().preferredColorScheme(.light).environment(\.locale, Locale(identifier: "ko_KR")) } }
}
