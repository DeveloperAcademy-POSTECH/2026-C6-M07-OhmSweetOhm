import SwiftUI

struct CheckOnMeView: View {
    @StateObject private var activityManager = PetCareActivityManager()

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            Image("SheepPet")
                .resizable()
                .scaledToFit()
                .frame(height: 180)
                .accessibilityLabel("양파카")

            VStack(spacing: 8) {
                Text("같이 놀자!")
                    .font(.largeTitle.weight(.bold))

                Text("양파카가 먼저 말을 걸 수 있도록\nDynamic Island에 머물게 해 주세요.")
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
        .navigationTitle("같이 놀자!")
        .navigationBarTitleDisplayMode(.inline)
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
