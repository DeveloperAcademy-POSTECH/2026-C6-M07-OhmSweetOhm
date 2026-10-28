import AVFoundation
import SwiftUI

enum OSOHomePanel: String, Identifiable {
    case field, hay, alpaca, settings, notifications, hardware, information
    var id: String { rawValue }
    var isSetting: Bool {
        [.settings, .notifications, .hardware, .information].contains(self)
    }
}

struct OSOHomeView: View {
    var safeAreaInsets = EdgeInsets()
    @EnvironmentObject private var presentation: OSOEmotionPresentationController
    @EnvironmentObject private var store: OSOAlpacaStateStore
    @EnvironmentObject private var interaction: OSOInteractionService
    @EnvironmentObject private var connection: OSODeviceConnectionManager
    @EnvironmentObject private var notifications: OSOCareNotificationService
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(OSOAppPreferences.yampacaNameKey) private var name = OSOAppPreferences.defaultName
    @State private var showsNameEditor = false
    @StateObject private var soundPlayer = OSOFarmSoundPlayer()
    @State private var panel: OSOHomePanel? = OSOCarePreview.initialPanel
    @State private var now = Date.now
    @State private var showsConnection = false
    @State private var isPetting = false
    @State private var speechEmoji: String?
    @State private var speechUntil = Date.distantPast
    @State private var activityStartedAt = Date.now
    @State private var pausedActivityElapsed: TimeInterval?
    @State private var meal: OSOFarmMeal?
    @State private var houseVisit: OSOHouseVisit? = OSOCarePreview.initialHouseVisit
    @State private var modelsReady = false
    @State private var lowerRowY = 0.66
    @State private var nextHouseVisitElapsed: TimeInterval = 72
    @State private var panelScrollAtTop = true
    @GestureState private var panelDragOffset: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                Image("FarmLandscape")
                    .resizable().scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped().accessibilityHidden(true)

                farmScene(size: size)
                    .allowsHitTesting(panel == nil)

