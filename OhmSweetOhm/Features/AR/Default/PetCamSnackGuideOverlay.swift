import SwiftUI

struct PetCamSnackGuideOverlay: View {
    let isDragging: Bool
    let hasDeliveredSnack: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(isDragging || hasDeliveredSnack ? 0 : 0.70)
                .ignoresSafeArea()

            VStack {
                Spacer()

                HStack(alignment: .center, spacing: 25) {
                    Spacer(minLength: 0)

                    Text("당근을 끌어놓아\n양파카에게 줄 수 있어요")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(OSOColors.Text.onColor)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .offset(x: -10)
                        .opacity(isDragging || hasDeliveredSnack ? 0 : 1)

                    Color.clear
                        .frame(width: 90, height: 90)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 134)
        }
        .animation(.easeOut(duration: 0.2), value: isDragging)
        .animation(.easeOut(duration: 0.2), value: hasDeliveredSnack)
        .allowsHitTesting(false)
        .accessibilityElement(children: .contain)
    }
}

struct PetCamSnackSelectionGuideOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.70)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}

            VStack {
                Spacer()

                HStack(alignment: .top, spacing: 16) {
                    Spacer(minLength: 0)

                    Text("간식을 길게 누르면\n다른 간식으로 변경할 수 있어요")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(OSOColors.Text.onColor)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .offset(x: -10)

                    Color.clear
                        .frame(width: 90, height: 330)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .contain)
    }
}
