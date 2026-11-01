import SwiftUI

/// Shares the saved name with the main screen and spoken-name recognition.
struct NamingOnboardingView: View {
    var onFinished: () -> Void
    var onDebugAttachedMode: (() -> Void)? = nil

    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @AppStorage(AppPreferences.firstMeetingDateKey) private var firstMeetingTimestamp = 0.0
    @State private var draftName = ""
    @FocusState private var isNameFocused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = OnboardingStage.arrival
    @State private var hasContinued = false
    @StateObject private var greetingSoundPlayer = EmotionSoundPlayer()

    private var displayedName: String {
        AppPreferences.normalizedPetName(petName)
    }

    private var meetingDate: String {
        let date = firstMeetingTimestamp > 0
            ? Date(timeIntervalSince1970: firstMeetingTimestamp) : .now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "yyyy년 M월 d일"
        return formatter.string(from: date)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                OnboardingCharacterView(hasContinued: hasContinued) { nextStage in
                    withAnimation(.easeInOut(duration: reduceMotion ? 0.15 : 0.7)) {
                        stage = nextStage
                    }
                    if nextStage == .meeting {
                        greetingSoundPlayer.play(.greeting) { _ in }
                    } else if nextStage == .approach {
                        greetingSoundPlayer.stop()
                    }
                }
                // Render through the home-indicator area without moving the controls.
                .frame(width: geometry.size.width,
                       height: geometry.size.height + geometry.safeAreaInsets.bottom)
                .clipped()
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)

                if stage == .meeting && !hasContinued {
                    Button {
                        hasContinued = true
                    } label: {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("화면을 터치해 이름 짓기로 계속하기")
                    .accessibilityIdentifier("onboarding-continue")
                }

                VStack(spacing: 8) {
                    Text("양파카와 처음 만난 오늘")
                        .font(.title2.weight(.semibold))
                    Text(meetingDate)
                        .font(.title3)
                }
                .foregroundStyle(Colors.Text.onColor)
                .multilineTextAlignment(.center)
                .frame(maxWidth: geometry.size.width - 40)
                .position(x: geometry.size.width / 2, y: geometry.size.height * 0.30)
                .offset(y: reduceMotion ? 0 : (stage >= .approach ? -80 : (stage == .arrival ? 20 : 0)))
                .opacity(stage == .meeting ? 1 : 0)
                .accessibilityHidden(stage != .meeting)
                .allowsHitTesting(false)

                namingFields
                    .frame(maxWidth: geometry.size.width - 40)
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.20)
                    .offset(y: reduceMotion || stage == .naming ? 0 : 28)
                    .opacity(stage == .naming ? 1 : 0)
                    .allowsHitTesting(stage == .naming)
                    .accessibilityHidden(stage != .naming)

                VStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Button("입력했어요") { finishNaming() }
                            .foregroundStyle(Colors.Text.onColor)
                            .background(Colors.Text.primary, in: Capsule())

                        Button("다음에 입력할래요") { finishNaming(useDefaultName: true) }
                            .foregroundStyle(Colors.Text.primary)
                            .background(Colors.hintBackground, in: Capsule())
                    }
                    .font(.body.weight(.bold))
                    .buttonStyle(OnboardingButtonStyle())
                    .padding(.horizontal, 18)
                    .padding(.bottom, 16)
                    .frame(maxWidth: 540)
                }
                .opacity(stage == .naming ? 1 : 0)
                .offset(y: reduceMotion || stage == .naming ? 0 : 24)
                .animation(.easeOut(duration: reduceMotion ? 0.15 : 0.6).delay(reduceMotion ? 0 : 0.35), value: stage)
                .allowsHitTesting(stage == .naming)
                .accessibilityHidden(stage != .naming)
            }
        }
        .background {
            LinearGradient(colors: [Colors.Orange.start, Colors.Orange.end],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        }
        // Keep the full layout height while the keyboard overlays the bottom of the screen.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .preferredColorScheme(.light)
#if DEBUG
        .overlay(alignment: .topTrailing) {
            if let onDebugAttachedMode {
                Button("가로 화면으로 돌리기", systemImage: "rotate.right") {
                    saveName()
                    isNameFocused = false
                    onDebugAttachedMode()
                }
                .font(.caption.bold())
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("debug-open-attached-mode")
                .padding(12)
            }
        }
#endif
        .onAppear {
            draftName = displayedName
            if firstMeetingTimestamp == 0 {
                firstMeetingTimestamp = Date.now.timeIntervalSince1970
            }
        }
        .onChange(of: isNameFocused) { _, focused in
            if !focused {
                saveName()
            }
        }
        .onDisappear { greetingSoundPlayer.stop() }
    }

    private var namingFields: some View {
        VStack(spacing: 28) {
            Text("나만의 양파카 이름을 지어주세요")
                .font(.system(size: 20, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(Colors.Text.onColor)

            HStack(spacing: 6) {
                TextField(AppPreferences.defaultPetName, text: $draftName)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($isNameFocused)
                    .accessibilityLabel("양파카 이름")
                    .onSubmit { isNameFocused = false }
                Image(systemName: "pencil")
                    .font(.subheadline)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Colors.Text.onColor)
            .padding(.horizontal, 16)
            .frame(width: 200, height: 40)
            .background(Colors.buttonBackground, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Colors.Text.onColor.opacity(0.8), lineWidth: 1)
            }
            .contentShape(Rectangle())
            .onTapGesture { isNameFocused = true }
        }
    }

    private func saveName() {
        petName = AppPreferences.normalizedPetName(draftName)
        draftName = petName
    }

    private func finishNaming(useDefaultName: Bool = false) {
        if useDefaultName {
            draftName = AppPreferences.defaultPetName
        }
        saveName()
        isNameFocused = false
        onFinished()
    }
}

private struct OnboardingButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

#Preview {
    NamingOnboardingView(onFinished: {})
        .environmentObject(CharacterAssetStore())
}
