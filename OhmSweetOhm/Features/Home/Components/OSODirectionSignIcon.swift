import SwiftUI

struct OSODirectionSignIcon: View {
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height

            ZStack {
                Capsule()
                    .fill(.primary)
                    .frame(width: width * 0.13, height: height * 0.72)
                    .offset(y: height * 0.15)

                signBoard(
                    direction: .right,
                    width: width * 0.88,
                    height: height * 0.28
                )
                .offset(x: width * 0.03, y: -height * 0.23)

                signBoard(
                    direction: .left,
                    width: width * 0.78,
                    height: height * 0.25
                )
                .offset(x: -width * 0.08, y: height * 0.11)
            }
        }
        .frame(width: 38, height: 38)
        .accessibilityHidden(true)
    }

    private func signBoard(
        direction: OSOSignBoardDirection,
        width: CGFloat,
        height: CGFloat
    ) -> some View {
        OSOSignBoardShape(direction: direction)
            .fill(.primary)
            .frame(width: width, height: height)
            .overlay {
                VStack(spacing: 2) {
                    Capsule()
                        .frame(width: width * 0.42, height: 1.5)
                    Capsule()
                        .frame(width: width * 0.30, height: 1.5)
                }
                .foregroundStyle(.background.opacity(0.9))
                .offset(x: direction == .right ? -width * 0.06 : width * 0.06)
            }
    }
}

private enum OSOSignBoardDirection {
    case left
    case right
}

private struct OSOSignBoardShape: Shape {
    let direction: OSOSignBoardDirection

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let pointWidth = rect.width * 0.18

        switch direction {
        case .right:
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: rect.maxX - pointWidth, y: 0))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX - pointWidth, y: rect.maxY))
            path.addLine(to: CGPoint(x: 0, y: rect.maxY))
        case .left:
            path.move(to: CGPoint(x: pointWidth, y: 0))
            path.addLine(to: CGPoint(x: rect.maxX, y: 0))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: pointWidth, y: rect.maxY))
            path.addLine(to: CGPoint(x: 0, y: rect.midY))
        }

        path.closeSubpath()
        return path
    }
}
