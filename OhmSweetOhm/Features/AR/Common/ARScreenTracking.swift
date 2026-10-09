import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

extension ARCameraView.Coordinator {
    @objc
    func updateSheepScreenDirection() {
        updateYangpakaEyes()
        updateSpatialWalkingState()
        guard
            isPlaced,
            isVisibleRequested,
            let sceneView,
            let sheepContainer,
            !sheepContainer.isHidden,
            let cameraNode = sceneView.pointOfView
        else {
            reportOffscreenDirection(nil)
            reportFaceScreenPoint(nil)
            return
        }

        let worldPosition = sheepContainer.presentation.worldPosition
        let cameraPosition = cameraNode.convertPosition(worldPosition, from: nil)
        let projected = sceneView.projectPoint(worldPosition)
        let bounds = sceneView.bounds.insetBy(dx: 28, dy: 52)
        let isInFront = cameraPosition.z < 0
        let isOnScreen = isInFront
            && projected.z >= 0
            && projected.z <= 1
            && bounds.contains(CGPoint(x: CGFloat(projected.x), y: CGFloat(projected.y)))

        let faceWorldPosition = curiousNode?.presentation.worldPosition
            ?? SCNVector3(worldPosition.x, worldPosition.y + 0.28, worldPosition.z)
        let projectedFace = sceneView.projectPoint(faceWorldPosition)
        let facePoint = CGPoint(
            x: CGFloat(projectedFace.x),
            y: CGFloat(projectedFace.y)
        )
        if isInFront,
           projectedFace.z >= 0,
           projectedFace.z <= 1,
           sceneView.bounds.insetBy(dx: -40, dy: -40).contains(facePoint) {
            reportFaceScreenPoint(facePoint)
        } else {
            reportFaceScreenPoint(nil)
        }

        guard !isOnScreen else {
            reportOffscreenDirection(nil)
            return
        }

        let rawDirection: CGPoint
        if isInFront, projected.x.isFinite, projected.y.isFinite {
            rawDirection = CGPoint(
                x: CGFloat(projected.x) - sceneView.bounds.midX,
                y: CGFloat(projected.y) - sceneView.bounds.midY
            )
        } else {
            rawDirection = CGPoint(
                x: -CGFloat(cameraPosition.x),
                y: max(0.35, CGFloat(cameraPosition.z))
            )
        }

        let length = max(0.001, hypot(rawDirection.x, rawDirection.y))
        reportOffscreenDirection(
            CGPoint(
                x: rawDirection.x / length,
                y: rawDirection.y / length
            )
        )
    }
    private func updateSpatialWalkingState() {
        guard isPlaced, isVisibleRequested,
              let sheepContainer, !sheepContainer.isHidden else {
            isSpatiallyMoving = false
            lastWalkingPosition = nil
            lastWalkingSampleTime = nil
            setWalking(false)
            return
        }

        let position = sheepContainer.presentation.simdPosition
        let sampleTime = CACurrentMediaTime()
        if let previous = lastWalkingPosition,
           let previousTime = lastWalkingSampleTime {
            let elapsed = sampleTime - previousTime
            if elapsed > 0, elapsed < 0.3 {
                let planarDistance = simd_length(
                    SIMD2<Float>(position.x - previous.x, position.z - previous.z)
                )
                isSpatiallyMoving = planarDistance / Float(elapsed) > 0.025
            } else {
                isSpatiallyMoving = false
            }
        } else {
            isSpatiallyMoving = false
        }
        lastWalkingPosition = position
        lastWalkingSampleTime = sampleTime
        setWalking(isSpatiallyMoving)
    }
    func reportOffscreenDirection(_ direction: CGPoint?) {
        if let direction, let previous = lastReportedOffscreenDirection,
           hypot(direction.x - previous.x, direction.y - previous.y) < 0.025 {
            return
        }
        if direction == nil, lastReportedOffscreenDirection == nil {
            return
        }
        lastReportedOffscreenDirection = direction
        onSheepOffscreenDirectionChanged?(direction)
    }
    func reportFaceScreenPoint(_ point: CGPoint?) {
        if let point, let previous = lastReportedFaceScreenPoint,
           hypot(point.x - previous.x, point.y - previous.y) < 1.5 {
            return
        }
        if point == nil, lastReportedFaceScreenPoint == nil {
            return
        }
        lastReportedFaceScreenPoint = point
        onSheepFaceScreenPointChanged?(point)
    }
}
