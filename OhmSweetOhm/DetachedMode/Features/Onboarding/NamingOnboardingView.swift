import SwiftUI

/// Shares the saved name with the main screen and spoken-name recognition.
struct NamingOnboardingView: View {
    var onFinished: () -> Void
    var onDebugAttachedMode: (() -> Void)? = nil

    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @AppStorage(AppPreferences.firstMeetingDateKey) private var firstMeetingTimestamp = 0.0
    @State private var draftName = ""
    @FocusState private var isNameFocused: Bool

    // Adjust the character's position inside the fixed image viewport.
    private let characterOffset = CGSize(width: 20, height: 200)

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
            ZStack(alignment: .bottom) {
                Color(red: 1, green: 0.49, blue: 0.08)
                Image("OnboardingCharacter")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.width * 3)
                    .offset(characterOffset)
                    .clipped()
                    .mask {
                        LinearGradient(
                            stops: [.init(color: .clear, location: 0),
                                    .init(color: .black, location: 0.16)],
                            startPoint: .top, endPoint: .bottom)
                    }
                    .accessibilityHidden(true)
            }
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    Spacer().frame(height: 120)

                    VStack(spacing: 8) {
                        Text("양파카와 처음 만난 오늘")
                            .font(.title2.weight(.semibold))
                        Text(meetingDate)
                            .font(.title3)
                    }
                    .foregroundStyle(.white)

                    Spacer().frame(height: 80)

                    VStack(spacing: 10) {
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
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(width: 200, height: 40)
                        .background(.white.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(.white.opacity(0.8), lineWidth: 1)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { isNameFocused = true }

                        Text("나만의 양파카 이름을 지어주세요")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.65))
                    }

                    Spacer(minLength: 160)

                    VStack(spacing: 8) {
                        Button("입력했어요") { finishNaming() }
                            .foregroundStyle(.white)
                            .background(Color(red: 0.11, green: 0.09, blue: 0.10), in: Capsule())

                        Button("지금은 좋은 이름이 생각 안 나요") { finishNaming() }
                            .foregroundStyle(.black)
                            .background(.white, in: Capsule())
                    }
                    .font(.body.weight(.bold))
                    .buttonStyle(OnboardingButtonStyle())
                    .padding(.bottom, 16)
                }
                .padding(.horizontal, 18)
                .frame(maxWidth: 540)
                .frame(minHeight: geometry.size.height)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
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
    }

    private func saveName() {
        petName = AppPreferences.normalizedPetName(draftName)
        draftName = petName
    }

    private func finishNaming() {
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
}
