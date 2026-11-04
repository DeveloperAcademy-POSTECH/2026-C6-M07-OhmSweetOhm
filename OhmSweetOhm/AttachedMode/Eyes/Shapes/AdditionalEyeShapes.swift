// AdditionalEyeShapes.swift
// 하트·어지러움 등 기본 눈 위에 겹치는 추가 도형을 그립니다.
// Reduce Motion 설정에 따라 움직임을 줄이며, Path 좌표와 회전 수식이 모양을 결정합니다.

import SwiftUI

/// White spiral laid over the existing brown iris, without rasterizing the eye.
struct DizzySpiralShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for index in 0 ... 200 {
            let t = CGFloat(index) / 200
            let angle = t * .pi * 5.5 - .pi / 2
            let radius = (0.02 + 0.44 * t) * (1 + 0.018 * sin(angle * 7))
            let point = CGPoint(x: rect.midX + cos(angle) * radius * rect.width,
                                y: rect.midY + sin(angle) * radius * rect.height)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

struct ClosedExpressionLine: Shape {
    var upProgress: CGFloat

    var animatableData: CGFloat {
        get { upProgress }
        set { upProgress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let p = min(max(upProgress, 0), 1)
        let edge = 0.35 + 0.35 * p
        let control = 0.98 - 0.96 * p
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * edge))
        path.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.92, y: rect.minY + rect.height * edge),
                          control: CGPoint(x: rect.midX, y: rect.minY + rect.height * control))
        return path
    }
}

struct DizzySpiralView: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let visibility: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reducesMotion || visibility <= 0.001)) { context in
            GeometryReader { proxy in
                DizzySpiralShape()
                    .stroke(.white, style: StrokeStyle(lineWidth: proxy.size.width * 0.042,
                                                      lineCap: .round, lineJoin: .round))
                    .rotationEffect(.degrees(reducesMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: 4) * 90))
            }
        }
        .opacity(visibility)
        .allowsHitTesting(false)
    }
}
