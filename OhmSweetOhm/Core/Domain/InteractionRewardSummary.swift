import Foundation

nonisolated struct InteractionSessionSnapshot {
    let seedIDs: Set<UUID>
    let consumedIDs: Set<UUID>

    init(seeds: [Seed]) {
        seedIDs = Set(seeds.map(\.id))
        consumedIDs = Set(seeds.filter { $0.consumedAt != nil }.map(\.id))
    }

    func summary(current seeds: [Seed]) -> InteractionRewardSummary {
        InteractionRewardSummary(
            earned: seeds.filter { !seedIDs.contains($0.id) },
            eaten: seeds.filter { $0.consumedAt != nil && !consumedIDs.contains($0.id) }
        )
    }
}

nonisolated struct InteractionRewardSummary: Identifiable {
    let id = UUID()
    let earned: [Seed]
    let eaten: [Seed]

    var displayedSnacks: [Seed] { eaten.isEmpty ? earned : eaten }
    func count(of snack: SnackKind) -> Int { displayedSnacks.filter { $0.snack == snack }.count }
}
