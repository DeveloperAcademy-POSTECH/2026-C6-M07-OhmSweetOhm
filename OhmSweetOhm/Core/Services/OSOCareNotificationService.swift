import Combine
import Foundation
import UserNotifications

@MainActor
final class OSOCareNotificationService: ObservableObject {
    @Published var harvestEnabled: Bool {
        didSet {
            defaults.set(harvestEnabled, forKey: "care.notifications.harvest")
            reschedule()
        }
    }
    @Published var hungerEnabled: Bool {
        didSet {
            defaults.set(hungerEnabled, forKey: "care.notifications.hunger")
            reschedule()
        }
    }
    @Published private(set) var isAuthorized = false
    @Published private(set) var errorMessage: String?
    private let defaults: UserDefaults
    private let center = UNUserNotificationCenter.current()
    private var latestState: OSOAlpacaState?
    private var scheduledSignature: String?
    private var isScheduling = false
    private var needsScheduling = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        harvestEnabled = defaults.bool(forKey: "care.notifications.harvest")
        hungerEnabled = defaults.bool(forKey: "care.notifications.hunger")
    }

    func refreshAuthorization() async {
        let settings = await center.notificationSettings()
        let authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        if isAuthorized != authorized {
            isAuthorized = authorized
            scheduledSignature = nil
            if let latestState { await synchronize(state: latestState) }
        }
    }

    func requestAuthorization() async {
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorization()
            scheduledSignature = nil
            if let latestState { await synchronize(state: latestState) }
        } catch { errorMessage = "알림 권한을 요청하지 못했어요. iPhone 설정을 확인해 주세요." }
    }

    private func reschedule() {
        scheduledSignature = nil
        Task { if let latestState { await synchronize(state: latestState) } }
    }

    func synchronize(state: OSOAlpacaState) async {
        latestState = state
        needsScheduling = true
        guard !isScheduling else { return }
        isScheduling = true
        defer { isScheduling = false }
        // One worker drains the latest state. An older async add cannot overwrite
        // a newer feeding/harvest schedule after it has already completed.
        while needsScheduling, let state = latestState {
            needsScheduling = false
            let signature =
                "\(isAuthorized)-\(harvestEnabled)-\(hungerEnabled)-\(state.farm.phase)-\(state.farm.finishesAt?.timeIntervalSince1970 ?? 0)-\(state.hunger.value)-\(state.hunger.lastUpdatedAt.timeIntervalSince1970)"
            if signature == scheduledSignature { continue }
            center.removePendingNotificationRequests(withIdentifiers: ["care.harvest", "care.hunger"])
            guard isAuthorized else {
                scheduledSignature = signature
                continue
            }
            do {
                if harvestEnabled, state.farm.phase == .growing, let finish = state.farm.finishesAt, finish > .now {
                    try await schedule(
                        id: "care.harvest", title: "풀이 다 자랐어요!",
                        body: "농장에서 풀을 수확해 양파카의 건초를 만들어 주세요.", at: finish)
                }
                if needsScheduling { continue }
                if hungerEnabled, state.hunger.value < 70 {
                    let steps = ceil(70 - state.hunger.value)
                    let hungryAt = state.hunger.lastUpdatedAt.addingTimeInterval(steps * OSOCareRules.hungerInterval)
                    if hungryAt > .now {
                        try await schedule(
                            id: "care.hunger", title: "양파카가 배고파요",
                            body: "모아 둔 건초로 양파카의 배를 채워 주세요.", at: hungryAt)
                    }
                }
                scheduledSignature = signature
                errorMessage = nil
            } catch { errorMessage = "알림을 예약하지 못했어요. 다시 시도해 주세요." }
        }
    }

    private func schedule(id: String, title: String, body: String, at date: Date) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
