import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

extension ARCameraView.Coordinator {
    func schedulePlacement() {
        placementTask?.cancel()
        placementTask = Task { @MainActor [weak self] in
            guard let self else { return }

            while !Task.isCancelled {
                guard !Task.isCancelled else { return }
                if placeSheepOnDetectedPlane() {
                    return
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }
    func placeSheepOnDetectedPlane() -> Bool {
        guard
            let sceneView,
            let sheepContainer,
            let frame = sceneView.session.currentFrame,
            let plane = detectedHorizontalPlane(in: frame)
        else { return false }

        let cameraPosition = frame.camera.transform.columns.3
        guard let worldCenter = placementPosition(
            on: plane,
            cameraPosition: cameraPosition
        ), horizontalDistance(worldCenter, cameraPosition) <= 1.9 else {
            return false
        }
        let directionX = cameraPosition.x - worldCenter.x
        let directionZ = cameraPosition.z - worldCenter.z
        let yaw = atan2(directionX, directionZ)

        var transform = matrix_identity_float4x4
        let cosine = cos(yaw)
        let sine = sin(yaw)
        transform.columns.0 = SIMD4(cosine, 0, -sine, 0)
        transform.columns.1 = SIMD4(0, 1, 0, 0)
        transform.columns.2 = SIMD4(sine, 0, cosine, 0)
        transform.columns.3 = SIMD4(
            worldCenter.x,
            worldCenter.y,
            worldCenter.z,
            1
        )

        sheepContainer.simdTransform = transform
        placementPlaneIdentifier = plane.identifier
        finishPlacement(with: transform)
        return true
    }
    func detectedHorizontalPlane(in frame: ARFrame) -> ARPlaneAnchor? {
        let planes = frame.anchors.compactMap { anchor -> ARPlaneAnchor? in
            guard
                let plane = anchor as? ARPlaneAnchor,
                plane.alignment == .horizontal,
                plane.extent.x >= 0.25,
                plane.extent.z >= 0.25
            else { return nil }
            return plane
        }

        if let floor = planes.first(where: { $0.classification == .floor }) {
            return floor
        }

        return planes.max {
            ($0.extent.x * $0.extent.z) < ($1.extent.x * $1.extent.z)
        }
    }
    func finishPlacement(with transform: simd_float4x4) {
        homeTransform = transform
        isPlaced = true
        appliedCloseUp = false
        sheepContainer?.isHidden = !isVisibleRequested
        onSpaceReady?()

        if isCloseUpRequested {
            appliedCloseUp = true
            moveSheep(isCloseUp: true)
        } else if isWalkModeActiveRequested, pendingWalkSnackFeed {
            pendingWalkSnackFeed = false
            presentWalkSnackFeeding()
        } else if isWalkModeActiveRequested,
                  let pendingDiscoveredMaterial {
            self.pendingDiscoveredMaterial = nil
            presentDiscovery(pendingDiscoveredMaterial)
        } else if isHandTrainingActiveRequested {
            presentHandOffer()
        } else if isTrainingMenuPresentedRequested {
            moveSheepToTrainingWaitPosition()
        } else {
            scheduleRoamingIfNeeded()
        }
    }
    func placementPosition(
        on plane: ARPlaneAnchor,
        cameraPosition: SIMD4<Float>
    ) -> SIMD4<Float>? {
        let margin: Float = 0.10
        let halfWidth = max(0, (plane.extent.x * 0.5) - margin)
        let halfDepth = max(0, (plane.extent.z * 0.5) - margin)
        guard halfWidth > 0.02, halfDepth > 0.02 else { return nil }

        let cameraLocal = simd_mul(simd_inverse(plane.transform), cameraPosition)
        let preferred = SIMD2<Float>(plane.center.x, plane.center.z)
        let fromCamera = preferred - SIMD2<Float>(cameraLocal.x, cameraLocal.z)
        let distance = simd_length(fromCamera)
        let direction = distance > 0.001
            ? fromCamera / distance
            : SIMD2<Float>(0, -1)
        let localDistance = min(distance, 1.25)
        let nearCamera = SIMD2<Float>(cameraLocal.x, cameraLocal.z)
            + (direction * localDistance)
        let localTarget = SIMD4<Float>(
            min(max(nearCamera.x, plane.center.x - halfWidth), plane.center.x + halfWidth),
            plane.center.y,
            min(max(nearCamera.y, plane.center.z - halfDepth), plane.center.z + halfDepth),
            1
        )
        return simd_mul(plane.transform, localTarget)
    }
    func horizontalDistance(
        _ lhs: SIMD4<Float>,
        _ rhs: SIMD4<Float>
    ) -> Float {
        hypot(lhs.x - rhs.x, lhs.z - rhs.z)
    }
    func targetOnPlane(
        _ plane: ARPlaneAnchor,
        cameraTransform: simd_float4x4,
        preferredCameraDistance: Float = 0.34
    ) -> simd_float4x4? {
        guard let sheepContainer else { return nil }

        let cameraPosition = cameraTransform.columns.3
        let inversePlaneTransform = simd_inverse(plane.transform)
        let cameraLocal = simd_mul(inversePlaneTransform, cameraPosition)
        let sheepWorldPosition = sheepContainer.presentation
            .simdWorldTransform.columns.3
        let sheepLocal = simd_mul(
            inversePlaneTransform,
            sheepWorldPosition
        )
        let center = plane.center
        let direction = SIMD2<Float>(
            cameraLocal.x - sheepLocal.x,
            cameraLocal.z - sheepLocal.z
        )
        let distance = simd_length(direction)
        guard distance > 0.001 else { return nil }

        let normalizedDirection = direction / distance
        let desiredTravel = max(0, distance - preferredCameraDistance)
        let unclampedTarget = SIMD2<Float>(sheepLocal.x, sheepLocal.z)
            + (normalizedDirection * desiredTravel)
        let margin: Float = 0.08
        let halfWidth = max(0, (plane.extent.x * 0.5) - margin)
        let halfDepth = max(0, (plane.extent.z * 0.5) - margin)
        let targetLocal = SIMD4<Float>(
            min(max(unclampedTarget.x, center.x - halfWidth), center.x + halfWidth),
            center.y,
            min(max(unclampedTarget.y, center.z - halfDepth), center.z + halfDepth),
            1
        )
        let targetPosition = simd_mul(plane.transform, targetLocal)

        return uprightFacingTransform(
            position: targetPosition,
            cameraPosition: cameraPosition
        )
    }
    func uprightFacingTransform(
        position targetPosition: SIMD4<Float>,
        cameraPosition: SIMD4<Float>
    ) -> simd_float4x4 {
        let directionX = cameraPosition.x - targetPosition.x
        let directionZ = cameraPosition.z - targetPosition.z
        let yaw = atan2(directionX, directionZ)
        let cosine = cos(yaw)
        let sine = sin(yaw)

        var transform = matrix_identity_float4x4
        transform.columns.0 = SIMD4(cosine, 0, -sine, 0)
        transform.columns.1 = SIMD4(0, 1, 0, 0)
        transform.columns.2 = SIMD4(sine, 0, cosine, 0)
        transform.columns.3 = SIMD4(
            targetPosition.x,
            targetPosition.y,
            targetPosition.z,
            1
        )
        return transform
    }
}
