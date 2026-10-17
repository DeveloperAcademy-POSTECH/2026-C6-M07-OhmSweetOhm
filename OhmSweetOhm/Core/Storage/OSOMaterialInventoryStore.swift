import Combine
import Foundation

enum OSOWalkMaterial: String, CaseIterable, Codable, Hashable, Identifiable {
    case sand
    case stone
    case water
    case branch

    var id: Self { self }

    var displayName: String {
        switch self {
        case .sand:
            return "모래"
        case .stone:
            return "돌멩이"
        case .water:
            return "물"
        case .branch:
            return "나뭇가지"
        }
    }

    func collectionLabel(amount: Int) -> String {
        switch self {
        case .sand:
            return amount == 1 ? "모래 한 줌" : "모래 \(amount)줌"
        case .stone:
            return "돌멩이 \(amount)개"
        case .water:
            return amount == 1 ? "물 한 컵" : "물 \(amount)컵"
        case .branch:
            return "나뭇가지 \(amount)개"
        }
    }

}

struct OSOCollectedMaterial: Codable, Equatable, Identifiable {
    let material: OSOWalkMaterial
    let amount: Int

    var id: OSOWalkMaterial { material }
}

struct OSOWalkResult: Equatable {
    let duration: TimeInterval
    let materials: [OSOCollectedMaterial]

    var formattedDuration: String {
        let totalSeconds = max(0, Int(duration.rounded(.down)))
        return String(
            format: "%02d:%02d",
            totalSeconds / 60,
            totalSeconds % 60
        )
    }
}

@MainActor
final class OSOMaterialInventoryStore: ObservableObject {
    static let shared = OSOMaterialInventoryStore()

    @Published private(set) var totals: [OSOWalkMaterial: Int]

    private static let storageKey = "walk.material-inventory.v1"
    private static let ledgerKey = "walk.material-ledger.v2"
    private let userDefaults: UserDefaults
    private var appliedWalkIDs: [UUID] = []
    private struct Ledger: Codable {
        var materials: [OSOCollectedMaterial]
        var appliedWalkIDs: [UUID]
    }

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        let saved: [OSOCollectedMaterial]
        if let data = userDefaults.data(forKey: Self.ledgerKey),
           let ledger = try? JSONDecoder().decode(Ledger.self, from: data) {
            saved = ledger.materials
            appliedWalkIDs = ledger.appliedWalkIDs
        } else if let data = userDefaults.data(forKey: Self.storageKey),
                  let legacy = try? JSONDecoder().decode([OSOCollectedMaterial].self, from: data) {
            saved = legacy
        } else { saved = [] }
        totals = saved.reduce(into: [:]) { $0[$1.material, default: 0] += $1.amount }
    }

    func amount(for material: OSOWalkMaterial) -> Int {
        totals[material, default: 0]
    }

    func add(_ collectedMaterials: [OSOCollectedMaterial], walkID: UUID? = nil) {
        if let walkID, appliedWalkIDs.contains(walkID) { return }
        var updatedTotals = totals

        for item in collectedMaterials where item.amount > 0 {
            updatedTotals[item.material, default: 0] += item.amount
        }

        guard updatedTotals != totals || walkID != nil else { return }
        if let walkID { appliedWalkIDs.append(walkID) }
        totals = updatedTotals
        save(updatedTotals)
    }

    private func save(_ totals: [OSOWalkMaterial: Int]) {
        let snapshot: [OSOCollectedMaterial] = OSOWalkMaterial.allCases
            .compactMap { material in
                guard let amount = totals[material], amount > 0 else {
                    return nil
                }
                return OSOCollectedMaterial(material: material, amount: amount)
            }

        guard let data = try? JSONEncoder().encode(Ledger(materials: snapshot, appliedWalkIDs: appliedWalkIDs)) else { return }
        userDefaults.set(data, forKey: Self.ledgerKey)
    }
}
