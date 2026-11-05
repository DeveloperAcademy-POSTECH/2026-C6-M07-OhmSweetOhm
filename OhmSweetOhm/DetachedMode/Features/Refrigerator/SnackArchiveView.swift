import SwiftUI

struct SnackArchiveView: View {
    var onPrepareFeeding: (UUID) -> Bool
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var seedStore: SeedStore
    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @State private var selectedSeed: Seed?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        VStack(spacing: 24) {
            Text("간식 창고")
                .font(.system(size: 21, weight: .bold))
                .foregroundStyle(Colors.Text.secondary)
                .padding(.top, 20)

            VStack(spacing: 0) {
                Text("\(AppPreferences.normalizedPetName(petName))에게 오늘은\n어떤 간식을 줄까요?")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Colors.Text.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 44)
                    .padding(.top, 48)

                if let error = seedStore.storageError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(Colors.Text.accent)
                        .padding(16)
                }

                if seedStore.availableSeeds.isEmpty {
                    ContentUnavailableView {
                        Label("지금은 남은 간식이 없어요", systemImage: "carrot")
                    } description: {
                        Text("먹은 간식은 정원의 칠판에서\n기록으로 다시 볼 수 있어요.")
                    }
                    .foregroundStyle(Colors.Text.secondary)
                } else {
                    storyHint
                        .padding(.top, 24)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)

                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 54) {
                            ForEach(seedStore.availableSeeds) { seed in
                                Button { selectedSeed = seed } label: {
                                    archiveCell(seed)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(seed.snack.title), \(monthAndDay(seed.occurredAt))")
                                .accessibilityHint(seed.id == seedStore.availableSeeds.first?.id ? "NFC로 다음에 먹을 간식이에요. 눌러서 저장된 이야기를 확인해요" : "눌러서 저장된 이야기를 확인해요")
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 4)
                        .padding(.bottom, 40)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(.regularMaterial, in: UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24))
            .overlay(alignment: .topTrailing) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 21, weight: .regular))
                        .foregroundStyle(.gray)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("간식 창고 닫기")
                .padding(10)
            }
            .padding(.horizontal, 16)
        }
        .background {
            GeometryReader { geometry in
                Image("Background")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .accessibilityHidden(true)
            }
            .ignoresSafeArea()
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .preferredColorScheme(.light)
        .accessibilityHidden(selectedSeed != nil)
        .overlay {
            if let selectedSeed {
                SeedStoryView(seed: selectedSeed, onClose: { self.selectedSeed = nil }, onFeed: {
                    guard onPrepareFeeding(selectedSeed.id) else { return }
                    self.selectedSeed = nil
                    dismiss()
                })
                .ignoresSafeArea()
            }
        }
        .accessibilityIdentifier("snack-archive-screen")
    }

    private var storyHint: some View {
        HStack {
            Spacer(minLength: 24)
            Text("간식을 누르면 안에 담긴\n우리의 이야기를 볼 수 있어요")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Colors.Text.secondary)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(Colors.hintBackground, in: RoundedRectangle(cornerRadius: 28))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrowtriangle.down.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Colors.hintBackground)
                        .offset(x: -24, y: 10)
                }
        }
    }

    private func archiveCell(_ seed: Seed) -> some View {
        VStack(spacing: 8) {
            Image(seed.snack.assetName)
                .resizable()
                .scaledToFit()
                .frame(height: 64)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            if seed.id == seedStore.availableSeeds.first?.id {
                Text("NFC 다음 간식")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Colors.Text.accent)
            }
            Text(monthAndDay(seed.occurredAt))
                .font(.system(size: 11))
                .foregroundStyle(Colors.Text.tertiary)
        }
        .contentShape(Rectangle())
    }

    private func monthAndDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM.dd"
        return formatter.string(from: date)
    }
}

#Preview {
    SnackArchiveView(onPrepareFeeding: { _ in true })
        .environmentObject(SeedStore())
}
