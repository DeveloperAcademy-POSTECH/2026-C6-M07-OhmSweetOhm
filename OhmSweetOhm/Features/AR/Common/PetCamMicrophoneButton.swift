import SwiftUI
import UIKit

struct PetCamMicrophoneButton: View {
    @State private var isTouchDown = false

    let state: PetCamMicrophoneState
    let onBeginPushToTalk: () -> Void
    let onEndPushToTalk: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: symbolName)
                .font(.system(size: symbolSize, weight: .medium))
                .foregroundStyle(OSOColors.Orange.main)
                .frame(width: 74, height: 74)
                .background(OSOColors.Background.icon, in: Circle())
                .overlay {
                    Circle()
                        .stroke(
                            state == .listening || isTouchDown
                                ? OSOColors.Orange.main
                                : .white.opacity(0.9),
                            lineWidth: 1.5
                        )
                }
                .shadow(
                    color: OSOColors.Orange.main.opacity(
                        state == .listening || isTouchDown ? 0.58 : 0.30
                    ),
                    radius: state == .listening || isTouchDown ? 20 : 14,
                    y: 5
                )
                .scaleEffect(state == .listening || isTouchDown ? 0.96 : 1)
        }
        .frame(width: 90, height: 90)
        .contentShape(Rectangle())
        .opacity(state == .disabled ? 0.2 : 1)
        .overlay {
            PetCamImmediatePressSurface(
                onPressBegan: {
                    isTouchDown = true
                    onBeginPushToTalk()
                },
                onPressEnded: {
                    isTouchDown = false
                    onEndPushToTalk()
                }
            )
        }
        .allowsHitTesting(state != .disabled && state != .analyzing)
        .onChange(of: state) { _, newState in
            if newState == .analyzing || newState == .disabled || newState == .error {
                isTouchDown = false
            }
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("누르고 있는 동안 음성을 인식합니다")
    }

    private var symbolName: String {
        switch state {
        case .idle:
            "mic.fill"
        case .listening:
            "waveform"
        case .analyzing:
            "ellipsis"
        case .disabled:
            "mic.slash.fill"
        case .error:
            "exclamationmark.triangle.fill"
        }
    }

    private var symbolSize: CGFloat {
        switch state {
        case .analyzing:
            30
        default:
            35
        }
    }

    private var accessibilityLabel: String {
        switch state {
        case .idle:
            "음성 인식 마이크"
        case .listening:
            "음성을 듣는 중"
        case .analyzing:
            "음성을 분석하는 중"
        case .disabled:
            "사용할 수 없는 음성 인식 마이크"
        case .error:
            "음성 인식 오류, 다시 시도"
        }
    }
}

private struct PetCamImmediatePressSurface: UIViewRepresentable {
    let onPressBegan: () -> Void
    let onPressEnded: () -> Void

    func makeUIView(context: Context) -> PetCamImmediatePressUIView {
        let view = PetCamImmediatePressUIView()
        view.onPressBegan = onPressBegan
        view.onPressEnded = onPressEnded
        return view
    }

    func updateUIView(
        _ uiView: PetCamImmediatePressUIView,
        context: Context
    ) {
        uiView.onPressBegan = onPressBegan
        uiView.onPressEnded = onPressEnded
    }
}

private final class PetCamImmediatePressUIView: UIView {
    var onPressBegan: (() -> Void)?
    var onPressEnded: (() -> Void)?
    private var isPressing = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard !isPressing else { return }
        isPressing = true
        NotificationCenter.default.post(
            name: PetCamMicrophonePressNotification.began,
            object: nil
        )
        onPressBegan?()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        finishPress()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        finishPress()
    }

    private func finishPress() {
        guard isPressing else { return }
        isPressing = false
        NotificationCenter.default.post(
            name: PetCamMicrophonePressNotification.ended,
            object: nil
        )
        onPressEnded?()
    }
}
