// EmotionControlView.swift
// 눈 화면과 이름 변경·전사문·소리 설정·BLE 연결 UI를 구성합니다.
// @State는 화면의 임시 상태, @StateObject는 화면이 소유하는 관리자, @EnvironmentObject는 앱에서 공유한 관리자입니다.
// 화면 활성화 때 카메라·듣기·센서를 시작하고 비활성화 또는 화면 종료 때 중단합니다.
// 기본 표정·경청 표정·소리 재생은 각 관리자에 요청하고 화면은 그 결과를 관찰합니다.

import AVFoundation
import AudioToolbox
import SwiftUI

struct EmotionControlView: View {
    var runsStep1: Bool
    var skipsInteractionGuide: Bool
    private enum Step1Phase { case waking, greeting, delay, photoChoice, photo, callName, conversation }
    @State private var step1Phase = Step1Phase.waking
    @State private var step1EyesAwake = false
    @StateObject private var step1VoicePlayer = IdleVoicePlayer()
    @StateObject private var photoVoicePlayer = IdleVoicePlayer()
    private var step1IsGuided: Bool { runsStep1 && step1Phase != .conversation }

    var onStep1Ready: () -> Void
    var onExit: () -> Void
    var onWishCompleted: (String) -> Void
    @State private var wishProgress: AttachedWishProgress?
    var onObservationTranscript: (String, Bool, UInt64) -> Void
    var onObservationEvent: (SeedEvent) -> Void
    var onMemoryPhoto: (Data) -> Void
    var onObservationDizzy: (ObservationDizzyEvent) -> Void
    var onSpeechFinisher: (GreetingSpeechController.DiaryFinisher?) -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @EnvironmentObject private var watchRemote: WatchRemoteReceiver
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @EnvironmentObject private var presentationController: EmotionPresentationController
    @EnvironmentObject private var seedStore: SeedStore
    @AppStorage(AppPreferences.hasCompletedUTKey) private var hasCompletedUT = false
    @AppStorage(AppPreferences.greetingWishStepsKey) private var greetingWishSteps = 0
    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @State private var showsNameEditor = false
    @State private var draftName = ""
    @State private var idleVoiceSchedule = IdleVoiceSchedule()
    @State private var interactionResetID = UUID()
    @State private var showsContextComparison = false
    @State private var showsTranscript = false
    @State private var showsSoundSettings = false
    @State private var showsDevicePicker = false
    @State private var isLandscape = false
    @State private var hidesScreenUI = true
    @State private var onboarding = AttachedOnboardingProgress()
    @StateObject private var snackSoundPlayer = IdleVoicePlayer()
    @StateObject private var wishSongPlayer = IdleVoicePlayer()
    @State private var wishSongRetryID = 0
    @State private var showsWishGuide = false
    @State private var finishedWishGuideID: String?
    @State private var lastKeywordEmotion: Emotion?
    @State private var lastKeywordUtteranceID: UInt64?
    @State private var wishPhotoRetryID = 0
    @State private var photoCaption: String?
    @State private var showsPhotoReflection = false
    @State private var photoBlinkProgress: CGFloat = 0
    @State private var photoCaptured = false
    @State private var photoSequenceFinished = false
    @State private var photoSequenceCancelled = false
    @State private var companionReplyPlaying = false
    @State private var lifecycleScreenID = UUID()

    private func traceLifecycle(_ event: String) {
        LatencyAudit.record("eye_view_\(event)_screen_\(lifecycleScreenID.uuidString.prefix(8))_phase_\(String(describing: scenePhase))_appState_\(UIApplication.shared.applicationState.rawValue)_cancelled_\(Task.isCancelled)")
    }
    @StateObject private var personTrackingController = PersonTrackingController()
    @StateObject private var appleReasoner: AppleEmotionReasoner
    @StateObject private var greetingInteractionController: GreetingInteractionController
    @StateObject private var deviceMotionController = DeviceMotionController()
    @StateObject private var emotionSoundPlayer = EmotionSoundPlayer()
    @StateObject private var listeningSoundPlayer = ListeningSoundPlayer()
    @StateObject private var idleVoicePlayer = IdleVoicePlayer()
    @StateObject private var companionReply = CompanionReplyController(generate: CompanionReplyGenerator.generate)

    init(runsStep1: Bool = false, skipsInteractionGuide: Bool = false, wishID: String? = nil,
         playsWishlistPerformance: Bool = false,
         onStep1Ready: @escaping () -> Void = {},
         onExit: @escaping () -> Void = {},
         onWishCompleted: @escaping (String) -> Void = { _ in },
         onObservationTranscript: @escaping (String, Bool, UInt64) -> Void = { _, _, _ in },
         onObservationEvent: @escaping (SeedEvent) -> Void = { _ in },
         onMemoryPhoto: @escaping (Data) -> Void = { _ in },
         onObservationDizzy: @escaping (ObservationDizzyEvent) -> Void = { _ in },
         onSpeechFinisher: @escaping (GreetingSpeechController.DiaryFinisher?) -> Void = { _ in }) {
        self.runsStep1 = runsStep1
        self.skipsInteractionGuide = skipsInteractionGuide
        self.onStep1Ready = onStep1Ready
        self.onExit = onExit
        self.onWishCompleted = onWishCompleted
        _wishProgress = State(initialValue: AttachedWishProgress(wishID: wishID,
            greetingCompletedSteps: UserDefaults.standard.integer(forKey: AppPreferences.greetingWishStepsKey),
            replaysPerformance: playsWishlistPerformance))
        self.onMemoryPhoto = onMemoryPhoto
        self.onObservationTranscript = onObservationTranscript
        self.onObservationEvent = onObservationEvent
        self.onObservationDizzy = onObservationDizzy
        self.onSpeechFinisher = onSpeechFinisher
        let reasoner = AppleEmotionReasoner()
        _appleReasoner = StateObject(wrappedValue: reasoner)
        _greetingInteractionController = StateObject(wrappedValue:
            GreetingInteractionController(intelligence: reasoner.makeController()))
    }

    private var needsInteractionGuide: Bool {
        !skipsInteractionGuide && !runsStep1 && wishProgress == nil && !hasCompletedUT
    }

    // Both direct expressions and the separate story-listening eye layer use
    // the emotion that was actually accepted for display, never a guessed file.
    private var emotionAudioCue: (id: String, emotion: Emotion)? {
        guard scenePhase == .active, !showsSoundSettings, !companionReplyPlaying,
              !snackSoundPlayer.isSpeaking, !wishSongPlayer.isSpeaking,
              wishProgress?.protectsCelebrationAudio != true else { return nil }
        if presentationController.listeningReactionWeight > 0,
           let emotion = presentationController.listeningEmotion, emotion != .idle {
            return ("story-\(presentationController.listeningVoiceCueID)", emotion)
        }
        let emotion = presentationController.soundCueEmotion
        guard emotion != .idle, emotion == presentationController.displayedEmotion,
              !presentationController.usesEatingSound else { return nil }
        return ("direct-\(presentationController.soundCueID)", emotion)
    }

    private func playSynchronizedEmotion(_ emotion: Emotion) {
        if needsInteractionGuide, emotion == .happy {
            onboarding.happyWasPresented(at: ProcessInfo.processInfo.systemUptime)
        }
        guard scenePhase == .active, !showsSoundSettings, !companionReplyPlaying,
              !watchRemote.isPlayingEatingSound,
              !snackSoundPlayer.isSpeaking, !wishSongPlayer.isSpeaking,
              wishProgress?.protectsCelebrationAudio != true,
              !presentationController.usesEatingSound else { return }
        idleVoicePlayer.stop()
        listeningSoundPlayer.stop()
        emotionSoundPlayer.play(emotion, synchronized: true) { active in
            // Mute only speaker samples: keep pending transcripts and onboarding progress alive.
            greetingInteractionController.speech.setAcknowledgementPlaying(active)
        }
    }

    private var waitsForOnboardingEyeCover: Bool {
        needsInteractionGuide && (onboarding.step == .prank || onboarding.step == .prankReaction)
    }

    private var showsCarrotGuide: Bool {
        watchRemote.showsCarrot || (needsInteractionGuide && onboarding.step == .carrot)
    }

    private var interactionGuide: (message: LocalizedStringKey, identifier: String)? {
        if runsStep1 { return nil }
        if let wishProgress {
            if wishProgress.step == .openingPerformance { return nil }
            if wishProgress.kind == .greeting && !wishProgress.usesSubtitle && !showsWishGuide { return nil }
            return (LocalizedStringKey(wishProgress.message), "eye-wish-\(wishProgress.guideID)")
        }
        if needsInteractionGuide, onboarding.step == .photoNotice, photoSequenceFinished {
            return (photoCaptured ? "이 순간을 사진으로 남겼어요" : "사진을 찍지 못했어요", "eye-onboarding-photoNotice")
        }
        guard needsInteractionGuide || onboarding.step == .finished,
              let message = onboarding.message else { return nil }
        return (LocalizedStringKey(message), "eye-onboarding-\(onboarding.step)")
    }

