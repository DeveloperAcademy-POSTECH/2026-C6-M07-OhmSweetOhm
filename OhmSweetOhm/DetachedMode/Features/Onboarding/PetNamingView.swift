import SwiftUI

struct PetNamingView: View {
    var onFinished: () -> Void
    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @State private var draftName = ""
    @State private var hasFinished = false
    @FocusState private var isNameFocused: Bool

    private var canContinue: Bool {
        !draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hasFinished
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("앞으로 당신의 이야기에 귀 기울일\n양파카를 뭐라고 부를까요?")
                    .font(.system(size: 23, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.top, 28)

                Image("OnboardingCharacter")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 270)
                    .accessibilityHidden(true)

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
                    Image(systemName: "pencil")
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Colors.Text.primary)
                .padding(18)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .frame(maxWidth: 320)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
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
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .background {
            LinearGradient(colors: [Colors.Orange.start, Colors.Orange.end], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .preferredColorScheme(.light)
        .onAppear { draftName = AppPreferences.normalizedPetName(petName) }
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
}
