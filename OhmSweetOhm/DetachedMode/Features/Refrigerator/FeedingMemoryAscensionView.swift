import SwiftUI

/// One transient memory per successfully consumed snack; it never changes inventory.
struct FeedingMemoryAscensionView: View {
    let seed: Seed
    var onFinished: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt: Date?

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
                let elapsed = max(0, context.date.timeIntervalSince(startedAt ?? context.date))
                let progress = min(1, elapsed / 4.5)
                let phase = Double(seed.id.uuid.0) / 255 * .pi * 2
                let sway = reduceMotion ? 0 : sin(elapsed * 2.5 + phase) * 26
                let rise = reduceMotion ? 0 : progress * geometry.size.height * 0.28
                let opacity = reduceMotion ? 0.85 : min(1, progress / 0.10) * min(1, (1 - progress) / 0.36) * 0.85

                VStack(spacing: 12) {
                    Text(FeedingMemoryContent.text(for: seed))
                        .font(Fonts.evidence(size: 21))
                        .foregroundStyle(Colors.Text.secondary)
                        .multilineTextAlignment(.center)
                        .textRenderer(MemoryWaveTextRenderer(time: elapsed, amplitude: reduceMotion ? 0 : 4))
                        .padding(.vertical, 8)
                        .frame(maxWidth: min(320, geometry.size.width * 0.82))

                    Image(FeedingMemoryContent.artwork(for: seed.emotion))
                        .resizable()
                        .scaledToFit()
                        .frame(width: min(260, geometry.size.width * 0.68))
                        .accessibilityHidden(true)
                }
                .opacity(opacity)
                .rotationEffect(.degrees(reduceMotion ? 0 : sin(elapsed * 2) * 4))
                .position(x: geometry.size.width * 0.36 + sway,
                          y: geometry.size.height * 0.38 - rise)
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("함께한 기억: \(FeedingMemoryContent.text(for: seed))")
        .task {
            startedAt = .now
            do {
                try await Task.sleep(for: .seconds(reduceMotion ? 2 : 4.5))
            } catch {
                // Don't replay an interrupted animation when returning from another screen.
                onFinished()
                return
            }
            onFinished()
        }
    }
}

/// Offset individual glyphs along a traveling sine wave while preserving line wrapping.
private struct MemoryWaveTextRenderer: TextRenderer {
    let time: Double
    let amplitude: Double

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var index = 0
        for line in layout {
            for run in line {
                for glyph in run {
                    var layer = context
                    layer.translateBy(x: 0, y: sin(time * 4 - Double(index) * 0.45) * amplitude)
                    layer.draw(glyph)
                    index += 1
                }
            }
        }
    }
}
