import SwiftUI

struct PetCamMicrophoneButton: View {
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
                            state == .listening
                                ? OSOColors.Orange.main
                                : .white.opacity(0.9),
                            lineWidth: 1.5
                        )
                }
                .shadow(
                    color: OSOColors.Orange.main.opacity(
                        state == .listening ? 0.58 : 0.30
                    ),
                    radius: state == .listening ? 20 : 14,
                    y: 5
                )
                .scaleEffect(state == .listening ? 0.96 : 1)
        }
        .frame(width: 90, height: 90)
        .contentShape(Rectangle())
        .opacity(state == .disabled ? 0.2 : 1)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    onBeginPushToTalk()
                }
                .onEnded { _ in
                    onEndPushToTalk()
                }
        )
        .allowsHitTesting(state != .disabled && state != .analyzing)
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
