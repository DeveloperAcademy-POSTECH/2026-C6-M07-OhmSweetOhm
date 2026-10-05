import AudioToolbox
import SwiftUI
import UIKit

struct PetCamView: View {
    let onHomeTapped: () -> Void
    let onGalleryTapped: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var audioViewModel = PetCamAudioViewModel()
    @StateObject private var defaultARViewModel = PetCamDefaultARViewModel()
    @StateObject private var walkViewModel = PetCamWalkViewModel()

    var body: some View {
        ZStack {
            ARCameraView(
                isSheepVisible: defaultARViewModel.isSheepVisible,
                isSheepWalking: walkViewModel.isActive
                    ? false
                    : defaultARViewModel.isSheepWalking,
                isSheepCloseUp: walkViewModel.isActive
                    ? false
                    : defaultARViewModel.isSheepCloseUp,
                isSheepEating: walkViewModel.isActive
                    ? false
                    : defaultARViewModel.isSheepEating,
                sheepCallRequestID: defaultARViewModel.sheepCallRequestID,
                isWalkModeActive: walkViewModel.isActive,
                discoveredMaterial: walkViewModel.latestDiscoveredMaterial,
                discoveryEventID: walkViewModel.discoveryEventID,
                walkSnackFeedEventID: walkViewModel.snackFeedEventID,
                isTrainingMenuPresented: defaultARViewModel.isTrainingMenuPresented
                    || defaultARViewModel.isHandTrainingIntroPresented,
                isHandTrainingActive: defaultARViewModel.handTrainingPhase.isActive,
                isHandTrackingEnabled: defaultARViewModel.handTrainingPhase.detectsHand,
                handTrainingRequestID: defaultARViewModel.handTrainingRequestID,
                handHighFiveRequestID: defaultARViewModel.handHighFiveRequestID,
                handTrackingPoint: defaultARViewModel.handTrackingPoint,
                onHandPresenceChanged: defaultARViewModel.handPresenceChanged,
                onHandGestureCompleted: defaultARViewModel.completeHandTraining
            )
            .ignoresSafeArea()

            Color.black.opacity(0.04)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            PetCamListeningGradientView(
                isActive: audioViewModel.isPushToTalkPressed
            )

            if walkViewModel.isActive {
                PetCamWalkView(
                    selectedSnack: $defaultARViewModel.selectedSnack,
                    viewModel: walkViewModel,
                    audioViewModel: audioViewModel
                )
                .transition(.opacity)
            } else {
                PetCamDefaultARView(
                    viewModel: defaultARViewModel,
                    audioViewModel: audioViewModel,
                    onHomeTapped: onHomeTapped,
                    onStartWalk: walkViewModel.start
                )
                .transition(.opacity)
            }

            if let result = walkViewModel.result {
                PetCamWalkResultOverlay(
                    result: result,
                    onOpenGalleryTapped: openGallery,
                    onReturnToARTapped: walkViewModel.dismissResult
                )
                .transition(.opacity)
                .zIndex(40)
            }
        }
        .background(.black)
        .animation(.easeInOut(duration: 0.2), value: walkViewModel.isActive)
        .animation(
            .easeInOut(duration: 1.8),
            value: defaultARViewModel.isSheepCloseUp
        )
        .animation(
            .spring(response: 0.32, dampingFraction: 0.82),
            value: walkViewModel.result
        )
        .onChange(of: defaultARViewModel.handTrainingPhase) { _, phase in
            guard phase == .success else { return }
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 1)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
            AudioServicesPlaySystemSound(1104)
        }
        .onChange(of: walkViewModel.isActive) { _, isActive in
            audioViewModel.setWalkTriggerEnabled(!isActive)
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            walkViewModel.handleAppActivation()
        }
        .onAppear {
            guard scenePhase == .active else { return }
            walkViewModel.handleAppActivation()
        }
        .onDisappear {
            audioViewModel.stop()
            walkViewModel.stop()
        }
    }

    private func openGallery() {
        walkViewModel.dismissResult()
        onGalleryTapped()
    }
}

#Preview {
    PetCamView(
        onHomeTapped: {},
        onGalleryTapped: {}
    )
}
