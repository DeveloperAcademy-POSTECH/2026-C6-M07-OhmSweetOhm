import ActivityKit
import SwiftUI
import UserNotifications

struct FeatureItem: Identifiable, Hashable {
    let id: Int
    let title: String

    var numberedTitle: String {
        "\(id). \(title)"
    }
}

struct ContentView: View {
    @State private var path: [FeatureItem] = []
    @State private var featureSessionID = UUID()

    private let features = [
        FeatureItem(id: 1, title: "훈련 세 가지 목적과 훈련 방법"),
        FeatureItem(id: 2, title: "친밀도 표현 방법 (이렇게 보여주는 이유)"),
        FeatureItem(id: 3, title: "펫캠 (홈캠)"),
        FeatureItem(id: 4, title: "잠깐 봐줘 (Dynamic Island)"),
        FeatureItem(id: 5, title: "주인 반겨주기 (앱 실행)"),
        FeatureItem(id: 6, title: "산책"),
        FeatureItem(id: 7, title: "통창 너머 양파카")
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(features) { feature in
                        NavigationLink(value: feature) {
                            FeatureGridItem(feature: feature)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("피처리스트 테스트")
            .navigationDestination(for: FeatureItem.self) { feature in
                destination(for: feature)
                    .id(featureSessionID)
            }
        }
        .tint(.black)
        .onChange(of: path.isEmpty) { wasAtHome, isAtHome in
            guard !wasAtHome, isAtHome else { return }
            resetFeatureStateForHome()
        }
        .onOpenURL { url in
            guard url.scheme == "featurelisttest" else { return }

            switch url.host {
            case "pet-care":
                openFeature(id: 4)
            case "walk":
                if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                   components.queryItems?.first(where: { $0.name == "action" })?.value == "liveActivity" {
                    WalkExternalActionStore.save(.liveActivity)
                }
                openFeature(id: 6)
                DispatchQueue.main.async {
                    guard let source = WalkExternalActionStore.consume() else { return }
                    NotificationCenter.default.post(
                        name: .walkReactionRequested,
                        object: source
                    )
                }
            default:
                break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openWalkFeature)) { _ in
            openFeature(id: 6)
        }
    }

    private func openFeature(id: Int) {
        guard let feature = features.first(where: { $0.id == id }) else { return }
        path = [feature]
    }

    private func resetFeatureStateForHome() {
        featureSessionID = UUID()
        WalkExternalActionStore.clear()

        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "walk.active-state.v2")
        defaults.set(false, forKey: "petCareReminderEnabled")

        let notificationCenter = UNUserNotificationCenter.current()
        let notificationIdentifiers = [
            "walk.reaction.ahead",
            "walk.reaction.discovery",
            "pet-care-three-second-reminder",
            "pet-care-five-minute-reminder"
        ]
        notificationCenter.removePendingNotificationRequests(withIdentifiers: notificationIdentifiers)
        notificationCenter.removeDeliveredNotifications(withIdentifiers: notificationIdentifiers)

        Task {
            for activity in Activity<PetCareAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }

            for activity in Activity<WalkActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    @ViewBuilder
    private func destination(for feature: FeatureItem) -> some View {
        switch feature.id {
        case 1:
            TrainingView()
        case 2:
            RelationshipView()
        case 3:
            PetCamView()
        case 4:
            CheckOnMeView()
        case 5:
            WelcomeHomeView()
        case 6:
            WalkFeatureView()
        case 7:
            GlassDoorView()
        default:
            EmptyView()
        }
    }
}

private struct FeatureGridItem: View {
    let feature: FeatureItem

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(feature.id)")
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.black, in: Circle())

            Text(feature.title)
                .font(.headline)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(feature.numberedTitle)
        .accessibilityHint("두 번 탭하여 기능 테스트 화면 열기")
    }
}
