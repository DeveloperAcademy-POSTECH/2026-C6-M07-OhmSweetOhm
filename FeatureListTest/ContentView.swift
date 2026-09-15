import SwiftUI

struct FeatureItem: Identifiable, Hashable {
    let id: Int
    let title: String

    var numberedTitle: String {
        "\(id). \(title)"
    }
}

struct ContentView: View {
    @State private var path: [FeatureItem] = []

    private let features = [
        FeatureItem(id: 1, title: "훈련 세 가지 목적과 훈련 방법"),
        FeatureItem(id: 2, title: "친밀도 표현 방법 (이렇게 보여주는 이유)"),
        FeatureItem(id: 3, title: "펫캠 (홈캠)"),
        FeatureItem(id: 4, title: "잠깐 봐줘 (Dynamic Island)"),
        FeatureItem(id: 5, title: "주인 반겨주기 (앱 실행)"),
        FeatureItem(id: 6, title: "산책")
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
                FeatureDetailView(feature: feature)
            }
        }
        .tint(.black)
        .onOpenURL { url in
            guard url.scheme == "featurelisttest",
                  url.host == "pet-care",
                  let petCareFeature = features.first(where: { $0.id == 4 }) else {
                return
            }
            path = [petCareFeature]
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

private struct FeatureDetailView: View {
    let feature: FeatureItem

    var body: some View {
        Group {
            if feature.id == 4 {
                PetCareView()
            } else {
                ZStack {
                    Color.white
                        .ignoresSafeArea()

                    Text(feature.numberedTitle)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.black)
                        .multilineTextAlignment(.center)
                        .padding(32)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PetCareView: View {
    @StateObject private var activityManager = PetCareActivityManager()

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            PetFaceView(size: 116)

            VStack(spacing: 8) {
                Text("잠깐 봐줘")
                    .font(.largeTitle.weight(.bold))

                Text("양이가 먼저 말을 걸 수 있도록\nDynamic Island에 머물게 해 주세요.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if let statusMessage = activityManager.status.message {
                Label(statusMessage, systemImage: statusIcon)
                    .font(.footnote)
                    .foregroundStyle(statusColor)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                    .accessibilityElement(children: .combine)
            }

            Spacer()

            VStack(spacing: 12) {
                if !activityManager.hasActivity {
                    if activityManager.supportsScheduling {
                        Button {
                            Task { await activityManager.schedule(after: 10) }
                        } label: {
                            Label("10초 뒤에 불러줘", systemImage: "bell.badge.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(activityManager.status == .unavailable)
                    }

                    Button {
                        Task { await activityManager.startNow() }
                    } label: {
                        Label("지금 바로 미리보기", systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(activityManager.status == .unavailable)
                }

                if activityManager.hasActivity {
                    Button(activityManager.status.isScheduled ? "예약 취소" : "이제 괜찮아") {
                        Task { await activityManager.end() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }

                Text("Dynamic Island가 없는 기기에서는 잠금 화면 Live Activity로 보여요.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
        .navigationTitle("잠깐 봐줘")
        .tint(.mint)
        .background(Color(uiColor: .systemBackground))
    }

    private var statusIcon: String {
        switch activityManager.status {
        case .active:
            "checkmark.circle.fill"
        case .scheduled:
            "clock.badge.checkmark.fill"
        case .failed, .unavailable:
            "exclamationmark.circle.fill"
        case .idle:
            "info.circle"
        }
    }

    private var statusColor: Color {
        switch activityManager.status {
        case .active, .scheduled:
            .mint
        case .failed, .unavailable:
            .orange
        case .idle:
            .secondary
        }
    }
}

private extension PetCareActivityManager.Status {
    var isScheduled: Bool {
        if case .scheduled = self {
            true
        } else {
            false
        }
    }
}
