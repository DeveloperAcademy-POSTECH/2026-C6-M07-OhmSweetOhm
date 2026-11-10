import SwiftUI

private enum CabinetLayout: String {
    case calendar, grid
    var title: String { self == .calendar ? "A 최근 + 달력" : "B 그리드" }
}

/// Both layouts share a flat peach header and overlapping storage badge.
struct CollectionView: View {
    @ObservedObject var store: MemoryStore
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var specialOnly = false
    @State private var month = CabinetCalendar.monthStart(Date())
    @State private var selectedDay: Date?
    @State private var showsHelp = false
    @State private var selectedMemory: Memory?
    #if DEBUG
    @AppStorage("yangpaca.debug.cabinetLayout.v2") private var layoutRaw = CabinetLayout.grid.rawValue
    #endif

    init(store: MemoryStore, onClose: (() -> Void)? = nil, specialOnly: Bool = false) {
        self.store = store
        self.onClose = onClose
        _specialOnly = State(initialValue: specialOnly)
    }

    private var layout: CabinetLayout {
        #if DEBUG
        CabinetLayout(rawValue: layoutRaw) ?? .grid
        #else
        .grid
        #endif
    }
    private var memories: [Memory] {
        store.memories.filter { !specialOnly || $0.isSpecial }.sorted { $0.date > $1.date }
    }
    private let muted = Color(red: 0.48, green: 0.39, blue: 0.34)

