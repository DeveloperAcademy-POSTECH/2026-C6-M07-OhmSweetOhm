import SwiftUI

struct PetCamSheepDirectionHint: View {
    let direction: CGPoint

    var body: some View {
        GeometryReader { geometry in
            let safeRect = CGRect(
                x: 48,
                y: geometry.safeAreaInsets.top + 76,
                width: max(1, geometry.size.width - 96),
                height: max(
                    1,
                    geometry.size.height
                        - geometry.safeAreaInsets.top
                        - geometry.safeAreaInsets.bottom
                        - 196
                )
            )
            let position = indicatorPosition(in: safeRect)

            Image(systemName: "arrow.up")
                .font(.system(size: 25, weight: .black))
                .foregroundStyle(OSOColors.Icon.primary)
                .frame(width: 52, height: 52)
                .background(.white.opacity(0.88), in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white, lineWidth: 2)
                }
                .shadow(color: .black.opacity(0.18), radius: 9, y: 3)
                .rotationEffect(arrowAngle)
                .position(position)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("화살표 방향에 양파카가 있어요")
    }

    private var arrowAngle: Angle {
        .radians(atan2(direction.y, direction.x) + (.pi / 2))
    }

    private func indicatorPosition(in rect: CGRect) -> CGPoint {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let x = direction.x
        let y = direction.y
        let horizontalDistance = (rect.width / 2) / max(abs(x), 0.001)
        let verticalDistance = (rect.height / 2) / max(abs(y), 0.001)
        let edgeDistance = max(0, min(horizontalDistance, verticalDistance) - 28)

        return CGPoint(
            x: center.x + (x * edgeDistance),
            y: center.y + (y * edgeDistance)
        )
    }
}

#Preview {
    ZStack {
        Color.gray
        PetCamSheepDirectionHint(direction: CGPoint(x: 0.8, y: -0.4))
    }
}
