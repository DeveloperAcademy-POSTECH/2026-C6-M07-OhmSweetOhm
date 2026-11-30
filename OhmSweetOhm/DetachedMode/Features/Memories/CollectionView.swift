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
    @State private var favoritesOnly = false
    @State private var month = CabinetCalendar.monthStart(Date())
    @State private var selectedDay: Date?
    @State private var showsHelp = false
    @State private var selectedMemory: Memory?
    #if DEBUG
    @AppStorage("yangpaca.debug.cabinetLayout.v2") private var layoutRaw = CabinetLayout.grid.rawValue
    #endif

    init(store: MemoryStore, onClose: (() -> Void)? = nil) {
        self.store = store
        self.onClose = onClose
    }

    private var layout: CabinetLayout {
        #if DEBUG
        CabinetLayout(rawValue: layoutRaw) ?? .grid
        #else
        .grid
        #endif
    }
    private var memories: [Memory] {
        store.visibleMemories.filter { !favoritesOnly || store.isFavorite($0) }.sorted { $0.date > $1.date }
    }
    private let muted = Color(red: 0.48, green: 0.39, blue: 0.34)

    var body: some View {
        GeometryReader { geo in
            // Reference canvas: 402 pt wide; white list begins 248 pt from the screen top.
            let scale = geo.size.width / 402
            let headerHeight = max(170 * scale, 248 * scale - geo.safeAreaInsets.top)
            VStack(spacing: 0) {
                header(width: geo.size.width, topInset: geo.safeAreaInsets.top)
                    .frame(height: headerHeight)
                ScrollView {
                    VStack(alignment: .leading, spacing: 25 * scale) {
                        if layout == .calendar {
                            if let recent = memories.first { recentCard(recent) }
                            monthView
                            if let selectedDay { dayRecords(selectedDay) }
                        } else {
                            filters
                            grid(scale: scale)
                        }
                    }
                    .padding(.horizontal, 22 * scale)
                    .padding(.top, layout == .calendar ? 76 : 23 * scale).padding(.bottom, 36)
                    .frame(maxWidth: .infinity,
                           minHeight: max(0, geo.size.height - headerHeight + geo.safeAreaInsets.bottom),
                           alignment: .topLeading)
                }
                .background(.white, in: UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 30))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 30))
            }
            .overlay(alignment: .top) {
                Image("CabinetBox").resizable().scaledToFit()
                    .frame(width: 76 * scale, height: 82 * scale)
                    .offset(x: geo.size.width * 122 / 402, y: headerHeight - 55 * scale - 15)
                    .allowsHitTesting(false).accessibilityHidden(true)
                    .frame(maxWidth: .infinity)
                    .frame(height: headerHeight, alignment: .top)
                    .clipped()
            }
            .ignoresSafeArea(edges: .bottom)

        }
        .background {
            GeometryReader { background in
                Image("CabinetBackground")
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
        .appOverlay(isPresented: $showsHelp) {
            CabinetHelpView { showsHelp = false }
        }
        .onAppear {
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--cabinet-calendar") { layoutRaw = CabinetLayout.calendar.rawValue }
            if args.contains("--cabinet-grid") { layoutRaw = CabinetLayout.grid.rawValue }
            #endif
        }
    }

    private func header(width: CGFloat, topInset: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ZStack {
                Text("구슬보관함")
                    .font(.jua(size: 20)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                HStack {
                    PageIconButton(symbol: "chevron.left", label: "홈으로 돌아가기",
                                   identifier: "closeCabinet", fill: Palette.setting.opacity(0.5)) {
                        if let onClose { onClose() } else { dismiss() }
                    }
                    Spacer(minLength: 0)
                    PageIconButton(symbol: "questionmark", label: "구슬보관함 도움말",
                                   identifier: "cabinetHelp", fill: Palette.setting.opacity(0.5),
                                   symbolSize: 23) { showsHelp = true }
                }
                .foregroundStyle(Palette.navigationIcon)
            }
            .padding(.horizontal, 16)
            .position(x: width / 2, y: max(24, width * 84 / 402 - topInset))

            Image("CabinetSpeech")
                .resizable().scaledToFit()
                .frame(width: 173, height: 69)
                .overlay(alignment: .topLeading) {
                    Text("양파카와 함께한\n구슬이 \(store.visibleMemories.count)개나 쌓였어요")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(muted)
                        .padding(.horizontal, width * 20 / 402)
                        .padding(.top, width * 16 / 402)
                }
                .position(x: width * 186 / 402,
                          y: max(80, width * 172 / 402 - topInset))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var filters: some View {
        HStack {
            Text("구슬 \(memories.count)개").font(.jua(size: 13, weight: .semibold))
            Spacer()
            Menu {
                Button { favoritesOnly = false } label: { Label("전체 기록", systemImage: "checkmark") }
                Button { favoritesOnly = true } label: { Label("최애 구슬", systemImage: "heart") }
            } label: {
                HStack(spacing: 7) { Text(favoritesOnly ? "최애 구슬" : "전체 기록"); Image(systemName: "chevron.down").font(.jua(size: 10, weight: .semibold)) }
                    .font(.jua(size: 12, weight: .medium)).foregroundStyle(muted)
                    .padding(.horizontal, 13).frame(minHeight: 36)
                    .overlay(Capsule().stroke(Palette.orange.opacity(0.18)))
            }.accessibilityIdentifier("cabinetRecordFilter")
        }
    }

    private func cabinetOrb(_ memory: Memory, badgeSize: CGFloat) -> some View {
        OrbView(memory: memory)
            .overlay(alignment: .bottomTrailing) {
                if store.isFavorite(memory) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: badgeSize * 0.48, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: badgeSize, height: badgeSize)
                        .background(Color(red: 1, green: 0.45, blue: 0.08), in: Circle())
                        .allowsHitTesting(false)
                        .accessibilityLabel("좋아요한 구슬")
                        .accessibilityIdentifier("memoryFavoriteBadge-" + memory.id)
                }
            }
    }

    private func recentCard(_ memory: Memory) -> some View {
        Button { selectedMemory = memory } label: {
            HStack(spacing: 16) {
                cabinetOrb(memory, badgeSize: 24).frame(width: 72, height: 72)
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
                    if let memory = records.first { cabinetOrb(memory, badgeSize: 18).aspectRatio(1, contentMode: .fit) }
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
                        cabinetOrb(memory, badgeSize: 20).frame(width: 52, height: 52)
                        Text(memory.title).font(.jua(size: 14, weight: .semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(muted)
                    }
                }.buttonStyle(.plain)
            }
        }
    }

    private func grid(scale: CGFloat) -> some View {
        Group {
            if memories.isEmpty {
                VStack(spacing: 16 * scale) {
                    Image("CabinetEmpty")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 200 * scale)
                        .accessibilityLabel("텅... 구슬이 없어요")
                    Text(favoritesOnly
                         ? "구슬 보관함의 구슬에\n좋아요를 눌러 전시해보세요"
                         : "피지컬 디바이스에 부착해\n구슬을 생성해주세요")
                        .font(.system(size: 16).bold())
                        .foregroundStyle(Colors.Text.disabled)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 45 * scale)
                .padding(.top, 30)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12 * scale), count: 4), alignment: .center, spacing: 18 * scale) {
                    ForEach(memories) { memory in
                        Button { selectedMemory = memory } label: {
                            VStack(spacing: 3) {
                                cabinetOrb(memory, badgeSize: 24 * scale).aspectRatio(1, contentMode: .fit)
                                Text(memory.date, format: .dateTime.month().day()).font(.jua(size: 10)).foregroundStyle(muted)
                                Text(memory.title).font(.jua(size: 11, weight: .medium)).lineLimit(2)
                                    .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 26, alignment: .top)
                            }
                        }.buttonStyle(.plain).accessibilityLabel(memory.title)
                            .accessibilityValue(store.isFavorite(memory) ? "좋아요함" : "")
                            .accessibilityIdentifier("memoryRecord-" + memory.id)
                    }
                }
            }
        }
    }
}

