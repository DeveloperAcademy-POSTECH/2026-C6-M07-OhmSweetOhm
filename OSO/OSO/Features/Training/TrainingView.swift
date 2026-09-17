import SwiftUI

enum TrainingPalette {
    static let sky = Color(red: 0.69, green: 0.88, blue: 0.95)
    static let grass = Color(red: 0.82, green: 0.93, blue: 0.73)
    static let cream = Color(red: 1.00, green: 0.97, blue: 0.82)
    static let ink = Color(red: 0.18, green: 0.26, blue: 0.20)
    static let leaf = Color(red: 0.31, green: 0.62, blue: 0.34)
    static let coral = Color(red: 0.94, green: 0.48, blue: 0.35)
    static let yellow = Color(red: 0.99, green: 0.82, blue: 0.34)
    static let aqua = Color(red: 0.22, green: 0.72, blue: 0.69)
}

struct TrainingView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var intimacyManager: IntimacyManager
    @State private var unlockPresentation: PetUnlockPresentation?

    var body: some View {
        ZStack {
            NavigationStack {
                ZStack {
                    LinearGradient(
                        colors: [TrainingPalette.sky, TrainingPalette.grass],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()

                    ScrollView {
                        VStack(spacing: 18) {
                            header
                            intimacyPanel
                            trainingCards
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 10)
                        .padding(.bottom, 36)
                    }
                }
                .toolbar(.hidden, for: .navigationBar)
            }

            if let unlockPresentation {
                UnlockCelebrationView(unlock: unlockPresentation) {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) {
                        self.unlockPresentation = nil
                    }
                }
                .transition(.scale(scale: 0.78).combined(with: .opacity))
                .zIndex(10)
            }
        }
        .fontDesign(.rounded)
        .onAppear(perform: presentPendingUnlockIfNeeded)
        .onChange(of: intimacyManager.currentIntimacyLevel) {
            presentPendingUnlockIfNeeded()
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.76), value: unlockPresentation)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("BONDING")
                    .font(.largeTitle.weight(.black))
                    .foregroundStyle(TrainingPalette.ink)

                Text("오소의 마음을 살피며 더 가까워져요")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TrainingPalette.ink.opacity(0.7))
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .black))
                    .frame(width: 44, height: 44)
                    .background(TrainingPalette.cream, in: Circle())
                    .overlay { Circle().stroke(.white.opacity(0.9), lineWidth: 2) }
                    .shadow(color: TrainingPalette.ink.opacity(0.16), radius: 0, y: 4)
            }
            .buttonStyle(.plain)
            .foregroundStyle(TrainingPalette.leaf)
            .accessibilityLabel("훈련 닫기")
        }
    }

    private var intimacyPanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Label("우리 사이", systemImage: "heart.fill")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(TrainingPalette.coral)

                Spacer()

                Text("Lv.\(intimacyManager.currentIntimacyLevel.rawValue) \(intimacyManager.currentIntimacyLevel.title)")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(TrainingPalette.ink)
            }

            ProgressView(value: intimacyManager.progressToNextLevel)
                .tint(TrainingPalette.coral)
                .scaleEffect(x: 1, y: 1.7, anchor: .center)

            HStack {
                Text(bondingProgressMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TrainingPalette.ink.opacity(0.68))

                Spacer()

                Image(systemName: "heart.text.square.fill")
                    .font(.headline.weight(.black))
                    .foregroundStyle(TrainingPalette.leaf)
            }
        }
        .padding(18)
        .trainingPanel()
    }

    private var trainingCards: some View {
        VStack(spacing: 14) {
            NavigationLink {
                WalkView()
            } label: {
                TrainingCard(
                    title: "산책하기",
                    englishTitle: "WALK",
                    subtitle: "화면을 내려놓고 나란히 걷는 시간",
                    symbol: "figure.walk",
                    tint: TrainingPalette.aqua
                ) {
                    TrainingStageRow(
                        symbol: "checkmark.circle.fill",
                        title: "손을 내밀어 출발",
                        detail: "길게 눌러 오소의 마음을 기다려요",
                        isLocked: false
                    )
                }
            }

            NavigationLink {
                ButtPatTrainingView()
            } label: {
                TrainingCard(
                    title: "궁디팡팡",
                    englishTitle: "BUTT PAT",
                    subtitle: "손길의 속도를 맞추며 반응 살피기",
                    symbol: "hand.tap.fill",
                    tint: TrainingPalette.coral
                ) {
                    TrainingStageRow(
                        symbol: "checkmark.circle.fill",
                        title: intimacyManager.isUnlocked(.buttPatLevel2) ? "손길에 몸을 기대요" : "새로운 반응",
                        detail: intimacyManager.isUnlocked(.buttPatLevel2)
                            ? "천천히 쓰다듬을 때 편안해해요"
                            : "친밀도 30에서 해금",
                        isLocked: !intimacyManager.isUnlocked(.buttPatLevel2)
                    )

                    TrainingStageRow(
                        symbol: "lock.fill",
                        title: intimacyManager.isUnlocked(.buttPatLevel3) ? "신나게 표현해요" : "???",
                        detail: intimacyManager.unlockDescription(for: .buttPatLevel3),
                        isLocked: !intimacyManager.isUnlocked(.buttPatLevel3)
                    )
                }
            }

            NavigationLink {
                CuteTrickTrainingView()
            } label: {
                TrainingCard(
                    title: "예쁜짓",
                    englishTitle: "CUTE TRICK",
                    subtitle: "몸짓으로 신호를 보내고 기다리기",
                    symbol: "sparkles",
                    tint: TrainingPalette.yellow
                ) {
                    TrainingStageRow(
                        symbol: "checkmark.circle.fill",
                        title: "몸짓으로 인사하기",
                        detail: "좌우로 손을 움직여 신호를 보내요",
                        isLocked: false
                    )

                    TrainingStageRow(
                        symbol: "lock.fill",
                        title: intimacyManager.isUnlocked(.cuteTrickSpin) ? "빙글 돌기" : "빙글 돌기",
                        detail: intimacyManager.unlockDescription(for: .cuteTrickSpin),
                        isLocked: !intimacyManager.isUnlocked(.cuteTrickSpin)
                    )

                    TrainingStageRow(
                        symbol: "lock.fill",
                        title: intimacyManager.isUnlocked(.cuteTrickSpecial) ? "특별한 애정 표현" : "???",
                        detail: intimacyManager.unlockDescription(for: .cuteTrickSpecial),
                        isLocked: !intimacyManager.isUnlocked(.cuteTrickSpecial)
                    )
                }
            }
        }
    }

    private func presentPendingUnlockIfNeeded() {
        guard unlockPresentation == nil else { return }
        unlockPresentation = intimacyManager.consumePendingUnlockPresentation()
    }

    private var bondingProgressMessage: String {
        let progress = intimacyManager.progressToNextLevel
        return switch progress {
        case ..<0.34: "오소가 당신을 천천히 알아가는 중이에요"
        case ..<0.75: "당신 곁에서 조금씩 편안해지고 있어요"
        default: "곧 오소가 새로운 마음을 보여줄 것 같아요"
        }
    }
}

