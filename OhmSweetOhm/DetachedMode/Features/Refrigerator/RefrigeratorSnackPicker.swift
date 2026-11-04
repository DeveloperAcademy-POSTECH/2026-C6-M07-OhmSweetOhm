import SwiftUI

struct RefrigeratorSnackPicker: View {
    @EnvironmentObject private var seedStore: SeedStore
    @Binding var selectedSeedID: UUID?
    var onExpand: () -> Void
    var onFeed: (UUID) -> Bool
    var onDrop: (UUID, CGPoint) -> Bool
    private let snackOrder: [SnackKind] = [.carrot, .onion, .hay]

    var body: some View {
        VStack(spacing: 18) {
            Button(action: onExpand) {
                Capsule()
                    .fill(.gray.opacity(0.3))
                    .frame(width: 68, height: 6)
                    .frame(width: 120, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                DragGesture(minimumDistance: 10)
                    .onEnded { value in
                        if value.translation.height < -24 { onExpand() }
                    }
            )
            .accessibilityLabel("냉장고 자세히 보기")
            .accessibilityHint("위로 쓸어 올리거나 두 번 탭해서 간식 창고를 열어요")
            .accessibilityIdentifier("refrigerator-expand-handle")

            Text("냉장고에서 간식을 선택해보세요")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Colors.Text.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 14) {
                ForEach(snackOrder, id: \.self) { snack in
                    let available = seedStore.availableSeeds.filter { $0.snack == snack }
                    // Retain the chosen memory; otherwise offer the oldest of this kind.
                    let seed = available.first { $0.id == selectedSeedID } ?? available.first
                    Button {
                        selectedSeedID = seed?.id
                    } label: {
                        snackCell(snack, seed: seed, count: available.count)
                    }
                    .buttonStyle(.plain)
                    .disabled(seed == nil)
                    .accessibilityLabel(snack.title)
                    .accessibilityValue("\(available.count)개")
                    .accessibilityAction(named: "양파카에게 주기") {
                        if let seed { _ = onFeed(seed.id) }
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 12)

            if let error = seedStore.storageError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Colors.Text.accent)
                    .padding(.horizontal, 18)
            }
            Spacer(minLength: 8)
        }
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 44, topTrailingRadius: 44)
                .fill(Colors.hintBackground)
                .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    private func snackCell(_ snack: SnackKind, seed: Seed?, count: Int) -> some View {
        Group {
            if let seed {
                SelectedFeedingSnack(seed: seed,
                                     onFeed: { _ = onFeed(seed.id) },
                                     onDrop: { onDrop(seed.id, $0) },
                                     imageSize: 88, minimumPressDuration: 0.2)
            } else {
                snackImage(snack).opacity(0.3)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 88)
        .overlay(alignment: .bottomTrailing) {
            SnackCountBadge(count: count)
                .offset(x: 2, y: 6)
                .allowsHitTesting(false)
        }
    }

    private func snackImage(_ snack: SnackKind) -> some View {
        Image(snack.assetName)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(height: 88)
            .accessibilityHidden(true)
    }
}

private struct SnackCountBadge: View {
    let count: Int

    var body: some View {
        ZStack {
            ForEach(0..<8) { index in
                let angle = Double(index) * .pi / 4
                Text("x\(count)")
                    .foregroundStyle(Colors.Orange.main)
                    .offset(x: cos(angle) * 2, y: sin(angle) * 2)
            }
            Text("x\(count)").foregroundStyle(.white)
        }
        .font(.system(size: 20, weight: .heavy, design: .rounded))
        .accessibilityHidden(true)
    }
}