    private var interactionSessionID: String {
        "\(scenePhase)-\(appleReasoner.mode.rawValue)-\(interactionResetID)"
    }

    private var interactionSubtitle: String? {
        if let wishProgress, wishProgress.usesSubtitle { return wishProgress.message }
        if onboarding.step == .eating { return onboarding.message }
        return nil
    }

    private func selectReactionMode(_ mode: AppleEmotionReasoner.Mode) {
        guard mode != appleReasoner.mode else { return }
        // 이전 판단과 입력을 먼저 취소한 뒤 새 모드로 다시 시작합니다.
        greetingInteractionController.stop()
        companionReply.stop()
        presentationController.invalidateListeningTranscript()
        appleReasoner.selectMode(mode)
    }

    private func startNewConversation() {
        greetingInteractionController.stop()
        companionReply.stop()
        presentationController.invalidateListeningTranscript()
        appleReasoner.clearEvaluations()
        interactionResetID = UUID()
    }

    @MainActor
    /// Reuse the toast's actual completion instead of starting independent timers.
    private func waitForWishGuide(_ guideID: String) async -> Bool {
        while finishedWishGuideID != guideID {
            guard !Task.isCancelled, scenePhase == .active,
                  wishProgress?.guideID == guideID else { return false }
            do { try await Task.sleep(for: .milliseconds(50)) } catch { return false }
        }
        return !Task.isCancelled && scenePhase == .active
    }

    @MainActor
    private func runStep1Phase() async {
        guard runsStep1, scenePhase == .active else { return }
        do {
            switch step1Phase {
            case .waking:
                while !isLandscape {
                    try await Task.sleep(for: .milliseconds(50))
                }
                presentationController.start(reducesMotion: reducesMotion)
                step1EyesAwake = false
                presentationController.presentWakeUp {
                    guard scenePhase == .active, step1Phase == .waking else { return }
                    step1EyesAwake = true
                    presentationController.presentImmediateEmotion(.idle)
                }
                for resource in ["YampacaIdle_yangpa", "YampacaIdle_paka"] {
                    try Task.checkCancellation()
                    step1VoicePlayer.playResource(resource) { active in
                        greetingInteractionController.speech.setPetVocalizing(active)
                    }
                    while step1VoicePlayer.isSpeaking {
                        try await Task.sleep(for: .milliseconds(50))
                    }
                    try Task.checkCancellation()
                    try await Task.sleep(for: .milliseconds(250))
                }
                while !step1EyesAwake {
                    try await Task.sleep(for: .milliseconds(50))
                }
                step1Phase = .greeting
            case .greeting, .photoChoice, .callName, .conversation:
                break
            case .delay:
                try await Task.sleep(for: .seconds(10))
                #if (DAYTIME || NIGHTTIME) && !ONBOARDING_FIRST
                step1Phase = .photoChoice
                #else
                step1Phase = .photo
                #endif
            case .photo:
                await takeEntryPhoto()
                try Task.checkCancellation()
                guard scenePhase == .active else { return }
                step1Phase = .callName
            }
        } catch {
            // The phase remains available to resume when the app becomes active.
        }
    }

