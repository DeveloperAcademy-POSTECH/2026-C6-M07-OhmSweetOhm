import SwiftUI

struct OSOHomeSingingOverlay: View {
    @State private var isPresented = false
    @State private var notesAreFloating = false

    var body: some View {
        GeometryReader { geometry in
            let scoreWidth = min(190, geometry.size.width * 0.28)
            let scoreHeight = scoreWidth * 0.56

            ZStack {
                floatingNote(
                    symbol: "music.note",
                    size: 27,
                    rotation: -16,
                    x: geometry.size.width * 0.34,
                    y: geometry.size.height * 0.35,
                    travel: CGSize(width: -13, height: -25),
                    delay: 0
                )

                floatingNote(
                    symbol: "music.note.list",
                    size: 30,
                    rotation: 13,
                    x: geometry.size.width * 0.68,
                    y: geometry.size.height * 0.31,
                    travel: CGSize(width: 14, height: -30),
                    delay: 0.18
                )

                floatingNote(
                    symbol: "music.quarternote.3",
                    size: 21,
                    rotation: -8,
                    x: geometry.size.width * 0.28,
                    y: geometry.size.height * 0.49,
                    travel: CGSize(width: -9, height: -19),
                    delay: 0.32
                )

                openScore(width: scoreWidth, height: scoreHeight)
                    .scaleEffect(x: isPresented ? 1 : 0.08, y: isPresented ? 1 : 0.72)
                    .opacity(isPresented ? 1 : 0)
                    .position(
                        x: geometry.size.width * 0.50,
                        y: geometry.size.height * 0.64
                    )
            }
        }
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.spring(response: 0.48, dampingFraction: 0.70)) {
                isPresented = true
            }
            withAnimation(
                .easeInOut(duration: 0.72)
                    .repeatForever(autoreverses: true)
            ) {
                notesAreFloating = true
            }
        }
    }

    private func openScore(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(OSOColors.Orange.deep)
                .frame(width: width + 10, height: height + 8)
                .shadow(color: .black.opacity(0.22), radius: 8, y: 4)

            HStack(spacing: 2) {
                scorePage(isLeftPage: true)
                    .rotation3DEffect(.degrees(7), axis: (x: 0, y: 1, z: 0))
                scorePage(isLeftPage: false)
                    .rotation3DEffect(.degrees(-7), axis: (x: 0, y: 1, z: 0))
            }
            .padding(5)
        }
        .frame(width: width, height: height)
        .rotationEffect(.degrees(-2))
    }

    private func scorePage(isLeftPage: Bool) -> some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(white: 0.98))

                VStack(spacing: 5) {
                    ForEach(0..<5, id: \.self) { _ in
                        Rectangle()
                            .fill(OSOColors.Text.secondary.opacity(0.36))
                            .frame(height: 1)
                    }
                }
                .padding(.horizontal, 7)

                Image(systemName: isLeftPage ? "music.note" : "music.note.list")
                    .font(.system(size: min(geometry.size.width, geometry.size.height) * 0.33, weight: .bold))
                    .foregroundStyle(OSOColors.Text.primary)
                    .offset(x: isLeftPage ? 7 : -4, y: isLeftPage ? -3 : 5)
            }
        }
    }

    private func floatingNote(
        symbol: String,
        size: CGFloat,
        rotation: Double,
        x: CGFloat,
        y: CGFloat,
        travel: CGSize,
        delay: Double
    ) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(OSOColors.Orange.main)
            .shadow(color: .white.opacity(0.75), radius: 3)
            .rotationEffect(.degrees(rotation + (notesAreFloating ? 8 : -4)))
            .scaleEffect(notesAreFloating ? 1.13 : 0.88)
            .opacity(isPresented ? 1 : 0)
            .offset(
                x: notesAreFloating ? travel.width : 0,
                y: notesAreFloating ? travel.height : 0
            )
            .animation(
                .easeInOut(duration: 0.72)
                    .repeatForever(autoreverses: true)
                    .delay(delay),
                value: notesAreFloating
            )
            .position(x: x, y: y)
    }
}

#Preview {
    ZStack {
        Color.gray
        OSOHomeSingingOverlay()
    }
    .frame(width: 430, height: 500)
}
