import ActivityKit
import Foundation

enum OSOWalkActivityMaterial: String, Codable, Hashable {
    case sand
    case stone
    case water
    case branch
}

struct OSOWalkActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let distanceCentimeters: Int
        let isItemDiscoveryPresented: Bool
        let latestDiscoveredItemName: String?
        let latestDiscoveredMaterial: OSOWalkActivityMaterial?
        let discoveredMaterials: [OSOWalkActivityMaterial]

        init(
            distanceCentimeters: Int,
            isItemDiscoveryPresented: Bool = false,
            latestDiscoveredItemName: String? = nil,
            latestDiscoveredMaterial: OSOWalkActivityMaterial? = nil,
            discoveredMaterials: [OSOWalkActivityMaterial] = []
        ) {
            self.distanceCentimeters = distanceCentimeters
            self.isItemDiscoveryPresented = isItemDiscoveryPresented
            self.latestDiscoveredItemName = latestDiscoveredItemName
            self.latestDiscoveredMaterial = latestDiscoveredMaterial
            self.discoveredMaterials = discoveredMaterials
        }

        var itemDiscoveryMessage: String {
            let itemName = latestDiscoveredItemName ?? "새로운 아이템"
            return "\(itemName)\(objectParticle(for: itemName)) 발견했어요"
        }

        var formattedDistance: String {
            guard distanceCentimeters >= 100 else {
                return "\(distanceCentimeters)cm"
            }

            if distanceCentimeters.isMultiple(of: 100) {
                return "\(distanceCentimeters / 100)m"
            }

            return String(
                format: "%.1fm",
                Double(distanceCentimeters) / 100
            )
        }

        private func objectParticle(for word: String) -> String {
            guard let lastScalar = word.unicodeScalars.last else {
                return "를"
            }

            let hangulOffset = Int(lastScalar.value) - 0xAC00
            guard (0..<11_172).contains(hangulOffset) else {
                return "를"
            }

            return hangulOffset.isMultiple(of: 28) ? "를" : "을"
        }
    }

    let startedAt: Date
}