    private func takeEntryPhoto() async {
        guard scenePhase == .active, !photoSequenceFinished, !photoSequenceCancelled else { return }
        defer {
            photoCaption = nil
            showsPhotoReflection = false
            personTrackingController.setReflectionEnabled(false)
            photoBlinkProgress = 0
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 15
        while !personTrackingController.canCaptureMemoryPhoto || !isLandscape {
            guard !Task.isCancelled, !photoSequenceCancelled else { return }
            if personTrackingController.cameraMessage != nil || ProcessInfo.processInfo.systemUptime >= deadline {
                photoCaption = "카메라를 사용할 수 없어 사진을 찍지 못했어요"
                photoSequenceFinished = true
                try? await Task.sleep(for: .seconds(2.5))
                return
            }
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
        }
        personTrackingController.setReflectionEnabled(true)
        showsPhotoReflection = true
        photoCaption = runsStep1 ? "양파카가 이 순간을 기억하고 싶은 것 같아요" : "사진을 찍을게요"
        do {
            try await Task.sleep(for: .seconds(2))
            for number in [3, 2, 1] {
                guard !photoSequenceCancelled else { return }
                if !personTrackingController.canCaptureMemoryPhoto {
                    photoCaption = "카메라를 사용할 수 없어 사진을 찍지 못했어요"
                    photoSequenceFinished = true
                    try await Task.sleep(for: .seconds(2))
                    return
                }
                photoCaption = String(number)
                try await Task.sleep(for: .seconds(1))
            }
            guard !photoSequenceCancelled else { return }
            if !personTrackingController.canCaptureMemoryPhoto {
                photoCaption = "카메라를 사용할 수 없어 사진을 찍지 못했어요"
                photoSequenceFinished = true
                try await Task.sleep(for: .seconds(2))
                return
            }
            withAnimation(.easeIn(duration: 0.12)) { photoBlinkProgress = 1 }
            try await Task.sleep(for: .milliseconds(150))
            guard !photoSequenceCancelled else { return }
            photoCaptured = false
            personTrackingController.captureMemoryPhoto(before: ProcessInfo.processInfo.systemUptime + 1.5) { data in
                guard !photoSequenceCancelled else { return }
                onMemoryPhoto(data)
                photoCaptured = true
                photoCaption = "찰칵!"
                photoVoicePlayer.playResource("YampacaIdle_paka") { active in
                    greetingInteractionController.speech.setAcknowledgementPlaying(active)
                }
            }
            let captureDeadline = ProcessInfo.processInfo.systemUptime + 1.5
            while !photoCaptured && ProcessInfo.processInfo.systemUptime < captureDeadline {
                guard !photoSequenceCancelled else { return }
                try await Task.sleep(for: .milliseconds(30))
            }
            photoSequenceFinished = true
            if !photoCaptured { photoCaption = "사진을 찍지 못했어요" }
            showsPhotoReflection = false
            personTrackingController.setReflectionEnabled(false)
            try await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 0.18)) { photoBlinkProgress = 0 }
            try await Task.sleep(for: .seconds(1))
        } catch { return }
    }

    private func selectSpeechClassifier(_ model: SpeechClassifierModel) {
        guard model != appleReasoner.speechClassifierModel else { return }
        greetingInteractionController.stop()
        companionReply.stop()
        presentationController.invalidateListeningTranscript()
        appleReasoner.selectSpeechClassifierModel(model)
        interactionResetID = UUID()
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            AnimatedEyesView(
                presentationController: presentationController,
                gazeOffset: personTrackingController.gazeOffset,
                tracksPerson: personTrackingController.gazePhase != .searching,
                showsCarrotGuide: showsCarrotGuide,
                showsMemorySparkles: needsInteractionGuide && onboarding.remainingMemoryMessages > 0,
                cameraReflectionFrame: personTrackingController.reflectionFrame,
                photoPreviewActive: showsPhotoReflection || watchRemote.showsPhotoReflection,
                photoBlinkProgress: max(photoBlinkProgress, watchRemote.photoBlinkProgress)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(watchRemote.status).font(.caption)
                        Text("표시 중: \(visibleEmotion.title)")
                            .accessibilityIdentifier("production-emotion-status")
                        if appleReasoner.mode == .apple {
                            Text(appleReasoner.availabilityMessage)
                                .accessibilityIdentifier("apple-intelligence-availability")
                        }

#if DEBUG
                        if personTrackingController.cameraMessage == nil {
                            Text(personTrackingController.trackingStatus)
                                .accessibilityIdentifier("production-person-tracking-status")
                        }
                        Text(greetingInteractionController.status)
                            .accessibilityIdentifier("production-greeting-detection-status")
                        Text(greetingInteractionController.fistStatus)
                            .accessibilityIdentifier("production-fist-detection-status")
                        Text(idleVoicePlayer.status)
                            .accessibilityIdentifier("idle-voice-status")
                        Text(deviceMotionController.status)
                            .accessibilityIdentifier("production-motion-status")
                        EmotionIntelligenceStatus(intelligence: greetingInteractionController.intelligence)
#endif

                        if let message = personTrackingController.cameraMessage {
                            Text(message)
                                .accessibilityIdentifier("production-hand-tracking-message")
                        }
                        GreetingListeningStatus(speech: greetingInteractionController.speech)
                        if personTrackingController.cameraMessage != nil || greetingInteractionController.speech.message != nil {
                            OpenSettingsButton()
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.72))

                    Spacer()
                }

                Spacer(minLength: 0)

                if needsInteractionGuide && onboarding.canAdvanceManually {
                    Button {
                        onboarding.advanceToNextStep()
                        restartManualOnboardingStep()
                    } label: {
                        Label("말하지 않고 다음 단계", systemImage: "chevron.right")
                            .frame(minHeight: 44)
                            .padding(.horizontal, 16)
                    }
                    .font(.callout.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .tint(Colors.Orange.main)
                    .accessibilityHint("발화 없이 현재 안내를 건너뛰고 다음 온보딩 단계로 이동해요")
                    .accessibilityIdentifier("next-attached-onboarding-step")
                }

                controls
            }
            .safeAreaPadding(12)
            .opacity(hidesScreenUI ? 0 : 1)
            .allowsHitTesting(!hidesScreenUI)
            .accessibilityHidden(hidesScreenUI)
        }
        .overlay(alignment: .bottom) {
            if runsStep1, step1Phase == .photoChoice {
                VStack(spacing: 16) {
                    AttachedSubtitleView("양파카가 이 순간을 기억하고 싶은 것 같아요")
                    HStack(spacing: 24) {
                        Button("YES") {
                            step1Phase = .photo
                        }
                        .accessibilityLabel("YES, 사진 찍기")
                        .accessibilityIdentifier("step1-photo-yes")

                        Button("NO") {
                            step1Phase = .callName
                        }
                        .accessibilityLabel("NO, 이름 부르기로 넘어가기")
                        .accessibilityIdentifier("step1-photo-no")
                    }
                    .font(.title3.bold())
                    .buttonStyle(.borderedProminent)
                    .tint(Colors.Orange.main)
                    .controlSize(.large)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
                .accessibilityIdentifier("step1-photo-choice")
            } else if let remoteCaption = watchRemote.photoCaption {
                AttachedSubtitleView(remoteCaption)
                    .accessibilityIdentifier("remote-photo-countdown")
            } else if let photoCaption {
                AttachedSubtitleView(photoCaption)
                    .padding(.bottom, 20)
                    .accessibilityIdentifier("memory-photo-caption")
                    .allowsHitTesting(false)
            } else if wishProgress?.awaitsPhoto == true, photoSequenceFinished, !photoCaptured {
                Button("사진 다시 찍기") {
                    photoSequenceFinished = false
                    wishPhotoRetryID += 1
                }
                .buttonStyle(.bordered)
                .tint(.white)
                .padding(.bottom, 20)
                .accessibilityIdentifier("retry-wishlist-photo")
            } else if let subtitle = companionReply.subtitle {
                AttachedSubtitleView(subtitle)
                    .padding(.horizontal, 24).padding(.bottom, 20)
                    .accessibilityLabel("양파카: \(subtitle)")
                    .accessibilityIdentifier("companion-reply-subtitle")
                    .allowsHitTesting(false)
            } else if let guide = interactionGuide {
                Group {
                    if let subtitle = interactionSubtitle {
                        AttachedSubtitleView(subtitle)
                    } else {
                        GuidingMessageView(guide.message)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityIdentifier(guide.identifier)
                .padding(.horizontal, 24)
                .padding(.bottom, hidesScreenUI ? 24 : 68)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if wishProgress?.step == .singing, wishSongPlayer.lastError != nil {
                Button("노래 다시 재생", systemImage: "arrow.clockwise") {
                    wishSongRetryID += 1
                }
                .buttonStyle(.borderedProminent)
                .padding(20)
                .accessibilityIdentifier("wish-song-retry")
            }
        }
        .onChange(of: needsInteractionGuide && onboarding.step == .prank, initial: true) { _, waiting in
            personTrackingController.cameraCoverageSensitivity = waiting ? .onboarding : .standard
        }
        .animation(.easeOut(duration: reducesMotion ? 0.1 : 0.3), value: onboarding.step)
        .onReceive(deviceConnectionManager.carrotEvents) { _ in completeCarrotGuide() }
        .onReceive(deviceConnectionManager.nfcTags) { _ in completeCarrotGuide() }
        .onReceive(deviceConnectionManager.sentActions) { action in
            guard action == .dance, scenePhase == .active else { return }
            playDanceSong()
        }
        .task(id: "\(onboarding.step)-\(scenePhase)") {
            guard needsInteractionGuide, scenePhase == .active else { return }
            let step = onboarding.step
            switch step {
            case .waking:
                // Progress belongs to the onboarding task, not the replaceable eye animation.
                do { try await Task.sleep(for: .milliseconds(3600)) } catch { return }
            case .memory:
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
            case .photoNotice:
                await takeEntryPhoto()
                guard !Task.isCancelled, scenePhase == .active, onboarding.step == .photoNotice else { return }
                onboarding.finishPresentation()
                onboarding.finishPresentation()
                presentationController.presentImmediateEmotion(.idle)
                return
            case .photoReassurance:
                // The normal path advances under closed lids. This fallback also advances
                // when a care/emotion request has replaced that animation.
                do { try await Task.sleep(for: .milliseconds(3600)) } catch { return }
            case .eating:
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
            case .prankReaction:
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            default: return
            }
            guard !Task.isCancelled, scenePhase == .active, onboarding.step == step else { return }
            onboarding.finishPresentation()
            if step == .waking { presentOnboardingMemoryMessages() }
            if step == .photoReassurance { presentationController.presentImmediateEmotion(.idle) }
        }

        .task(id: "before-meeting-\(onboarding.step)-\(scenePhase)") {
            guard needsInteractionGuide, scenePhase == .active, onboarding.step == .beforeMeeting else { return }
            while !Task.isCancelled {
                let speech = greetingInteractionController.speech
                if onboarding.updateBeforeMeeting(at: ProcessInfo.processInfo.systemUptime,
                                                  lastVoiceAt: speech.lastDetectedVoiceAt,
                                                  speaking: speech.isUserSpeaking) {
                    presentationController.presentImmediateEmotion(.questioned)
                }
                do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
            }
        }

        .task(id: "conversation-\(onboarding.step)-\(scenePhase)") {
            guard needsInteractionGuide, scenePhase == .active,
                  onboarding.step == .favoriteSong || onboarding.step == .dislikedFood else { return }
            while !Task.isCancelled {
                let speech = greetingInteractionController.speech
                let emotion: Emotion = onboarding.step == .favoriteSong ? .happy : .disappointed
                if onboarding.updateConversation(at: ProcessInfo.processInfo.systemUptime,
                                                 lastVoiceAt: speech.lastDetectedVoiceAt,
                                                 speaking: speech.isUserSpeaking) {
                    presentationController.presentImmediateEmotion(emotion)
                } else if onboarding.awaitsHappyPresentation, !presentationController.isReacting {
                    // Retry if another expression superseded the requested Happy transition.
                    presentationController.presentImmediateEmotion(.happy)
                }
                do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
            }
        }

        .task(id: "wish-\(String(describing: wishProgress?.step))-\(scenePhase)-\(wishSongRetryID)") {
            guard scenePhase == .active else { wishSongPlayer.stop(); return }
            if wishProgress?.step == .openingPerformance {
                while !isLandscape || !presentationController.canPresentGuide {
                    guard !Task.isCancelled, scenePhase == .active else { return }
                    do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                }
                guard !Task.isCancelled else { return }
                wishProgress?.finishPerformanceOpening()
                return
            }
            if wishProgress?.step == .singing {
                playDanceSong()
                // Playback preparation can fail, so trigger only after audio starts.
                if wishSongPlayer.isSpeaking, deviceConnectionManager.state.isReady {
                    deviceConnectionManager.sendAction(.dance)
                }
                while wishSongPlayer.isSpeaking {
                    do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                }
                guard !Task.isCancelled, scenePhase == .active else { return }
                wishProgress?.finishSongPlayback(
                    completed: wishSongPlayer.completedResource == AttachedWishProgress.songResource)
                return
            }
            guard wishProgress?.step == .achieved || wishProgress?.step == .celebration else { return }
            // Let any existing acknowledgement finish before starting the reward song.
            while snackSoundPlayer.isSpeaking {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
            if let progress = wishProgress, progress.kind == .greeting, progress.step == .achieved {
                guard await waitForWishGuide(progress.guideID) else { return }
            } else {
                do { try await Task.sleep(for: .seconds(wishProgress?.celebrationDelay ?? 2)) } catch { return }
            }
            guard !Task.isCancelled, scenePhase == .active else { return }
            wishProgress?.finishCelebration()
        }
        .contentShape(Rectangle())
        .onGeometryChange(for: Bool.self) { geometry in
            geometry.size.width > geometry.size.height
        } action: { landscape in
            isLandscape = landscape
            hidesScreenUI = landscape
        }
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 1.5)
                .onEnded { _ in
                    guard isLandscape else { return }
                    hidesScreenUI.toggle()
                }
        )

        .alert("이름 변경", isPresented: $showsNameEditor) {
            TextField("양파카", text: $draftName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("취소", role: .cancel) {}
            Button("저장") {
                petName = AppPreferences.normalizedPetName(draftName)
            }
            .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text("이 이름으로 부르면 Happy 표정으로 반응해요.")
        }
        .onChange(of: petName) { _, _ in
            greetingInteractionController.speech.refreshPetName()
        }
        .sheet(isPresented: $showsContextComparison) {
            EmotionContextComparisonView(
                reasoner: appleReasoner,
                intelligence: greetingInteractionController.intelligence,
                presentation: presentationController,
                speech: greetingInteractionController.speech,
                onModeChanged: selectReactionMode,
                onClassifierChanged: selectSpeechClassifier,
                onNewConversation: startNewConversation)
        }
        .sheet(isPresented: $showsTranscript) {
            SpeechTranscriptView(
                speech: greetingInteractionController.speech,
                intelligence: greetingInteractionController.intelligence,
                presentation: presentationController,
                onSubmitText: { text in
                    if greetingInteractionController.speech.submitText(text),
                       needsInteractionGuide, onboarding.step == .beforeMeeting {
                        let now = ProcessInfo.processInfo.systemUptime
                        _ = onboarding.updateBeforeMeeting(at: now, lastVoiceAt: now, speaking: true)
                        _ = onboarding.updateBeforeMeeting(at: now, lastVoiceAt: now, speaking: false)
                    }
                }
            )
        }
        .sheet(isPresented: $showsSoundSettings) {
            SoundLevelView(player: emotionSoundPlayer, listeningPlayer: listeningSoundPlayer,
                           idlePlayer: idleVoicePlayer, presentation: presentationController) {
                greetingInteractionController.speech.setPetVocalizing($0)
            }
        }
        .sheet(isPresented: $showsDevicePicker) {
            NavigationStack {
                ConnectionView(manager: deviceConnectionManager)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("완료") { showsDevicePicker = false }
                        }
                    }
            }
        }
        .persistentSystemOverlays(.hidden)
        .accessibilityIdentifier("production-eye-landscape-screen")
        .onChange(of: watchRemote.cancellationID) { _, _ in
            wishSongPlayer.stop()
            snackSoundPlayer.stop()
            emotionSoundPlayer.stop()
            listeningSoundPlayer.stop()
            idleVoicePlayer.stop()
        }
        .onAppear {
            watchRemote.claimEyeScreen(lifecycleScreenID)
            if wishProgress?.kind == .greeting, wishProgress?.greetingCompletedSteps == 3,
               wishProgress?.isPerformanceReplay == false {
                onWishCompleted("greeting")
            }
            companionReply.start()
            companionReply.onReply = { reply in
                guard UIApplication.shared.applicationState == .active,
                      !step1IsGuided, isLandscape, photoCaption == nil, wishProgress == nil,
                      !showsSoundSettings, !presentationController.speechIsActive,
                      !greetingInteractionController.speech.isUserSpeaking,
                      !emotionSoundPlayer.isPlaying, !idleVoicePlayer.isSpeaking,
                      !snackSoundPlayer.isSpeaking, !wishSongPlayer.isSpeaking else { return false }
                listeningSoundPlayer.stop()
                emotionSoundPlayer.play(reply.emotion, synchronized: true,
                    onPlaybackStarted: { companionReply.show(reply) },
                    onActivityChanged: { companionReplyPlaying = $0 })
                return emotionSoundPlayer.isPlaying
            }
            watchRemote.activeCamera = personTrackingController
            watchRemote.onPhotoVoiceActivity = { active in
                if active {
                    idleVoicePlayer.stop()
                    emotionSoundPlayer.stop()
                    listeningSoundPlayer.stop()
                }
                greetingInteractionController.speech.setAcknowledgementPlaying(active)
            }
            watchRemote.isEyeScreenActive = true
            onSpeechFinisher {
                step1VoicePlayer.stop()
                photoVoicePlayer.stop()
                companionReply.stop()
                deviceMotionController.stop()
                personTrackingController.stop()
                snackSoundPlayer.stop()
                wishSongPlayer.stop()
                idleVoicePlayer.stop()
                emotionSoundPlayer.stop()
                listeningSoundPlayer.stop()
                await greetingInteractionController.finishForDiary()
            }
            presentationController.onEmotionVoiceRequested = playSynchronizedEmotion
            traceLifecycle("appear")
            // The screen owns the shared presenter. A child renderer or sheet
            // must not stop it while speech callbacks remain active.
            if scenePhase == .active {
                presentationController.defersListeningReactionsDuringSpeech = true
                presentationController.start(reducesMotion: reducesMotion)
                if !needsInteractionGuide && !runsStep1 { presentationController.presentWakeUp() }
            }
        }
        .task {
            UIApplication.shared.isIdleTimerDisabled = true
            do { try LandscapeAudioSession.prepare() }
            catch {
#if DEBUG
                print("가로 화면 오디오 세션 준비 실패: \(error)")
#endif
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in
            guard scenePhase == .active else { return }
            greetingInteractionController.speech.refreshOutputRoute()
            do { try LandscapeAudioSession.protectSpeakerOutput() }
            catch {
#if DEBUG
                print("스피커 출력 경로 복구 실패: \(error)")
#endif
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                step1VoicePlayer.stop()
                photoVoicePlayer.stop()
            }
        }
        .onDisappear {
            step1VoicePlayer.stop()
            photoVoicePlayer.stop()
        }
        .task(id: "step1-\(step1Phase)-\(scenePhase)") {
            await runStep1Phase()
        }
        .task(id: "entry-photo-\(scenePhase)-\(wishProgress?.awaitsPhoto == true)-\(wishPhotoRetryID)") {
            // Free interaction starts listening immediately; photos require a remote request.
            guard !runsStep1, !skipsInteractionGuide else { return }
            if let progress = wishProgress {
                guard progress.awaitsPhoto, scenePhase == .active else { return }
                // The five seconds begin when the eyes are ready and the guide actually appears.
                guard await waitForWishGuide(progress.guideID),
                      wishProgress?.awaitsPhoto == true else { return }
                await takeEntryPhoto()
                guard !Task.isCancelled, scenePhase == .active, photoCaptured else { return }
                if wishProgress?.receivePhotoCaptured() == true, let progress = wishProgress {
                    greetingWishSteps = progress.greetingCompletedSteps
                }
            } else {
                // The onboarding step owns its announcement and countdown.
                guard !needsInteractionGuide else { return }
                await takeEntryPhoto()
            }
        }
        .task(id: "wish-guide-\(scenePhase)-\(wishProgress?.guideID ?? "none")") {
            showsWishGuide = false
            finishedWishGuideID = nil
            guard scenePhase == .active, wishProgress?.kind == .greeting,
                  wishProgress?.step != .openingPerformance,
                  let guideID = wishProgress?.guideID else { return }
            while !isLandscape || !presentationController.canPresentGuide {
                guard !Task.isCancelled, scenePhase == .active else { return }
                do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            showsWishGuide = true
            do { try await Task.sleep(for: .seconds(AttachedWishProgress.guideDuration)) } catch { return }
            withAnimation(.easeOut(duration: 0.2)) { showsWishGuide = false }
            finishedWishGuideID = guideID
        }
        .task(id: interactionSessionID) {
            appleReasoner.refreshAvailability()
            traceLifecycle("phase_task_enter")
            defer { traceLifecycle("phase_task_exit") }
            let greeting = greetingInteractionController
            if scenePhase == .active {
                companionReply.start()
                presentationController.start(reducesMotion: reducesMotion)
                startOnboardingOpening()
                await personTrackingController.start(
                    onFistSample: { [weak greeting] hand, time in
                        guard !step1IsGuided else { return }
                        if waitsForOnboardingEyeCover { return }
                        greeting?.receiveFist(hand, at: time)
                    },
                    onRaisedHandsSample: { [weak greeting] hands, face, time in
                        guard !step1IsGuided else { return }
                        if waitsForOnboardingEyeCover { return }
                        greeting?.receiveRaisedHands(hands, face: face, at: time)
                    },
                    onCameraCovered: { [weak greeting] time in
                        guard !step1IsGuided else { return }
                        if completeOnboardingPrank() { return }
                        greeting?.receiveCameraCovered(at: time)
                        presentationController.presentImmediateEmotion(.questioned)
                    },
                    onTrackingReset: { [weak greeting] in
                        greeting?.resetHand()
                    }
                )
                traceLifecycle("camera_start_returned")
                guard !Task.isCancelled else { return }
                await greeting.start(
                    onGreeting: {
                        presentationController.presentImmediateEmotion(.greeting)
                    },
                    onAngry: { presentationController.presentImmediateEmotion(.angry) },
                    onOfferhand: {
                        presentationController.presentImmediately(.action(.offerHand))
                    },
                    onSurprised: { presentationController.presentImmediateEmotion(.surprised) },
                    onWink: {
                        guard scenePhase == .active else { return }
                        presentationController.start(reducesMotion: reducesMotion)
                        presentationController.presentWink()
                    },
                    onEmotion: {
                        guard !step1IsGuided else { return }
                        presentationController.presentEmotion($0)
                    },
                    canReactToName: {
                        if step1IsGuided { return step1Phase == .callName }
                        if let progress = wishProgress, progress.kind == .greeting { return progress.awaitsNameCall }
                        return !needsInteractionGuide || onboarding.step == .callName
                    },
                    onNameCall: { _, id in
                        // Name recognition is immediate; guide milestones consume the same event
                        // without waiting for a final result that speaker playback may interrupt.
                        if runsStep1, step1Phase == .callName {
                            step1Phase = .conversation
                            onStep1Ready()
                        } else if needsInteractionGuide, onboarding.step == .callName {
                            onboarding.receiveNameCall()
                        } else if wishProgress?.awaitsNameCall == true,
                                  wishProgress?.receiveNameCall(utteranceID: id) == true,
                                  let progress = wishProgress {
                            greetingWishSteps = progress.greetingCompletedSteps
                            onWishCompleted(progress.kind.rawValue)
                        }
                        presentationController.presentImmediateEmotion(skipsInteractionGuide ? .questioned : .happy)
                    },
                    nameCallEmotion: skipsInteractionGuide ? .questioned : .happy,
                    onAcknowledgement: { emotion in
                        guard !step1IsGuided else { return }
                        presentationController.acknowledgeEmotion(emotion)
                    },
                    onVoiceActivity: { active in
                        if active && companionReplyPlaying { emotionSoundPlayer.stop() }
                        companionReply.observeVoice(active,
                            speechEndedAt: active ? nil : greeting.speech.captureTiming.endedAt)
                        idleVoiceSchedule.observeUserSpeech(active)
                        if active { idleVoicePlayer.stop() }
                        presentationController.setSpeechActive(active)
                    },
                    onVoiceScale: { presentationController.setSpeechIrisScale($0) },
                    onListeningTranscript: { text, isFinal in
                        guard !step1IsGuided else { return }
                        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            idleVoiceSchedule.observeTranscript()
                            idleVoicePlayer.stop()
                        }
                        presentationController.observeListeningTranscript(text, isFinal: isFinal)
                    },
                    onDiaryTranscript: { text, isFinal, id in
                        onObservationTranscript(text, isFinal, id)
                        companionReply.observeTranscript(text, isFinal: isFinal, id: id)
                    },
                    consumeImmediateSpeech: { text, isFinal, id in
                        if skipsInteractionGuide, let emotion = InteractionSpeechRule.emotion(for: text) {
                            if lastKeywordUtteranceID != id || lastKeywordEmotion != emotion {
                                lastKeywordUtteranceID = id
                                lastKeywordEmotion = emotion
                                greeting.protectImmediateSpeechEmotion(emotion)
                                presentationController.presentImmediateEmotion(emotion)
                            }
                            return true
                        }
                        return false
                    },
                    consumeWishSpeech: { text, isFinal, id in
                        if wishProgress != nil {
                            if wishProgress?.receiveSpeech(text, isFinal: isFinal,
                                faceDetected: personTrackingController.canCalibrate,
                                petName: petName, utteranceID: id) == true,
                               let wishProgress {
                                onWishCompleted(wishProgress.kind.rawValue)
                            }
                            if let progress = wishProgress, progress.kind == .greeting {
                                greetingWishSteps = progress.greetingCompletedSteps
                            }
                            // Wait for commitment before a voiced reaction can pause recognition.
                            // The committed turn still uses the normal wink/hand/greeting response.
                            return !isFinal
                        }
                        return false
                    },
                    consumeTutorialSpeech: { text, isFinal, id in
                        if step1IsGuided {
                            if step1Phase == .greeting, SpeechPhrasePolicy.isImmediateGreeting(text) {
                                presentationController.presentImmediateEmotion(.greeting)
                                step1Phase = .delay
                            }
                            return true
                        }
                        guard wishProgress == nil else { return false }
                        if waitsForOnboardingEyeCover { return true }
                        guard needsInteractionGuide, onboarding.step != .finished else { return false }
                        if isFinal {
                            let previous = onboarding.step
                            onboarding.receiveSpeech(text, utteranceID: id)
                            if previous == .greeting && onboarding.step == .callName {
                                presentationController.presentImmediateEmotion(.greeting)

                            }
                        }
                        return true
                    },
                    onListeningInvalidated: { presentationController.invalidateListeningTranscript() },
                    onListeningReaction: { decision in
                        guard !step1IsGuided else { return }
                        companionReply.observeEmotion(decision.storyEmotion, id: decision.utteranceID)
                        presentationController.presentListeningReaction(decision)
                    },
                    onSeed: { event in
                        // Use the existing classification and emotion before the
                        // inventory applies reward quotas or persistence rules.
                        onObservationEvent(event)
                        seedStore.record(event)

                    },
                    currentEmotion: presentationController.displayedEmotion
                )
                traceLifecycle("speech_start_returned")
                guard !Task.isCancelled, scenePhase == .active else { return }
                deviceMotionController.start { time in
                    guard !step1IsGuided else { return }
                    if waitsForOnboardingEyeCover { return }
                    greeting.receiveDeviceFall(at: time)
                    presentationController.presentFallReaction()
                    onObservationDizzy(ObservationDizzyEvent(emotion: CharacterAction.dizzy.eyeEmotion))
                }
            } else {
                companionReply.stop()
                deviceMotionController.stop()
                greeting.stop()
                snackSoundPlayer.stop()
                wishSongPlayer.stop()
                idleVoicePlayer.stop()
                emotionSoundPlayer.stop()
                listeningSoundPlayer.stop()
                personTrackingController.stop()
                presentationController.stop(reason: "scene_\(String(describing: scenePhase))_screen_\(lifecycleScreenID.uuidString.prefix(8))")
            }
        }
        .task(id: interactionSessionID) {
            idleVoiceSchedule.reset()
            defer {
                idleVoicePlayer.stop()
                idleVoiceSchedule.reset()
            }
            guard scenePhase == .active else { return }
            let speech = greetingInteractionController.speech
            while !Task.isCancelled {
                let canSpeak = canPlayIdleVoice && !idleVoicePlayer.isSpeaking
                let time = ProcessInfo.processInfo.systemUptime
                if let reason = idleVoicePauseReason {
                    idleVoicePlayer.updateWaitingStatus("Idle 음성 대기 · \(reason)")
                } else if let nextVoiceAt = idleVoiceSchedule.nextVoiceAt {
                    let remaining = max(0, Int(ceil(nextVoiceAt - time)))
                    idleVoicePlayer.updateWaitingStatus("Idle 음성 · 약 \(remaining)초 뒤")
                }
                if idleVoiceSchedule.takeOpportunity(at: time, canSpeak: canSpeak) {
                    let phrase = IdleVoicePhrase.allCases.randomElement() ?? .yangpa
                    idleVoicePlayer.speak(phrase) { [weak speech] vocalizing in
                        speech?.setPetVocalizing(vocalizing)
                    }
                }
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            }
        }
        .onChange(of: canPlayIdleVoice) { _, allowed in
            if !allowed {
                idleVoicePlayer.stop()
                idleVoiceSchedule.observeTranscript()
            }
        }
        .onDisappear {
            companionReply.stop()
            companionReply.onReply = nil
            let ownedSharedScreen = watchRemote.releaseEyeScreen(lifecycleScreenID)
            onSpeechFinisher(nil)
            traceLifecycle("disappear")
            deviceMotionController.stop()
            greetingInteractionController.stop()
            idleVoicePlayer.stop()
            snackSoundPlayer.stop()
            wishSongPlayer.stop()
            emotionSoundPlayer.stop()
            listeningSoundPlayer.stop()
            personTrackingController.stop()
            if ownedSharedScreen {
                presentationController.onEmotionVoiceRequested = nil
                presentationController.stop(reason: "view_disappear_screen_\(lifecycleScreenID.uuidString.prefix(8))")
                UIApplication.shared.isIdleTimerDisabled = false
            }
        }
        .onChange(of: personTrackingController.gazePhase) { _, phase in
            presentationController.updateGazePhase(phase)
        }
        .onChange(of: allowsAutonomousGaze, initial: true) { _, allowed in
            personTrackingController.allowsAutonomousMotion = allowed
        }
        .onChange(of: reducesMotion) { _, reduced in
            presentationController.setReducesMotion(reduced)
        }
        .onChange(of: showsSoundSettings) { _, visible in
            if !visible, scenePhase == .active { presentationController.start(reducesMotion: reducesMotion) }
        }
        .onChange(of: showsTranscript) { _, visible in
            if !visible, scenePhase == .active { presentationController.start(reducesMotion: reducesMotion) }
        }
        .onChange(of: presentationController.speechIsActive) { _, active in
            if active {
                listeningSoundPlayer.stop()
            }
        }
        .onChange(of: presentationController.displayedEmotion) { _, emotion in
            greetingInteractionController.intelligence.updateDisplayedEmotion(emotion)
        }
        .background {
            ConversationAttentionBridge(intelligence: greetingInteractionController.intelligence,
                                           presentation: presentationController)
        }
        .onChange(of: presentationController.listeningSoundCueID) { _, _ in
            guard scenePhase == .active, !showsSoundSettings, !idleVoicePlayer.isSpeaking,
              !snackSoundPlayer.isSpeaking, !wishSongPlayer.isSpeaking,
              !watchRemote.isPlayingEatingSound,
                  wishProgress?.protectsCelebrationAudio != true,
                  !emotionSoundPlayer.isPlaying, emotionAudioCue == nil,
                  !presentationController.speechIsActive else { return }
            // Keep inference and the recognition generation alive while excluding
            // the voiced acknowledgement and its short speaker tail from input.
            listeningSoundPlayer.play { active in
                greetingInteractionController.speech.setAcknowledgementPlaying(active)
            }
        }
    }

    private func playDanceSong() {
        // The wishlist starts audio before sending dance; its BLE event must not
        // restart the same song. Remote dance commands use this path as well.
        guard !wishSongPlayer.isSpeaking else { return }
        idleVoicePlayer.stop()
        snackSoundPlayer.stop()
        emotionSoundPlayer.stop()
        listeningSoundPlayer.stop()
        wishSongPlayer.playResource(AttachedWishProgress.songResource) { active in
            greetingInteractionController.speech.setCelebrationPlayback(active)
        }
    }

    private func startOnboardingOpening() {
        guard needsInteractionGuide else { return }
        if onboarding.step == .waking {
            presentationController.presentWakeUp(onAwake: {})
        } else if onboarding.remainingMemoryMessages > 0 {
            presentOnboardingMemoryMessages()
        }
    }

    private func presentOnboardingMemoryMessages() {
        presentationController.presentOnboardingMemory(messageCount: onboarding.remainingMemoryMessages,
            onClosed: {
                if onboarding.step == .photoReassurance { onboarding.finishPresentation() }
            })
    }

    @discardableResult
    private func completeOnboardingPrank() -> Bool {
        guard scenePhase == .active else { return false }
        // Ignore repeated camera samples and speech revisions while the reaction plays.
        if onboarding.step == .prankReaction { return true }
        guard onboarding.receivePrank() else { return false }
        greetingInteractionController.protectOnboardingSurprise()
        presentationController.presentImmediateEmotion(.surprised)
        return true
    }

    private func completeCarrotGuide() {
        guard scenePhase == .active, needsInteractionGuide, onboarding.receiveCarrot() else { return }
        playCarrotAcknowledgement()
    }

    private func playCarrotAcknowledgement() {
        idleVoicePlayer.stop()
        emotionSoundPlayer.stop()
        listeningSoundPlayer.stop()
        snackSoundPlayer.playResource("YampacaSnackEating") { active in
            greetingInteractionController.speech.setPetVocalizing(active)
        }
    }

    // 기본 깜빡임과 시선 이동은 허용하지만, 대화·표정 반응·설정 중에는 Idle 음성을 내지 않습니다.
    private var canPlayIdleVoice: Bool {
        idleVoicePauseReason == nil
    }

    private var idleVoicePauseReason: String? {
        if step1IsGuided { return "step1 진행 중" }
        if scenePhase != .active { return "앱이 비활성 상태" }
        if wishProgress != nil { return "위시리스트 안내 중" }
        if needsInteractionGuide && onboarding.step != .finished { return "온보딩 안내 중" }
        if presentationController.displayedEmotion != .idle { return "다른 표정 재생 중" }
        if presentationController.isReacting { return "표정 반응 중" }
        if presentationController.speechIsActive || greetingInteractionController.speech.isUserSpeaking {
            return "말소리를 감지하는 중"
        }
        if greetingInteractionController.intelligence.conversationState != .quiet {
            return "사용자 발화를 듣고 처리하는 중"
        }
        if presentationController.awaitingReaction { return "문맥 판단 대기 중" }
        if presentationController.listeningReactionWeight != 0 { return "경청 표정 재생 중" }
        if presentationController.winkProgress != 0 || presentationController.isAcknowledging {
            return "윙크/경청 동작 중"
        }
        if showsNameEditor || showsTranscript || showsSoundSettings || showsDevicePicker || showsContextComparison {
            return "설정/비교 화면이 열려 있음"
        }
        if emotionSoundPlayer.isPlaying || listeningSoundPlayer.isPlaying { return "다른 소리 재생 중" }
        return nil
    }

    private var visibleEmotion: Emotion {
        if presentationController.listeningReactionWeight > 0,
           let emotion = presentationController.listeningEmotion { return emotion }
        return presentationController.displayedEmotion
    }

    private var allowsAutonomousGaze: Bool {
        scenePhase == .active && !reducesMotion && !presentationController.isReacting
            && !presentationController.speechIsActive && !presentationController.awaitingReaction
            && presentationController.listeningReactionWeight == 0
            && presentationController.displayedEmotion == .idle
    }

    private func restartManualOnboardingStep() {
        snackSoundPlayer.stop()
        emotionSoundPlayer.stop()
        listeningSoundPlayer.stop()
        idleVoicePlayer.stop()
        presentationController.stop(reason: "manual_onboarding_step")
        presentationController.start(reducesMotion: reducesMotion)
        presentationController.presentImmediateEmotion(.idle)
        greetingInteractionController.speech.refreshPetName()
        startOnboardingOpening()
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button("Detached로 돌아가기", systemImage: "rectangle.portrait.and.arrow.right", action: onExit)
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .tint(Colors.Orange.main)
                .frame(minHeight: 44)
                .accessibilityHint("교감을 마무리하고 Detached 화면으로 돌아가요")
                .accessibilityIdentifier("debug-return-to-detached")

            if needsInteractionGuide {
                Button("이전 단계", systemImage: "chevron.left") {
                    onboarding.goToPreviousStep()
                    restartManualOnboardingStep()
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .tint(Colors.Orange.main)
                .frame(minHeight: 44)
                .disabled(!onboarding.canGoBackManually)
                .accessibilityHint("이전 온보딩 안내로 돌아가 다시 진행해요")
                .accessibilityIdentifier("previous-attached-onboarding-step")
            }

            if needsInteractionGuide {
                Button("온보딩 건너뛰기") {
                    onboarding.skip()
                    hasCompletedUT = true
                    snackSoundPlayer.stop()
                    emotionSoundPlayer.stop()
                    listeningSoundPlayer.stop()
                    presentationController.presentImmediateEmotion(.idle)
                    hidesScreenUI = true
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .tint(Colors.Orange.main)
                .frame(minHeight: 44)
                .accessibilityHint("온보딩 안내를 종료하고 양파카와 자유롭게 교감해요")
                .accessibilityIdentifier("skip-attached-onboarding")
            }

            if showsCarrotGuide && needsInteractionGuide {
                Button("건너뜀") {
                    onboarding.skipCarrot()
                    hidesScreenUI = true
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .tint(Colors.Orange.main)
                .frame(minHeight: 44)
                .accessibilityHint("당근 먹이기를 건너뛰고 만나기 전에 무엇을 했는지 묻는 질문으로 넘어가요")
                .accessibilityIdentifier("skip-carrot-guide")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Emotion.displayOrder, id: \.rawValue) { emotion in
                        Button(emotion.title) {
                            greetingInteractionController.intelligence.protectImmediateEmotion(
                                emotion, at: ProcessInfo.processInfo.systemUptime
                            )
                            presentationController.presentImmediateEmotion(emotion)
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(
                            presentationController.displayedEmotion == emotion
                                ? .orange
                                : .gray.opacity(0.78)
                        )
                        .accessibilityIdentifier("production-emotion-\(emotion.rawValue)")
                    }

                    Button("Dance") {
                        greetingInteractionController.intelligence.protectImmediateEmotion(
                            .happy, at: ProcessInfo.processInfo.systemUptime
                        )
                        presentationController.presentImmediately(.action(.dance))
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(.gray.opacity(0.78))
                    .accessibilityIdentifier("production-action-dance")

                    Button("Walk") {
                        deviceConnectionManager.sendAction(.walk)
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(.gray.opacity(0.78))
                    .accessibilityIdentifier("production-action-walk")
                }
            }

            Button("문맥 비교", systemImage: "brain") { showsContextComparison = true }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .accessibilityIdentifier("production-context-comparison")

            Button("이름 변경", systemImage: "pencil") {
                draftName = AppPreferences.normalizedPetName(petName)
                showsNameEditor = true
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(.white)
            .accessibilityValue(AppPreferences.normalizedPetName(petName))
            .accessibilityIdentifier("production-pet-name")

            Button("텍스트 입력 · 전사문", systemImage: "text.bubble") { showsTranscript = true }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .accessibilityHint("음성 인식 원문과 반응에 사용하는 최근 발화를 확인합니다")
                .accessibilityIdentifier("production-speech-transcript")

            Button("소리 설정", systemImage: "speaker.wave.2") { showsSoundSettings = true }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .accessibilityIdentifier("production-sound-settings")

            Button("중앙 맞추기", action: personTrackingController.calibrateNeutralCenter)
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.white)
                .disabled(!personTrackingController.canCalibrate)
                .accessibilityHint("얼굴을 화면 정면에 둔 뒤 눌러 시선 중앙을 맞춥니다")
                .accessibilityIdentifier("production-gaze-calibrate")

            Button { showsDevicePicker = true } label: {
                Image(
                    systemName: deviceConnectionManager.state.isReady
                        ? "antenna.radiowaves.left.and.right.circle.fill"
                        : "antenna.radiowaves.left.and.right"
                )
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .controlSize(.small)
            .tint(.white)
            .accessibilityLabel("ESP32 기기 선택 및 연결 관리")
            .accessibilityIdentifier("production-ble-connection")
        }
        .padding(8)
        .background(.black.opacity(0.62), in: Capsule())
    }
}

private struct SoundLevelView: View {
    @ObservedObject var player: EmotionSoundPlayer
    @ObservedObject var listeningPlayer: ListeningSoundPlayer
    @ObservedObject var idlePlayer: IdleVoicePlayer
    @ObservedObject var presentation: EmotionPresentationController
    let onActivityChanged: @MainActor @Sendable (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var emotion: Emotion = .happy
    @State private var variant = 0
    @State private var measured = ""
    @State private var result = ""
    @State private var listeningMeasured = ""
    @State private var listeningResult = ""

    private var measuredValue: Double? {
        Double(measured.replacingOccurrences(of: ",", with: "."))
    }

    private var idleVoiceSection: some View {
        Section("Idle 음성 · 8초 간격") {
            Text("자동 재생은 Idle 상태가 이어질 때만 나와요. 아래 버튼으로 음원을 바로 확인할 수 있어요.")
            ForEach(IdleVoicePhrase.allCases, id: \.self) { phrase in
                Button("\(phrase.rawValue) 미리듣기") {
                    player.stop()
                    listeningPlayer.stop()
                    idlePlayer.speak(phrase, onActivityChanged: onActivityChanged)
                }
                .disabled(idlePlayer.isSpeaking)
            }
            Text(idlePlayer.status)
                .accessibilityIdentifier("idle-voice-preview-status")
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                Text("기기 볼륨: \(Int(player.systemVolume * 100))% · \(player.outputRouteDescription)")
                    .font(.caption)
            }
            if let error = idlePlayer.lastError {
                Text(error).foregroundStyle(.red)
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                idleVoiceSection
                Section("경청 확인음 · 50cm에서 50~60dBA") {
                    Text("말이 잠깐 끊겼을 때 짧게 한 번 들려주는 확인음이에요. 현재 기기 볼륨을 고정하고 스피커에서 50cm 떨어진 소음계로 A가중 Fast 최대값(LAFmax)을 측정하세요.")
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        Text("기기 볼륨: \(Int(listeningPlayer.systemVolume * 100))% · \(listeningPlayer.outputRouteDescription)")
                        Text(listeningPlayer.calibrationStatus).font(.caption)
                    }
                    Button("음꾸… · 잘 들었어") {
                        idlePlayer.stop()
                        player.stop()
                        listeningMeasured = ""
                        listeningResult = ""
                        listeningPlayer.play(isPreview: true, onActivityChanged: onActivityChanged)
                    }
                    .disabled(presentation.speechIsActive)
                    Text(listeningPlayer.status).font(.caption)
                    TextField("확인음 실측 dBA (예: 55)", text: $listeningMeasured)
                        .keyboardType(.decimalPad)
                    Button("확인음 측정값으로 보정") {
                        guard let value = Double(listeningMeasured.replacingOccurrences(of: ",", with: ".")) else { return }
                        listeningResult = listeningPlayer.calibrate(measuredDBA: value)
                        listeningMeasured = ""
                    }
                    .disabled(Double(listeningMeasured.replacingOccurrences(of: ",", with: ".")) == nil)
                    if !listeningResult.isEmpty { Text(listeningResult) }
                    Text("범위를 벗어나면 55dBA를 목표로 보정해요. 다시 재생해 확인하세요. 기기 볼륨이나 출력 장치가 바뀌면 다시 측정해야 해요.")
                        .font(.caption)
                }
                Section("목표: 50cm에서 60~65dBA") {
                    Text("이 화면은 소리를 측정하지 않아요. 별도 소음계를 스피커에서 50cm 떨어뜨려 놓고, 조용한 곳에서 각 소리의 A가중 Fast 최대값(LAFmax)을 확인하세요.")
                    Text("기기 볼륨과 스피커 방향을 고정하세요. 볼륨이나 출력 장치가 바뀌면 다시 보정해야 해요.")
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        Text("현재 기기 볼륨: \(Int(player.systemVolume * 100))%")
                        Text("출력: \(player.outputRouteDescription)")
                        Text(player.playbackLevels).font(.caption.monospaced())
                        Text(player.calibrationStatus(emotion, variant: variant))
                    }
                }
                Section("각 감정 · 두 가지 소리별 보정") {
                    Picker("감정", selection: $emotion) {
                        ForEach(Emotion.displayOrder.filter { $0 != .idle }, id: \.rawValue) {
                            Text($0.title).tag($0)
                        }
                    }
                    Picker("소리", selection: $variant) {
                        Text("1번").tag(0)
                        Text("2번").tag(1)
                    }
                    Button("선택한 소리 재생") {
                        idlePlayer.stop()
                        listeningPlayer.stop()
                        measured = ""
                        result = ""
                        player.preview(emotion, variant: variant, onActivityChanged: onActivityChanged)
                    }
                    .disabled(presentation.speechIsActive)
                    Text(player.levelStatus).font(.caption)
                    TextField("실측 dBA 입력 (예: 68.2)", text: $measured)
                        .keyboardType(.decimalPad)
                    Button("측정값으로 보정") {
                        guard let value = measuredValue else { return }
                        result = player.calibrate(emotion, variant: variant, measuredDBA: value)
                        measured = ""
                    }
                    .disabled(measuredValue == nil)
                    if !result.isEmpty { Text(result) }
                    Text("범위를 벗어나면 62.5dBA를 목표로 보정해요. 보정 후에는 다시 재생·측정해 확인하세요. 앱 피크 제한을 해제한 상태로, 큰 출력에서는 음질이 깨질 수 있어요.")
                        .font(.caption)
                }
            }
            .navigationTitle("소리 설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("닫기") { dismiss() }
                }
            }
            .onChange(of: emotion) { _, _ in measured = ""; result = "" }
            .onChange(of: variant) { _, _ in measured = ""; result = "" }
            .onDisappear { player.stop(); listeningPlayer.stop(); idlePlayer.stop() }
        }
    }
}

private struct SpeechTranscriptView: View {
    @ObservedObject var speech: GreetingSpeechController
    @ObservedObject var intelligence: EmotionIntelligenceController
    @ObservedObject var presentation: EmotionPresentationController
    let onSubmitText: (String) -> Void
    @State private var typedText = ""
    @FocusState private var isTextFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("말 대신 텍스트로 입력").font(.headline)
                        TextField("양파카에게 할 말을 입력하세요", text: $typedText, axis: .vertical)
                            .lineLimit(2...5)
                            .textFieldStyle(.roundedBorder)
                            .focused($isTextFocused)
                            .accessibilityIdentifier("attached-text-input")
                        Button("입력 보내기", systemImage: "paperplane.fill") {
                            let text = typedText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty else { return }
                            onSubmitText(text)
                            typedText = ""
                            isTextFocused = false
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(typedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("attached-text-submit")
                    }

                    Label(
                        speech.isListening ? "음성 인식 중" : "음성 인식 대기 중",
                        systemImage: speech.isListening ? "mic.fill" : "mic.slash"
                    )
                    .font(.headline)
                    .accessibilityIdentifier("speech-transcript-status")

                    if let message = speech.message {
                        Text(message)
                            .foregroundStyle(.secondary)
                        OpenSettingsButton()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Picker("받아쓰기 방식", selection: Binding(
                            get: { speech.selectedEngine },
                            set: { speech.selectEngine($0) }
                        )) {
                            ForEach(GreetingSpeechController.RecognitionEngine.allCases, id: \.self) { engine in
                                Text(engine.rawValue).tag(engine)
                            }
                        }
                        .pickerStyle(.segmented)
                        Toggle("주변 잡음 줄이기", isOn: Binding(
                            get: { speech.noiseReductionEnabled },
                            set: { speech.setNoiseReduction($0) }
                        ))
                        Text(speech.recognitionStatus)
                        Text(speech.noiseReductionStatus)
                    }
                    .font(.caption)
                    .accessibilityIdentifier("speech-recognition-options")

                    transcriptSection(
                        "음성 인식 원문",
                        text: speech.recognizedText,
                        placeholder: "아직 인식된 말이 없어요. 양파카에게 말을 걸어보세요.",
                        identifier: "speech-transcript-recognized"
                    )

                    Text("말하는 동안 텍스트가 실시간으로 바뀌며, 인식 결과에 따라 앞부분도 수정될 수 있어요. 음성 인식이 새로 시작되면 원문이 바뀔 수 있어요.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    transcriptSection(
                        "반응에 사용하는 최근 발화",
                        text: intelligence.heardUtterance,
                        placeholder: "아직 전달된 텍스트가 없어요.",
                        identifier: "speech-transcript-local-input"
                    )
                    transcriptSection(
                        "최근 반응 구간",
                        text: intelligence.latestListeningSegment,
                        placeholder: "아직 판단한 구간이 없어요.",
                        identifier: "speech-transcript-latest-segment"
                    )
                    VStack(alignment: .leading, spacing: 8) {
                        Text("실시간 피드백 속도").font(.subheadline.weight(.semibold))
                        Text(speech.completionStatus)
                        Text(intelligence.latestOutputDescription)
                        if let timing = intelligence.latestFeedbackTiming {
                            Text(timing.outputSummary)
                                .accessibilityIdentifier("speech-to-emotion-latency")
                        }
                        Text(intelligence.listeningTimingStatus)
                        Text("최근 표시: \(presentation.listeningFeedbackTiming)")
                        Text(presentation.listeningReactionStatus)
                    }
                    .font(.caption.monospaced())
                    .accessibilityIdentifier("speech-transcript-feedback-timing")
                    Text("로컬 모드는 정해진 표현으로, Apple AI 모드는 앞의 대화와 현재 문맥으로 판단해요.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("전사문")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("닫기") { dismiss() }
                }
            }
        }
    }

    private func transcriptSection(_ title: String, text: String, placeholder: String,
                                   identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(text.isEmpty ? placeholder : text)
                .foregroundStyle(text.isEmpty ? .secondary : .primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityIdentifier(identifier)
        }
    }
}

