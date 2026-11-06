// EyeShapes.swift
// 흰자·눈꺼풀·눈동자 질감 등 눈을 구성하는 SwiftUI 도형을 정의합니다.
// 입력 사각형에 맞춰 디자인 좌표를 변환하며 애니메이션 값으로 경로를 바꿉니다.
// Path와 보간 수식은 시각적 결과를 결정하므로 숫자 변경은 실제 렌더링과 함께 확인합니다.

import SwiftUI

struct ScleraShape: Shape {
    private static let sourceSize = CGSize(width: 254.7568, height: 248.4987)

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let transform = sourceTransform(from: Self.sourceSize, to: rect)

        path.move(to: CGPoint(x: 254.7568, y: 138.1283).applying(transform))
        path.addCurve(
            to: CGPoint(x: 126.7885, y: 248.4987).applying(transform),
            control1: CGPoint(x: 254.7568, y: 206.7493).applying(transform),
            control2: CGPoint(x: 195.4096, y: 248.4987).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: 114.7764).applying(transform),
            control1: CGPoint(x: 58.1675, y: 248.4987).applying(transform),
            control2: CGPoint(x: 0, y: 183.3975).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 126.7885, y: 0).applying(transform),
            control1: CGPoint(x: 0, y: 46.1554).applying(transform),
            control2: CGPoint(x: 58.1675, y: 0).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 254.7568, y: 138.1283).applying(transform),
            control1: CGPoint(x: 195.4096, y: 0).applying(transform),
            control2: CGPoint(x: 254.7568, y: 69.5072).applying(transform)
        )
        path.closeSubpath()
        return path
    }
}

struct FinalScleraShape: Shape {
    private static let sourceSize = CGSize(width: 578.203613, height: 564)

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let transform = sourceTransform(from: Self.sourceSize, to: rect)

        path.move(to: CGPoint(x: 578.203613, y: 313.5).applying(transform))
        path.addCurve(
            to: CGPoint(x: 287.763031, y: 564).applying(transform),
            control1: CGPoint(x: 578.203613, y: 469.244293).applying(transform),
            control2: CGPoint(x: 443.507324, y: 564).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: 260.5).applying(transform),
            control1: CGPoint(x: 132.018738, y: 564).applying(transform),
            control2: CGPoint(x: 0, y: 416.244293).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 287.763031, y: 0).applying(transform),
            control1: CGPoint(x: 0, y: 104.755707).applying(transform),
            control2: CGPoint(x: 132.018738, y: 0).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 578.203613, y: 313.5).applying(transform),
            control1: CGPoint(x: 443.507324, y: 0).applying(transform),
            control2: CGPoint(x: 578.203613, y: 157.755707).applying(transform)
        )
        path.closeSubpath()
        return path
    }
}

struct IrisRayShape: Shape {
    private static let sourceSize = CGSize(width: 6.13151, height: 85.36952)

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let transform = sourceTransform(from: Self.sourceSize, to: rect)

        path.move(to: CGPoint(x: 3.06576, y: 0).applying(transform))
        path.addLine(to: CGPoint(x: 6.13151, y: 64.57517).applying(transform))
        path.addLine(to: CGPoint(x: 3.06576, y: 85.36952).applying(transform))
        path.addLine(to: CGPoint(x: 0, y: 64.57517).applying(transform))
        path.closeSubpath()
        return path
    }
}

struct SmallHighlightShape: Shape {
    private static let sourceSize = CGSize(width: 41.9526, height: 50.3431)

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let transform = sourceTransform(from: Self.sourceSize, to: rect)

        path.move(to: CGPoint(x: 41.9526, y: 25.1716).applying(transform))
        path.addCurve(
            to: CGPoint(x: 25.1716, y: 50.3431).applying(transform),
            control1: CGPoint(x: 41.9526, y: 39.0734).applying(transform),
            control2: CGPoint(x: 39.0734, y: 50.3431).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: 25.1716).applying(transform),
            control1: CGPoint(x: 11.2697, y: 50.3431).applying(transform),
            control2: CGPoint(x: 0, y: 39.0734).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 25.1716, y: 0).applying(transform),
            control1: CGPoint(x: 0, y: 11.2697).applying(transform),
            control2: CGPoint(x: 11.2697, y: 0).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 41.9526, y: 25.1716).applying(transform),
            control1: CGPoint(x: 39.0734, y: 0).applying(transform),
            control2: CGPoint(x: 41.9526, y: 11.2697).applying(transform)
        )
        path.closeSubpath()
        return path
    }
}

