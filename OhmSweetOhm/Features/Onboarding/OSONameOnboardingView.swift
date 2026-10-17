import SwiftUI

struct OSONameOnboardingView: View {
    @AppStorage(OSOAppPreferences.yampacaNameKey) private var savedName = "양파카"
    @AppStorage(OSOAppPreferences.hasCompletedNamingKey) private var hasCompletedNaming = false
    @AppStorage(OSOAppPreferences.firstLaunchTimestampKey) private var firstLaunchTimestamp = Date().timeIntervalSince1970
    @State private var name = ""
    @FocusState private var isNameFocused: Bool

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 1, green: 0.45, blue: 0.07), Color(red: 1, green: 0.59, blue: 0.16)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // The supplied transparent character fills the lower screen.
            // Its oversized frame intentionally crops the body at the bottom.
            GeometryReader { geometry in
                Image("OnboardingYangpaca")
                    .resizable()
                    .scaledToFit()
                    .frame(width: geometry.size.width * 1.89)
                    .position(x: geometry.size.width * 0.52, y: geometry.size.height * 0.87)
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
            .allowsHitTesting(false)

            GeometryReader { geometry in
                VStack(spacing: 0) {
                    Spacer().frame(height: geometry.size.height * 0.12)

                    VStack(spacing: 8) {
                        Text("양파카와 처음 만난 오늘")
                            .font(.system(size: 23, weight: .bold))
                        Text(firstMetDateText)
                            .font(.system(size: 21))
                    }
                    .foregroundStyle(.white)
                    .accessibilityElement(children: .combine)

                    VStack(spacing: 10) {
                        nameEditor
                        Text("나만의 양파카 이름을 지어주세요")
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    .padding(.top, geometry.size.height * 0.09)

                    Spacer(minLength: 16)
                    completionButtons
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .preferredColorScheme(.light)
        .onAppear {
            name = savedName
            OSOInterfaceOrientationCoordinator.shared.restoreAppPortrait()
        }
    }

    private var completionButtons: some View {
        VStack(spacing: 8) {
            Button {
                finish(with: trimmedName)
            } label: {
                Text("입력했어요")
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(OSOColors.Character.face, in: Capsule())
                    .foregroundStyle(.white)
            }
            .disabled(trimmedName.isEmpty)
            .accessibilityIdentifier("onboarding-save-name")

            Button {
                let existingName = savedName.trimmingCharacters(in: .whitespacesAndNewlines)
                finish(with: existingName.isEmpty ? "양파카" : existingName)
            } label: {
                Text("지금은 좋은 이름이 생각 안 나요")
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(.white, in: Capsule())
                    .foregroundStyle(OSOColors.Text.primary)
            }
            .accessibilityIdentifier("onboarding-skip-name")
        }
        .font(.system(size: 17, weight: .bold))
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private var nameEditor: some View {
        HStack(spacing: 6) {
            TextField("양파카", text: $name)
                .multilineTextAlignment(.center)
                .focused($isNameFocused)
                .submitLabel(.done)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit { isNameFocused = false }
                .accessibilityLabel("양파카 이름")
                .accessibilityIdentifier("onboarding-name-field")

            Button {
                isNameFocused = true
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .semibold))
            }
            .accessibilityLabel("이름 수정")
        }
        .font(.system(size: 19, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(width: 204, height: 40)
        .background(.white.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(.white.opacity(0.85), lineWidth: 1)
        }
    }

    private var firstMetDateText: String {
        let date = Date(timeIntervalSince1970: firstLaunchTimestamp)
        return Self.dateFormatter.string(from: date)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy년 M월 d일"
        return formatter
    }()

    private func finish(with name: String) {
        savedName = name
        isNameFocused = false
        hasCompletedNaming = true
    }
}

#Preview {
    OSONameOnboardingView()
}
