import SwiftUI

struct PetCamSnackButton: View {
    @Binding var isInteractionActive: Bool

    @State private var isMenuPresented = false
    @State private var isDispensing = false
    @State private var flyingSnack: Snack?
    @State private var flightProgress = false

    var body: some View {
        ZStack {
            if isMenuPresented {
                ForEach(Snack.menuItems) { snack in
                    snackOptionButton(snack)
                        .offset(snack.menuOffset)
                        .transition(.scale(scale: 0.55).combined(with: .opacity))
                }
            }

            if let flyingSnack {
                Image(flyingSnack.assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 82, height: 82)
                    .shadow(
                        color: OSOColors.Orange.main.opacity(0.55),
                        radius: 15,
                        y: 7
                    )
                    .scaleEffect(flightProgress ? 1.45 : 0.9)
                    .offset(
                        x: flightProgress ? -145 : 0,
                        y: flightProgress ? -175 : 0
                    )
                    .opacity(flightProgress ? 0 : 1)
                    .allowsHitTesting(false)
                    .zIndex(3)
            }

            mainSnackButton
                .zIndex(2)
        }
        .frame(width: 90, height: 90)
        .animation(
            .spring(response: 0.32, dampingFraction: 0.78),
            value: isMenuPresented
        )
    }

    private var mainSnackButton: some View {
        Image(Snack.carrot.assetName)
            .resizable()
            .scaledToFit()
            .frame(width: 48, height: 48)
            .frame(width: 74, height: 74)
            .background(OSOColors.Background.icon, in: Circle())
            .overlay {
                Circle()
                    .stroke(
                        isMenuPresented
                            ? OSOColors.Orange.main
                            : .white.opacity(0.9),
                        lineWidth: isMenuPresented ? 3 : 1.5
                    )
            }
            .shadow(
                color: OSOColors.Orange.main.opacity(
                    isMenuPresented ? 0.58 : 0.30
                ),
                radius: isMenuPresented ? 20 : 14,
                y: 5
            )
            .opacity(isDispensing ? 0.2 : 1)
            .frame(width: 90, height: 90)
            .contentShape(Rectangle())
            .gesture(snackPresentationGesture)
            .allowsHitTesting(!isDispensing)
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(
                isMenuPresented ? "당근 간식 주기" : "간식 선택하기"
            )
            .accessibilityHint("누르거나 길게 눌러 간식 메뉴를 엽니다")
            .accessibilityAction {
                handleMainSnackAction()
            }
    }

    private var snackPresentationGesture: some Gesture {
        TapGesture()
            .exclusively(before: LongPressGesture(minimumDuration: 0.35))
            .onEnded { _ in
                handleMainSnackAction()
            }
    }

    private func snackOptionButton(_ snack: Snack) -> some View {
        Button {
            dispense(snack)
        } label: {
            Image(snack.assetName)
                .resizable()
                .scaledToFit()
                .frame(width: 48, height: 48)
                .frame(width: 74, height: 74)
                .background(OSOColors.Background.icon, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.9), lineWidth: 1.5)
                }
        }
        .buttonStyle(.plain)
        .frame(width: 90, height: 90)
        .contentShape(Rectangle())
        .accessibilityLabel("\(snack.name) 간식 주기")
    }

    private func handleMainSnackAction() {
        if isMenuPresented {
            dispense(.carrot)
        } else {
            isInteractionActive = true
            withAnimation {
                isMenuPresented = true
            }
        }
    }

    private func dispense(_ snack: Snack) {
        guard !isDispensing else { return }

        flyingSnack = snack
        flightProgress = false
        isDispensing = true
        withAnimation {
            isMenuPresented = false
        }

        Task { @MainActor in
            await Task.yield()
            withAnimation(.easeInOut(duration: 0.8)) {
                flightProgress = true
            }

            try? await Task.sleep(for: .milliseconds(850))
            flyingSnack = nil
            flightProgress = false
            isDispensing = false
            isInteractionActive = false
        }
    }
}

private extension PetCamSnackButton {
    enum Snack: String, CaseIterable, Identifiable {
        case carrot
        case apple
        case cucumber
        case banana
        case greens

        var id: Self { self }

        static let menuItems: [Self] = [
            .apple,
            .cucumber,
            .banana,
            .greens
        ]

        var name: String {
            switch self {
            case .carrot: "당근"
            case .apple: "사과"
            case .cucumber: "오이"
            case .banana: "바나나"
            case .greens: "채소"
            }
        }

        var assetName: String {
            switch self {
            case .carrot: "SnackCarrot"
            case .apple: "SnackApple"
            case .cucumber: "SnackCucumber"
            case .banana: "SnackBanana"
            case .greens: "SnackGreens"
            }
        }

        var menuOffset: CGSize {
            switch self {
            case .carrot:
                .zero
            case .apple:
                CGSize(width: 0, height: -150)
            case .cucumber:
                CGSize(width: -115, height: -82)
            case .banana:
                CGSize(width: -120, height: 68)
            case .greens:
                CGSize(width: 0, height: 145)
            }
        }
    }
}
