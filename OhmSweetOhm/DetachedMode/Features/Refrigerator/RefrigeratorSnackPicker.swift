import SwiftUI
import UIKit

struct RefrigeratorSnackPicker: View {
    @EnvironmentObject private var seedStore: SeedStore
    @Binding var selectedSeedID: UUID?
    var onExpand: () -> Void
    var onFeed: (UUID) -> Bool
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
                    // Retain the chosen memory; otherwise offer the newest of this kind.
                    let seed = available.first { $0.id == selectedSeedID } ?? available.last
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
                snackImage(snack)
                    .contentShape(.dragPreview, SnackDragOutline(assetName: snack.assetName))
                    .draggable(seed.id.uuidString) {
                        snackImage(snack)
                            .frame(width: 88, height: 88)
                            .contentShape(.dragPreview, SnackDragOutline(assetName: snack.assetName))
                    }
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

/// The system's lifted preview follows the PNG alpha instead of its rectangular bounds.
private struct SnackDragOutline: Shape {
    let assetName: String

    private static let outlines: [String: Path] = {
        var outlines: [String: Path] = [:]
        for name in ["SnackCarrot", "SnackHay", "SnackOnion"] {
            guard let image = UIImage(named: name)?.cgImage else { continue }
            let size = 96
            var pixels = [UInt8](repeating: 0, count: size * size * 4)
            let path: Path? = pixels.withUnsafeMutableBytes { bytes in
                guard let context = CGContext(data: bytes.baseAddress, width: size, height: size,
                                              bitsPerComponent: 8, bytesPerRow: size * 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
                // Match scaledToFit, including the asset's transparent margins.
                let scale = min(CGFloat(size) / CGFloat(image.width), CGFloat(size) / CGFloat(image.height))
                let width = CGFloat(image.width) * scale
                let height = CGFloat(image.height) * scale
                context.translateBy(x: 0, y: CGFloat(size))
                context.scaleBy(x: 1, y: -1)
                context.draw(image, in: CGRect(x: (CGFloat(size) - width) / 2,
                                              y: (CGFloat(size) - height) / 2, width: width, height: height))
                let data = bytes.bindMemory(to: UInt8.self)
                var path = Path()
                for y in 0..<size {
                    var x = 0
                    while x < size {
                        guard data[(y * size + x) * 4 + 3] > 8 else { x += 1; continue }
                        let start = x
                        while x < size && data[(y * size + x) * 4 + 3] > 8 { x += 1 }
                        path.addRect(CGRect(x: CGFloat(start) / CGFloat(size), y: CGFloat(y) / CGFloat(size),
                                            width: CGFloat(x - start) / CGFloat(size), height: 1 / CGFloat(size)))
                    }
                }
                return path
            }
            outlines[name] = path
        }
        return outlines
    }()

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        return (Self.outlines[assetName] ?? Path()).applying(
            CGAffineTransform(scaleX: side, y: side)
                .concatenating(CGAffineTransform(translationX: rect.midX - side / 2,
                                               y: rect.midY - side / 2)))
    }
}
