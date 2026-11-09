import SwiftUI

private enum CabinetLayout: String {
    case calendar, grid
    var title: String { self == .calendar ? "A 최근 + 달력" : "B 그리드" }
}

/// Two layouts share the exact orange image header and a pure-white memory surface.
struct CollectionView: View {
    @ObservedObject var store: MemoryStore
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var specialOnly = false
    @State private var month = CabinetCalendar.monthStart(Date())
    @State private var selectedDay: Date?
    #if DEBUG
    @AppStorage("yangpaca.debug.cabinetLayout.v1") private var layoutRaw = CabinetLayout.calendar.rawValue
    #endif

    private var layout: CabinetLayout {
        #if DEBUG
        CabinetLayout(rawValue: layoutRaw) ?? .calendar
        #else
        .calendar
        #endif
    }
    private var memories: [Memory] {
        store.memories.filter { layout != .grid || !specialOnly || $0.isSpecial }.sorted { $0.date > $1.date }
    }
    private let muted = Color(red: 0.48, green: 0.39, blue: 0.34)

    var body: some View {
        GeometryReader { geo in
            let headerHeight = geo.size.width * 0.65
            let recentHeight: CGFloat = layout == .calendar && !memories.isEmpty ? 126 : 0
            VStack(spacing: 0) {
                header.frame(height: headerHeight)
                if layout == .calendar, let recent = memories.first {
                    recentCard(recent)
                        .padding(.horizontal, AppLayout.pageInset).padding(.top, 10).padding(.bottom, 24)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if layout == .calendar {
                            monthView
                            if let selectedDay { dayRecords(selectedDay) }
                        } else {
                            filters
                            grid
                        }
                    }
                    .padding(.horizontal, AppLayout.pageInset)
                    .padding(.top, layout == .calendar ? 76 : 24).padding(.bottom, 36)
                    .frame(maxWidth: .infinity,
                           minHeight: max(0, geo.size.height - headerHeight - recentHeight + geo.safeAreaInsets.bottom),
                           alignment: .topLeading)
                }
                .background(.white, in: UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 30))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 30))
            }
            .ignoresSafeArea(edges: .bottom)
            .background {
                Color.orange.overlay {
                    Image("CabinetBackdrop").resizable().scaledToFill()
                }.ignoresSafeArea()
            }
        }
        .foregroundStyle(Palette.ink)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--cabinet-calendar") { layoutRaw = CabinetLayout.calendar.rawValue }
            if args.contains("--cabinet-grid") { layoutRaw = CabinetLayout.grid.rawValue }
            #endif
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                PageIconButton(symbol: "chevron.left", label: "홈으로 돌아가기",
                               identifier: "closeCabinet", fill: .white.opacity(0.7)) {
                    if let onClose { onClose() } else { dismiss() }
                }
                #if DEBUG
                layoutComparison
                #endif
                Spacer(minLength: 0)
            }
            Spacer().frame(height: 20)
            Text("양파카의\n구슬 수납장").font(AppLayout.pageTitle).lineSpacing(2)
            Spacer().frame(height: 12)
            Text("양파카가 나와 함께한 시간을\n구슬에 기록해 두었어요")
                .font(.system(size: 12)).lineSpacing(4).foregroundStyle(.black.opacity(0.9))
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 26).padding(.top, 8).padding(.bottom, 24)
    }

    #if DEBUG
    private var layoutComparison: some View {
        Button {
            layoutRaw = layout == .calendar ? CabinetLayout.grid.rawValue : CabinetLayout.calendar.rawValue
        } label: {
            Label("시안 · " + layout.title, systemImage: "rectangle.on.rectangle")
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.ink)
                .padding(.horizontal, 13).frame(minHeight: 44)
                .background(.white.opacity(0.7), in: Capsule())
        }.buttonStyle(.plain).accessibilityIdentifier("cabinetLayoutComparison")
            .accessibilityValue(layout.title).accessibilityHint("두 번 탭하면 다른 수납장 시안으로 전환합니다")
    }
    #endif

    private var filters: some View {
        HStack {
            Text("구슬 \(memories.count)개").font(.system(size: 13, weight: .semibold))
            Spacer()
            Menu {
                Button { specialOnly = false } label: { Label("전체 기록", systemImage: specialOnly ? "circle" : "checkmark") }
                Button { specialOnly = true } label: { Label("특별 구슬", systemImage: specialOnly ? "checkmark" : "sparkle") }
            } label: {
                HStack(spacing: 7) { Text(specialOnly ? "특별 구슬" : "전체 기록"); Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)) }
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(muted)
                    .padding(.horizontal, 13).frame(minHeight: 36)
                    .overlay(Capsule().stroke(Palette.orange.opacity(0.18)))
            }.accessibilityIdentifier("cabinetRecordFilter")
        }
    }

    private func recentCard(_ memory: Memory) -> some View {
        NavigationLink { JournalView(store: store, memoryID: memory.id) } label: {
            HStack(spacing: 16) {
                OrbView(memory: memory).frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 9) {
                    Text(memory.title).font(.system(size: 16, weight: .bold)).lineLimit(2)
                    Text(memory.date, format: .dateTime.year().month().day()).font(.system(size: 11)).foregroundStyle(muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(muted)
            }.padding(10).padding(.trailing, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white, in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).accessibilityLabel("최근 기록: " + memory.title)
    }

    private var monthView: some View {
        VStack(spacing: 14) {
            HStack {
                Button { changeMonth(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("이전 달")
                Spacer()
                Text(month, format: .dateTime.year().month(.wide)).font(.system(size: 17, weight: .bold))
                Spacer()
                Button { changeMonth(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("다음 달")
            }.foregroundStyle(Palette.ink)
            HStack(spacing: 8) {
                ForEach(Array(["일", "월", "화", "수", "목", "금", "토"].enumerated()), id: \.offset) { index, title in
                    Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(index == 0 ? Palette.orange : muted).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 13) {
                ForEach(Array(CabinetCalendar.days(in: month).enumerated()), id: \.offset) { _, date in
                    if let date { dayCell(date) }
                    else { Color.clear.frame(height: 60).accessibilityHidden(true) }
                }
            }
        }
    }
    private func dayCell(_ date: Date) -> some View {
        let records = CabinetCalendar.records(on: date, in: memories)
        let selected = selectedDay.map { CabinetCalendar.calendar.isDate($0, inSameDayAs: date) } ?? false
        return Button { selectedDay = date } label: {
            VStack(spacing: 6) {
                Text("\(CabinetCalendar.calendar.component(.day, from: date))")
                    .font(.system(size: 11, weight: selected ? .bold : .medium)).foregroundStyle(selected ? Palette.orange : Palette.ink)
                ZStack(alignment: .bottomTrailing) {
                    if let memory = records.first { OrbView(memory: memory).aspectRatio(1, contentMode: .fit) }
                    else { Circle().fill(Color.white).overlay(Circle().stroke(Color.black.opacity(0.055))) }
                    if records.count > 1 {
                        Text("+\(records.count - 1)").font(.system(size: 8, weight: .bold)).foregroundStyle(.white)
                            .padding(3).background(Palette.orange, in: Capsule())
                    }
                }.aspectRatio(1, contentMode: .fit)
                    .overlay(Circle().stroke(selected ? Palette.orange : .clear, lineWidth: 1.5))
            }.frame(minHeight: 60)
        }.buttonStyle(.plain)
            .accessibilityLabel(date.formatted(.dateTime.month().day()) + ", 기억 \(records.count)개")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func changeMonth(_ amount: Int) {
        month = CabinetCalendar.calendar.date(byAdding: .month, value: amount, to: month)!
        selectedDay = nil
    }
    private func dayRecords(_ date: Date) -> some View {
        let records = CabinetCalendar.records(on: date, in: memories)
        return VStack(alignment: .leading, spacing: 14) {
            Divider().overlay(Palette.orange.opacity(0.08))
            Text(date, format: .dateTime.month().day()).font(.system(size: 15, weight: .bold))
            if records.isEmpty { Text("이 날의 기억은 아직 없어요.").font(.system(size: 12)).foregroundStyle(muted).padding(.vertical, 8) }
            ForEach(records) { memory in
                NavigationLink { JournalView(store: store, memoryID: memory.id) } label: {
                    HStack(spacing: 14) {
                        OrbView(memory: memory).frame(width: 52, height: 52)
                        Text(memory.title).font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(muted)
                    }
                }.buttonStyle(.plain)
            }
        }
    }

    private var grid: some View {
        Group {
            if memories.isEmpty {
                Text("아직 담긴 기억이 없어요.").font(.system(size: 14)).foregroundStyle(muted).frame(maxWidth: .infinity).padding(.vertical, 45)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), alignment: .center, spacing: 18) {
                    ForEach(memories) { memory in
                        NavigationLink { JournalView(store: store, memoryID: memory.id) } label: {
                            VStack(spacing: 3) {
                                OrbView(memory: memory).aspectRatio(1, contentMode: .fit)
                                Text(memory.date, format: .dateTime.month().day()).font(.system(size: 10)).foregroundStyle(muted)
                                Text(memory.title).font(.system(size: 11, weight: .medium)).lineLimit(2)
                                    .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 26, alignment: .top)
                            }
                        }.buttonStyle(.plain).accessibilityLabel(memory.title)
                    }
                }
            }
        }
    }
}
