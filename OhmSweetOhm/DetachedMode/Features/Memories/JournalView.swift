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
    @EnvironmentObject private var diaryService: ObservationDiaryService
    @Binding var selection: Memory?
    @State private var expandedMemory: Memory?
    @State private var reviewSession: AttachedObservationDraft?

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

                    // The card artwork includes an empty glass orb. Hide it before
                    // drawing the live photo/emotion orb so its rim appears only once.
                    Circle().fill(.white)
                        .frame(width: width * 0.30, height: width * 0.30)
                        .position(x: width * 0.5, y: height * 0.435)
                        .accessibilityHidden(true)
                    Button { expandedMemory = memory } label: {
                        OrbView(memory: memory, showsSpecialBadge: false)
                            .frame(width: width * 0.27, height: width * 0.27)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .position(x: width * 0.5, y: height * 0.435)
                    .accessibilityLabel("기억 구슬 크게 보기")
                    .accessibilityIdentifier("expand-journal-memory-orb")
                    navigationArrow(previous: true, width: width, height: height)
                    navigationArrow(previous: false, width: width, height: height)

                    diaryText(memory, width: width, height: height)

                    if let draft = store.diaryDraft(for: memory) {
                        Button("전체 일지 · 발화 원문 보기") { reviewSession = draft }
                            .font(.jua(size: width * 0.026)).foregroundStyle(Palette.orange)
                            .frame(width: width * 0.61, height: height * 0.028)
                            .position(x: width * 0.5, y: height * 0.771)
                    }

                    Text(wishText(memory))
                        .font(.jua(size: width * 0.034, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.orange)
                        .lineLimit(2).minimumScaleFactor(0.8)
                        .multilineTextAlignment(.leading)
                        // Match the title's left edge baked into MemoryDetailFrame.
                        // A fixed top edge also keeps one- and two-line wishes aligned.
                        .frame(width: width * 0.48, height: height * 0.044, alignment: .topLeading)
                        .position(x: width * 0.57, y: height * 0.878)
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
        .accessibilityHidden(expandedMemory != nil)
        .overlay {
            if let memory = expandedMemory {
                ExpandedMemoryOrbView(memory: memory) { expandedMemory = nil }
            }
        }
        .onChange(of: current?.id) { _, _ in expandedMemory = nil }
        .task(id: current?.id) {
            if let memory = current {
#if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--preview-expanded-memory") { expandedMemory = memory }
#endif
                DiaryFlowAudit.record("orb_opened", session: memory.id,
                    fields: ["hasDiary": String(memory.hasSavedDiary), "fullCharacters": String(memory.observationDiary?.count ?? 0),
                        "cardCharacters": String(memory.cardDiary?.count ?? 0), "version": String(memory.diaryVersion ?? 0)])
                diaryService.ensureDiary(for: memory, store: store)
            }
        }
        .sheet(item: $reviewSession) { draft in
            NavigationStack {
                Group {
                    if let memory = current, memory.hasSavedDiary {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 20) {
                                Text(memory.observationDiary ?? "")
                                    .font(.jua(size: 18)).lineSpacing(6)
                                DiaryRetryControls(store: store, memory: memory, draft: draft)
                                    .id(memory.id)
                                Divider()
                                Text("발화 원문").font(.headline)
                                Text(draft.text).font(.body)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(24).textSelection(.enabled)
                        }
                        .navigationTitle(memory.title)
                    } else if let memory = current {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 20) {
                                DiaryRetryControls(store: store, memory: memory, draft: draft)
                                    .id(memory.id)
                                Divider()
                                Text("발화 원문").font(.headline)
                                Text(draft.text).textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(24)
                        }
                        .navigationTitle("양파카의 관찰 일지")
                    }
                }
                .toolbar { ToolbarItem(placement: .confirmationAction) {
                    Button("닫기") { reviewSession = nil }
                } }
            }
        }
    }

    private func diaryText(_ memory: Memory, width: CGFloat, height: CGFloat) -> some View {
        AppTypography.register()
        let font = UIFont(name: "BMJUA", size: width * 0.035)
            ?? UIFont.systemFont(ofSize: width * 0.035)
        // The four printed rules in the 3216 × 5008 artwork are 281px apart.
        let linePitch = height * 281 / 5008
        let lineSpacing = max(0, linePitch - font.lineHeight)
        let textHeight = font.lineHeight * 4 + lineSpacing * 3
        let firstBaseline = height * 2908 / 5008 - width * 0.004
        let top = firstBaseline - font.ascender
        // Paragraph separators must not consume the four ruled writing lines.
        let diary = memory.cardDiary ?? memory.observationDiary
            ?? (memory.sessionData == nil && !memory.id.hasPrefix("seed/") ? memory.note : nil)
        let sessionID = store.diaryDraft(for: memory)?.id
        let generating = sessionID.map { diaryService.activeSessionIDs.contains($0) } ?? false
        let progress = sessionID.flatMap { diaryService.generationStages[$0] }
        let error = sessionID.flatMap { diaryService.generationErrors[$0] } ?? memory.diaryError
        let displayed = diary ?? (generating
            ? (progress ?? "양파카가 관찰 일지를 쓰고 있어요…")
            : (error ?? "아직 작성된 일지가 없어요. 발화 원문 보기에서 작성을 시작해 주세요."))
        let text = displayed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return Text(text)
            .font(Font(font))
            .lineSpacing(lineSpacing)
            .lineLimit(4)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
            .frame(width: width * 0.61, height: textHeight, alignment: .topLeading)
            .position(x: width * 0.5, y: top + textHeight / 2)
            .id(memory.id)
            .accessibilityIdentifier("detailNotes")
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

/// Presented above the journal; dismissing it keeps the current diary open.
private struct ExpandedMemoryOrbView: View {
    let memory: Memory
    let onClose: () -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.8).ignoresSafeArea()
                    .contentShape(Rectangle()).onTapGesture(perform: onClose)
                    .accessibilityHidden(true)
                Button(action: onClose) {
                    OrbView(memory: memory, showsSpecialBadge: false)
                        .frame(width: min(geo.size.width - 32, geo.size.height * 0.75),
                               height: min(geo.size.width - 32, geo.size.height * 0.75))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("확대된 기억 구슬, 터치하면 닫기")
                .accessibilityIdentifier("expanded-memory-orb")
                VStack {
                    HStack {
                        Spacer()
                        PageIconButton(symbol: "xmark", label: "확대 화면 닫기",
                            identifier: "close-expanded-memory", fill: .white.opacity(0.15), action: onClose)
                            .foregroundStyle(.white)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20).padding(.top, max(geo.safeAreaInsets.top, 20) + 12)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
    }
}

/// Retry input is separate from the original microphone transcript.
private struct DiaryRetryControls: View {
    @ObservedObject var store: MemoryStore
    @EnvironmentObject private var diaryService: ObservationDiaryService
    let memory: Memory
    let draft: AttachedObservationDraft
    @State private var editedStory: String

    init(store: MemoryStore, memory: Memory, draft: AttachedObservationDraft) {
        self.store = store
        self.memory = memory
        self.draft = draft
        _editedStory = State(initialValue: memory.editedStoryText ?? draft.storyText)
    }

    private var isGenerating: Bool { diaryService.activeSessionIDs.contains(draft.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isGenerating {
                ProgressView(diaryService.generationStages[draft.id] ?? "양파카가 이야기를 정리하고 있어요…")
            } else {
                if let error = diaryService.generationErrors[draft.id] ?? memory.diaryError {
                    Text(error).font(.callout).foregroundStyle(.secondary)
                }
            }
            if !draft.storyText.isEmpty {
                DisclosureGroup("잘못 들은 말 고치기") {
                    TextEditor(text: $editedStory).frame(minHeight: 140)
                        .accessibilityLabel("일지에 사용할 이야기")
                    Text("고친 이야기로 일지를 다시 만들어요. 발화 원문은 그대로 보관돼요.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .disabled(isGenerating)
            }
            Button(memory.hasSavedDiary ? "이 일지 다시 만들기" : "관찰 일지 다시 만들기") {
                let text = editedStory.trimmingCharacters(in: .whitespacesAndNewlines)
                guard store.recordSession(draft, at: memory.date, memoryID: memory.id),
                      store.setEditedStoryText(sessionID: draft.id, text: text == draft.storyText ? nil : text) else { return }
                diaryService.generate(draft, store: store, replacingExisting: memory.hasSavedDiary)
            }
            .buttonStyle(.borderedProminent).tint(Palette.orange)
            .disabled(isGenerating || (editedStory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !draft.hasInteractions))
            .accessibilityIdentifier("retry-observation-diary")
            if let error = store.storageError { Text(error).font(.caption).foregroundStyle(.secondary) }
        }
    }
}
