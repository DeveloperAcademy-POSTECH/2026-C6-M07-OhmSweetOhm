import Combine
import SwiftUI

@MainActor
private final class OnboardingJourney: ObservableObject {
    @Published private(set) var progress = OnboardingProgress()
    func tick(_ delta: TimeInterval) { progress.tick(delta) }
    func next(reduceMotion: Bool) { progress.next(reduceMotion: reduceMotion) }
    func skip() { progress.skipToNaming() }
    func feed() { progress.feed() }
}

/// A guided demonstration followed by the existing saved-name form.
struct NamingOnboardingView: View {
    var onFinished: () -> Void
    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @AppStorage(AppPreferences.firstMeetingDateKey) private var firstMeetingTimestamp = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var journey = OnboardingJourney()
    @StateObject private var voice = EmotionSoundPlayer()
    @State private var draftName = ""
    @State private var snackOffset = CGSize.zero
    @FocusState private var isNameFocused: Bool

    private var progress: OnboardingProgress { journey.progress }
    private var step: OnboardingStep { progress.step }
    private var ready: Bool { progress.isReady(reduceMotion: reduceMotion) }
    private static let demoMemory = Seed(id: UUID(), eventID: "onboarding-demo-only", evidence: "정말 행복해",
                                       emotion: .happy, occurredAt: .now, source: .story, snack: .onion,
                                       utterance: "나 오늘 정말 행복해!")

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if step != .seed {
                    OnboardingCharacterView(progress: progress)
                        .frame(width: geometry.size.width, height: geometry.size.height + geometry.safeAreaInsets.bottom)
                        .clipped()
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                        .allowsHitTesting(false)
                }

                if step == .empathy { empathyExample(in: geometry.size) }
                if step == .seed { seedDemonstration(in: geometry.size) }
                if step == .memory { memoryExperience(in: geometry.size) }

