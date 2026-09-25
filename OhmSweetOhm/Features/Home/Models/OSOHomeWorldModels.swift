import CoreGraphics
import Foundation

struct OSONormalizedPoint: Equatable, Sendable {
    let x: CGFloat
    let y: CGFloat

    init(x: CGFloat, y: CGFloat) {
        self.x = min(max(x, 0), 1)
        self.y = min(max(y, 0), 1)
    }

    func rendered(in size: CGSize) -> CGPoint {
        CGPoint(x: x * size.width, y: y * size.height)
    }
}

struct OSONormalizedRect: Equatable, Sendable {
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat

    init(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        self.x = min(max(x, 0), 1)
        self.y = min(max(y, 0), 1)
        self.width = min(max(width, 0), 1 - self.x)
        self.height = min(max(height, 0), 1 - self.y)
    }

    func rendered(in size: CGSize) -> CGRect {
        CGRect(
            x: x * size.width,
            y: y * size.height,
            width: width * size.width,
            height: height * size.height
        )
    }
}

struct OSOHomeLandmark: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let description: String
    let normalizedPosition: OSONormalizedPoint
    let proximityRadius: CGFloat
    let activity: OSOHomeActivity
}

enum OSOHomeActivity: String, Equatable, Sendable {
    case walking
    case eating
    case showering
    case measuringHeight
    case sleeping
    case stretching
    case findingSnack
    case makingPottery
    case displayingPottery
    case playing
    case stackingGrass

    var title: String {
        switch self {
        case .walking: "총총 이동 중"
        case .eating: "밥 먹는 중"
        case .showering: "샤워하는 중"
        case .measuringHeight: "키 재는 중"
        case .sleeping: "낮잠 자는 중"
        case .stretching: "목 늘리는 중"
        case .findingSnack: "간식 찾는 중"
        case .makingPottery: "도예하는 중"
        case .displayingPottery: "작품 자랑 중"
        case .playing: "장난감 놀이 중"
        case .stackingGrass: "풀 정리 중"
        }
    }
}

enum OSOHomeLandmarkDirection: Equatable, Sendable {
    case left
    case visible
    case right
}

enum OSOHomeWorldGeometry {
    static func distance(
        from firstPosition: OSONormalizedPoint,
        to secondPosition: OSONormalizedPoint
    ) -> CGFloat {
        hypot(
            firstPosition.x - secondPosition.x,
            firstPosition.y - secondPosition.y
        )
    }

    static func direction(
        of landmark: OSOHomeLandmark,
        visibleWorldRange: ClosedRange<CGFloat>
    ) -> OSOHomeLandmarkDirection {
        if landmark.normalizedPosition.x < visibleWorldRange.lowerBound {
            return .left
        }

        if landmark.normalizedPosition.x > visibleWorldRange.upperBound {
            return .right
        }

        return .visible
    }
}
