import SwiftUI
import UIKit

struct PetCamSnackIcon: View {
    let assetName: String
    let isSelected: Bool

    var body: some View {
        Image(assetName)
            .resizable()
            .scaledToFit()
            .frame(width: 48, height: 48)
            .frame(width: 74, height: 74)
            .background(OSOColors.Background.icon, in: Circle())
            .overlay {
                Circle()
                    .stroke(
                        isSelected
                            ? OSOColors.Orange.main
                            : .white.opacity(0.9),
                        lineWidth: isSelected ? 3 : 1.5
                    )
            }
            .shadow(
                color: OSOColors.Orange.main.opacity(
                    isSelected ? 0.58 : 0.30
                ),
                radius: isSelected ? 20 : 14,
                y: 5
            )
    }
}

struct PetCamSnackButton: View {
    @Binding var selectedSnack: PetCamSnack
    @Binding var isInteractionActive: Bool
    let onSnackDropped: (CGPoint?) -> Bool
    var onSnackDragChanged: (CGPoint?) -> Void = { _ in }
    var onSnackTapped: (() -> Void)? = nil

    @State private var isMenuPresented = false
    @State private var isDispensing = false
    @State private var flyingSnack: PetCamSnack?
    @State private var flightProgress = false
    @State private var flightOffset = CGSize.zero
    @State private var dragOffset = CGSize.zero
    @State private var isDragging = false

    var body: some View {
        ZStack {
            if isMenuPresented {
                ForEach(menuItems.indices, id: \.self) { index in
                    snackOptionButton(menuItems[index])
                        .offset(PetCamSnack.menuOffsets[index])
                        .transition(.scale(scale: 0.55).combined(with: .opacity))
                }
            }

            if let flyingSnack {
                Image(flyingSnack.assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 82, height: 82)
                    .shadow(
                        color: OSOColors.Orange.main.opacity(0.55),
                        radius: 15,
                        y: 7
                    )
                    .scaleEffect(flightProgress ? 1.45 : 0.9)
                    .offset(
                        x: flightOffset.width,
                        y: flightOffset.height + (flightProgress ? -24 : 0)
                    )
                    .opacity(flightProgress ? 0 : 1)
                    .allowsHitTesting(false)
                    .zIndex(3)
            }

            mainSnackButton
                .zIndex(2)
        }
        .frame(width: 90, height: 90)
        .animation(
            .spring(response: 0.32, dampingFraction: 0.78),
            value: isMenuPresented
        )
    }

    private var menuItems: [PetCamSnack] {
        PetCamSnack.allCases.filter { $0 != selectedSnack }
    }

    private var mainSnackButton: some View {
        PetCamSnackIcon(
            assetName: selectedSnack.assetName,
            isSelected: isMenuPresented
        )
        .opacity(isDispensing ? 0.2 : 1)
        .scaleEffect(isDragging ? 1.06 : 1)
        .offset(dragOffset)
        .frame(width: 90, height: 90)
        .contentShape(Rectangle())
        .gesture(snackInteractionGesture)
        .simultaneousGesture(snackSelectionGesture)
        .allowsHitTesting(!isDispensing)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(
            isMenuPresented
                ? "선택된 간식, \(selectedSnack.name)"
                : "\(selectedSnack.name) 간식 주기"
        )
        .accessibilityHint("화면에서 원하는 위치로 끌어놓거나, 2초 이상 눌러 다른 간식을 선택합니다")
        .accessibilityAction(named: "간식 놓기") {
            if onSnackDropped(nil) {
                dispense(
                    selectedSnack,
                    from: CGSize(width: -145, height: -175)
                )
            }
        }
        .accessibilityAction(named: "다른 간식 선택") {
            presentSnackMenu()
        }
    }

    private var snackInteractionGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                guard !isMenuPresented, !isDispensing else { return }

                let distance = hypot(
                    value.translation.width,
                    value.translation.height
                )
                guard distance >= 8 else { return }

                isDragging = true
                isInteractionActive = true
                dragOffset = value.translation
                onSnackDragChanged(value.location)
            }
            .onEnded { value in
                onSnackDragChanged(nil)
                guard !isMenuPresented, !isDispensing else {
                    resetDrag()
                    return
                }

                let distance = hypot(
                    value.translation.width,
                    value.translation.height
                )

                guard isDragging, distance >= 8 else {
                    if distance < 8, !isDragging {
                        onSnackTapped?()
                    }
                    resetDrag()
                    return
                }

                let droppedOffset = value.translation
                dragOffset = .zero
                isDragging = false
                guard onSnackDropped(value.location) else {
                    UINotificationFeedbackGenerator()
                        .notificationOccurred(.warning)
                    resetDrag()
                    return
                }
                dispense(selectedSnack, from: droppedOffset)
            }
    }

    private var snackSelectionGesture: some Gesture {
        LongPressGesture(
            minimumDuration: 0.5,
            maximumDistance: 12
        )
        .onEnded { _ in
            guard !isDragging, !isMenuPresented, !isDispensing else { return }
            presentSnackMenu()
        }
    }

    private func snackOptionButton(_ snack: PetCamSnack) -> some View {
        Button {
            selectSnack(snack)
        } label: {
            PetCamSnackIcon(
                assetName: snack.assetName,
                isSelected: false
            )
        }
        .buttonStyle(.plain)
        .frame(width: 90, height: 90)
        .contentShape(Rectangle())
        .accessibilityLabel("\(snack.name) 선택")
    }

    private func presentSnackMenu() {
        guard !isDispensing, !isMenuPresented else { return }

        isInteractionActive = true
        withAnimation {
            isMenuPresented = true
        }
    }

    private func selectSnack(_ snack: PetCamSnack) {
        selectedSnack = snack
        closeSnackMenu()
    }

    private func closeSnackMenu() {
        withAnimation {
            isMenuPresented = false
        }
        isInteractionActive = false
    }

    private func resetDrag() {
        onSnackDragChanged(nil)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
            dragOffset = .zero
            isDragging = false
        }
        isInteractionActive = isMenuPresented
    }

    private func dispense(
        _ snack: PetCamSnack,
        from offset: CGSize
    ) {
        guard !isDispensing else { return }

        isInteractionActive = true
        flyingSnack = snack
        flightOffset = offset
        flightProgress = false
        isDispensing = true
        withAnimation {
            isMenuPresented = false
        }

        Task { @MainActor in
            await Task.yield()
            withAnimation(.easeInOut(duration: 0.8)) {
                flightProgress = true
            }

            try? await Task.sleep(for: .milliseconds(850))
            flyingSnack = nil
            flightOffset = .zero
            flightProgress = false
            isDispensing = false
            isInteractionActive = false
        }
    }
}
