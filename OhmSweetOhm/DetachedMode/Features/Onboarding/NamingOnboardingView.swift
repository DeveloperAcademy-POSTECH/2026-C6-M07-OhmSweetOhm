import SwiftUI

/// A waving greeting, followed by the date of our first meeting.
struct NamingOnboardingView: View {
    var onBack: () -> Void = {}
    var onFinished: () -> Void
    @AppStorage(AppPreferences.firstMeetingDateKey) private var firstMeetingTimestamp = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var progress = OnboardingProgress()
    @StateObject private var voice = EmotionSoundPlayer()

    private var showsMeeting: Bool { progress.step == .firstMeeting }
    private var meetingDate: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "yyyy년 M월 d일"
        return formatter.string(from: Date(timeIntervalSince1970: firstMeetingTimestamp))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                greetingBackground(in: geometry.size)
                Ellipse()
                    .fill(.black.opacity(0.20))
                    .frame(width: geometry.size.width * 0.43, height: geometry.size.height * 0.025)
                    .blur(radius: 9)
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.82)
                    .accessibilityHidden(true)

                OnboardingCharacterView(progress: progress)
                    .allowsHitTesting(false)

                meetingBubble
                    .frame(width: geometry.size.width * 0.30, height: geometry.size.width * 0.30)
                    .position(x: geometry.size.width * 0.78, y: geometry.size.height * 0.35)
                    .accessibilityHidden(true)

                if showsMeeting {
                    VStack(spacing: 8) {
                        Text("양파카와 처음 만난 오늘")
                            .font(.system(size: 22, weight: .semibold))
                            .accessibilityIdentifier("onboarding-meeting-message")
                        Text(meetingDate)
                            .font(.system(size: 21))
                            .accessibilityIdentifier("onboarding-meeting-date")
                    }
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.19)
                    .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : 10)))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .onTapGesture(perform: advance)
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: showsMeeting ? "이름 지으러 가기" : "첫 만남 날짜 보기", advance)
            .accessibilityHint(showsMeeting ? "화면을 다시 터치하면 양파카가 다가와 이름을 물어봐요" : "화면을 터치하면 첫 만남 날짜가 나타나요")
        }
        .ignoresSafeArea()
        .preferredColorScheme(.light)
        .animation(.easeOut(duration: reduceMotion ? 0.15 : 0.6), value: showsMeeting)
        .task(id: scenePhase) {
            guard scenePhase == .active else { voice.stop(); return }
            guard !reduceMotion else { return }
            let clock = ContinuousClock()
            var previous = clock.now
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(33)) } catch { return }
                let now = clock.now
                let delta = previous.duration(to: now)
                previous = now
                progress.tick(min(0.1, Double(delta.components.seconds) + Double(delta.components.attoseconds) / 1e18))
            }
        }
        .onAppear {
            if firstMeetingTimestamp == 0 { firstMeetingTimestamp = Date.now.timeIntervalSince1970 }
            voice.play(.greeting) { _ in }
        }
        .onDisappear { voice.stop() }
        .overlay(alignment: .topLeading) {
            OnboardingBackButton(identifier: "greeting-onboarding-back") {
                if showsMeeting { progress.previous() } else { onBack() }
            }
            .padding(.leading, 16).padding(.top, 70)
        }
    }

    private func greetingBackground(in size: CGSize) -> some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [Color(red: 1, green: 0.46, blue: 0.07), Color(red: 1, green: 0.55, blue: 0.12)],
                startPoint: .top, endPoint: .bottom
            )
            LinearGradient(
                colors: [Color(red: 0.91, green: 0.45, blue: 0.02), Color(red: 0.96, green: 0.49, blue: 0.04)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: size.height * 0.25)
            .blur(radius: 2)
        }
    }

    private var meetingBubble: some View {
        GeometryReader { geometry in
            let side = geometry.size.width
            ZStack {
                Circle().frame(width: side * 0.67).offset(y: -side * 0.17)
                Circle().frame(width: side * 0.67).offset(x: side * 0.17)
                Circle().frame(width: side * 0.67).offset(y: side * 0.17)
                Circle().frame(width: side * 0.67).offset(x: -side * 0.17)
                Circle().frame(width: side * 0.52)
                Text("☺️").font(.system(size: side * 0.38))
                Circle().frame(width: side * 0.24)
                    .offset(x: -side * 0.50, y: side * 0.49)
            }
            .foregroundStyle(Color(red: 1, green: 0.91, blue: 0.81))
            .frame(width: side, height: side)
            .compositingGroup()
            .shadow(color: .brown.opacity(0.12), radius: 8, y: 5)
        }
    }

    private func advance() {
        guard progress.step != .finished else { return }
        progress.next()
        if progress.step == .finished { onFinished() }
    }
}

#Preview {
    NamingOnboardingView(onFinished: {})
        .environmentObject(CharacterAssetStore())
}