    var body: some View {
        GeometryReader { geo in
            let headerHeight = geo.size.width * 0.66
            VStack(spacing: 0) {
                header.frame(height: headerHeight)
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if layout == .calendar {
                            if let recent = memories.first { recentCard(recent) }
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
                           minHeight: max(0, geo.size.height - headerHeight + geo.safeAreaInsets.bottom),
                           alignment: .topLeading)
                }
                .background(.white, in: UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 30))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 30))
            }
            .overlay(alignment: .top) {
                Image("CabinetBox").resizable().scaledToFit()
                    .frame(width: 76, height: 82)
                    .offset(x: geo.size.width * 0.30, y: headerHeight - 72)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            .ignoresSafeArea(edges: .bottom)

        }
        .background {
            GeometryReader { background in
                Image("HomeBackground")
                    .resizable()
                    .scaledToFill()
                    .frame(width: background.size.width, height: background.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
        }
        .foregroundStyle(Palette.ink)
        .toolbar(.hidden, for: .navigationBar)
        .memoryDetailPopup(store: store, selection: $selectedMemory)
        .alert("구슬보관함", isPresented: $showsHelp) {
            Button("확인", role: .cancel) { }
        } message: {
            Text("양파카와 함께한 기억을 모아두는 곳이에요. 구슬을 누르면 사진과 기록을 볼 수 있어요. 별 표시가 있는 구슬에는 함께 성공한 위시리스트가 담겨 있어요.")
        }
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
            ZStack {
                Text("구슬보관함").font(.jua(size: 25)).foregroundStyle(Palette.setting)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 64)
                HStack(spacing: 6) {
                PageIconButton(symbol: "chevron.left", label: "홈으로 돌아가기",
                               identifier: "closeCabinet", fill: Palette.setting.opacity(0.5)) {
                    if let onClose { onClose() } else { dismiss() }
                }
                Spacer(minLength: 0)
                PageIconButton(symbol: "questionmark.circle.fill", label: "구슬보관함 도움말",
                               identifier: "cabinetHelp", fill: Palette.setting.opacity(0.5), symbolSize: 23) { showsHelp = true }
                }
                .foregroundStyle(Palette.navigationIcon)
            }
            Spacer(minLength: 0)
            Text("양파카와 함께한\n구슬이 \(store.memories.count)개나 쌓였어요")
                .font(.jua(size: 16)).lineSpacing(3)
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 22)
                .background { Image("CabinetSpeech").resizable() }
                .frame(width: 190).padding(.leading, 64)
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 26).padding(.top, 8).padding(.bottom, 24)
    }

    private var filters: some View {
        HStack {
            Text("구슬 \(memories.count)개").font(.jua(size: 13, weight: .semibold))
            Spacer()
            Menu {
                Button { specialOnly = false } label: { Label("전체 기록", systemImage: specialOnly ? "circle" : "checkmark") }
                Button { specialOnly = true } label: { Label("특별 구슬", systemImage: specialOnly ? "checkmark" : "sparkle") }
            } label: {
                HStack(spacing: 7) { Text(specialOnly ? "특별 구슬" : "전체 기록"); Image(systemName: "chevron.down").font(.jua(size: 10, weight: .semibold)) }
                    .font(.jua(size: 12, weight: .medium)).foregroundStyle(muted)
                    .padding(.horizontal, 13).frame(minHeight: 36)
                    .overlay(Capsule().stroke(Palette.orange.opacity(0.18)))
            }.accessibilityIdentifier("cabinetRecordFilter")
        }
    }

    private func recentCard(_ memory: Memory) -> some View {
        Button { selectedMemory = memory } label: {
            HStack(spacing: 16) {
                OrbView(memory: memory).frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 9) {
                    Text(memory.title).font(.jua(size: 16, weight: .bold)).lineLimit(2)
                    Text(memory.date, format: .dateTime.year().month().day()).font(.jua(size: 11)).foregroundStyle(muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.jua(size: 11, weight: .semibold)).foregroundStyle(muted)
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
                Text(month, format: .dateTime.year().month(.wide)).font(.jua(size: 17, weight: .bold))
                Spacer()
                Button { changeMonth(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("다음 달")
            }.foregroundStyle(Palette.ink)
            HStack(spacing: 8) {
                ForEach(Array(["일", "월", "화", "수", "목", "금", "토"].enumerated()), id: \.offset) { index, title in
                    Text(title).font(.jua(size: 11, weight: .semibold)).foregroundStyle(index == 0 ? Palette.orange : muted).frame(maxWidth: .infinity)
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
                    .font(.jua(size: 11, weight: selected ? .bold : .medium)).foregroundStyle(selected ? Palette.orange : Palette.ink)
                ZStack(alignment: .bottomTrailing) {
                    if let memory = records.first { OrbView(memory: memory).aspectRatio(1, contentMode: .fit) }
                    else { Circle().fill(Color.white).overlay(Circle().stroke(Color.black.opacity(0.055))) }
                    if records.count > 1 {
                        Text("+\(records.count - 1)").font(.jua(size: 8, weight: .bold)).foregroundStyle(.white)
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
            Text(date, format: .dateTime.month().day()).font(.jua(size: 15, weight: .bold))
            if records.isEmpty { Text("이 날의 기억은 아직 없어요.").font(.jua(size: 12)).foregroundStyle(muted).padding(.vertical, 8) }
            ForEach(records) { memory in
                Button { selectedMemory = memory } label: {
                    HStack(spacing: 14) {
                        OrbView(memory: memory).frame(width: 52, height: 52)
                        Text(memory.title).font(.jua(size: 14, weight: .semibold))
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
                Text(specialOnly ? "아직 특별 구슬이 없어요." : "아직 담긴 기억이 없어요.").font(.jua(size: 14)).foregroundStyle(muted).frame(maxWidth: .infinity).padding(.vertical, 45)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), alignment: .center, spacing: 18) {
                    ForEach(memories) { memory in
                        Button { selectedMemory = memory } label: {
                            VStack(spacing: 3) {
                                OrbView(memory: memory).aspectRatio(1, contentMode: .fit)
                                Text(memory.date, format: .dateTime.month().day()).font(.jua(size: 10)).foregroundStyle(muted)
                                Text(memory.title).font(.jua(size: 11, weight: .medium)).lineLimit(2)
                                    .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 26, alignment: .top)
                            }
                        }.buttonStyle(.plain).accessibilityLabel(memory.title)
                            .accessibilityIdentifier("memoryRecord-" + memory.id)
                    }
                }
            }
        }
    }
}