struct FinalSmallHighlightShape: Shape {
    private static let vectorSourceSize = CGSize(width: 41.9526, height: 50.3431)
    private static let groupSourceSize = CGSize(width: 323.560, height: 365.759)

    let nodeSize: CGSize
    let relativeTransform: CGAffineTransform

    func path(in rect: CGRect) -> Path {
        var path = Path()

        path.move(to: transformedPoint(CGPoint(x: 41.9526, y: 25.1716), in: rect))
        path.addCurve(
            to: transformedPoint(CGPoint(x: 25.1716, y: 50.3431), in: rect),
            control1: transformedPoint(CGPoint(x: 41.9526, y: 39.0734), in: rect),
            control2: transformedPoint(CGPoint(x: 39.0734, y: 50.3431), in: rect)
        )
        path.addCurve(
            to: transformedPoint(CGPoint(x: 0, y: 25.1716), in: rect),
            control1: transformedPoint(CGPoint(x: 11.2697, y: 50.3431), in: rect),
            control2: transformedPoint(CGPoint(x: 0, y: 39.0734), in: rect)
        )
        path.addCurve(
            to: transformedPoint(CGPoint(x: 25.1716, y: 0), in: rect),
            control1: transformedPoint(CGPoint(x: 0, y: 11.2697), in: rect),
            control2: transformedPoint(CGPoint(x: 11.2697, y: 0), in: rect)
        )
        path.addCurve(
            to: transformedPoint(CGPoint(x: 41.9526, y: 25.1716), in: rect),
            control1: transformedPoint(CGPoint(x: 39.0734, y: 0), in: rect),
            control2: transformedPoint(CGPoint(x: 41.9526, y: 11.2697), in: rect)
        )
        path.closeSubpath()
        return path
    }

    private func transformedPoint(_ point: CGPoint, in rect: CGRect) -> CGPoint {
        let nodePoint = CGPoint(
            x: point.x * nodeSize.width / Self.vectorSourceSize.width,
            y: point.y * nodeSize.height / Self.vectorSourceSize.height
        )
        let groupPoint = nodePoint.applying(relativeTransform)

        return CGPoint(
            x: rect.minX + (groupPoint.x * rect.width / Self.groupSourceSize.width),
            y: rect.minY + (groupPoint.y * rect.height / Self.groupSourceSize.height)
        )
    }
}

struct SparkleShape: Shape {
    private static let sourceSize = CGSize(width: 36.5394, height: 42.6293)

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let transform = sourceTransform(from: Self.sourceSize, to: rect)

        path.move(to: CGPoint(x: 18.7381, y: 0).applying(transform))
        path.addCurve(
            to: CGPoint(x: 0, y: 21.3146).applying(transform),
            control1: CGPoint(x: 18.0827, y: 14.5042).applying(transform),
            control2: CGPoint(x: 13.1948, y: 19.2847).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 18.7381, y: 42.6293).applying(transform),
            control1: CGPoint(x: 13.1948, y: 22.3296).applying(transform),
            control2: CGPoint(x: 18.0045, y: 27.3949).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 36.5394, y: 21.3146).applying(transform),
            control1: CGPoint(x: 19.5824, y: 26.2217).applying(transform),
            control2: CGPoint(x: 24.3596, y: 23.1681).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 18.7381, y: 0).applying(transform),
            control1: CGPoint(x: 24.3596, y: 19.4612).applying(transform),
            control2: CGPoint(x: 20.5721, y: 15.3074).applying(transform)
        )
        path.closeSubpath()
        return path
    }
}