private struct EmotionIntelligenceStatus: View {
    @ObservedObject var intelligence: EmotionIntelligenceController

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(intelligence.status)
                .accessibilityIdentifier("production-local-emotion-status")
            if !intelligence.heardUtterance.isEmpty {
                Text("로컬 입력: \(intelligence.heardUtterance)")
                    .lineLimit(1)
                    .accessibilityIdentifier("production-local-emotion-input")
            }
        }
    }
}

private struct GreetingListeningStatus: View {
    @ObservedObject var speech: GreetingSpeechController

    var body: some View {
        if let message = speech.message {
            Text(message)
                .accessibilityIdentifier("production-greeting-message")
        }
#if DEBUG
        if speech.message == nil, speech.isListening {
            Text("말을 듣는 중 · 손동작과 말에 맞춰 반응해요")
                .accessibilityIdentifier("production-greeting-listening")
        }
        if !speech.recognizedText.isEmpty {
            Text("들은 말: \(speech.recognizedText)")
                .lineLimit(1)
                .accessibilityIdentifier("production-greeting-transcript")
        }
#endif
    }
}

private extension Emotion {
    var title: String {
        switch self {
        case .idle: "Idle"
        case .greeting: "Greeting"
        case .happy: "Happy"
        case .surprised: "Surprised"
        case .questioned: "Questioned"
        case .disappointed: "Disappointed"
        case .angry: "Angry"
        case .expectation: "Expectation"
        case .dizzy: "Dizzy"
        case .closedDownFast: "Closed Down Fast"
        case .closedDownSlow: "Closed Down Slow"
        case .closedUp: "Closed Up"
        }
    }
}

