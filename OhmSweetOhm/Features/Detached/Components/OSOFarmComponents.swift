import SwiftUI
import UIKit

enum OSOFarmStyle {
    static let orange = Color(red: 1, green: 0.43, blue: 0.08)
    static let ink = Color(red: 0.27, green: 0.20, blue: 0.15)
    static let secondary = Color(red: 0.62, green: 0.48, blue: 0.36)
    static let cream = Color(red: 1, green: 0.96, blue: 0.90)
    static let green = Color(red: 0.20, green: 0.57, blue: 0.25)
}

struct OSOFarmPrimaryButton: View {
    let title: String
    var systemImage = "leaf.fill"
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(.body, design: .rounded, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(.white)
                .background(disabled ? Color.gray.opacity(0.45) : OSOFarmStyle.orange, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

struct OSOFarmProgress: View {
    let value: Double
    var tint = OSOFarmStyle.green
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(OSOFarmStyle.ink.opacity(0.10))
                Capsule().fill(tint).frame(width: geometry.size.width * min(1, max(0, value)))
            }
        }
        .frame(height: 11)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("진행률")
        .accessibilityValue("\(Int(value * 100))퍼센트")
    }
}

struct OSOFarmBadge: View {
    let title: String
    var green = false
    var body: some View {
        Text(title)
            .font(.caption.weight(.bold))
            .foregroundStyle(green ? OSOFarmStyle.green : Color(red: 0.72, green: 0.32, blue: 0.03))
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(green ? Color.green.opacity(0.10) : Color.orange.opacity(0.14), in: Capsule())
    }
}

struct OSOFarmNote: View {
    let text: String
    var body: some View {
        Text(text).font(.subheadline).lineSpacing(4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(15)
            .background(OSOFarmStyle.cream, in: RoundedRectangle(cornerRadius: 19))
    }
}

struct OSOFarmRow<Accessory: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let accessory: () -> Accessory
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.body.weight(.bold))
                Text(subtitle).font(.caption).foregroundStyle(OSOFarmStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            accessory().foregroundStyle(OSOFarmStyle.secondary)
        }
        .frame(minHeight: 48)
        .padding(16)
        .background(.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 20))
    }
}

/// Shared, unchanged artwork for both dock icons and depth-tested farm planes.
enum OSOFarmSprites {
    struct Sprite {
        let image: UIImage
        let footprint: CGRect
    }
    // Measured opaque tray boundaries in source pixels; these do not include the leaves.
    static let empty: Sprite? = {
        guard let source = UIImage(named: "FarmEmptyPlot"), let pixels = source.cgImage else { return nil }
        return Sprite(image: UIImage(cgImage: pixels), footprint: CGRect(x: 56, y: 382, width: 1143, height: 696))
    }()
    static let tiles: [Sprite] = {
        guard let sheet = UIImage(named: "FarmCropStages")?.cgImage else { return [] }
        let width = sheet.width / 3
        let footprints = [
            CGRect(x: 115, y: 310, width: 538, height: 281),
            CGRect(x: 88, y: 326, width: 552, height: 272),
            CGRect(x: 87, y: 330, width: 552, height: 269)
        ]
        return (0..<3).compactMap { index in
            guard let tile = sheet.cropping(to: CGRect(x: index * width, y: 0, width: width, height: sheet.height)) else { return nil }
            return Sprite(image: UIImage(cgImage: tile), footprint: footprints[index])
        }
    }()

    static func sprite(stage: Int) -> Sprite? {
        let index = min(2, max(0, stage))
        return stage < 0 ? empty : (tiles.indices.contains(index) ? tiles[index] : nil)
    }
}

/// Align the soil footprint, not the full transparent image (which includes growing leaves).
struct OSOGrassTile: View {
    var stage: Int

    var body: some View {
        GeometryReader { geometry in
            let sprite = OSOFarmSprites.sprite(stage: stage)
            if let sprite {
                let scaleX = geometry.size.width * 0.80 / sprite.footprint.width
                let scaleY = geometry.size.width * 0.41 / sprite.footprint.height
                Image(uiImage: sprite.image)
                    .resizable()
                    .frame(width: sprite.image.size.width * scaleX, height: sprite.image.size.height * scaleY)
                    .position(
                        x: geometry.size.width / 2 + (sprite.image.size.width / 2 - sprite.footprint.midX) * scaleX,
                        y: geometry.size.height / 2 + geometry.size.width * 0.08
                            + (sprite.image.size.height / 2 - sprite.footprint.midY) * scaleY)
            } else {
                Image(systemName: "leaf.fill").foregroundStyle(OSOFarmStyle.green)
            }
        }
        .accessibilityHidden(true)
    }
}

struct OSOHayStack: View {
    let quantity: Int
    var spoiledQuantity: Int = 0
    var body: some View {
        OSOHayStorageView(quantity: quantity, spoiledQuantity: spoiledQuantity)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(quantity == 0 ? "빈 먹이대" : "건초 \(quantity)개, 상한 건초 \(spoiledQuantity)개")
    }
}

struct OSOHayIcon: View {
    var body: some View {
        Image("HayBaleReference").resizable().scaledToFit()
            .aspectRatio(1.22, contentMode: .fit)
            .shadow(color: .brown.opacity(0.14), radius: 2, y: 3)
            .accessibilityHidden(true)
    }
}
