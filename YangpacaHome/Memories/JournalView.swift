import SwiftUI

/// Shared popup presentation for both the home shelf and the collection.
extension View {
    func memoryDetailPopup(store: MemoryStore, selection: Binding<Memory?>) -> some View {
        appOverlay(isPresented: Binding(get: { selection.wrappedValue != nil }, set: {
            if !$0 { selection.wrappedValue = nil }
        })) {
            JournalView(store: store, selection: selection)
        }
    }
}

/// The supplied card owns the decoration; only record data and controls are native.
struct JournalView: View {
    @ObservedObject var store: MemoryStore
    @Binding var selection: Memory?

    private var records: [Memory] { store.memories.sorted { $0.date > $1.date } }
    private var current: Memory? { store.memories.first { $0.id == selection?.id } }
    private var index: Int { records.firstIndex { $0.id == selection?.id } ?? 0 }

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width - 8, 500, (geometry.size.height - 24) * 3216 / 5008)
            let height = width * 5008 / 3216
            ZStack(alignment: .topLeading) {
                Image("MemoryDetailFrame").resizable().scaledToFit()
                    .frame(width: width, height: height).accessibilityHidden(true)
                if let memory = current {
                    Text(memory.title)
                        .font(.jua(size: width * 0.056, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.orange).lineLimit(1).minimumScaleFactor(0.75)
                        .frame(width: width * 0.65)
                        .position(x: width * 0.5, y: height * 0.235)
                        .accessibilityIdentifier("detailMemoryTitle")
                    Text(memory.date, format: .dateTime.month().day().weekday(.wide))
                        .font(.jua(size: width * 0.033, weight: .semibold))
                        .foregroundStyle(Palette.ink.opacity(0.8))
                        .position(x: width * 0.5, y: height * 0.282)

                    OrbView(memory: memory, showsSpecialBadge: false)
                        .frame(width: width * 0.27, height: width * 0.27)
                        .position(x: width * 0.5, y: height * 0.435)
                    navigationArrow(previous: true, width: width, height: height)
                    navigationArrow(previous: false, width: width, height: height)

                    ScrollView {
                        Text(memory.note)
                            .font(.jua(size: width * 0.035, weight: .medium, design: .rounded))
                            .lineSpacing(max(4, height * 0.051 - (UIFont(name: "BMJUA", size: width * 0.035) ?? UIFont.systemFont(ofSize: width * 0.035)).lineHeight))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .scrollIndicators(.hidden)
                    .frame(width: width * 0.61, height: height * 0.205)
                    .position(x: width * 0.5, y: height * 0.655)
                    .id(memory.id)
                    .accessibilityIdentifier("detailNotes")

                    Text(wishText(memory))
                        .font(.jua(size: width * 0.034, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.orange)
                        .lineLimit(2).minimumScaleFactor(0.8)
                        .frame(width: width * 0.45, alignment: .leading)
                        .position(x: width * 0.60, y: height * 0.87)
                } else {
                    Text("기억을 찾을 수 없어요")
                        .position(x: width * 0.5, y: height * 0.45)
                }
                PageIconButton(symbol: "", label: "기억 상세 닫기", identifier: "closeJournal", symbolSize: 23) {
                    selection = nil
                }
                .foregroundStyle(Palette.settingsIcon)
                .position(x: width * 0.80, y: height * 0.153)
            }
            .frame(width: width, height: height)
            .foregroundStyle(Palette.ink)
            .accessibilityElement(children: .contain)
            .accessibilityAction(.escape) { selection = nil }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func navigationArrow(previous: Bool, width: CGFloat, height: CGFloat) -> some View {
        let destination = index + (previous ? -1 : 1)
        let available = records.indices.contains(destination)
        return Button {
            if available { selection = records[destination] }
        } label: {
            Color.clear
                .font(.jua(size: width * 0.044))
                .foregroundStyle(Palette.settingsIcon)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!available)
        .position(x: width * (previous ? 0.20 : 0.81), y: height * 0.435)
        .accessibilityLabel(previous ? "이전 기억" : "다음 기억")
        .accessibilityIdentifier(previous ? "previousMemory" : "nextMemory")
    }

    private func wishText(_ memory: Memory) -> String {
        memory.completedWishTitle
            ?? WarpWish.all.first(where: { $0.id == memory.response })?.thought
            ?? WarpWish.all.first?.thought
            ?? "다음에 함께 새로운 일을 해보고 싶어"
    }
}