/// Observe the nested model directly; its published changes are not forwarded by
/// GreetingInteractionController's ObservableObject publisher.
private struct ConversationAttentionBridge: View {
    @ObservedObject var intelligence: EmotionIntelligenceController
    let presentation: EmotionPresentationController

    var body: some View {
        Color.clear
            .onChange(of: intelligence.isAwaitingReaction, initial: true) { _, awaiting in
                presentation.setAwaitingReaction(awaiting)
            }
    }
}

/// Watch commands control expressions; the shared front camera supplies gaze and remote photos.
struct WatchControlledEyesView: View {
    @State private var screenID = UUID()
    @State private var showsControls = false
    @State private var showsSoundSettings = false
    @State private var showsDevicePicker = false
    var onExit: () -> Void
    @EnvironmentObject private var presentation: EmotionPresentationController
    @EnvironmentObject private var remote: WatchRemoteReceiver
    @EnvironmentObject private var deviceConnectionManager: DeviceConnectionManager
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @StateObject private var sound = EmotionSoundPlayer()
    @StateObject private var danceSong = IdleVoicePlayer()
    @StateObject private var previewVoice = IdleVoicePlayer()
    @StateObject private var listeningSound = ListeningSoundPlayer()
    @StateObject private var personTracking = PersonTrackingController()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            AnimatedEyesView(
                presentationController: presentation,
                gazeOffset: personTracking.gazeOffset,
                tracksPerson: personTracking.gazePhase != .searching,
                showsCarrotGuide: remote.showsCarrot,
                cameraReflectionFrame: personTracking.reflectionFrame,
                photoPreviewActive: remote.showsPhotoReflection,
                photoBlinkProgress: remote.photoBlinkProgress
            )
                .ignoresSafeArea()
            if let caption = remote.photoCaption {
                AttachedSubtitleView(caption)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding()
                    .accessibilityIdentifier("remote-photo-countdown")
            }
            if let message = personTracking.cameraMessage {
                Text(message)
                    .font(.caption).foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding().allowsHitTesting(false)
                    .accessibilityIdentifier("watch-gaze-camera-status")
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 1.5)
                .onEnded { _ in showsControls.toggle() }
        )
        .accessibilityAction(named: "조작 메뉴 열기") { showsControls = true }
        .overlay(alignment: .bottom) {
            if showsControls {
                controls
                    .safeAreaPadding(12)
            }
        }
        .sheet(isPresented: $showsSoundSettings) {
            SoundLevelView(player: sound, listeningPlayer: listeningSound,
                           idlePlayer: previewVoice, presentation: presentation,
                           onActivityChanged: { _ in })
        }
        .sheet(isPresented: $showsDevicePicker) {
            NavigationStack {
                ConnectionView(manager: deviceConnectionManager)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("완료") { showsDevicePicker = false }
                        }
                    }
            }
        }
        .persistentSystemOverlays(.hidden)
        .accessibilityIdentifier("watch-controlled-eye-screen")
        .onChange(of: remote.cancellationID) { _, _ in
            sound.stop()
            danceSong.stop()
            previewVoice.stop()
            listeningSound.stop()
        }
        .onReceive(deviceConnectionManager.sentActions) { action in
            guard action == .dance, scenePhase == .active, !danceSong.isSpeaking else { return }
            sound.stop()
            danceSong.playResource(AttachedWishProgress.songResource) { active in
                LandscapeAudioSession.isPlayingCelebration = active
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            presentation.onEmotionVoiceRequested = { emotion in
                guard scenePhase == .active, !showsSoundSettings, !presentation.usesEatingSound,
                      !danceSong.isSpeaking, !remote.isPlayingEatingSound else { return }
                sound.play(emotion, synchronized: true, onActivityChanged: { _ in })
            }
            resume()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            // Default gesture callbacks do nothing: this mode only follows the face.
            personTracking.allowsAutonomousMotion = false
            await personTracking.start()
        }
        .onChange(of: personTracking.gazePhase) { _, phase in
            presentation.updateGazePhase(phase)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { resume() }
            else {
                let ownedSharedScreen = remote.releaseEyeScreen(screenID)
                stopTracking()
                sound.stop()
                danceSong.stop()
                previewVoice.stop()
                listeningSound.stop()
                if ownedSharedScreen { presentation.stop(reason: "watch_control_inactive") }
            }
        }
        .onChange(of: reducesMotion) { _, value in
            presentation.setReducesMotion(value)
        }
        .onDisappear {
            let ownedSharedScreen = remote.releaseEyeScreen(screenID)
            stopTracking()
            sound.stop()
            danceSong.stop()
            previewVoice.stop()
            listeningSound.stop()
            if ownedSharedScreen {
                presentation.onEmotionVoiceRequested = nil
                presentation.stop(reason: "watch_control_exit")
                UIApplication.shared.isIdleTimerDisabled = false
            }
        }
    }

    private var controls: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button("Detached로 돌아가기", systemImage: "rectangle.portrait.and.arrow.right", action: onExit)
                    .tint(Colors.Orange.main)
                    .accessibilityIdentifier("exitWatchControlButton")
                ForEach(Emotion.displayOrder, id: \.rawValue) { emotion in
                    Button(emotion.title) {
                        presentation.presentRemoteExpression(.emotion(emotion))
                    }
                    .tint(presentation.displayedEmotion == emotion ? .orange : .gray)
                    .accessibilityIdentifier("watch-emotion-\(emotion.rawValue)")
                }
                Button("소리 설정", systemImage: "speaker.wave.2") {
                    sound.stop()
                    danceSong.stop()
                    showsSoundSettings = true
                }
                .accessibilityIdentifier("watch-sound-settings")
                Button("중앙 맞추기", action: personTracking.calibrateNeutralCenter)
                    .disabled(!personTracking.canCalibrate)
                    .accessibilityIdentifier("watch-gaze-calibrate")
                Button("기기 연결", systemImage: "antenna.radiowaves.left.and.right") {
                    showsDevicePicker = true
                }
                .accessibilityIdentifier("watch-device-connection")
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(.gray)
            .padding(8)
        }
        .background(.black.opacity(0.62), in: Capsule())
        .accessibilityIdentifier("watch-eye-controls")
    }

    private func stopTracking() {
        if remote.activeCamera === personTracking { remote.activeCamera = nil }
        personTracking.stop()
    }

    private func resume() {
        guard scenePhase == .active else { return }
        remote.claimEyeScreen(screenID)
        try? LandscapeAudioSession.prepare()
        presentation.start(reducesMotion: reducesMotion)
        remote.activeCamera = personTracking
        remote.isEyeScreenActive = true
    }
}
