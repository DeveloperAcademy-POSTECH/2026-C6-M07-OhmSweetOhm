import SwiftUI

struct ConstellationView: View {
    @EnvironmentObject private var store: AffinityStore
    @State private var selectedMemory: AffinityMemory?

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(0..<pageCount, id: \.self) { page in
                            SkyPage(state: store.constellation, page: page, select: { selectedMemory = $0 })
                                .frame(height: max(geometry.size.height - 90, 480))
                                .id(page)
                        }
                        Label("함께 바라보는 하늘", systemImage: "pawprint.fill")
                            .font(.footnote).foregroundStyle(.white.opacity(0.8)).padding(24)
                    }
                }
                .overlay(alignment: .top) {
                    if store.constellation.stars.isEmpty {
                        Text("함께한 순간들이 이곳에 별로 남을 거예요.")
                            .foregroundStyle(.white.opacity(0.8)).padding()
                    }
                }
                .onChange(of: store.constellation.stars.count) { old, new in
                    if new > old {
                        withAnimation { proxy.scrollTo(pageCount - 1, anchor: .bottom) }
                    }
                }
            }
        }
        .background(Color(red: 0.025, green: 0.045, blue: 0.12).ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if let error = store.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.white)
                    .padding().background(Color.red.opacity(0.8))
            }
        }
        .navigationTitle("우리의 별자리")
        .tint(.white)
        .preferredColorScheme(.dark)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(Color(red: 0.025, green: 0.045, blue: 0.12), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(item: $selectedMemory) { memory in
            VStack(alignment: .leading, spacing: 16) {
                Text(memory.message).font(.title3)
                Text(memory.createdAt, format: .dateTime.year().month().day()).foregroundStyle(.secondary)
                Text(memory.eventType.title).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .presentationDetents([.height(230), .medium])
            .presentationDragIndicator(.visible)
        }
        #if DEBUG
        .toolbar { ToolbarItem(placement: .topBarTrailing) { AffinityDebugControls().tint(.white) } }
        #endif
    }

    private var pageCount: Int {
        (store.constellation.stars.last?.starPosition.page ?? 0) + 1
    }
}

private struct SkyPage: View {
    let state: ConstellationState
    let page: Int
    let select: (AffinityMemory) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleIDs: Set<UUID> = []
    @State private var connectedIDs: Set<UUID> = []

    private var stars: [AffinityMemory] { state.stars.filter { $0.starPosition.page == page } }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Canvas { context, size in
                    for index in 0..<45 {
                        let x = CGFloat((index * 67 + page * 31) % 997) / 997 * size.width
                        let y = CGFloat((index * 137 + page * 47) % 991) / 991 * size.height
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.5, height: 1.5)),
                                     with: .color(.white.opacity(0.25)))
                    }
                }.accessibilityHidden(true)
                ForEach(state.connections.filter { connection in
                    stars.contains { $0.id == connection.to }
                }) { connection in
                    if let from = state.stars.first(where: { $0.id == connection.from }),
                       let to = state.stars.first(where: { $0.id == connection.to }) {
                        Path { path in
                            path.move(to: point(from, size: geometry.size))
                            path.addLine(to: point(to, size: geometry.size))
                        }
                        .trim(from: 0, to: connectedIDs.contains(to.id) ? 1 : 0)
                        .stroke(.white.opacity(0.35), lineWidth: 1)
                        .accessibilityHidden(true)
                    }
                }
                ForEach(stars) { star in
                    Button { select(star) } label: {
                        Circle()
                            .fill(.white.opacity(star.importance == 1 ? 1 : 0.8))
                            .frame(width: star.importance == 1 ? 10 : 7, height: star.importance == 1 ? 10 : 7)
                            .shadow(color: .white.opacity(0.65), radius: 7)
                            .opacity(visibleIDs.contains(star.id) ? 1 : 0)
                            .scaleEffect(visibleIDs.contains(star.id) ? 1 : 0.3)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(point(star, size: geometry.size))
                    .accessibilityLabel(star.message)
                    .accessibilityHint("기억과 날짜 보기")
                    .task(id: star.id) {
                        withAnimation(reduceMotion ? nil : .easeIn(duration: 0.8)) { _ = visibleIDs.insert(star.id) }
                        if !reduceMotion { try? await Task.sleep(for: .milliseconds(650)) }
                        guard !Task.isCancelled else { return }
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.6)) { _ = connectedIDs.insert(star.id) }
                    }
                }
            }
        }
    }

    private func point(_ star: AffinityMemory, size: CGSize) -> CGPoint {
        // Cross-page links continue into the previous page without changing saved positions.
        CGPoint(x: star.starPosition.x * size.width,
                y: (Double(star.starPosition.page - page) + star.starPosition.y) * size.height)
    }
}
