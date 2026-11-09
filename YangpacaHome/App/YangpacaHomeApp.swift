import SwiftUI

@main
struct YangpacaHomeApp: App {
    @UIApplicationDelegateAdaptor(YangpacaAppDelegate.self) private var appDelegate
    var body: some Scene { WindowGroup { LaunchView().preferredColorScheme(.light).environment(\.locale, Locale(identifier: "ko_KR")) } }
}
