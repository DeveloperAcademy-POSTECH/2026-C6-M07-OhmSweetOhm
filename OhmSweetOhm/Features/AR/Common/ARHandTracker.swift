import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

private final class SendablePixelBuffer: @unchecked Sendable {
    let value: CVPixelBuffer

    init(_ value: CVPixelBuffer) {
        self.value = value
    }
}

extension ARCameraView.Coordinator {
    func setHandTrackingEnabled(_ isEnabled: Bool) {
        guard isHandTrackingEnabledRequested != isEnabled else { return }
        isHandTrackingEnabledRequested = isEnabled
        handTrackingTask?.cancel()
        handTrackingTask = nil
        handMissingFrameCount = 0
        openPalmFrameCount = 0

        guard isEnabled else { return }
        didCompleteHandGesture = false
        handTrackingTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled, isHandTrackingEnabledRequested {
                requestHandDetectionIfPossible()
                try? await Task.sleep(for: .milliseconds(180))
            }
        }
    }

    func requestHandDetectionIfPossible() {
        guard
            !isHandDetectionInFlight,
            isHandTrackingEnabledRequested,
            let pixelBuffer = sceneView?.session.currentFrame?.capturedImage
        else { return }

        isHandDetectionInFlight = true
        let sendableBuffer = SendablePixelBuffer(pixelBuffer)
        handDetectionQueue.async { [weak self] in
            let result = Self.detectHand(in: sendableBuffer.value)
            DispatchQueue.main.async { [weak self] in
                self?.handleHandDetection(result)
            }
        }
    }

    nonisolated private static func detectHand(
        in pixelBuffer: CVPixelBuffer
    ) -> (
        isPresent: Bool,
        isOpenPalm: Bool,
        point: CGPoint?,
        isPinching: Bool,
        pinchPoint: CGPoint?
    ) {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        let handler = VNImageRequestHandler(
            cvPixelBuffer: pixelBuffer,
            orientation: .right,
            options: [:]
        )
        guard
            (try? handler.perform([request])) != nil,
            let observation = request.results?.first,
            let wrist = try? observation.recognizedPoint(.wrist),
            wrist.confidence > 0.25
        else { return (false, false, nil, false, nil) }

        let fingerPairs: [(VNHumanHandPoseObservation.JointName,
                           VNHumanHandPoseObservation.JointName)] = [
            (.indexTip, .indexPIP),
            (.middleTip, .middlePIP),
            (.ringTip, .ringPIP),
            (.littleTip, .littlePIP)
        ]
        var visiblePoints = [wrist.location]
        var extendedFingerCount = 0

        for (tipName, jointName) in fingerPairs {
            guard
                let tip = try? observation.recognizedPoint(tipName),
                let joint = try? observation.recognizedPoint(jointName),
                tip.confidence > 0.25,
                joint.confidence > 0.25
            else { continue }

            visiblePoints.append(tip.location)
            if distance(tip.location, wrist.location)
                > distance(joint.location, wrist.location) * 1.18 {
                extendedFingerCount += 1
            }
        }

        let average = visiblePoints.reduce(CGPoint.zero) { partial, point in
            CGPoint(x: partial.x + point.x, y: partial.y + point.y)
        }
        let point = CGPoint(
            x: average.x / CGFloat(visiblePoints.count),
            y: average.y / CGFloat(visiblePoints.count)
        )
        let thumbTip = try? observation.recognizedPoint(.thumbTip)
        let indexTip = try? observation.recognizedPoint(.indexTip)
        let hasReliablePinchPoints = (thumbTip?.confidence ?? 0) > 0.25
            && (indexTip?.confidence ?? 0) > 0.25
        let pinchDistance = hasReliablePinchPoints
            ? distance(thumbTip!.location, indexTip!.location)
            : .greatestFiniteMagnitude
        let pinchPoint = hasReliablePinchPoints
            ? CGPoint(
                x: (thumbTip!.location.x + indexTip!.location.x) * 0.5,
                y: (thumbTip!.location.y + indexTip!.location.y) * 0.5
            )
            : nil
        return (
            true,
            extendedFingerCount >= 3,
            point,
            pinchDistance <= 0.10,
            pinchPoint
        )
    }

    nonisolated private static func distance(
        _ lhs: CGPoint,
        _ rhs: CGPoint
    ) -> CGFloat {
        hypot(lhs.x - rhs.x, lhs.y - rhs.y)
    }

    func handleHandDetection(
        _ result: (
            isPresent: Bool,
            isOpenPalm: Bool,
            point: CGPoint?,
            isPinching: Bool,
            pinchPoint: CGPoint?
        )
    ) {
        isHandDetectionInFlight = false
        guard isHandTrackingEnabledRequested else { return }

        if result.isPresent {
            if isAwaitingCallFallRescue {
                if rescueTouchStartPoint == nil {
                    let handPoint = result.isPinching
                        ? result.pinchPoint
                        : (result.isOpenPalm ? result.point : nil)
                    if let handPoint {
                        handleCallFallRescueHand(at: handPoint)
                    } else {
                        handleCallFallRescueHandMissing()
                    }
                }
            } else if isPettingDetectionEnabledRequested,
               !isHandTrainingActiveRequested,
               !isEverydayInvitationActive,
               let point = result.point {
                handlePettingHand(at: point)
            }
        } else {
            if isAwaitingCallFallRescue {
                handleCallFallRescueHandMissing()
            }
            if isPettingDetectionEnabledRequested,
               handMissingFrameCount >= 2 {
                resetPettingTracking()
            }
        }

        if isHandTrainingActiveRequested || isEverydayInvitationActive {
            if result.isOpenPalm, let point = result.point {
                handMissingFrameCount = 0
                openPalmFrameCount += 1
                latestOpenPalmPoint = point
                latestOpenPalmDate = .now
                if isHandTrainingActiveRequested {
                    onHandPresenceChanged?(true, point)
                }
                if openPalmFrameCount >= 3 {
                    if isHandTrainingActiveRequested {
                        startHandSniff(near: point)
                        if isFollowingHand {
                            followTrainingHand(at: point)
                        }
                    }
                    scheduleHandPawAttempt(near: point)
                }
            } else {
                handMissingFrameCount += 1
                if handMissingFrameCount >= 3 {
                    openPalmFrameCount = 0
                    latestOpenPalmPoint = nil
                    stopHandSniff()
                    stopFollowingHand()
                    hasSniffedCurrentHand = false
                }
                if handMissingFrameCount == 3 {
                    if isHandTrainingActiveRequested {
                        onHandPresenceChanged?(false, nil)
                    }
                    retractHandPawAttempt()
                    startHandInvitation()
                }
            }
        } else if !result.isPresent {
            handMissingFrameCount += 1
            openPalmFrameCount = 0
        } else {
            handMissingFrameCount = 0
        }
    }
}
