import SwiftUI

struct PetCamControlsView: View {
    @State private var isSnackInteractionActive = false

    let isWalkModeActive: Bool
    let microphoneState: PetCamMicrophoneState
    let transcript: String
    let onHomeTapped: () -> Void
    let onWalkEndTapped: () -> Void
    let onBeginPushToTalk: () -> Void
    let onEndPushToTalk: () -> Void

    var body: some View {
        VStack {
            HStack {
                if isWalkModeActive {
                    walkModeTopControls
                } else {
                    defaultTopControls
                }
            }

            Spacer()

            HStack(alignment: .bottom, spacing: 25) {
                Spacer(minLength: 0)

                PetCamTranscriptView(
                    text: microphoneState == .listening ? transcript : ""
                )

                VStack(spacing: 16) {
                    PetCamSnackButton(
                        isInteractionActive: $isSnackInteractionActive
                    )
                    .zIndex(2)

                    microphoneButton
                        .opacity(isSnackInteractionActive ? 0 : 1)
                        .allowsHitTesting(!isSnackInteractionActive)
                        .zIndex(1)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 28)
    }

    private var defaultTopControls: some View {
        Group {
            VStack(spacing: 16) {
                circularButton(
                    systemName: "house.fill",
                    accessibilityLabel: "홈으로 돌아가기",
                    action: onHomeTapped
                )

                circularButton(
                    systemName: "pawprint.fill",
                    accessibilityLabel: "훈련북",
                    action: {}
                )
            }

            Spacer()
        }
    }

    private var walkModeTopControls: some View {
        Group {
            VStack(spacing: 16) {
                circularButton(
                    systemName: "xmark",
                    accessibilityLabel: "산책 모드 종료",
                    action: onWalkEndTapped
                )

                circularTextButton(
                    title: "2D",
                    accessibilityLabel: "2D 보기",
                    action: {}
                )
            }

            Spacer()

            circularButton(
                systemName: "questionmark",
                accessibilityLabel: "산책 도움말",
                foreground: OSOColors.Orange.deeper,
                action: {}
            )
        }
    }

    private func circularButton(
        systemName: String,
        accessibilityLabel: String,
        foreground: Color = Color.secondary,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(foreground)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.78), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .accessibilityLabel(accessibilityLabel)
    }

    private func circularTextButton(
        title: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Color.secondary)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.78), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .accessibilityLabel(accessibilityLabel)
    }

    private var microphoneButton: some View {
        VStack(spacing: 0) {
            Image(systemName: microphoneSymbolName)
                .font(.system(size: microphoneSymbolSize, weight: .medium))
                .foregroundStyle(OSOColors.Orange.main)
                .frame(width: 74, height: 74)
                .background(OSOColors.Background.icon, in: Circle())
                .overlay {
                    Circle()
                        .stroke(
                            microphoneState == .listening
                                ? OSOColors.Orange.main
                                : .white.opacity(0.9),
                            lineWidth: 1.5
                        )
                }
                .shadow(
                    color: OSOColors.Orange.main.opacity(
                        microphoneState == .listening ? 0.58 : 0.30
                    ),
                    radius: microphoneState == .listening ? 20 : 14,
                    y: 5
                )
                .scaleEffect(microphoneState == .listening ? 0.96 : 1)
        }
        .frame(width: 90, height: 90)
        .contentShape(Rectangle())
        .opacity(microphoneState == .disabled ? 0.2 : 1)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    onBeginPushToTalk()
                }
                .onEnded { _ in
                    onEndPushToTalk()
                }
        )
        .allowsHitTesting(
            microphoneState != .disabled && microphoneState != .analyzing
        )
        .accessibilityElement()
        .accessibilityLabel(microphoneAccessibilityLabel)
        .accessibilityHint("누르고 있는 동안 음성을 인식합니다")
    }

    private var microphoneSymbolName: String {
        switch microphoneState {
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

    private var microphoneSymbolSize: CGFloat {
        switch microphoneState {
        case .analyzing:
            30
        default:
            35
        }
    }

    private var microphoneAccessibilityLabel: String {
        switch microphoneState {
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
