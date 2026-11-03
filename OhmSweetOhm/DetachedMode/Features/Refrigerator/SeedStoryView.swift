import SwiftUI

/// Snack selection card presented over the archive without system sheet chrome.
struct SeedStoryView: View {
    let seed: Seed
    var usesSharedMemoryTitle = false
    var onClose: () -> Void
    var onFeed: () -> Void
    @EnvironmentObject private var seedStore: SeedStore
    @State private var draftUtterance = ""
    @FocusState private var isEditingUtterance: Bool

    private var isTestCarrot: Bool { seed.eventID == SeedStore.testCarrotEventID }

    private var isConsumed: Bool {
        seedStore.seeds.first(where: { $0.id == seed.id })?.consumedAt != nil
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(0.70)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)
                    .accessibilityHidden(true)

                card(height: min(geometry.size.height * 0.72, 650))
                    .frame(width: min(geometry.size.width - 56, 420))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        .accessibilityIdentifier("snack-selection-card")
        .onAppear {
            draftUtterance = seedStore.seeds.first(where: { $0.id == seed.id })?.utterance ?? seed.utterance ?? ""
        }
        .onChange(of: draftUtterance) { _, text in
            guard isTestCarrot else { return }
            seedStore.updateTestCarrotUtterance(seed.id, text: text)
        }
    }

    private func card(height: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                Image(seed.snack.assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(height: min(180, height * 0.28))
                    .shadow(color: .black.opacity(0.18), radius: 5, x: 0, y: 8)
                    .padding(.top, 40)
                    .accessibilityHidden(true)

                Text(isTestCarrot || usesSharedMemoryTitle ? "양파카와 공유한\n기억이 담긴 \(seed.snack.title)" : "\(harvestDate)에 수확한\n\(seed.snack.title)\(objectParticle) 줄까요?")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Colors.Text.onColor)
                    .multilineTextAlignment(.center)
                    .padding(.top, 24)
                    .padding(.horizontal, 12)

                Spacer(minLength: 20)

                Text(isTestCarrot || usesSharedMemoryTitle ? "양파카에게 한 이야기" : "그때 나눈 우리의 이야기")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Colors.Text.onColor)
                    .padding(.bottom, 12)

                HStack(spacing: 8) {
                    if isTestCarrot {
                        TextField("실제 발화 내용", text: $draftUtterance, axis: .vertical)
                            .font(Fonts.evidence(size: 18))
                            .foregroundStyle(Colors.Text.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .focused($isEditingUtterance)
                            .submitLabel(.done)
                            .onSubmit { isEditingUtterance = false }
                            .accessibilityLabel("실제 발화 내용 수정")
                            .accessibilityIdentifier("test-carrot-utterance")
                    } else {
                        Text(FeedingMemoryContent.text(for: seed))
                        .font(Fonts.evidence(size: 18))
                        .foregroundStyle(Colors.Text.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                    }
                    Image(FeedingMemoryContent.artwork(for: seed.emotion))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 48, height: 48)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(minHeight: 76)
                .background(Colors.speechBackground, in: RoundedRectangle(cornerRadius: 22))
                .padding(.bottom, 10)

                if let error = seedStore.storageError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(Colors.Text.onColor)
                        .padding(.bottom, 8)
                }

                Button(isConsumed ? "이미 먹은 간식이에요" : "이 간식 주기", action: onFeed)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Colors.Text.onColor)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Colors.Text.primary, in: Capsule())
                    .buttonStyle(.plain)
                    .disabled(isConsumed)
                    .opacity(isConsumed ? 0.55 : 1)
                    .accessibilityIdentifier("feed-selected-snack")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .frame(minHeight: height)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: height)
        .background {
            LinearGradient(colors: [Colors.Orange.start, Colors.Orange.end],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipShape(RoundedRectangle(cornerRadius: 34))
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Colors.Text.onColor)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("간식 선택 닫기")
            .padding(12)
        }
    }

    private var harvestDate: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일"
        return formatter.string(from: seed.occurredAt)
    }

    private var objectParticle: String { seed.snack == .carrot ? "을" : "를" }

}
