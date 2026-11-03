import Combine
import RealityKit
import SwiftUI

struct HomeGardenView: View {
    @EnvironmentObject private var garden: HomeGardenStore
    @EnvironmentObject private var characterAssets: CharacterAssetStore
    var onOpenRefrigerator: () -> Void
    var onOpenHistory: () -> Void
    var pausesCharacter = false
    @State private var dragStartPan: SIMD2<Float>?
    @State private var pinchStartZoom: Float?
    @State private var isVisible = false
    @State private var renderedScene: HomeGardenScene?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            Group {
                if let cachedScene = garden.scene {
                    let scene = renderedScene ?? cachedScene
                    RealityView { content in
                        // RealityKit entities belong to one renderer. Never move the
                        // cached root between old/new views during navigation.
                        let presentation = (renderedScene ?? garden.presentationScene ?? cachedScene).makePresentationCopy()
                        content.camera = .virtual
                        content.add(presentation.root)
                        content.add(presentation.camera)
                        presentation.fitCamera(to: geometry.size)
                        presentation.start(in: content)
                        presentation.setActive(isVisible && scenePhase == .active && !pausesCharacter,
                                               reduceMotion: reduceMotion)
                        renderedScene = presentation
                        garden.registerPresentation(presentation)
                    } update: { _ in
                        guard let presentation = renderedScene else { return }
                        presentation.fitCamera(to: geometry.size)
                        presentation.setActive(isVisible && scenePhase == .active && !pausesCharacter,
                                               reduceMotion: reduceMotion)
                    }
                    .realityViewCameraControls(.none)
                    .gesture(SpatialTapGesture().targetedToAnyEntity().onEnded { event in
                        if event.entity.name == "garden-snack-store" { onOpenRefrigerator() }
                        if event.entity.name == "garden-snack-history" { onOpenHistory() }
                    })
                    .gesture(GardenPanGesture { gesture in
                        switch gesture.state {
                        case .began:
                            dragStartPan = scene.panOffset
                        case .changed:
                            guard pinchStartZoom == nil, let start = dragStartPan else { return }
                            let translation = gesture.translation(in: gesture.view)
                            scene.pan(from: start, translation: CGSize(width: translation.x, height: 0),
                                      viewport: geometry.size)
                        case .ended, .cancelled, .failed:
                            dragStartPan = nil
                        default: break
                        }
                    })
                    .gesture(GardenPinchGesture { gesture in
                        switch gesture.state {
                        case .began:
                            dragStartPan = nil
                            pinchStartZoom = scene.zoomFactor
                        case .changed, .ended:
                            if let start = pinchStartZoom {
                                scene.setZoom(start * Float(gesture.scale), viewport: geometry.size)
                            }
                            if gesture.state == .ended { pinchStartZoom = nil }
                        case .cancelled, .failed:
                            pinchStartZoom = nil
                        default: break
                        }
                    })
                    .accessibilityLabel("양파카가 돌아다니며 밭을 돌보는 3D 정원")
                    .accessibilityHint("한 손가락으로 드래그하면 좌우로 이동하고, 두 손가락을 벌리거나 오므리면 확대·축소해요")
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: scene.setPan(scene.panOffset + SIMD2(0.5, 0), viewport: geometry.size)
                        case .decrement: scene.setPan(scene.panOffset + SIMD2(-0.5, 0), viewport: geometry.size)
                        @unknown default: break
                        }
                    }
                    .accessibilityAction(named: "간식 창고 열기", onOpenRefrigerator)
                    .accessibilityAction(named: "먹은 간식 기록 보기", onOpenHistory)
                    .accessibilityAction(named: "정원 확대") {
                        scene.setZoom(scene.zoomFactor * 1.25, viewport: geometry.size)
                    }
                    .accessibilityAction(named: "정원 축소") {
                        scene.setZoom(scene.zoomFactor / 1.25, viewport: geometry.size)
                    }
                    .accessibilityAction(named: "기본 배율로 보기") {
                        scene.setZoom(1, viewport: geometry.size)
                        scene.setPan(.zero, viewport: geometry.size)
                    }
                    .accessibilityAction(named: "정원 왼쪽 보기") {
                        scene.setPan(scene.panOffset + SIMD2(-0.5, 0), viewport: geometry.size)
                    }
                    .accessibilityAction(named: "정원 오른쪽 보기") {
                        scene.setPan(scene.panOffset + SIMD2(0.5, 0), viewport: geometry.size)
                    }
                } else {
                    ZStack {
                        Image("HomeGarden").resizable().scaledToFit().opacity(0.35)
                        if garden.failed {
                            Button("정원 다시 불러오기") {
                                Task { await garden.load(characterAssets: characterAssets) }
                            }
                            .buttonStyle(.borderedProminent)
                        } else {
                            ProgressView("양파카의 정원을 준비하고 있어요")
                        }
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .task { await garden.load(characterAssets: characterAssets) }
        .onAppear { isVisible = true }
        .onDisappear {
            isVisible = false
            dragStartPan = nil
            pinchStartZoom = nil
            renderedScene?.setActive(false, reduceMotion: reduceMotion)
        }
    }
}