private struct UnlockCelebrationView: View {
    let unlock: PetUnlockPresentation
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.38)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(TrainingPalette.yellow)
                        .frame(width: 98, height: 98)
                    Image("ButtPatSheep")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 86, height: 86)
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "sparkles")
                        .font(.title.weight(.black))
                        .foregroundStyle(TrainingPalette.coral)
                        .offset(x: 12, y: -7)
                }

                VStack(spacing: 5) {
                    Text("INTIMACY Lv.\(unlock.level.rawValue)")
                        .font(.caption.weight(.black))
                        .foregroundStyle(TrainingPalette.leaf)
                    Text(unlock.title)
                        .font(.title2.weight(.black))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(TrainingPalette.ink)
                }

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(unlock.unlockedItems, id: \.self) { item in
                        Label(item, systemImage: "checkmark.seal.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(TrainingPalette.ink)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 20))

                Button(action: onClose) {
                    Text("만나러 가기")
                        .font(.headline.weight(.black))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(TrainingPalette.leaf, in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(0.9), lineWidth: 3) }
                .shadow(color: TrainingPalette.ink.opacity(0.2), radius: 0, y: 5)
            }
            .padding(24)
            .trainingPanel()
            .padding(.horizontal, 28)
        }
        .accessibilityAddTraits(.isModal)
    }
}

