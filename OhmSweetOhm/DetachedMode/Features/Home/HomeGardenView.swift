import Combine
import RealityKit
import SwiftUI
import UIKit

struct HomeGardenView: View {
    @EnvironmentObject private var garden: HomeGardenStore
    @EnvironmentObject private var characterAssets: CharacterAssetStore
    var onOpenRefrigerator: () -> Void
    var onOpenHistory: () -> Void
    var onOpenSnackList: () -> Void
    var onEnterAttachedMode: () -> Void = {}
    var pausesCharacter = false
    var onPresentationReady: (HomeGardenScene) -> Void = { _ in }
    @State private var dragStartPan: SIMD2<Float>?
    @State private var pinchStartZoom: Float?
    @State private var rotationStartYaw: Float?
    @State private var isVisible = false
    @State private var renderedScene: HomeGardenScene?
    @State private var isWalkingToBambooGrove = false
    @State private var showsBambooGroveRouteError = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            Group {
                if let cachedScene = garden.scene {
                    let scene = renderedScene ?? cachedScene
                    let realityView = RealityView { content in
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
                        onPresentationReady(presentation)
                    } update: { _ in
                        guard let presentation = renderedScene else { return }
                        presentation.fitCamera(to: geometry.size)
                        presentation.setActive(isVisible && scenePhase == .active && !pausesCharacter,
                                               reduceMotion: reduceMotion)
                    }
                    .realityViewCameraControls(.none)

                    let navigableGarden = realityView
                    .gesture(SpatialTapGesture().targetedToAnyEntity().onEnded { event in
                        if event.entity.name == "garden-snack-store" { onOpenRefrigerator() }
                        if event.entity.name == "garden-snack-history" { onOpenHistory() }
                        if event.entity.name == "garden-character-snack-list" { onOpenSnackList() }
                        if event.entity.name == "garden-bamboo-grove-button" { enterBambooGrove() }
                    })
                    .gesture(GardenPanGesture { gesture in
                        handlePan(gesture, scene: scene, viewport: geometry.size)
                    })
                    .gesture(GardenPinchGesture { gesture in
                        handlePinch(gesture, scene: scene, viewport: geometry.size)
                    })
                    .gesture(GardenRotationGesture { gesture in
                        handleRotation(gesture, scene: scene, viewport: geometry.size)
                    })

                    let accessibleGarden = navigableGarden
                    .accessibilityLabel("양파카가 돌아다니며 밭을 돌보는 3D 정원")
                    .accessibilityHint("한 손가락으로 드래그하면 좌우로 이동하고, 두 손가락을 벌리거나 오므리면 확대·축소하고, 돌리면 하늘 섬이 회전해요")
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: scene.setPan(scene.panOffset + SIMD2(0.5, 0), viewport: geometry.size)
                        case .decrement: scene.setPan(scene.panOffset + SIMD2(-0.5, 0), viewport: geometry.size)
                        @unknown default: break
                        }
                    }
                    .accessibilityAction(named: "간식 창고 열기", onOpenRefrigerator)
                    .accessibilityAction(named: "먹은 간식 기록 보기", onOpenHistory)
                    .accessibilityAction(named: "양파카에게 줄 간식 목록 보기", onOpenSnackList)
                    .accessibilityAction(named: "대나무 숲으로 가서 교감하기", enterBambooGrove)

