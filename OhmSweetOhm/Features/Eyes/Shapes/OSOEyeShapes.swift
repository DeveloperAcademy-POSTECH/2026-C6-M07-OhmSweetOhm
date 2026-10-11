import SwiftUI

struct OSOScleraShape: Shape {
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

struct OSOFinalScleraShape: Shape {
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

struct OSOIrisRayShape: Shape {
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

struct OSOSmallHighlightShape: Shape {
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

struct OSOFinalSmallHighlightShape: Shape {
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

struct OSOSparkleShape: Shape {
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

struct OSOSmilingEyelidShape: Shape {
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

struct OSOSmilingOuterEyelidShape: Shape {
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

struct OSODisappointedEyelidShape: Shape {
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

struct OSOHeartHighlightShape: Shape {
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
