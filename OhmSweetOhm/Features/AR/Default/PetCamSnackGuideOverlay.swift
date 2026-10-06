import SwiftUI
import UIKit

struct PetCamSnackGuideOverlay: View {
    let onSnackDropped: (CGPoint?) -> Bool

    @State private var dragOffset = CGSize.zero
    @State private var isDragging = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.70)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}

            VStack {
                Spacer()

                HStack(alignment: .center, spacing: 25) {
                    Spacer(minLength: 0)

                    Text("당근을 끌어놓아\n양파카에게 줄 수 있어요")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(OSOColors.Text.onColor)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    draggableCarrot
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 134)
        }
        .accessibilityElement(children: .contain)
    }

    private var draggableCarrot: some View {
        PetCamSnackIcon(
            assetName: PetCamSnack.carrot.assetName,
            isSelected: false
        )
        .frame(width: 90, height: 90)
        .contentShape(Rectangle())
        .scaleEffect(isDragging ? 1.06 : 1)
        .offset(dragOffset)
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    isDragging = true
                    dragOffset = value.translation
                }
                .onEnded { value in
                    let distance = hypot(
                        value.translation.width,
                        value.translation.height
                    )

                    guard distance >= 8 else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                            dragOffset = .zero
                            isDragging = false
                        }
                        return
                    }

                    guard onSnackDropped(value.location) else {
                        UINotificationFeedbackGenerator()
                            .notificationOccurred(.warning)
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                            dragOffset = .zero
                            isDragging = false
                        }
                        return
                    }
                }
        )
        .accessibilityElement()
        .accessibilityLabel("당근 간식")
        .accessibilityHint("화면에서 원하는 위치로 끌어놓으세요")
        .accessibilityAction(named: "간식 놓기") {
            _ = onSnackDropped(nil)
        }
        .zIndex(1)
    }
}

struct PetCamSnackSelectionGuideOverlay: View {
    let selectedSnack: PetCamSnack
    let onSnackSelected: (PetCamSnack) -> Void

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

                    Text("간식을 2초 이상 누르면\n다른 간식으로 변경할 수 있어요")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(OSOColors.Text.onColor)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    snackMenu
                        .frame(width: 90, height: 330)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .accessibilityElement(children: .contain)
    }

    private var menuItems: [PetCamSnack] {
        PetCamSnack.allCases.filter { $0 != selectedSnack }
    }

    private var snackMenu: some View {
        ZStack {
            ForEach(menuItems.indices, id: \.self) { index in
                snackButton(menuItems[index], isSelected: false)
                    .offset(PetCamSnack.menuOffsets[index])
            }

            snackButton(selectedSnack, isSelected: true)
                .zIndex(1)
        }
    }

    private func snackButton(
        _ snack: PetCamSnack,
        isSelected: Bool
    ) -> some View {
        Button {
            onSnackSelected(snack)
        } label: {
            PetCamSnackIcon(
                assetName: snack.assetName,
                isSelected: isSelected
            )
        }
        .buttonStyle(.plain)
        .frame(width: 90, height: 90)
        .contentShape(Rectangle())
        .accessibilityLabel(
            isSelected ? "선택된 간식, \(snack.name)" : "\(snack.name) 선택"
        )
    }
}
