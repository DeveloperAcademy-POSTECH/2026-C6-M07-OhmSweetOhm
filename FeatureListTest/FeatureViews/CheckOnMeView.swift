import SwiftUI
import UserNotifications

struct CheckOnMeView: View {
    @StateObject private var activityManager = PetCareActivityManager()
    @AppStorage("petCareReminderEnabled") private var reminderEnabled = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 12) {
                Toggle(isOn: reminderBinding) {
                    Text("5분마다 알림 받기")
                        .font(.headline)
                }
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Button {
                    Task { await activityManager.startNow() }
                } label: {
                    Text("다이나믹 아일랜드 켜기")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Color(hex: 0xFB731A))
                .disabled(activityManager.status == .unavailable)

                Button {
                    scheduleAfterThreeSeconds()
                } label: {
                    Text("3초 뒤에 부르기")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(Color(hex: 0xFB731A))
                .disabled(activityManager.status == .unavailable)
            }

            Spacer()
        }
        .padding(20)
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("잠깐 봐줘")
        .navigationBarTitleDisplayMode(.inline)
        .tint(Color(hex: 0xFB731A))
        .onDisappear {
            Task { await activityManager.end() }
        }
    }

    private func scheduleAfterThreeSeconds() {
        Task {
            let notificationCenter = UNUserNotificationCenter.current()
            guard await requestNotificationAuthorization(from: notificationCenter) else { return }

            let content = reminderContent()
            let request = UNNotificationRequest(
                identifier: "pet-care-three-second-reminder",
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
            )

            notificationCenter.removePendingNotificationRequests(withIdentifiers: [request.identifier])
            try? await notificationCenter.add(request)
        }
    }

    private var reminderBinding: Binding<Bool> {
        Binding(
            get: { reminderEnabled },
            set: { isEnabled in
                reminderEnabled = isEnabled
                Task { await updateReminder(isEnabled) }
            }
        )
    }

    private func updateReminder(_ isEnabled: Bool) async {
        let notificationCenter = UNUserNotificationCenter.current()

        guard isEnabled else {
            notificationCenter.removePendingNotificationRequests(withIdentifiers: ["pet-care-five-minute-reminder"])
            return
        }

        guard await requestNotificationAuthorization(from: notificationCenter) else {
            reminderEnabled = false
            return
        }

        let request = UNNotificationRequest(
            identifier: "pet-care-five-minute-reminder",
            content: reminderContent(),
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5 * 60, repeats: true)
        )

        do {
            notificationCenter.removePendingNotificationRequests(withIdentifiers: [request.identifier])
            try await notificationCenter.add(request)
        } catch {
            reminderEnabled = false
        }
    }

    private func requestNotificationAuthorization(
        from notificationCenter: UNUserNotificationCenter
    ) async -> Bool {
        let settings = await notificationCenter.notificationSettings()

        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await notificationCenter.requestAuthorization(options: [.alert, .sound])) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    private func reminderContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "양파카가 기다리고 있어요"
        content.body = "같이 놀자!"
        content.sound = .default
        return content
    }
}

private extension Color {
    init(hex: UInt, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
