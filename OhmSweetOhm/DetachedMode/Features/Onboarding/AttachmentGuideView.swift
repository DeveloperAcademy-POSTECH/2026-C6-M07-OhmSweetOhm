import ImageIO
import SwiftUI

/// Shared attachment instruction; callers can keep their current screen as the backdrop.
struct AttachmentGuideView: View {
    var showsStoryBackground = true
    var backgroundImageName = "StoryFirstMeeting"
    var onBack: (() -> Void)? = nil
    var onAttached: () -> Void
    var onDebugPreview: () -> Void
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frame: CGImage?
    @State private var hasFinished = false

    private var isAnimating: Bool { scenePhase == .active && !reduceMotion }

    var body: some View {
        GeometryReader { geometry in
            let guideWidth = min(geometry.size.width * 328 / 402, geometry.size.height * 328 / 874)
            let guideHeight = guideWidth * 336 / 328
            ZStack {
                if showsStoryBackground {
                    Image(backgroundImageName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                        .accessibilityHidden(true)
                }

                Color.black.opacity(0.8)

                Group {
                    if let frame {
                        Image(decorative: frame, scale: 1)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(.white)
                            .padding(70)
                    }
                }
                .frame(width: guideWidth, height: guideHeight)
                .position(x: geometry.size.width * 188 / 402, y: geometry.size.height * 366 / 874)
                .accessibilityHidden(true)

                Text("아이폰을 가로로 돌려서\n양파카에게 붙여보세요")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: max(0, geometry.size.width - 48))
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 548 / 874)
                    .accessibilityIdentifier("ut-attachment-instruction")
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .onAppear {
                guard !hasFinished else { return }
                InterfaceOrientationCoordinator.shared.lockPortrait()
                finishIfAttached()
            }
            .onReceive(deviceConnectionManager.$isPhoneAttached) { isAttached in
                if isAttached == true { finish() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active && !hasFinished {
                    InterfaceOrientationCoordinator.shared.lockPortrait()
                    finishIfAttached()
                }
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
#if DEBUG
            // Temporary shortcut shared by every attachment guide.
            Button("가로모드로 돌리기 (디버깅)", systemImage: "rotate.right") {
                guard scenePhase == .active, !hasFinished else { return }
                hasFinished = true
                onDebugPreview()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .accessibilityIdentifier("attachment-guide-debug-landscape")
#endif
        }
        .overlay(alignment: .topLeading) {
            if let onBack {
                OnboardingBackButton(identifier: "attachment-guide-back", action: onBack)
                    .padding(.leading, 16).padding(.top, 70)
            }
        }
        .statusBarHidden()
        .task(id: isAnimating) { await playGuide() }
    }

    private func finishIfAttached() {
        guard deviceConnectionManager.isPhoneAttached == true else { return }
        finish()
    }

    private func finish() {
        guard scenePhase == .active, !hasFinished else { return }
        hasFinished = true
        onAttached()
    }

    @MainActor
    private func playGuide() async {
        guard let url = Bundle.main.url(forResource: "AttachGuide", withExtension: "gif"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return }
        frame = CGImageSourceCreateImageAtIndex(source, reduceMotion ? count - 1 : 0, nil)
        guard isAnimating else { return }

        let clock = ContinuousClock()
        var deadline = clock.now
        // Decode just the displayed frame, rather than retaining the full GIF.
        while !Task.isCancelled {
            for index in 0..<count {
                guard !Task.isCancelled else { return }
                frame = CGImageSourceCreateImageAtIndex(source, index, nil)
                let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
                let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
                let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                    ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
                deadline += .seconds(max(delay, 0.02))
                do { try await clock.sleep(until: deadline) } catch { return }
            }
        }
    }
}

#Preview {
    AttachmentGuideView(onAttached: {}, onDebugPreview: {})
        .environmentObject(DeviceConnectionManager())
}