struct SmilingEyelidShape: Shape {
    private static let sourceSize = CGSize(width: 294.35855103, height: 163.62123108)

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let transform = sourceTransform(from: Self.sourceSize, to: rect)

        path.move(to: CGPoint(x: 0, y: 46.84778595).applying(transform))
        path.addCurve(
            to: CGPoint(x: 294.35855103, y: 46.84778595).applying(transform),
            control1: CGPoint(x: 117.26119995, y: -10.49706650).applying(transform),
            control2: CGPoint(x: 181.69889069, y: -20.53396606).applying(transform)
        )
        path.addLine(to: CGPoint(x: 294.35855103, y: 163.62123108).applying(transform))
        path.addLine(to: CGPoint(x: 0, y: 163.62123108).applying(transform))
        path.closeSubpath()
        return path
    }
}

struct SmilingOuterEyelidShape: Shape {
    private static let sourceSize = CGSize(width: 409.23993683, height: 271.58853912)

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let transform = sourceTransform(from: Self.sourceSize, to: rect)

        path.move(to: CGPoint(x: 45.44396591, y: 0).applying(transform))
        path.addLine(to: CGPoint(x: 324.87930298, y: 0).applying(transform))
        path.addCurve(
            to: CGPoint(x: 311.31539917, y: 162.50933838).applying(transform),
            control1: CGPoint(x: 324.87930298, y: 0).applying(transform),
            control2: CGPoint(x: 409.23993683, y: 271.58853912).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 29.97397423, y: 178.04089355).applying(transform),
            control1: CGPoint(x: 213.39086151, y: 53.43013763).applying(transform),
            control2: CGPoint(x: 105.49153709, y: 87.31320190).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 45.44396591, y: 0).applying(transform),
            control1: CGPoint(x: -45.54358864, y: 268.76858521).applying(transform),
            control2: CGPoint(x: 45.44396591, y: 0).applying(transform)
        )
        path.closeSubpath()
        return path
    }
}

struct DisappointedEyelidShape: Shape {
    private static let sourceSize = CGSize(width: 296.10150146, height: 178.39288330)

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let transform = sourceTransform(from: Self.sourceSize, to: rect)

        path.move(to: CGPoint(x: 16.66607094, y: 0).applying(transform))
        path.addLine(to: CGPoint(x: 296.10150146, y: 0).applying(transform))
        path.addLine(to: CGPoint(x: 272.19641113, y: 178.39288330).applying(transform))
        path.addCurve(
            to: CGPoint(x: 0, y: 171.31503296).applying(transform),
            control1: CGPoint(x: 178.44062805, y: 120.57332611).applying(transform),
            control2: CGPoint(x: 104.25330353, y: 118.99497986).applying(transform)
        )
        path.addLine(to: CGPoint(x: 16.66607094, y: 0).applying(transform))
        path.closeSubpath()
        return path
    }
}

struct HeartHighlightShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let transform = sourceTransform(
            from: CGSize(width: 69, height: 64),
            to: rect
        )

        path.move(to: CGPoint(x: 34.5, y: 64).applying(transform))
        path.addCurve(
            to: CGPoint(x: 31.323267326732672, y: 62.70016034206307).applying(transform),
            control1: CGPoint(x: 33.646039603960396, y: 64).applying(transform),
            control2: CGPoint(x: 32.3480198019802, y: 63.350080171031536).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: 21.310529128808124).applying(transform),
            control1: CGPoint(x: 12.22871287128713, y: 50.38588989845003).applying(transform),
            control2: CGPoint(x: 0, y: 35.95082843399252).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 19.57277227722772, y: 0).applying(transform),
            control1: CGPoint(x: 0, y: 8.756814537680384).applying(transform),
            control2: CGPoint(x: 8.676237623762374, y: 0).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 34.5, y: 9.406734366648852).applying(transform),
            control1: CGPoint(x: 26.336138613861383, y: 0).applying(transform),
            control2: CGPoint(x: 31.45990099009901, y: 3.796900053447355).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 49.46138613861386, y: 0).applying(transform),
            control1: CGPoint(x: 37.57425742574257, y: 3.762693746659541).applying(transform),
            control2: CGPoint(x: 42.66386138613861, y: 0).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 69, y: 21.310529128808124).applying(transform),
            control1: CGPoint(x: 60.357920792079206, y: 0).applying(transform),
            control2: CGPoint(x: 69, y: 8.756814537680384).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 37.676732673267324, y: 62.70016034206307).applying(transform),
            control1: CGPoint(x: 69, y: 35.95082843399252).applying(transform),
            control2: CGPoint(x: 56.77128712871287, y: 50.38588989845003).applying(transform)
        )
        path.addCurve(
            to: CGPoint(x: 34.5, y: 64).applying(transform),
            control1: CGPoint(x: 36.6519801980198, y: 63.350080171031536).applying(transform),
            control2: CGPoint(x: 35.388118811881185, y: 64).applying(transform)
        )
        path.closeSubpath()
        return path
    }
}

