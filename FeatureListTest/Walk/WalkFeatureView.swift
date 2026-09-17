import Combine
import Foundation
import MapKit
import RealityKit
import SwiftUI

struct WalkFeatureView: View {
    @StateObject private var viewModel = WalkViewModel()
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var isDebugPresented = false

    var body: some View {
        Group {
            if viewModel.phase == .walking || viewModel.phase == .discovered {
                mapWalkView
            } else {
                standardFlowView
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("6. 산책")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isDebugPresented = true
                } label: {
                    Image(systemName: "ladybug.fill")
                }
                .accessibilityLabel("Mock Debug 열기")
            }
        }
        .sheet(isPresented: $isDebugPresented) {
            debugSheet
        }
        .onAppear {
            if let source = WalkExternalActionStore.consume() {
                viewModel.handleExternalReaction(source: source)
            }
        }
        .onDisappear {
            viewModel.resetPrototype()
        }
        .onReceive(NotificationCenter.default.publisher(for: .walkReactionRequested)) { notification in
            guard let source = notification.object as? WalkReactionSource else { return }
            viewModel.handleExternalReaction(source: source)
        }
    }

    private var standardFlowView: some View {
        ScrollView {
            VStack(spacing: 20) {
                phaseHeader
                phaseContent
            }
            .padding(20)
        }
    }

    private var phaseHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("양파카와 함께하는 산책")
                    .font(.title2.bold())
                Text("실제 보행 테스트 · 백그라운드 지원")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(viewModel.phase.title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch viewModel.phase {
        case .idle:
            idleView
        case .walking, .discovered:
            EmptyView()
        case .viewingTogether:
            viewingTogetherView
        case .ending:
            endingView
        case .finished:
            finishedView
        }
    }

    private var idleView: some View {
        PrototypeCard {
            YangpacaMockView(behavior: viewModel.behavior)

            Text("양파카와 함께 걸어볼까요?")
                .font(.headline)

            Text("30초~1분 동안 실제로 걸어보세요. 화면을 잠가도 Live Activity에서 양파카의 세 가지 반응을 확인할 수 있어요.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("산책 시작하기") {
                viewModel.startWalk()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var mapWalkView: some View {
        ZStack {
            Map(position: $cameraPosition) {
                if viewModel.routeCoordinates.count > 1 {
                    MapPolyline(coordinates: viewModel.routeCoordinates)
                        .stroke(
                            .blue.opacity(0.65),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
                        )
                }

                Annotation("내 위치", coordinate: viewModel.userCoordinate) {
                    UserMapMarker()
                }

                Annotation("양파카", coordinate: viewModel.yangpacaCoordinate) {
                    YangpacaMapMarker(
                        behavior: viewModel.behavior,
                        showsDiscoveryAlert: viewModel.phase == .discovered
                    )
                }

                if let discovery = viewModel.discovery,
                   let coordinate = viewModel.discoveryCoordinate {
                    Annotation(discovery.title, coordinate: coordinate) {
                        DiscoveryMapMarker(discovery: discovery)
                    }
                }
            }
            .mapStyle(.standard)
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            .ignoresSafeArea(edges: .bottom)
            .animation(.easeInOut(duration: 0.8), value: viewModel.yangpacaCoordinate.latitude)
            .animation(.easeInOut(duration: 0.8), value: viewModel.yangpacaCoordinate.longitude)

            VStack(spacing: 12) {
                if let session = viewModel.session {
                    MapStatusOverlay(session: session)
                }

                WalkTestStatusOverlay(
                    locationState: viewModel.locationState,
                    respondedCount: viewModel.respondedReactionCount,
                    totalCount: WalkReactionKind.allCases.count
                )

                Spacer()

                if viewModel.phase == .walking && viewModel.isMockMovementEnabled {
                    HStack {
                        Spacer()
                        MockDirectionPad { direction in
                            viewModel.moveMockUser(direction)
                        }
                    }
                }

                mapBottomPanel
            }
            .padding(16)
        }
        .onAppear {
            centerMap(on: viewModel.userCoordinate, animated: false)
        }
        .onChange(of: viewModel.userCoordinate.latitude) { _, _ in
            centerMap(on: viewModel.userCoordinate)
        }
        .onChange(of: viewModel.userCoordinate.longitude) { _, _ in
            centerMap(on: viewModel.userCoordinate)
        }
    }

    private var mapBottomPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: viewModel.phase == .discovered ? "exclamationmark.circle.fill" : "figure.walk")
                    .foregroundStyle(viewModel.phase == .discovered ? .orange : .blue)

                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.behavior.title)
                        .font(.headline)
                    Text(viewModel.behavior.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if viewModel.phase == .discovered {
                Text("양파카가 먼저 멈췄어요!")
                    .font(.subheadline.weight(.semibold))

                Text("아래 행동을 선택할 때까지 발견 상태가 유지돼요.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack {
                    Button("계속 걷기") {
                        withAnimation(.easeInOut(duration: 0.8)) {
                            viewModel.returnToWalk()
                        }
                    }
                    .buttonStyle(.bordered)

                    Button("같이 보기") {
                        viewModel.viewTogether()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                HStack {
                    if let reaction = viewModel.currentReaction,
                       reaction != .discovery,
                       viewModel.reactionEvents.first(where: { $0.kind == reaction })?.didRespond == false {
                        Button(reaction.actionTitle) {
                            viewModel.acknowledgeCurrentReaction()
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    Spacer()

                    Button("산책 종료") {
                        viewModel.requestWalkEnd()
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }

    private var viewingTogetherView: some View {
        PrototypeCard {
            if let discovery = viewModel.discovery {
                DiscoveryObjectView(discovery: discovery)
            }

            YangpacaMockView(behavior: viewModel.behavior)

            Button {
                viewModel.sendHeart()
            } label: {
                Label("하트 보내기", systemImage: "heart.fill")
            }
            .buttonStyle(.borderedProminent)
            .tint(.pink)

            Text("보낸 하트 \(viewModel.heartCount)개")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let reactionMessage = viewModel.reactionMessage {
                Text(reactionMessage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.pink)
                    .multilineTextAlignment(.center)
            }

            Button("산책으로 돌아가기") {
                viewModel.returnToWalk()
            }
            .buttonStyle(.bordered)
        }
    }

    private var endingView: some View {
        PrototypeCard {
            YangpacaMockView(behavior: viewModel.behavior)

            Text("벌써 산책을 끝내려고요?")
                .font(.headline)

            Text("양파카가 조금 아쉬운 표정으로 바라봐요.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            WalkReactionSummaryView(events: viewModel.reactionEvents)

            Button("2분 더 걷기") {
                viewModel.continueWalking()
            }
            .buttonStyle(.borderedProminent)

            Button("종료") {
                viewModel.finishWalk()
            }
            .buttonStyle(.bordered)
            .tint(.red)
        }
    }

    private var finishedView: some View {
        VStack(spacing: 16) {
            if let session = viewModel.session {
                WalkMetricsView(session: session)
            }

            PrototypeCard {
                YangpacaMockView(behavior: viewModel.behavior)

                Text("오늘도 함께 걸어서 즐거웠어요!")
                    .font(.headline)
                    .multilineTextAlignment(.center)

                WalkReactionSummaryView(events: viewModel.reactionEvents)

                if viewModel.didChooseExtraWalk {
                    Label("2분 더 걷기를 선택했어요", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                }

                Button("다시 테스트하기") {
                    viewModel.resetPrototype()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var debugSheet: some View {
        NavigationStack {
            ScrollView {
                debugPanel
                    .padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Mock Debug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") {
                        isDebugPresented = false
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var debugPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("DEBUG · 제품 UI 아님", systemImage: "ladybug.fill")
                .font(.headline)
                .foregroundStyle(.orange)

            Text("실제 기기에서는 GPS를 사용합니다. 시뮬레이터에서는 모의 이동을 켜고 방향키로 테스트할 수 있습니다.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("핵심 행동: \(availableBehaviorTitles)")
                .font(.caption)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: debugColumns, spacing: 10) {
                Button(viewModel.isMockMovementEnabled ? "모의 이동 끄기" : "모의 이동 켜기") {
                    viewModel.setMockMovementEnabled(!viewModel.isMockMovementEnabled)
                }

                Button("거리 +100m") {
                    viewModel.addMockDistance()
                }
                .disabled(viewModel.phase != .walking)

                Button("다음 허용 행동") {
                    withAnimation(.easeInOut(duration: 0.8)) {
                        viewModel.moveToNextAvailableBehavior()
                    }
                }
                .disabled(viewModel.phase != .walking)

                Menu("행동 강제 변경") {
                    ForEach(YangpacaBehavior.allCases) { behavior in
                        Button(behavior.title) {
                            withAnimation(.easeInOut(duration: 0.8)) {
                                viewModel.forceBehavior(behavior)
                            }
                        }
                    }
                }
                .disabled(viewModel.phase != .walking)

                Button("발견 발생") {
                    withAnimation(.easeInOut(duration: 0.8)) {
                        viewModel.triggerDiscovery()
                    }
                }
                .disabled(viewModel.phase != .walking)
            }
            .buttonStyle(.bordered)

            Text("기본 화면에서는 발견까지 자동으로 진행되고, 발견 후에는 사용자가 행동을 선택하면 복귀합니다.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.orange.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [5]))
        }
    }

    private var availableBehaviorTitles: String {
        viewModel.availableBehaviors.map(\.title).joined(separator: ", ")
    }

    private var debugColumns: [GridItem] {
        [GridItem(.flexible()), GridItem(.flexible())]
    }

    private func centerMap(on coordinate: CLLocationCoordinate2D, animated: Bool = true) {
        let newPosition = MapCameraPosition.region(
            MKCoordinateRegion(
                center: coordinate,
                latitudinalMeters: 90,
                longitudinalMeters: 90
            )
        )

        if animated {
            withAnimation(.easeInOut(duration: 0.65)) {
                cameraPosition = newPosition
            }
        } else {
            cameraPosition = newPosition
        }
    }
}

private struct PrototypeCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 16) {
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct MockDirectionPad: View {
    let move: (MockMoveDirection) -> Void

    var body: some View {
        VStack(spacing: 5) {
            Text("DEBUG MOVE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(.orange)

            directionButton(
                systemName: "arrow.up",
                accessibilityLabel: "Mock 북쪽 이동",
                direction: .forward
            )

            HStack(spacing: 5) {
                directionButton(
                    systemName: "arrow.left",
                    accessibilityLabel: "Mock 서쪽 이동",
                    direction: .left
                )

                Image(systemName: "person.fill")
                    .font(.caption)
                    .foregroundStyle(.blue)
                    .frame(width: 30, height: 30)
                    .background(.white.opacity(0.85), in: Circle())

                directionButton(
                    systemName: "arrow.right",
                    accessibilityLabel: "Mock 동쪽 이동",
                    direction: .right
                )
            }

            directionButton(
                systemName: "arrow.down",
                accessibilityLabel: "Mock 남쪽 이동",
                direction: .backward
            )
        }
        .padding(8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(.orange.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4]))
        }
    }

    private func directionButton(
        systemName: String,
        accessibilityLabel: String,
        direction: MockMoveDirection
    ) -> some View {
        Button {
            move(direction)
        } label: {
            Image(systemName: systemName)
                .font(.caption.bold())
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.circle)
        .tint(.orange)
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct UserMapMarker: View {
    var body: some View {
        Image(systemName: "person.fill")
            .font(.headline)
            .foregroundStyle(.white)
            .frame(width: 38, height: 38)
            .background(.blue, in: Circle())
            .overlay {
                Circle().stroke(.white, lineWidth: 3)
            }
            .shadow(radius: 3, y: 2)
            .accessibilityLabel("사용자 위치")
    }
}

private struct YangpacaMapMarker: View {
    let behavior: YangpacaBehavior
    let showsDiscoveryAlert: Bool

    var body: some View {
        VStack(spacing: 3) {
            if showsDiscoveryAlert {
                Text("!!")
                    .font(.headline.bold())
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.white, in: Capsule())
            }

            SheepRealityView(behavior: behavior)
                .frame(width: 76, height: 76)
                .background(.white, in: Circle())
                .clipShape(Circle())
                .overlay {
                    Circle().stroke(.orange.opacity(0.45), lineWidth: 3)
                }
                .shadow(radius: 4, y: 2)

            Text(behavior.title)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: behavior)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("양파카, \(behavior.title)")
    }
}

private struct SheepRealityView: UIViewRepresentable {
    let behavior: YangpacaBehavior

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ARView {
        let realityView = ARView(
            frame: .zero,
            cameraMode: .nonAR,
            automaticallyConfigureSession: false
        )
        realityView.isOpaque = false
        realityView.backgroundColor = .clear
        realityView.environment.background = .color(.clear)
        realityView.renderOptions.insert(.disableCameraGrain)
        realityView.isUserInteractionEnabled = false

        let cameraAnchor = AnchorEntity(world: .zero)
        let camera = PerspectiveCamera()
        camera.look(
            at: .zero,
            from: SIMD3<Float>(0, 0.15, 2),
            relativeTo: nil
        )
        cameraAnchor.addChild(camera)
        realityView.scene.addAnchor(cameraAnchor)

        let lightAnchor = AnchorEntity(world: SIMD3<Float>(0, 1, 1))
        let light = DirectionalLight()
        light.light.intensity = 8_000
        light.look(
            at: .zero,
            from: SIMD3<Float>(0, 1, 1),
            relativeTo: nil
        )
        lightAnchor.addChild(light)
        realityView.scene.addAnchor(lightAnchor)

        guard let modelURL = Bundle.main.url(forResource: "Sheep", withExtension: "usdz") else {
            return realityView
        }

        context.coordinator.behavior = behavior
        context.coordinator.loadCancellable = Entity.loadAsync(contentsOf: modelURL)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { _ in },
                receiveValue: { [weak realityView] sheep in
                    guard let realityView else { return }

                    let bounds = sheep.visualBounds(relativeTo: sheep)
                    let largestExtent = max(bounds.extents.x, bounds.extents.y, bounds.extents.z)
                    guard largestExtent > 0 else { return }

                    let scale = Float(3.5) / largestExtent
                    sheep.scale = SIMD3<Float>(repeating: scale)
                    sheep.position = -(bounds.center * scale)
                    context.coordinator.sheep = sheep
                    context.coordinator.applyBehavior()

                    let sheepAnchor = AnchorEntity(world: SIMD3<Float>(0, 0, -1.6))
                    sheepAnchor.addChild(sheep)
                    realityView.scene.addAnchor(sheepAnchor)
                }
            )

        return realityView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.behavior = behavior
        context.coordinator.applyBehavior()
    }

    final class Coordinator {
        var loadCancellable: AnyCancellable?
        var sheep: Entity?
        var behavior: YangpacaBehavior = .following

        func applyBehavior() {
            let angle: Float
            switch behavior {
            case .lookingBack, .waiting:
                angle = .pi - (.pi / 10)
            case .wandering, .circling:
                angle = .pi / 3
            case .discovering, .suggesting:
                angle = -.pi / 3
            case .returning, .reacting:
                angle = .pi / 10
            case .following, .goingAhead:
                angle = -.pi / 10
            }

            sheep?.orientation = simd_quatf(
                angle: angle,
                axis: SIMD3<Float>(0, 1, 0)
            )
        }
    }
}

private struct DiscoveryMapMarker: View {
    let discovery: MockDiscovery

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: discovery.symbolName)
                .font(.system(size: 25, weight: .semibold))
                .foregroundStyle(.yellow)
                .frame(width: 46, height: 46)
                .background(.white, in: Circle())
                .overlay {
                    Circle().stroke(.yellow.opacity(0.65), lineWidth: 3)
                }
                .shadow(radius: 3, y: 2)

            Text(discovery.title)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("발견 대상, \(discovery.title)")
    }
}

private struct WalkTestStatusOverlay: View {
    let locationState: WalkLocationState
    let respondedCount: Int
    let totalCount: Int

    var body: some View {
        HStack(spacing: 10) {
            Label(locationState.title, systemImage: locationState.systemImage)
                .foregroundStyle(locationColor)

            Spacer()

            Label("반응 \(respondedCount)/\(totalCount)", systemImage: "hand.tap.fill")
                .foregroundStyle(respondedCount >= 2 ? .green : .primary)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private var locationColor: Color {
        switch locationState {
        case .active: .green
        case .denied, .unavailable: .orange
        case .idle, .requesting: .primary
        }
    }
}

private struct WalkReactionSummaryView: View {
    let events: [WalkReactionEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("양파카 반응 확인")
                .font(.subheadline.bold())

            ForEach(WalkReactionKind.allCases) { kind in
                let event = events.first(where: { $0.kind == kind })

                HStack(spacing: 8) {
                    Image(systemName: event?.didRespond == true ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(event?.didRespond == true ? .green : .secondary)

                    Text(kind.title)
                        .font(.caption)

                    Spacer()

                    if let source = event?.responseSource {
                        Text(source.title)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct MapStatusOverlay: View {
    let session: WalkSession

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 14) {
                Label("산책 중", systemImage: "figure.walk")
                    .font(.subheadline.weight(.semibold))

                Spacer()

                Label(formattedTime(at: context.date), systemImage: "clock")
                Label(formattedDistance, systemImage: "point.topleft.down.to.point.bottomright.curvepath")
            }
            .font(.caption.monospacedDigit())
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func formattedTime(at date: Date) -> String {
        let totalSeconds = Int(session.elapsedTime(at: date))
        return String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    private var formattedDistance: String {
        if session.distance >= 1_000 {
            return String(format: "%.1f km", session.distance / 1_000)
        }
        return String(format: "%.0f m", session.distance)
    }
}

private struct YangpacaMockView: View {
    let behavior: YangpacaBehavior

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(.orange)
                .frame(width: 74, height: 74)
                .background(.orange.opacity(0.12), in: Circle())
                .accessibilityHidden(true)

            Text("양파카")
                .font(.headline)

            Text(behavior.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.blue)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("양파카, 현재 행동 \(behavior.title)")
    }
}

private struct DiscoveryObjectView: View {
    let discovery: MockDiscovery

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: discovery.symbolName)
                .font(.system(size: 40))
                .foregroundStyle(.yellow)

            Text(discovery.title)
                .font(.headline)

            Text(discovery.detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct WalkMetricsView: View {
    let session: WalkSession

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 12) {
                metric(title: "산책 시간", value: formattedTime(at: context.date))
                metric(title: "이동 거리", value: formattedDistance)
            }
        }
    }

    private func metric(title: String, value: String) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.monospacedDigit().bold())
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private func formattedTime(at date: Date) -> String {
        let totalSeconds = Int(session.elapsedTime(at: date))
        return String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    private var formattedDistance: String {
        if session.distance >= 1_000 {
            return String(format: "%.1f km", session.distance / 1_000)
        }
        return String(format: "%.0f m", session.distance)
    }
}
