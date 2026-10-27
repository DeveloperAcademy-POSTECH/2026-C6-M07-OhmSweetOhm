import AppKit
import SwiftUI

@main struct RenderListeningEyes {
    @MainActor static func main() throws {
        let intents: [OSOListeningIntent] = [.listen, .celebrate, .concern, .surprise]
        let content = VStack(spacing: 18) {
            ForEach(0 ..< 2) { row in
                HStack(spacing: 18) {
                    ForEach(0 ..< 2) { column in
                        let intent = intents[row * 2 + column]
                        VStack(alignment: .leading, spacing: 8) {
                            Text(intent.rawValue).font(.system(size: 18)).foregroundStyle(.white)
                            YangpacaEyesView(emotion: .idle, attentionWeight: 1,
                                             listeningIntent: intent, listeningWeight: intent == .listen ? 0 : 0.4)
                                .frame(width: 437, height: 201).background(.black)
                        }
                    }
                }
            }
        }.padding(20).background(Color(white: 0.18))
        let renderer = ImageRenderer(content: content)
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            fatalError("Could not render listening eyes")
        }
        let path = CommandLine.arguments.dropFirst().first ?? "/tmp/oso-listening-eyes.png"
        try png.write(to: URL(fileURLWithPath: path))
        print("Rendered \(path)")
    }
}
