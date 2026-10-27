import SwiftUI
import AppKit

/// Compile on macOS with the production eye renderer, without DEBUG previews.
@main
struct RenderEyeExpressions {
    private static let rows: [[OSOEmotion]] = [
        [.idle, .greeting, .expectation, .happy, .questioned, .surprised],
        [.disappointed, .angry, .dizzy, .closedDownFast, .closedDownSlow, .closedUp]
    ]

    @MainActor static func main() throws {
        let content = VStack(spacing: 24) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: 12) {
                    ForEach(rows[row], id: \.rawValue) { emotion in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(emotion.modelName).font(.system(size: 17)).foregroundStyle(.white)
                            YangpacaEyesView(emotion: emotion)
                                .frame(width: 290, height: 134)
                                .background(.black, in: RoundedRectangle(cornerRadius: 18))
                        }
                    }
                }
            }
        }.padding(24).background(Color(white: 0.24))
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            fatalError("Could not render expressions")
        }
        let path = CommandLine.arguments.dropFirst().first ?? "/tmp/oso-eye-expressions.png"
        try png.write(to: URL(fileURLWithPath: path))
        print("Rendered \(path)")
    }
}