private struct TrainingCard<Content: View>: View {
    let title: String
    let englishTitle: String
    let subtitle: String
    let symbol: String
    let tint: Color
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 13) {
                Image(systemName: symbol)
                    .font(.system(size: 23, weight: .black))
                    .foregroundStyle(TrainingPalette.ink)
                    .frame(width: 54, height: 54)
                    .background(tint, in: Circle())
                    .overlay { Circle().stroke(.white.opacity(0.8), lineWidth: 2) }

                VStack(alignment: .leading, spacing: 2) {
                    Text(englishTitle)
                        .font(.caption2.weight(.black))
                        .foregroundStyle(TrainingPalette.ink.opacity(0.55))

                    Text(title)
                        .font(.title3.weight(.black))
                        .foregroundStyle(TrainingPalette.ink)

                    Text(subtitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(TrainingPalette.ink.opacity(0.67))
                }

                Spacer()

                Image(systemName: "chevron.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(TrainingPalette.leaf)
            }

            VStack(spacing: 9) {
                content
            }
        }
        .padding(17)
        .trainingPanel()
    }
}

private struct TrainingStageRow: View {
    let symbol: String
    let title: String
    let detail: String
    let isLocked: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isLocked ? "lock.fill" : symbol)
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(isLocked ? TrainingPalette.ink.opacity(0.42) : TrainingPalette.leaf)
                .frame(width: 28, height: 28)
                .background(.white.opacity(0.58), in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                Text(detail)
                    .font(.caption2.weight(.semibold))
                    .opacity(0.65)
            }
            .foregroundStyle(TrainingPalette.ink)

            Spacer()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(.white.opacity(isLocked ? 0.35 : 0.55), in: Capsule())
    }
}

private struct TrainingPlaceholderView: View {
    let title: String
    let message: String
    let symbol: String

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [TrainingPalette.sky, TrainingPalette.grass],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                Image(systemName: symbol)
                    .font(.system(size: 52, weight: .black))
                    .foregroundStyle(TrainingPalette.leaf)
                Text(title)
                    .font(.largeTitle.weight(.black))
                Text(message)
                    .font(.headline.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(TrainingPalette.ink.opacity(0.7))
            }
            .foregroundStyle(TrainingPalette.ink)
            .padding(28)
            .trainingPanel()
            .padding(24)
        }
        .fontDesign(.rounded)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension View {
    func trainingPanel() -> some View {
        background {
            UnevenRoundedRectangle(
                cornerRadii: .init(
                    topLeading: 30,
                    bottomLeading: 25,
                    bottomTrailing: 34,
                    topTrailing: 23
                ),
                style: .continuous
            )
            .fill(TrainingPalette.cream)
            .shadow(color: TrainingPalette.ink.opacity(0.15), radius: 0, y: 5)
        }
        .overlay {
            UnevenRoundedRectangle(
                cornerRadii: .init(
                    topLeading: 30,
                    bottomLeading: 25,
                    bottomTrailing: 34,
                    topTrailing: 23
                ),
                style: .continuous
            )
            .stroke(.white.opacity(0.82), lineWidth: 3)
        }
    }
}
