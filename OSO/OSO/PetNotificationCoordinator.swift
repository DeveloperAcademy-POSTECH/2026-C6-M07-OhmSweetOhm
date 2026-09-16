import Combine
import Foundation
import UIKit
import UserNotifications

enum LookAtMeScenario: String, CaseIterable, Identifiable {
    case foundApricot
    case waitingByWater
    case wantsCompany

    var id: String { rawValue }

    var title: String {
        switch self {
        case .foundApricot:
            "오소가 보여줄 게 있대요"
        case .waitingByWater:
            "오소가 물가에서 기다려요"
        case .wantsCompany:
            "오소가 잠깐 보고 싶대요"
        }
    }

    var body: String {
        switch self {
        case .foundApricot:
            "바구니에서 뭔가 발견했나 봐요. 잠깐 봐줄래요?"
        case .waitingByWater:
            "혼자 물을 구경하다가 당신 생각이 났나 봐요."
        case .wantsCompany:
            "잠깐만 같이 있어 주면 좋겠대요."
        }
    }

    var sceneMessage: String {
        switch self {
        case .foundApricot:
            "바구니에서 살구를 발견하고 기다렸어요"
        case .waitingByWater:
            "물가에서 발견한 것을 보여주고 싶어 해요"
        case .wantsCompany:
            "오두막 옆에서 당신을 기다리고 있었어요"
        }
    }

    var responseMessage: String {
        switch self {
        case .foundApricot:
            "발견한 살구를 신나게 자랑하고 있어요"
        case .waitingByWater:
            "함께 물을 바라보니 마음이 편안한가 봐요"
        case .wantsCompany:
            "와줘서 기쁜 마음을 온몸으로 표현하고 있어요"
        }
    }

    var discoveryAnimationName: String {
        switch self {
        case .foundApricot:
            "Basket_Discovery"
        case .waitingByWater:
            "Waterside_Discovery"
        case .wantsCompany:
            "Cabin_Discovery"
        }
    }

    var responseAnimationName: String {
        switch self {
        case .foundApricot:
            "Basket_Response"
        case .waitingByWater:
            "Waterside_Response"
        case .wantsCompany:
            "Cabin_Response"
        }
    }

    var responseAnimationDurationMilliseconds: Int {
        switch self {
        case .foundApricot:
            4_000
        case .waitingByWater:
            6_000
        case .wantsCompany:
            4_800
        }
    }

    var symbol: String {
        switch self {
        case .foundApricot:
            "shippingbox.fill"
        case .waitingByWater:
            "drop.fill"
        case .wantsCompany:
            "heart.fill"
        }
    }

    var waypointIndex: Int {
        switch self {
        case .foundApricot:
            4
        case .waitingByWater:
            0
        case .wantsCompany:
            1
        }
    }
}

@MainActor
final class PetNotificationCoordinator: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = PetNotificationCoordinator()

    @Published private(set) var pendingScenario: LookAtMeScenario?

    private override init() {
        super.init()
    }

    func configure() {
        UNUserNotificationCenter.current().delegate = self
    }

    func scheduleTestNotification() async -> Bool {
        let center = UNUserNotificationCenter.current()

        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            guard granted else { return false }

            let scenario = LookAtMeScenario.allCases.randomElement() ?? .wantsCompany
            let content = UNMutableNotificationContent()
            content.title = scenario.title
            content.body = scenario.body
            content.sound = .default
            content.userInfo = ["scenario": scenario.rawValue]
            content.threadIdentifier = "pet-look-at-me"

            let request = UNNotificationRequest(
                identifier: "pet-look-at-me-test",
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
            )

            center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    func consumePendingScenario() {
        pendingScenario = nil
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard
            let rawValue = response.notification.request.content.userInfo["scenario"] as? String,
            let scenario = LookAtMeScenario(rawValue: rawValue)
        else { return }

        await MainActor.run {
            pendingScenario = scenario
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        PetNotificationCoordinator.shared.configure()
        return true
    }
}