                VStack(spacing: 0) {
                    progressHeader
                        .padding(.horizontal, 22)
                        .padding(.top, 8)
                    if step != .naming {
                        Text(step.message)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(step == .seed || step == .memory ? Colors.Text.secondary : Colors.Text.onColor)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 22)
                            .padding(.top, 36)
                            .allowsHitTesting(false)
                            .accessibilityIdentifier("onboarding-message")
                    }
                    Spacer(minLength: 0)
                    if step == .naming { namingButtons }
                    else { continueButton }
                }

                if step == .naming {
                    namingFields
                        .frame(maxWidth: geometry.size.width - 40)
                        .position(x: geometry.size.width / 2, y: geometry.size.height * 0.23)
                        .opacity(progress.elapsed >= (reduceMotion ? 0 : 2.6) ? 1 : 0)
                        .allowsHitTesting(progress.elapsed >= (reduceMotion ? 0 : 2.6))
                        .accessibilityHidden(progress.elapsed < (reduceMotion ? 0 : 2.6))
                        .offset(y: reduceMotion || progress.elapsed >= 2.6 ? 0 : 20)
                        .animation(.easeOut(duration: reduceMotion ? 0.15 : 0.6), value: progress.elapsed >= 2.6)
                }
                if step == .memory && progress.hasFed {
                    FeedingMemoryAscensionView(seed: Self.demoMemory, onFinished: {})
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(name: "onboarding")
            .contentShape(Rectangle())
            .onTapGesture { if ready { advance() } }
        }
        .background {
            if step == .seed || step == .memory {
                GeometryReader { geometry in
                    Image("Background").resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
                .ignoresSafeArea()
            } else {
                LinearGradient(colors: [Colors.Orange.start, Colors.Orange.end], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .preferredColorScheme(.light)
        .animation(.easeInOut(duration: reduceMotion ? 0.15 : 0.45), value: step)
        .task(id: scenePhase) {
            guard scenePhase == .active else { voice.stop(); return }
            let clock = ContinuousClock()
            var previous = clock.now
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(33)) } catch { return }
                let now = clock.now
                let delta = previous.duration(to: now)
                previous = now
                journey.tick(min(0.1, Double(delta.components.seconds) + Double(delta.components.attoseconds) / 1e18))
                if step == .naming && progress.elapsed > 3.3 { return }
            }
        }
        .task(id: step) {
            guard step == .empathy else { return }
            do { try await Task.sleep(for: .seconds(reduceMotion ? 0.3 : 1.4)) } catch { return }
            guard scenePhase == .active else { return }
            voice.play(.happy) { _ in }
        }
        .onAppear {
            draftName = AppPreferences.normalizedPetName(petName)
            if firstMeetingTimestamp == 0 { firstMeetingTimestamp = Date.now.timeIntervalSince1970 }
            voice.play(.greeting) { _ in }
        }
        .onChange(of: step) { _, _ in voice.stop() }
        .onChange(of: isNameFocused) { _, focused in if !focused { saveName() } }
        .onDisappear { voice.stop() }
    }

    private var progressHeader: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(OnboardingStep.allCases, id: \.rawValue) { page in
                    Capsule()
                        .fill((step == .seed || step == .memory ? Colors.Text.secondary : Colors.Text.onColor)
                            .opacity(page == step ? 1 : 0.35))
                        .frame(width: page == step ? 22 : 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("온보딩 \(step.rawValue + 1)/5 단계")
            Spacer()
            if step != .naming {
                Button("건너뛰기") { journey.skip() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(step == .seed || step == .memory ? Colors.Text.secondary : Colors.Text.onColor)
                    .padding(.vertical, 10)
                    .accessibilityIdentifier("onboarding-skip")
            }
        }
    }

    private var continueButton: some View {
        Button(action: advance) {
            Text(ready ? "화면을 터치해 계속하기" : (step == .memory && !progress.hasFed ? "양파를 양파카에게 드래그해 주세요" : "양파카의 이야기를 지켜봐 주세요"))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(step == .seed || step == .memory ? Colors.Text.secondary : Colors.Text.onColor)
                .padding(.horizontal, 20)
                .frame(minHeight: 48)
        }
        .disabled(!ready)
        .padding(.bottom, 18)
        .accessibilityIdentifier("onboarding-continue")
    }

    private func empathyExample(in size: CGSize) -> some View {
        VStack(spacing: 12) {
            Text("나 오늘 정말 행복해!")
                .font(Fonts.evidence(size: 23))
                .foregroundStyle(Colors.Text.secondary)
                .padding(.horizontal, 22).padding(.vertical, 16)
                .background(Colors.speechBackground, in: RoundedRectangle(cornerRadius: 22))
            if progress.elapsed > 1.4 {
                Image("YangpacaHappy").resizable().scaledToFit().frame(width: 100)
                    .accessibilityLabel("행복한 표정으로 공감해요")
            }
        }
        .opacity(progress.elapsed > 0.8 ? 1 : 0)
        .scaleEffect(reduceMotion || progress.elapsed > 0.8 ? 1 : 0.9)
        .animation(.easeOut(duration: 0.4), value: progress.elapsed > 0.8)
        .position(x: size.width / 2, y: size.height * 0.40)
        .allowsHitTesting(false)
    }

    private func seedDemonstration(in size: CGSize) -> some View {
        let t = progress.elapsed
        let seedAt = reduceMotion ? 0.3 : 1.5
        let gardenAt = reduceMotion ? 0.7 : 3.1
        return ZStack {
            Text("나 오늘 정말 행복해!")
                .font(Fonts.evidence(size: 23))
                .foregroundStyle(Colors.Text.secondary)
                .padding(18).background(Colors.speechBackground, in: Capsule())
                .scaleEffect(t < seedAt ? 1 : 0.1)
                .opacity(t < seedAt ? 1 : 0)
                .position(x: size.width / 2, y: size.height * 0.38)
            OnboardingSeedIllustration()
                .frame(width: 70, height: 95)
                .scaleEffect(t >= seedAt && t < gardenAt + 1 ? 1 : 0.1)
                .opacity(t >= seedAt && t < gardenAt + 1 ? 1 : 0)
                .position(x: size.width / 2, y: size.height * (t < gardenAt ? 0.40 : 0.62))
            OnboardingGardenPreview(elapsed: t)
                .frame(width: size.width, height: size.height * 0.48)
                .opacity(t >= gardenAt ? 1 : 0)
                .accessibilityHidden(t < gardenAt)
                .position(x: size.width / 2, y: size.height * 0.65)
        }
        .animation(.easeInOut(duration: reduceMotion ? 0.15 : 0.8), value: t >= seedAt)
        .animation(.easeInOut(duration: reduceMotion ? 0.15 : 0.8), value: t >= gardenAt)
        .allowsHitTesting(false)
    }

    private func memoryExperience(in size: CGSize) -> some View {
        Button { feedDemo() } label: {
            Image("SnackOnion").resizable().scaledToFit()
                .frame(width: 100, height: 100)
                .shadow(color: .black.opacity(0.12), radius: 5, y: 6)
        }
        .buttonStyle(.plain)
        .offset(snackOffset)
        .position(x: size.width / 2, y: size.height * 0.86)
        .opacity(progress.hasFed ? 0 : 1)
        .allowsHitTesting(!progress.hasFed)
        .gesture(DragGesture(coordinateSpace: .named("onboarding"))
            .onChanged { snackOffset = $0.translation }
            .onEnded { value in
                let target = CGRect(x: size.width * 0.12, y: size.height * 0.35, width: size.width * 0.76, height: size.height * 0.35)
                if target.contains(value.location) { feedDemo() }
                withAnimation(.spring(response: 0.3)) { snackOffset = .zero }
            })
        .accessibilityLabel("체험용 양파 주기")
        .accessibilityHint("누르거나 양파카에게 드래그해보세요. 실제 간식은 사용하지 않아요")
        .accessibilityIdentifier("onboarding-feed-demo")
    }

    private var namingFields: some View {
        VStack(spacing: 24) {
            Text(OnboardingStep.naming.message)
                .font(.system(size: 21, weight: .semibold))
                .multilineTextAlignment(.center)
            HStack(spacing: 6) {
                TextField(AppPreferences.defaultPetName, text: $draftName)
                    .font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.done).focused($isNameFocused)
                    .accessibilityLabel("양파카 이름")
                    .onSubmit { isNameFocused = false }
                Image(systemName: "pencil").accessibilityHidden(true)
            }
            .padding(.horizontal, 16).frame(width: 220, height: 44)
            .background(Colors.buttonBackground, in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.8), lineWidth: 1) }
            .contentShape(Rectangle()).onTapGesture { isNameFocused = true }
        }
        .foregroundStyle(Colors.Text.onColor)
    }

    private var namingButtons: some View {
        VStack(spacing: 8) {
            Button("입력했어요") { finishNaming() }
                .foregroundStyle(Colors.Text.onColor).background(Colors.Text.primary, in: Capsule())
            Button("다음에 입력할래요") { finishNaming(useDefaultName: true) }
                .foregroundStyle(Colors.Text.primary).background(Colors.hintBackground, in: Capsule())
        }
        .font(.body.weight(.bold))
        .buttonStyle(OnboardingButtonStyle())
        .padding(.horizontal, 18).padding(.bottom, 16)
        .frame(maxWidth: 540)
        .opacity(progress.elapsed >= (reduceMotion ? 0 : 2.6) ? 1 : 0)
        .allowsHitTesting(progress.elapsed >= (reduceMotion ? 0 : 2.6))
        .accessibilityHidden(progress.elapsed < (reduceMotion ? 0 : 2.6))
        .animation(.easeOut(duration: reduceMotion ? 0.15 : 0.6), value: progress.elapsed >= 2.6)
    }

    private func advance() { journey.next(reduceMotion: reduceMotion) }
    private func feedDemo() {
        guard !progress.hasFed else { return }
        journey.feed()
        voice.play(.happy) { _ in }
    }
    private func saveName() {
        petName = AppPreferences.normalizedPetName(draftName)
        draftName = petName
    }
    private func finishNaming(useDefaultName: Bool = false) {
        if useDefaultName { draftName = AppPreferences.defaultPetName }
        saveName()
        isNameFocused = false
        onFinished()
    }
}

private struct OnboardingButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.multilineTextAlignment(.center).padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(Capsule()).opacity(configuration.isPressed ? 0.75 : 1)
    }
}

private struct OnboardingSeedIllustration: View {
    var body: some View {
        Ellipse()
            .fill(LinearGradient(colors: [.brown, Color(red: 0.28, green: 0.10, blue: 0.03), .brown], startPoint: .leading, endPoint: .trailing))
            .overlay { Ellipse().stroke(.black.opacity(0.25), lineWidth: 3).padding(.horizontal, 20).padding(.vertical, 8) }
            .rotationEffect(.degrees(25))
            .shadow(color: .yellow.opacity(0.75), radius: 25)
    }
}

#Preview {
    NamingOnboardingView(onFinished: {})
        .environmentObject(CharacterAssetStore())
        .environmentObject(HomeGardenStore())
}
