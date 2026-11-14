import SwiftUI

/// All home bubble variants share this placement, including return and wish guides.
struct HomeSpeechBubblePlacement<Content: View>: View {
    let size: CGSize
    @ViewBuilder let content: (CGFloat) -> Content

    private var isLandscape: Bool { size.width > size.height }
    private var width: CGFloat {
        isLandscape ? min(size.width * 0.31, 360) : min(size.width * 0.78, 343)
    }
    private var center: CGPoint {
        isLandscape
            ? CGPoint(x: size.width * 0.80, y: size.height * 0.31)
            : CGPoint(x: size.width * 0.53 + 10 , y: size.height * 0.49 + 30)
    }

    var body: some View {
        content(width)
            .frame(width: width)
            .position(center)
    }
}

/// Home wishes and saved memories share the artwork's actual aspect ratio
/// and the same text area above its tail.
struct HomeSpeechBubbleLayout: View {
    let title: String
    let message: String
    var maximumLines = 3
    var showsNextIndicator = false

    var body: some View {
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    Image("HomeSpeechBubble").resizable()
                        .frame(width: geo.size.width, height: geo.size.height)
                    Text(title)
                        .font(.system(size: geo.size.width * 0.045, weight: .bold, design: .default))
                        .foregroundStyle(.white)
                        .frame(width: geo.size.width * 127 / 313,
                               height: geo.size.width * 34 / 313)
                        .background(Color(red: 1, green: 0.45, blue: 0), in: Capsule())
                        .offset(x: geo.size.width * 0.065, y: -geo.size.width * 0.022)
                    Text(message)
                        .font(.system(size: geo.size.width * 0.045, weight: .bold, design: .default))
                        .lineLimit(maximumLines)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(geo.size.width * 0.015)
                        .minimumScaleFactor(0.85)
                        .frame(width: geo.size.width * 0.76, height: geo.size.height * 0.40, alignment: .topLeading)
                        .offset(x: geo.size.width * 0.12, y: geo.size.height * 0.22)
                    if showsNextIndicator {
                        Image(systemName: "play.fill")
                            .font(.system(size: geo.size.width * 17 / 313))
                            .foregroundStyle(Colors.Orange.main)
                            .position(x: geo.size.width * 0.87, y: geo.size.height * 0.59)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .aspectRatio(313.0 / 190, contentMode: .fit)
    }
}