enum FigmaBlinkEyelidLayer: Sendable {
    case upper
    case lower
}

/// Both curved edges meet exactly at progress 1, hiding all expression layers.
struct CurvedBlinkEyelidShape: Shape {
    let layer: FigmaBlinkEyelidLayer
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let p = min(max(progress, 0), 1)
        let openY: CGFloat = layer == .upper ? -0.1 : 1.1
        // Slightly overlap at full closure; two separately antialiased edges
        // meeting exactly can otherwise leak a bright line from the iris.
        let overlap = rect.height * 0.006 * pow(p, 8) * (layer == .upper ? 1 : -1)
        let edgeY = rect.minY + rect.height * (openY + (0.54 - openY) * p) + overlap
        let controlY = rect.minY + rect.height * (openY + (0.65 - openY) * p) + overlap
        let outsideY = layer == .upper ? rect.minY - rect.height : rect.maxY + rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: outsideY))
        path.addLine(to: CGPoint(x: rect.minX, y: edgeY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: edgeY),
                          control: CGPoint(x: rect.midX, y: controlY))
        path.addLine(to: CGPoint(x: rect.maxX, y: outsideY))
        path.closeSubpath()
        return path
    }
}

/// The four eyelid vectors from Figma node 2050:37309, flattened into each
/// sclera's 578.203613 × 564 local coordinate space. The animation only changes
/// the source node's Y translation; no opacity, rotation, or scale is introduced.
struct FigmaBlinkEyelidShape: Shape {
    private static let scleraSize = CGSize(width: 578.203613, height: 564)

    let eye: EyeSide
    let layer: FigmaBlinkEyelidLayer
    var progress: CGFloat
    let phase: BlinkPresentationPhase

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let clampedProgress = min(max(progress, 0), 1)
        let motionY = interpolatedMotionY(progress: clampedProgress)
        let point: (CGPoint) -> CGPoint = {
            transformedPoint($0, motionY: motionY, in: rect)
        }

