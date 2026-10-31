import SwiftUI

/// Shares the saved name with the main screen and spoken-name recognition.
struct NamingOnboardingView: View {
    var onFinished: () -> Void

    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @AppStorage(AppPreferences.firstMeetingDateKey) private var firstMeetingTimestamp = 0.0
    @State private var showsNameEditor = false
    @State private var draftName = ""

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
                    .frame(width: geometry.size.width, height: geometry.size.width * 1.12)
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
                    Spacer(minLength: 40)

                    VStack(spacing: 8) {
                        Text("양파카와 처음 만난 오늘")
                            .font(.title2.weight(.semibold))
                        Text(meetingDate)
                            .font(.title3)
                    }
                    .foregroundStyle(.white)

                    Spacer(minLength: 40)

                    VStack(spacing: 10) {
                        Button {
                            draftName = displayedName
                            showsNameEditor = true
                        } label: {
                            HStack(spacing: 6) {
                                Text(displayedName)
                                    .font(.title3.weight(.semibold))
                                Image(systemName: "pencil")
                                    .font(.subheadline)
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .frame(minWidth: 200, minHeight: 40)
                            .background(.white.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8)
                                    .strokeBorder(.white.opacity(0.8), lineWidth: 1)
                            }
                        }
                        .accessibilityLabel("양파카 이름 변경")
                        .accessibilityValue(displayedName)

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
        }
        .preferredColorScheme(.light)
        .onAppear {
            if firstMeetingTimestamp == 0 {
                firstMeetingTimestamp = Date.now.timeIntervalSince1970
            }
        }
        .alert("이름 변경", isPresented: $showsNameEditor) {
            TextField("양파카", text: $draftName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("취소", role: .cancel) {}
            Button("저장") {
                petName = AppPreferences.normalizedPetName(draftName)
            }
            .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text("이 이름으로 부르면 Happy 표정으로 반응해요.")
        }
    }

    private func finishNaming() {
        petName = displayedName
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