                    accessibleGarden
                    .accessibilityAction(named: "정원 확대") {
                        scene.setZoom(scene.zoomFactor * 1.25, viewport: geometry.size)
                    }
                    .accessibilityAction(named: "정원 축소") {
                        scene.setZoom(scene.zoomFactor / 1.25, viewport: geometry.size)
                    }
                    .accessibilityAction(named: "기본 배율로 보기") {
                        scene.setZoom(1, viewport: geometry.size)
                        scene.setPan(.zero, viewport: geometry.size)
                        scene.setOrbitYaw(0, viewport: geometry.size)
                    }
                    .accessibilityAction(named: "하늘 섬 왼쪽으로 회전") {
                        scene.setOrbitYaw(scene.orbitYaw - .pi / 6, viewport: geometry.size)
                    }
                    .accessibilityAction(named: "하늘 섬 오른쪽으로 회전") {
                        scene.setOrbitYaw(scene.orbitYaw + .pi / 6, viewport: geometry.size)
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
            isWalkingToBambooGrove = false
            dragStartPan = nil
            pinchStartZoom = nil
            rotationStartYaw = nil
            renderedScene?.setActive(false, reduceMotion: reduceMotion)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { isWalkingToBambooGrove = false }
        }
        .onChange(of: pausesCharacter) { _, paused in
            if paused { isWalkingToBambooGrove = false }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced && isWalkingToBambooGrove {
                isWalkingToBambooGrove = false
                onEnterAttachedMode()
            }
        }
        .overlay(alignment: .bottom) {
            if isWalkingToBambooGrove {
                Text("대나무 숲으로 가고 있어요")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Colors.Text.primary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 110)
                    .allowsHitTesting(false)
            }
        }
        .alert("대나무 숲으로 가는 길을 찾지 못했어요", isPresented: $showsBambooGroveRouteError) {
            Button("다시 걷기") { enterBambooGrove() }
            Button("바로 교감하기", action: onEnterAttachedMode)
            Button("취소", role: .cancel) { }
        }
    }

    private func handlePan(_ gesture: UIPanGestureRecognizer, scene: HomeGardenScene, viewport: CGSize) {
        guard !isWalkingToBambooGrove else { return }
        switch gesture.state {
        case .began:
            dragStartPan = scene.panOffset
        case .changed:
            guard pinchStartZoom == nil, rotationStartYaw == nil, let start = dragStartPan else { return }
            let translation = gesture.translation(in: gesture.view)
            scene.pan(from: start, translation: CGSize(width: translation.x, height: 0), viewport: viewport)
        case .ended, .cancelled, .failed:
            dragStartPan = nil
        default: break
        }
    }

    private func handlePinch(_ gesture: UIPinchGestureRecognizer, scene: HomeGardenScene, viewport: CGSize) {
        guard !isWalkingToBambooGrove else { return }
        switch gesture.state {
        case .began:
            dragStartPan = nil
            pinchStartZoom = scene.zoomFactor
        case .changed, .ended:
            if let start = pinchStartZoom {
                scene.setZoom(start * Float(gesture.scale), viewport: viewport)
            }
            if gesture.state == .ended { pinchStartZoom = nil }
        case .cancelled, .failed:
            pinchStartZoom = nil
        default: break
        }
    }

    private func handleRotation(_ gesture: UIRotationGestureRecognizer, scene: HomeGardenScene, viewport: CGSize) {
        guard !isWalkingToBambooGrove else { return }
        switch gesture.state {
        case .began:
            dragStartPan = nil
            rotationStartYaw = scene.orbitYaw
        case .changed, .ended:
            if let start = rotationStartYaw {
                scene.setOrbitYaw(start + Float(gesture.rotation), viewport: viewport)
            }
            if gesture.state == .ended { rotationStartYaw = nil }
        case .cancelled, .failed:
            rotationStartYaw = nil
        default: break
        }
    }

    private func enterBambooGrove() {
        guard !isWalkingToBambooGrove, !pausesCharacter, isVisible, scenePhase == .active,
              let scene = renderedScene else { return }
        if reduceMotion {
            onEnterAttachedMode()
            return
        }
        isWalkingToBambooGrove = scene.walkToBambooGrove {
            guard isVisible, scenePhase == .active, isWalkingToBambooGrove else { return }
            isWalkingToBambooGrove = false
            onEnterAttachedMode()
        }
        if !isWalkingToBambooGrove { showsBambooGroveRouteError = true }
    }
}