        var path = Path()
        switch layer {
        case .upper:
            let geometry = upperGeometry
            path.move(to: point(geometry.start))
            path.addLine(to: point(geometry.topRight))
            path.addLine(to: point(geometry.curveStart))
            path.addCurve(
                to: point(geometry.curveEnd),
                control1: point(geometry.control1),
                control2: point(geometry.control2)
            )
            path.addLine(to: point(geometry.start))

        case .lower:
            path.move(to: point(CGPoint(x: 0, y: 56.26653289794922)))
            path.addCurve(
                to: point(CGPoint(x: 789, y: 56.26653289794922)),
                control1: point(CGPoint(x: 317.1665344238281, y: -15.886329650878906)),
                control2: point(CGPoint(x: 490.63018798828125, y: -21.570701599121094))
            )
            path.addLine(to: point(CGPoint(x: 789, y: 369.26654052734375)))
            path.addLine(to: point(CGPoint(x: 0, y: 369.26654052734375)))
            path.addLine(to: point(CGPoint(x: 0, y: 56.26653289794922)))
        }
        path.closeSubpath()
        return path
    }

    private func transformedPoint(
        _ point: CGPoint,
        motionY: CGFloat,
        in rect: CGRect
    ) -> CGPoint {
        let transform = nodeTransform
        let stagePoint = CGPoint(
            x: (transform.a * point.x) + (transform.c * point.y) + transform.tx,
            y: (transform.b * point.x) + (transform.d * point.y) + transform.ty + motionY
        )
        let localPoint = CGPoint(
            x: stagePoint.x - scleraOrigin.x,
            y: stagePoint.y - scleraOrigin.y
        )
        return CGPoint(
            x: rect.minX + (localPoint.x * rect.width / Self.scleraSize.width),
            y: rect.minY + (localPoint.y * rect.height / Self.scleraSize.height)
        )
    }

    private var scleraOrigin: CGPoint {
        eye == .left
            ? CGPoint(x: 279, y: 258)
            : CGPoint(x: 1063, y: 258)
    }

    private var nodeTransform: CGAffineTransform {
        switch (eye, layer) {
        case (.left, .upper):
            CGAffineTransform(
                a: 0.9546236991882324,
                b: -0.29781466722488403,
                c: 0.29781466722488403,
                d: 0.9546236991882324,
                tx: 35.3544921875,
                ty: -54.6328125
            )
        case (.right, .upper):
            CGAffineTransform(
                a: -0.9729786515235901,
                b: -0.23089516162872314,
                c: -0.23089516162872314,
                d: 0.9729786515235901,
                tx: 1868.080078125,
                ty: -171.86376953125
            )
        case (.left, .lower):
            CGAffineTransform(
                a: 0.993174135684967,
                b: -0.11664111167192459,
                c: 0.11664111167192459,
                d: 0.993174135684967,
                tx: 152.1572265625,
                ty: 872.02978515625
            )
        case (.right, .lower):
            CGAffineTransform(
                a: 0.9895235300064087,
                b: 0.1443718522787094,
                c: -0.1443718522787094,
                d: 0.9895235300064087,
                tx: 1012.7890625,
                ty: 780
            )
        }
    }

    private var upperGeometry: UpperGeometry {
        if eye == .left {
            UpperGeometry(
                start: CGPoint(x: 44.671810150146484, y: 0),
                topRight: CGPoint(x: 793.6718139648438, y: 0),
                curveStart: CGPoint(x: 749, y: 459.1935729980469),
                control1: CGPoint(x: 466.4306640625, y: 381.3851013183594),
                control2: CGPoint(x: 301.4209289550781, y: 389.3441925048828),
                curveEnd: CGPoint(x: 0, y: 459.1935729980469)
            )
        } else {
            UpperGeometry(
                start: CGPoint(x: 48.48841857910156, y: 0),
                topRight: CGPoint(x: 797.4884033203125, y: 0),
                curveStart: CGPoint(x: 749, y: 520.3253784179688),
                control1: CGPoint(x: 466.4306640625, y: 442.51690673828125),
                control2: CGPoint(x: 301.4209289550781, y: 450.4759979248047),
                curveEnd: CGPoint(x: 0, y: 520.3253784179688)
            )
        }
    }

    private func interpolatedMotionY(progress: CGFloat) -> CGFloat {
        let maximum = layer == .upper
            ? CGFloat(388.9999084472656)
            : CGFloat(-230.99989318847656)
        let open: CGFloat

        switch phase {
        case .generalClosing:
            open = 0
        case .generalOpening:
            open = layer == .upper
                ? -76.00017547607422
                : 42.00011444091797
        case .transition, .nod:
            open = 0
        }

        return open + ((maximum - open) * progress)
    }

    private struct UpperGeometry {
        let start: CGPoint
        let topRight: CGPoint
        let curveStart: CGPoint
        let control1: CGPoint
        let control2: CGPoint
        let curveEnd: CGPoint
    }
}

private func sourceTransform(from sourceSize: CGSize, to rect: CGRect) -> CGAffineTransform {
    CGAffineTransform(
        a: rect.width / sourceSize.width,
        b: 0,
        c: 0,
        d: rect.height / sourceSize.height,
        tx: rect.minX,
        ty: rect.minY
    )
}