/// Cabinet help, laid out in the proportions of the supplied reference.
private struct CabinetHelpView: View {
    let onClose: () -> Void
    private let ink = Color(red: 0.34, green: 0.32, blue: 0.31)
    private let orange = Color(red: 1, green: 0.57, blue: 0.36)

    var body: some View {
        GeometryReader { geometry in
            let scale = min((geometry.size.width - 36) / 638,
                            (geometry.size.height - 24) / 1082, 1) * 0.9
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 58).fill(.white)
                VStack(alignment: .leading, spacing: 0) {
                    cabinetIcon
                        .frame(width: 80, height: 80)
                        .padding(.bottom, 24)
                    Text("구슬 보관함이 뭔가요?")
                        .font(.jua(size: 44))
                        .padding(.bottom, 14)
                    Text("양파카가 나와 함께한 기억을 구슬에\n기록해두었어요.\n양파카가 본 나의 모습과 생각이 담겨 있어요.")
                        .font(.system(size: 27)).lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 510, alignment: .leading)
                .offset(x: 90, y: 182)

                VStack(alignment: .leading, spacing: 0) {
                    attachmentIcon
                        .frame(width: 110, height: 110)
                        .padding(.bottom, 24)
                    Text("구슬은 어떻게 생기나요?")
                        .font(.jua(size: 44))
                        .padding(.bottom, 14)
                    Text("아이폰을 피지컬 디바이스에 부착한 뒤\n떼어내면 자동으로 생겨요.\n양파카와 했던 다양한 상호작용을 바탕으로,\n양파카의 생각이 담긴 구슬이 생겨요.")
                        .font(.system(size: 27)).lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 510, alignment: .leading)
                .offset(x: 90, y: 554)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 43, weight: .regular))
                        .foregroundStyle(orange)
                        .frame(width: 72, height: 72)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("구슬보관함 도움말 닫기")
                .accessibilityIdentifier("closeCabinetHelp")
                .offset(x: 519, y: 45)
            }
            .foregroundStyle(ink)
            .frame(width: 638, height: 1082)
            .scaleEffect(scale)
            .frame(width: 638 * scale, height: 1082 * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, onClose)
    }

    private var cabinetIcon: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(red: 1, green: 0.92, blue: 0.87))
                .frame(width: 77, height: 65).offset(y: 15)
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(red: 1, green: 0.92, blue: 0.87))
                .frame(width: 91, height: 21)
            Rectangle().fill(Color(red: 1, green: 0.85, blue: 0.75))
                .frame(width: 77, height: 5).offset(y: 20)
            Capsule().fill(Color(red: 1, green: 0.44, blue: 0.08))
                .frame(width: 25, height: 7).offset(y: 24)
        }
        .accessibilityHidden(true)
    }

    private var attachmentIcon: some View {
        ZStack {
            Circle().stroke(Color(red: 1, green: 0.79, blue: 0.67),
                            style: StrokeStyle(lineWidth: 6, dash: [7, 6]))
                .padding(5)
            Circle().trim(from: 0.40, to: 0.72)
                .stroke(Color(red: 1, green: 0.42, blue: 0),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(12)).padding(5)
            Image(systemName: "arrow.down")
                .font(.system(size: 29, weight: .bold))
                .rotationEffect(.degrees(-24))
                .foregroundStyle(Color(red: 1, green: 0.42, blue: 0))
                .offset(x: -43, y: 23)
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(white: 0.32))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(white: 0.23), lineWidth: 4))
                .frame(width: 57, height: 29)
        }
        .accessibilityHidden(true)
    }
}
