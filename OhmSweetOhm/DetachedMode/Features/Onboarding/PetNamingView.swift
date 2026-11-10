import SwiftUI

struct PetNamingView: View {
    var onBack: () -> Void = {}
    var onFinished: () -> Void
    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var draftName = ""
    @State private var elapsed: TimeInterval = 0
    @State private var isCharacterReady = false
    @State private var hasFinished = false
    @FocusState private var isNameFocused: Bool

    private var isReady: Bool { isCharacterReady && OnboardingApproach.isReady(at: elapsed, reduceMotion: reduceMotion) }
    private var canAnimate: Bool { isCharacterReady && scenePhase == .active && !reduceMotion }
    private var canContinue: Bool {
        isReady && !draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hasFinished
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 24) {
                    Text("앞으로 당신의 이야기에 귀 기울일\n양파카를 뭐라고 부를까요?")
                        .font(.system(size: 23, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)

                    HStack(spacing: 12) {
                        TextField(AppPreferences.defaultPetName, text: $draftName)
                            .font(.title3.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused($isNameFocused)
                            .onSubmit { isNameFocused = false }
                            .accessibilityLabel("양파카 이름")
                            .accessibilityIdentifier("ut-pet-name")
                        Image(systemName: "pencil").accessibilityHidden(true)
                    }
                    .foregroundStyle(Colors.Text.primary)
                    .padding(18)
                    .background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: 320)
                }
                .padding(.horizontal, 24)
                .padding(.top, 28)
            }
            .scrollDismissesKeyboard(.interactively)
            .frame(maxHeight: isNameFocused ? .infinity : 230)
            Spacer(minLength: 12)
            Button(action: finish) {
                Text("이 이름으로 할게요")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundStyle(.white)
                    .background(Colors.Text.primary, in: Capsule())
                    .contentShape(Capsule())
                    .opacity(canContinue ? 1 : 0.45)
            }
            .buttonStyle(.plain)
            .disabled(!canContinue)
            .accessibilityIdentifier("ut-confirm-pet-name")
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .opacity(isReady ? 1 : 0)
        .allowsHitTesting(isReady)
        .accessibilityHidden(!isReady)
        .animation(.easeOut(duration: reduceMotion ? 0.15 : 0.6), value: isReady)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            OnboardingCharacterView(progress: OnboardingProgress(), approachElapsed: elapsed, onReady: { isCharacterReady = true })
                .allowsHitTesting(false)
                .ignoresSafeArea()
                .ignoresSafeArea(.keyboard)
                .background {
                    LinearGradient(colors: [Colors.Orange.start, Colors.Orange.end], startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                }
        }
        .preferredColorScheme(.light)
        .overlay(alignment: .topLeading) {
            OnboardingBackButton(identifier: "pet-naming-back", action: onBack)
                .padding(.leading, 16).padding(.top, 10)
        }
        .onAppear { draftName = AppPreferences.normalizedPetName(petName) }
        .task(id: canAnimate) {
            guard canAnimate else { return }
            let clock = ContinuousClock()
            var previous = clock.now
            while !Task.isCancelled && !isReady {
                do { try await Task.sleep(for: .milliseconds(33)) } catch { return }
                let now = clock.now
                let delta = previous.duration(to: now)
                previous = now
                elapsed += min(0.1, Double(delta.components.seconds) + Double(delta.components.attoseconds) / 1e18)
            }
        }
    }

    private func finish() {
        guard canContinue else { return }
        hasFinished = true
        petName = AppPreferences.normalizedPetName(draftName)
        isNameFocused = false
        onFinished()
    }
}

#Preview {
    PetNamingView(onFinished: {})
        .environmentObject(CharacterAssetStore())
}