                if panel != nil {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { dismissPanel() }
                        .accessibilityLabel("패널 닫기")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { dismissPanel() }
                }

                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, 24)
                        .padding(.top, safeAreaInsets.top + 12)
                    #if DEBUG
                    if panel == nil {
                        debugFarmControls
                            .padding(.horizontal, 24).padding(.top, 10)
                    }
                    #endif
                    Spacer(minLength: 0)
                    if let panel {
                        panelContent(panel)
                            .padding(.horizontal, 16)
                            .padding(.bottom, max(safeAreaInsets.bottom, 16))
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        homeDock
                            .onGeometryChange(for: CGFloat.self) { proxy in
                                proxy.frame(in: .named("farmLayout")).minY
                            } action: { dockTop in
                                // Keep the bottom edge of the soil trays 12pt above the status control.
                                let trayBottom = size.width * 0.29 * 0.285
                                let row = Double((dockTop - 12 - trayBottom) / max(1, size.height))
                                lowerRowY = min(0.75, max(0.5, row))
                            }
                            .padding(.horizontal, 26)
                            .padding(.bottom, max(safeAreaInsets.bottom + 20, 45))
                            .transition(.opacity)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(name: "farmLayout")
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: panel)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.light)
        .foregroundStyle(OSOFarmStyle.ink)
        .tint(OSOFarmStyle.orange)
        .sheet(isPresented: $showsNameEditor) {
            OSOPetNameEditor(name: petName) { name = $0 }
        }
        .sheet(isPresented: $showsConnection) {
            NavigationStack {
                OSOConnectionView(manager: connection)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("완료") { showsConnection = false }
                        }
                    }
            }
        }
        .alert(
            "확인해 주세요",
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } })
        ) {
            Button("확인") { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else {
                interaction.stop()
                isPetting = false
                presentation.stop()
                soundPlayer.stop()
                if meal == nil && houseVisit == nil { pausedActivityElapsed = nil }
                return
            }
            presentation.start(reducesMotion: reduceMotion)
            if meal == nil && houseVisit == nil { activityStartedAt = .now }
            now = .now
            while !Task.isCancelled {
                if meal == nil && houseVisit == nil && store.state.hunger.state == .hungry && store.state.inventory.edibleQuantity(at: now) > 0 { beginMeal(dismissesPanel: false) }
                if houseVisit == nil && meal == nil && !isPetting && now.timeIntervalSince(activityStartedAt) >= nextHouseVisitElapsed { beginHouseVisit() }
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard scenePhase == .active else { return }
                let tickDate = Date.now
                let interval = max(0, tickDate.timeIntervalSince(now))
                advanceMeal(by: interval)
                advanceHouseVisit(by: interval)
                now = tickDate
            }
        }
        .onChange(of: store.careReactionID) { _, _ in say("🥰🌾") }
        .onChange(of: store.state.hunger.state) { _, hunger in
            if hunger == .hungry { say("🍽️") }
        }
        .onChange(of: store.state.farm.phase) { _, phase in
            switch phase {
            case .growing: say("🌱")
            case .readyToHarvest: say("🌾✨")
            case .readyToStore: say("🌾")
            default: break
            }
        }
        .onChange(of: panel) { _, _ in panelScrollAtTop = true }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            if (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue {
                soundPlayer.stop()
            }
        }
        .onDisappear {
            soundPlayer.stop()
            interaction.stop()
            presentation.stop()
            isPetting = false
        }
        .accessibilityIdentifier("detached-home")
    }

    private var header: some View {
        HStack {
            if let panel {
                Button {
                    self.panel = panel.isSetting && panel != .settings ? .settings : nil
                } label: {
                    Label(panel.isSetting && panel != .settings ? "설정으로" : "농장으로", systemImage: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 17).padding(.vertical, 12)
                        .background(OSOFarmStyle.cream, in: Capsule())
                }
                Spacer()
                if !panel.isSetting { timeBadge }
            } else {
                Color.clear.frame(width: 44, height: 44)
                Spacer()
                Text("\(petName)네").font(.title3.weight(.bold)).foregroundStyle(.white)
                Spacer()
                Button {
                    self.panel = .settings
                } label: {
                    Image(systemName: "gearshape.fill").font(.title3)
                        .frame(width: 44, height: 44)
                        .background(OSOFarmStyle.cream, in: Circle())
                        .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1))
                }
                .accessibilityLabel("설정")
            }
        }
        .buttonStyle(.plain)
    }

    private var timeBadge: some View {
        Label(timeLabel, systemImage: "clock")
            .font(.caption.weight(.bold))
            .padding(.horizontal, 13).padding(.vertical, 12)
            .background(OSOFarmStyle.cream, in: Capsule())
    }

    private var timeLabel: String {
        guard let finish = store.state.farm.finishesAt,
            store.state.farm.phase == .growing || store.state.farm.phase == .drying
        else { return "함께 키우는 농장" }
        let seconds = max(0, Int(ceil(finish.timeIntervalSince(now))))
        return
            "\(store.state.farm.phase == .growing ? "수확" : "건조 완료")까지 \(seconds / 3600):\(String(format: "%02d", (seconds % 3600) / 60)):\(String(format: "%02d", seconds % 60))"
    }

    private func farmScene(size: CGSize) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: scenePhase != .active)) { context in
            let elapsed =
                OSOCarePreview.frozenActivityTime ?? pausedActivityElapsed
                ?? context.date.timeIntervalSince(activityStartedAt)
            let activity = OSOFarmLife.sample(
                elapsed: elapsed, farm: store.state.farm,
                hungry: store.state.hunger.state == .hungry, lowerRowY: lowerRowY)
            // Presentation panels never reposition or hide the farm underneath them.
            let mealTime = meal.map { min(OSOFarmMeal.duration, $0.elapsed + (scenePhase == .active ? max(0, context.date.timeIntervalSince(now)) : 0)) }
            let mealTravel = meal.map { $0.travel(at: mealTime ?? 0) }
            let mealPosition = meal.flatMap { value in
                mealTime.map { time in
                    reduceMotion
                        ? (time < OSOFarmMeal.biteTime ? OSOFarmMeal.trough : (x: value.originX, y: value.originY))
                        : value.position(at: time)
                }
            }
            let eating = mealTime.map { $0 >= OSOFarmMeal.approachDuration && $0 < OSOFarmMeal.biteTime } ?? false
            let characterX = mealPosition?.x ?? (reduceMotion ? 0.5 : activity.x)
            let characterY = mealPosition?.y ?? (reduceMotion ? lowerRowY - 0.155 : activity.y)
            let visitTime = OSOCarePreview.frozenHouseVisitTime ?? houseVisit.map { $0.elapsed + (scenePhase == .active ? max(0, context.date.timeIntervalSince(now)) : 0) } ?? 0
            let restingAtHome = houseVisit?.sample(at: visitTime).phase == .resting
            let traveling = houseVisit?.sample(at: visitTime).walking ?? (meal != nil ? !eating : activity.walking && !isPetting)
            let soundCue = OSOFarmSoundCue.select(
                active: scenePhase == .active && modelsReady,
                eating: eating,
                sleeping: restingAtHome,
                happy: isPetting || (houseVisit == nil && context.date < speechUntil && speechEmoji == "🥰🌾"),
                stretching: !reduceMotion && meal == nil && houseVisit == nil && !isPetting && activity.stretching > 0.02)
            let emoji = houseVisit != nil ? (restingAtHome && visitTime < 10 ? "💤" : nil) : eating ? "😋" : context.date < speechUntil ? speechEmoji : activity.emoji

            ZStack {
                Button {
                    panel = .hay
                } label: {
                    OSOHayStack(quantity: store.state.inventory.hayQuantity, spoiledQuantity: store.state.inventory.spoiledQuantity(at: now))
                        .frame(width: size.width * 0.43, height: size.height * 0.16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .position(x: size.width * 0.71, y: size.height * 0.455)
                .accessibilityLabel("양파카 식사 공간 열기")

                    Group {
                        ForEach(0..<OSOCareRules.plotCount, id: \.self) { index in
                            let position = OSOFarmLife.plotPosition(index, lowerRowY: lowerRowY)
                            Button {
                                panel = .field
                            } label: {
                                Color.clear
                                    .frame(width: size.width * 0.29, height: size.height * 0.065)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .position(
                                x: size.width * position.x,
                                y: size.height * position.y
                            )
                            .zIndex(index < 3 ? 20 : 40)
                            .accessibilityLabel(
                                "밭 \(index + 1), \(store.state.farm.containsCrop(at: index) ? farmTitle : "비어 있음")")
                        }
                    }

                    OSOHomeModelView(
                        plotStages: (0..<OSOCareRules.plotCount).map { plotStage(index: $0) }, lowerRowY: lowerRowY,
                        characterX: characterX, characterY: characterY,
                        isWalking: (meal != nil ? !eating : activity.walking) && !isPetting && !reduceMotion,
                        isSinging: isPetting || (meal == nil && context.date < speechUntil && speechEmoji == "🥰🌾"),
                        direction: mealTravel.map { $0.dx >= 0 ? 1 : -1 } ?? activity.direction,
                        laneDirection: mealTravel?.laneDirection ?? activity.laneDirection,
                        neckStretch: reduceMotion || meal != nil ? 0 : Float(activity.stretching),
                        isWatering: meal == nil && activity.watering && !isPetting,
                        isEating: eating,
                        emotion: isPetting || eating ? .happy : presentation.displayedEmotion,
                        animates: scenePhase == .active && !reduceMotion,
                        visit: houseVisit, visitTime: visitTime, reduceMotion: reduceMotion,
                        onReady: {
                            modelsReady = true
                            if OSOCarePreview.scenario == "houseVisit" { beginHouseVisit() }
                        }
                    )
                    .frame(width: size.width, height: size.height)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                    Button { beginHouseVisit() } label: {
                        Color.clear.frame(width: size.width * 0.46, height: size.height * 0.21)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(x: size.width * 0.23, y: size.height * 0.385)
                    .disabled(!modelsReady || houseVisit != nil || meal != nil || isPetting)
                    .accessibilityLabel("양파카 집에 다녀오기")

                    Color.clear
                    .frame(width: size.width * 0.25, height: size.height * 0.16)
                    .contentShape(Rectangle())
                    .onTapGesture { panel = .alpaca }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 6)
                            .onChanged { _ in
                                guard !isPetting, meal == nil, houseVisit == nil else { return }
                                isPetting = true
                                pausedActivityElapsed = elapsed
                                say("🥰", duration: 2)
                                presentation.presentCareEmotion(.happy)
                                interaction.setPettingActive(true)
                            }
                            .onEnded { _ in
                                guard isPetting else { return }
                                isPetting = false
                                if let pausedActivityElapsed {
                                    activityStartedAt = .now.addingTimeInterval(-pausedActivityElapsed)
                                    self.pausedActivityElapsed = nil
                                }
                                interaction.setPettingActive(false)
                            }
                    )
                    .position(x: size.width * characterX, y: size.height * characterY)
                    .zIndex(characterY + 0.06 > OSOFarmLife.plotDepthY(0, lowerRowY: lowerRowY) ? 30 : 10)
                    .allowsHitTesting(houseVisit == nil)
                    .accessibilityHidden(houseVisit != nil)
                    .accessibilityLabel("양파카")
                    .accessibilityHint("탭하면 상태를 확인하고, 손가락으로 쓰다듬으면 교감 시간이 쌓여요")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { panel = .alpaca }

                    if eating && !reduceMotion {
                        ForEach(0..<3) { index in
                            let bite = (context.date.timeIntervalSinceReferenceDate * 2.2 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                            Capsule().fill(Color(red: 1, green: 0.73, blue: 0.21))
                                .frame(width: 5, height: 2)
                                .rotationEffect(.degrees(bite * 180))
                                .opacity(1 - bite)
                                .position(x: size.width * (characterX + 0.08 + bite * 0.035),
                                          y: size.height * (characterY + 0.015 + bite * 0.025))
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    if let emoji, !traveling {
                        sceneBubble(emoji)
                            .position(x: size.width * (houseVisit == nil ? characterX : 0.23), y: size.height * (houseVisit == nil ? characterY - 0.085 : 0.28))
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
            }
            .onChange(of: soundCue, initial: true) { _, cue in soundPlayer.update(cue) }
        }
    }

    private func beginHouseVisit() {
        guard modelsReady, houseVisit == nil, meal == nil, !isPetting else { return }
        let elapsed = pausedActivityElapsed ?? now.timeIntervalSince(activityStartedAt)
        let activity = OSOFarmLife.sample(elapsed: elapsed, farm: store.state.farm,
                                          hungry: store.state.hunger.state == .hungry, lowerRowY: lowerRowY)
        pausedActivityElapsed = elapsed
        #if DEBUG
        if OSOCarePreview.scenario == "houseVisit" { print("[HouseVisit] start \(Date.now.timeIntervalSince1970)") }
        #endif
        houseVisit = OSOHouseVisit(originX: reduceMotion ? 0.5 : activity.x,
                                  originY: reduceMotion ? lowerRowY - 0.155 : activity.y)
    }

    private func advanceHouseVisit(by interval: TimeInterval) {
        guard OSOCarePreview.frozenHouseVisitTime == nil, var visit = houseVisit else { return }
        #if DEBUG
        let previousPhase = visit.sample(at: visit.elapsed).phase
        #endif
        visit.elapsed += interval
        #if DEBUG
        if OSOCarePreview.scenario == "houseVisit", previousPhase != visit.sample(at: visit.elapsed).phase {
            print("[HouseVisit] \(visit.sample(at: visit.elapsed).phase) elapsed=\(visit.elapsed)")
        }
        #endif
        if visit.isFinished {
            #if DEBUG
            if OSOCarePreview.scenario == "houseVisit" { print("[HouseVisit] finished elapsed=\(visit.elapsed)") }
            #endif
            houseVisit = nil
            if let pausedActivityElapsed {
                activityStartedAt = .now.addingTimeInterval(-pausedActivityElapsed)
                nextHouseVisitElapsed = pausedActivityElapsed + 72
                self.pausedActivityElapsed = nil
            }
        } else { houseVisit = visit }
    }

    private func beginMeal(dismissesPanel: Bool = true) {
        guard modelsReady, meal == nil, houseVisit == nil, !isPetting, store.state.inventory.edibleQuantity(at: .now) > 0 else { return }
        let elapsed = pausedActivityElapsed ?? now.timeIntervalSince(activityStartedAt)
        let activity = OSOFarmLife.sample(elapsed: elapsed, farm: store.state.farm,
                                          hungry: store.state.hunger.state == .hungry, lowerRowY: lowerRowY)
        pausedActivityElapsed = elapsed
        meal = OSOFarmMeal(originX: reduceMotion ? 0.5 : activity.x,
                           originY: reduceMotion ? lowerRowY - 0.155 : activity.y, lowerRowY: lowerRowY)
        if dismissesPanel { dismissPanel() }
        say("🌾😋")
    }

    private func advanceMeal(by interval: TimeInterval) {
        guard var current = meal else { return }
        if !current.consumed && store.state.inventory.edibleQuantity(at: .now) == 0 {
            finishMeal()
            return
        }
        current.elapsed += interval
        if current.elapsed >= OSOFarmMeal.biteTime && !current.consumed {
            // Publish consumption only after chewing; one UUID keeps retries idempotent.
            guard store.send(.feedHayRequested, id: current.id) else {
                finishMeal()
                return
            }
            current.consumed = true
        }
        if current.isFinished { finishMeal() }
        else { meal = current }
    }

    private func finishMeal() {
        meal = nil
        if let pausedActivityElapsed {
            activityStartedAt = .now.addingTimeInterval(-pausedActivityElapsed)
            self.pausedActivityElapsed = nil
        }
    }

    private func say(_ emoji: String, duration: TimeInterval = 2.5) {
        speechEmoji = emoji
        speechUntil = .now.addingTimeInterval(duration)
    }

    private func sceneBubble(_ emoji: String) -> some View {
        Text(emoji).font(.title3)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(.white.opacity(0.94), in: Capsule())
            .accessibilityLabel("양파카 \(emoji)")
    }

    private func plotStage(index: Int) -> Int {
        #if DEBUG
        if OSOCarePreview.scenario == "plotSizes" { return [-1, 0, 1, 2, -1, 2][index] }
        #endif
        guard store.state.farm.containsCrop(at: index) else { return -1 }
        return store.state.farm.phase == .readyToHarvest ? 2 : store.state.farm.progress(at: now) > 0.5 ? 1 : 0
    }

    #if DEBUG
    private var debugFarmControls: some View {
        HStack(spacing: 8) {
            Button {
                store.debugFarm(.collectSeed)
                now = .now
            } label: {
                Text("씨앗 +1 · \(store.state.plantableQuantity)개")
            }
            .accessibilityIdentifier("debug-collect-seed")
            Button {
                store.debugFarm(.advance)
                now = .now
            } label: { Text(debugAdvanceTitle) }
            .disabled((store.state.farm.phase == .empty && store.state.plantableQuantity == 0)
                || (store.state.farm.phase == .readyToStore && !store.state.farm.hayIsSpoiled(at: now) && store.state.inventory.freeSlots == 0))
            .accessibilityIdentifier("debug-advance-farm")
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(.white)
        .buttonStyle(.borderedProminent)
        .tint(OSOFarmStyle.ink.opacity(0.8))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel("농장 테스트")
    }

    private var debugAdvanceTitle: String {
        switch store.state.farm.phase {
        case .empty: "테스트 · 바로 심기"
        case .growing: store.state.farm.progress(at: now) < 0.5 ? "테스트 · 성장 60%" : "테스트 · 성장 완료"
        case .readyToHarvest: "테스트 · 바로 수확"
        case .drying: "테스트 · 건조 완료"
        case .readyToStore: store.state.farm.hayIsSpoiled(at: now) ? "테스트 · 상한 건초 버리기" : "테스트 · 건초 쌓기"
        }
    }
    #endif

    private var homeDock: some View {
        VStack(spacing: 17) {
            Button {
                panel = .field
            } label: {
                VStack(spacing: 5) {
                    Text(farmMessage).font(.caption.weight(.bold))
                    OSOFarmProgress(value: store.state.farm.progress(at: now), tint: OSOFarmStyle.orange)
                        .frame(width: 170)
                }
                .padding(.horizontal, 15).padding(.vertical, 9)
                .background(OSOFarmStyle.cream.opacity(0.85), in: Capsule())
            }
            HStack(spacing: 9) {
                dockItem(title: "밭", subtitle: farmTitle, target: .field) {
                    OSOGrassTile(
                        stage: store.state.farm.occupiedPlotCount == 0
                            ? -1 : store.state.farm.phase == .readyToHarvest ? 2 : 1)
                }
                dockItem(title: "식사 공간", subtitle: "\(store.state.inventory.hayQuantity)/6개", target: .hay) {
                    OSOHayStorageView(
                        quantity: store.state.inventory.hayQuantity,
                        spoiledQuantity: store.state.inventory.spoiledQuantity(at: now),
                        animatesStacking: false)
                        .padding(.horizontal, 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                dockItem(title: "양파카", subtitle: hungerTitle, target: .alpaca) {
                    YangpacaEyesView(emotion: .idle)
                        .padding(.horizontal, 7)
                        .frame(height: 43)
                        .background(Color(white: 0.10), in: Capsule())
                        .padding(.horizontal, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(14)
            .background(OSOFarmStyle.cream.opacity(0.94), in: RoundedRectangle(cornerRadius: 32))
        }
        .buttonStyle(.plain)
    }

    private func dockItem<Content: View>(
        title: String, subtitle: String, target: OSOHomePanel,
        @ViewBuilder image: () -> Content
    ) -> some View {
        Button {
            panel = target
        } label: {
            VStack(spacing: 3) {
                image().frame(height: 59)
                Text(title).font(.caption.weight(.bold))
                Text(subtitle).font(.system(size: 10)).foregroundStyle(OSOFarmStyle.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 22))
        }
    }

    private func panelContent(_ panel: OSOHomePanel) -> some View {
        VStack(spacing: 0) {
            Capsule().fill(OSOFarmStyle.secondary.opacity(0.25)).frame(width: 44, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, 10).padding(.bottom, 16)
                .contentShape(Rectangle())
                .gesture(panelDismissGesture(fromHandle: true))
                .accessibilityLabel("패널 닫기")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { dismissPanel() }
            ScrollView {
                VStack(alignment: .leading, spacing: 19) {
                    switch panel {
                    case .field: fieldPanel
                    case .hay: hayPanel
                    case .alpaca: alpacaPanel
                    case .settings: settingsPanel
                    case .notifications: notificationPanel
                    case .hardware: hardwarePanel
                    case .information: informationPanel
                    }
                }
                .padding(.horizontal, 22).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .clipped()
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y <= -geometry.contentInsets.top + 1
            } action: { _, atTop in
                panelScrollAtTop = atTop
            }
        }
        .frame(maxHeight: panel.isSetting ? 560 : panel == .field ? 400 : 390)
        .background(OSOFarmStyle.cream.opacity(0.95), in: RoundedRectangle(cornerRadius: 34))
        .clipShape(RoundedRectangle(cornerRadius: 34))
        .overlay(RoundedRectangle(cornerRadius: 34).stroke(.white.opacity(0.65), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 34))
        .simultaneousGesture(panelDismissGesture())
        .offset(y: panelDragOffset)
        .animation(
            reduceMotion ? nil : .interactiveSpring(response: 0.3, dampingFraction: 0.85), value: panelDragOffset
        )
        .accessibilityAction(.escape) { dismissPanel() }
    }

    private func dismissPanel() {
        panel = nil
    }

    private func panelDismissGesture(fromHandle: Bool = false) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($panelDragOffset) { value, offset, _ in
                guard fromHandle || panelScrollAtTop,
                    value.translation.height > abs(value.translation.width)
                else { return }
                offset = max(0, value.translation.height)
            }
            .onEnded { value in
                guard fromHandle || panelScrollAtTop,
                    value.translation.height > abs(value.translation.width)
                else { return }
                if value.translation.height > 75
                    || (value.translation.height > 20 && value.predictedEndTranslation.height > 150)
                {
                    dismissPanel()
                }
            }
    }

    private func heading(_ title: String, subtitle: String, badge: String? = nil, green: Bool = false) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(.title2, design: .rounded, weight: .bold))
                Text(subtitle).font(.caption).foregroundStyle(OSOFarmStyle.secondary)
            }
            Spacer(minLength: 4)
            if let badge { OSOFarmBadge(title: badge, green: green) }
        }
    }

    private var farmMessage: String {
        switch store.state.farm.phase {
        case .empty: "씨앗을 심어주세요"
        case .growing: "풀이 자라고 있어요"
        case .readyToHarvest: "풀이 다 자랐어요"
        case .drying: "건초를 만들고 있어요"
        case .readyToStore: store.state.farm.hayIsSpoiled(at: now) ? "건초가 상했어요" : "건초가 완성됐어요"
        }
    }

    private var farmTitle: String {
        switch store.state.farm.phase {
        case .empty: "씨앗을 심어주세요"
        case .growing: "성장 중"
        case .readyToHarvest: "수확 가능"
        case .drying: "건초 만드는 중"
        case .readyToStore: store.state.farm.hayIsSpoiled(at: now) ? "상한 건초" : "건초 완성"
        }
    }

    private var hungerTitle: String {
        switch store.state.hunger.state {
        case .full: "배부름"
        case .normal: "편안해요"
        case .hungry: "배고픔"
        }
    }

    private var fieldPanel: some View {
        Group {
            heading(
                store.state.farm.phase == .readyToHarvest
                    ? "풀이 다 자랐어요!" : store.state.farm.phase == .readyToStore ? "건초가 완성됐어요!" : "우리의 밭",
                subtitle: "양파카와의 교감으로 풀을 키워요", badge: farmTitle,
                green: store.state.farm.phase == .growing)
            HStack(spacing: 8) {
                statistic("쌓인 교감", value: "\(Int(store.state.totalInteractionDuration))초")
                statistic(
                    store.state.farm.phase == .drying || store.state.farm.phase == .readyToStore ? "수확한 풀" : "밭에 심은 풀",
                    value: "\(store.state.farm.grassQuantity)개")
                statistic("남은 씨앗", value: "\(store.state.plantableQuantity)개")
            }
            if store.state.farm.phase != .empty {
                HStack {
                    Text(
                        store.state.farm.phase == .drying || store.state.farm.phase == .readyToStore ? "건초 진행률" : "풀 성장"
                    )
                    Spacer()
                    Text("\(Int(store.state.farm.progress(at: now) * 100))%")
                        .foregroundStyle(OSOFarmStyle.green)
                }.font(.subheadline.weight(.bold))
                OSOFarmProgress(value: store.state.farm.progress(at: now))
            }
            switch store.state.farm.phase {
            case .empty:
                OSOFarmNote(text: "대화하거나 쓰다듬은 시간 30초마다 씨앗 1개를 얻어요. 남은 교감은 다음 재배로 이어져요.")
                OSOFarmPrimaryButton(
                    title: "씨앗 \(store.state.nextPlantingQuantity)개 심기", disabled: store.state.plantableQuantity == 0
                ) {
                    store.send(.plantRequested)
                }
            case .growing:
                OSOFarmNote(text: "🌱 \(timeLabel)\n자라는 동안에도 다음 재배를 위한 교감을 쌓을 수 있어요.")
            case .readyToHarvest:
                OSOFarmNote(text: "다 자란 풀을 수확해 양파카의 건초를 만들어 주세요.")
                OSOFarmPrimaryButton(title: "풀 수확하기", systemImage: "scissors") { store.send(.harvestRequested) }
            case .drying:
                OSOFarmNote(text: "☀️ 수확한 풀을 햇볕에 말리고 있어요.\n\(timeLabel)")
            case .readyToStore:
                if store.state.farm.hayIsSpoiled(at: now) {
                    OSOFarmNote(text: "완성 후 2시간이 지나 건초가 상했어요. 먹이지 않고 버려 주세요.")
                    OSOFarmPrimaryButton(title: "상한 건초 버리기", systemImage: "trash") {
                        store.send(.discardSpoiledHayRequested)
                    }
                } else {
                    OSOFarmNote(text: "건초 \(store.state.farm.grassQuantity)개가 준비됐어요.\n완성 후 2시간 안에 먹여 주세요. 빈자리만큼 쌓을 수 있어요.")
                    OSOFarmPrimaryButton(
                        title: store.state.inventory.freeSlots == 0 ? "식사 공간이 가득 찼어요" : "먹이대에 건초 쌓기",
                        systemImage: "leaf.fill", disabled: store.state.inventory.freeSlots == 0
                    ) {
                        if store.send(.storeHayRequested) { panel = .hay }
                    }
                    if store.state.inventory.freeSlots == 0 {
                        Button("식사 공간 확인하기") { panel = .hay }
                    }
                }
            }
        }
    }

    private func statistic(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 10)).foregroundStyle(OSOFarmStyle.secondary)
            Text(value).font(.title3.weight(.bold)).minimumScaleFactor(0.7).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 19))
    }

    private var hayPanel: some View {
        let inventory = store.state.inventory
        let edible = inventory.edibleQuantity(at: now)
        let spoiled = inventory.spoiledQuantity(at: now)
        return Group {
            heading("식사 공간", subtitle: "건초는 최대 6개, 완성 후 2시간까지 먹을 수 있어요",
                    badge: spoiled > 0 ? "상한 건초 있음" : inventory.hayQuantity == 0 ? "비어 있음" : "식사 준비")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(inventory.hayQuantity) / 6").font(.system(size: 40, weight: .bold, design: .rounded))
                Text("개").foregroundStyle(OSOFarmStyle.secondary)
            }
            OSOFarmNote(text: "먹을 수 있는 건초 \(edible)개 · 상한 건초 \(spoiled)개\n건초 1개당 포만감이 15% 올라가요.")
            if let expiry = inventory.nextExpiry(at: now) {
                let minutes = max(1, Int(ceil(expiry.timeIntervalSince(now) / 60)))
                Text("가장 먼저 상하는 건초까지 \(minutes / 60)시간 \(minutes % 60)분")
                    .font(.caption).foregroundStyle(OSOFarmStyle.secondary)
            }
            if spoiled > 0 {
                OSOFarmPrimaryButton(title: "상한 건초 \(spoiled)개 버리기", systemImage: "trash") {
                    store.send(.discardSpoiledHayRequested)
                }
            }
            OSOFarmPrimaryButton(
                title: inventory.hayQuantity == 0 ? "밭으로 가기" : meal != nil ? "양파카가 먹고 있어요" : "건초 1개 먹이기",
                systemImage: "fork.knife",
                disabled: inventory.hayQuantity > 0 && (edible == 0 || !modelsReady || meal != nil || houseVisit != nil)
            ) {
                if inventory.hayQuantity == 0 { panel = .field } else { beginMeal() }
            }
        }
    }

    private var alpacaPanel: some View {
        Group {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(petName).font(.system(.title2, design: .rounded, weight: .bold))
                        Button { showsNameEditor = true } label: {
                            Image(systemName: "pencil")
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("양파카 이름 수정")
                        .accessibilityIdentifier("edit-pet-name")
                    }
                    Text(store.state.hunger.state == .hungry ? "\(petName)가 배가 고픈가 봐요" : "\(petName)가 편안하게 지내고 있어요")
                        .font(.caption).foregroundStyle(OSOFarmStyle.secondary)
                }
                Spacer(minLength: 4)
                OSOFarmBadge(title: hungerTitle, green: store.state.hunger.state != .hungry)
            }
            HStack {
                Text("현재 포만감").font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int(100 - store.state.hunger.value))%")
                    .font(.title3.weight(.bold)).foregroundStyle(OSOFarmStyle.green)
            }
            OSOFarmProgress(value: (100 - store.state.hunger.value) / 100)
            OSOFarmRow(title: "먹이대의 건초", subtitle: "건초 1개당 포만감 +15%") {
                Text("\(store.state.inventory.hayQuantity)개").font(.title3.weight(.bold))
            }
            OSOFarmPrimaryButton(
                title: "건초 1개 먹이기", systemImage: "fork.knife", disabled: !modelsReady || store.state.inventory.edibleQuantity(at: now) == 0 || meal != nil || houseVisit != nil
            ) {
                beginMeal()
            }
            Text("양파카를 쓰다듬거나, 아이폰을 가로로 돌려 대화하며 교감해 주세요.")
                .font(.caption).foregroundStyle(OSOFarmStyle.secondary)
        }
    }

    private var settingsPanel: some View {
        Group {
            heading("설정", subtitle: "양파카와 함께하는 환경을 관리해요")
            settingsLink("알림 설정", subtitle: "수확 준비와 양파카 상태 알림", target: .notifications)
            settingsLink("하드웨어 연결", subtitle: "ESP32 연결 상태 확인", target: .hardware)
            settingsLink("개인정보처리방침", subtitle: "개인정보 처리에 관한 안내", target: .information)
            OSOFarmNote(text: "주황빛 농장에서 함께하는 하루\n\n양파카와 교감하고 풀을 키워 건초를 만들어 주세요.")
            Text("🌿 양파카네").font(.caption).foregroundStyle(OSOFarmStyle.secondary)
        }
    }

    private func settingsLink(_ title: String, subtitle: String, target: OSOHomePanel) -> some View {
        Button {
            panel = target
        } label: {
            OSOFarmRow(title: title, subtitle: subtitle) { Image(systemName: "chevron.right") }
        }.buttonStyle(.plain)
    }

    private var notificationPanel: some View {
        Group {
            heading(
                "알림 설정", subtitle: "양파카가 도움이 필요할 때 알려줘요", badge: notifications.isAuthorized ? "알림 허용됨" : "권한 필요",
                green: notifications.isAuthorized)
            OSOFarmRow(title: "수확 준비 알림", subtitle: "풀이 다 자라 수확할 때") {
                Toggle("수확 준비 알림", isOn: $notifications.harvestEnabled).labelsHidden()
            }
            OSOFarmRow(title: "양파카 상태 알림", subtitle: "양파카가 배고파질 때") {
                Toggle("양파카 상태 알림", isOn: $notifications.hungerEnabled).labelsHidden()
            }
            if !notifications.isAuthorized {
                OSOFarmPrimaryButton(title: "알림 허용하기", systemImage: "bell.badge") {
                    Task { await notifications.requestAuthorization() }
                }
                OSOOpenSettingsButton()
            }
            OSOFarmNote(text: "알림을 놓쳐도 앱에서 상태를 확인할 수 있어요. 밭과 건초는 자동으로 사라지지 않아요.")
            if let message = notifications.errorMessage {
                Text(message).font(.caption).foregroundStyle(.red)
            }
            Text("알림 권한은 iPhone 설정에서도 변경할 수 있어요.")
                .font(.caption).foregroundStyle(OSOFarmStyle.secondary)
        }
    }

    private var hardwarePanel: some View {
        Group {
            heading(
                "하드웨어 연결", subtitle: "기존 ESP32 연결 기능을 사용해요", badge: connection.state.isReady ? "연결됨" : "연결 대기",
                green: connection.state.isReady)
            OSOFarmRow(
                title: connection.state.isReady ? "ESP32가 연결되어 있어요" : "ESP32를 연결해 주세요",
                subtitle: "감정을 전달하고 NFC 당근 신호를 받아요"
            ) {
                Image(systemName: "antenna.radiowaves.left.and.right")
            }
            OSOFarmPrimaryButton(title: "연결 관리", systemImage: "antenna.radiowaves.left.and.right") {
                showsConnection = true
            }
            OSOFarmNote(text: "가로로 돌리면 기존 눈 화면에서 교감하고, 세로로 돌리면 농장으로 돌아와요.")
            Text("부착 모드의 눈 화면에서 NFC 리더에 당근을 대면 행복한 표정을 보여요. 농장·백그라운드에서는 당근 신호를 실행하지 않아요.")
                .font(.caption).foregroundStyle(OSOFarmStyle.secondary)
        }
    }

    private var informationPanel: some View {
        OSOPrivacyPolicyView()
    }

    private var petName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? OSOAppPreferences.defaultName : trimmed
    }
}

private struct OSOPetNameEditor: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool
    @State var name: String
    let onSave: (String) -> Void

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("이름", text: $name)
                        .focused($isFocused)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(save)
                        .accessibilityIdentifier("pet-name-field")
                } footer: {
                    Text("1~20자로 입력해 주세요. 눈 화면에서 이름을 부르면 반응해요.")
                }
            }
            .navigationTitle("이름 수정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save)
                        .disabled(trimmedName.isEmpty || trimmedName.count > 20)
                }
            }
            .onAppear { isFocused = true }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        guard !trimmedName.isEmpty, trimmedName.count <= 20 else { return }
        onSave(trimmedName)
        dismiss()
    }
}
