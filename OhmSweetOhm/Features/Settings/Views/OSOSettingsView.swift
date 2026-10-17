import SwiftUI

struct OSOSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(OSOAppPreferences.yampacaNameKey) private var yampacaName = "양파카"
    @AppStorage(OSOAppPreferences.notificationsEnabledKey) private var notificationsEnabled = true
    @AppStorage(OSOAppPreferences.firstLaunchTimestampKey) private var firstLaunchTimestamp = Date().timeIntervalSince1970
    @State private var isTestRecordsPresented = false
    @State private var isPermissionPresented = false
    @FocusState private var isNameFieldFocused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                profileCircle
                    .padding(.top, 18)

                nameEditor
                    .padding(.top, 20)

                Text("나만의 양파카 이름을 지어주세요")
                    .font(.subheadline)
                    .foregroundStyle(OSOColors.Text.disabled)
                    .padding(.top, 10)

                firstMetSection
                    .padding(.top, 52)

                settingsCard
                    .padding(.top, 50)
                    .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, OSOSettingsDesignTokens.horizontalPadding)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .sheet(isPresented: $isTestRecordsPresented) { OSOTestRecordsView() }
        .sheet(isPresented: $isPermissionPresented) { OSOPermissionSettingsView() }
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("설정")
                    .font(.system(
                        size: OSOSettingsDesignTokens.titleFontSize,
                        weight: .bold
                    ))
                    .foregroundStyle(OSOColors.Text.primary)
            }

            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(OSOColors.Text.tertiary)
                        .frame(width: 44, height: 44)
                        .background(Color(uiColor: .secondarySystemBackground))
                        .clipShape(Circle())
                }
                .accessibilityLabel("홈으로 돌아가기")
            }
        }
    }

    private var profileCircle: some View {
        Circle()
            .fill(
                LinearGradient(
                    colors: [OSOColors.Gradient.start, OSOColors.Gradient.end],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(
                width: OSOSettingsDesignTokens.profileCircleSize,
                height: OSOSettingsDesignTokens.profileCircleSize
            )
            .accessibilityHidden(true)
    }

    private var nameEditor: some View {
        ZStack(alignment: .trailing) {
            TextField("양파카", text: $yampacaName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(OSOColors.Text.primary)
                .multilineTextAlignment(.center)
                .submitLabel(.done)
                .focused($isNameFieldFocused)
                .onSubmit {
                    isNameFieldFocused = false
                }
                .padding(.horizontal, 34)

            Button {
                isNameFieldFocused = true
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OSOColors.Text.disabled)
                    .frame(width: 34, height: OSOSettingsDesignTokens.nameFieldHeight)
            }
            .accessibilityLabel("이름 수정")
        }
        .frame(
            width: OSOSettingsDesignTokens.nameFieldWidth,
            height: OSOSettingsDesignTokens.nameFieldHeight
        )
        .background(Color(uiColor: .systemBackground))
        .clipShape(
            RoundedRectangle(
                cornerRadius: OSOSettingsDesignTokens.nameFieldCornerRadius,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: OSOSettingsDesignTokens.nameFieldCornerRadius,
                style: .continuous
            )
            .stroke(Color.black.opacity(0.10), lineWidth: 1)
        }
    }

    private var firstMetSection: some View {
        VStack(spacing: 8) {
            Text("양파카와 처음 만난 날")
                .font(.system(
                    size: OSOSettingsDesignTokens.firstMetTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(OSOColors.Text.secondary)

            Text(firstLaunchDateText)
                .font(.callout)
                .foregroundStyle(OSOColors.Text.tertiary)
        }
    }

    private var settingsCard: some View {
        VStack(spacing: 0) {
            Button { isTestRecordsPresented = true } label: {
                OSOSettingsNavigationRow(title: "테스트 기록", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.plain)
            Divider().padding(.leading, 24)

            OSOSettingsNavigationRow(
                title: "하드웨어 연결",
                systemImage: "antenna.radiowaves.left.and.right"
            )

            Divider()
                .padding(.leading, 24)

            Button {
                isPermissionPresented = true
            } label: {
                OSOSettingsNavigationRow(title: "권한", systemImage: "hand.raised")
            }
            .buttonStyle(.plain)

            Divider()
                .padding(.leading, 24)

            Toggle(isOn: $notificationsEnabled) {
                Label("알림", systemImage: "bell")
                    .font(.body)
                    .foregroundStyle(OSOColors.Text.primary)
            }
            .tint(OSOColors.Orange.main)
            .frame(height: OSOSettingsDesignTokens.settingsRowHeight)
            .padding(.horizontal, 18)

            Divider()
                .padding(.leading, 24)

            OSOSettingsNavigationRow(
                title: "앱 정보",
                systemImage: "info.circle"
            )
        }
        .background(Color(uiColor: .systemBackground))
        .clipShape(
            RoundedRectangle(
                cornerRadius: OSOSettingsDesignTokens.settingsCardCornerRadius,
                style: .continuous
            )
        )
    }

    private var firstLaunchDateText: String {
        Self.firstLaunchDateFormatter.string(
            from: Date(timeIntervalSince1970: firstLaunchTimestamp)
        )
    }

    private static let firstLaunchDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy년 M월 d일"
        return formatter
    }()
}

private struct OSOSettingsNavigationRow: View {
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 18))
                .frame(width: 24)

            Text(title)
                .font(.body)

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(OSOColors.Text.tertiary)
        }
        .foregroundStyle(OSOColors.Text.primary)
        .frame(height: OSOSettingsDesignTokens.settingsRowHeight)
        .padding(.horizontal, 18)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        OSOSettingsView()
    }
}
