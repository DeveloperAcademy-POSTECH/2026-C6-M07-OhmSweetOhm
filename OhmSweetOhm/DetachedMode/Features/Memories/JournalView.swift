import SwiftUI

/// Shared popup presentation for both the home shelf and the collection.
extension View {
    func memoryDetailPopup(store: MemoryStore, selection: Binding<Memory?>, allowsBrowsing: Bool = true) -> some View {
        appOverlay(isPresented: Binding(get: { selection.wrappedValue != nil }, set: {
            if !$0 { selection.wrappedValue = nil }
        })) {
            JournalView(store: store, selection: selection, allowsBrowsing: allowsBrowsing)
        }
    }
}

/// The supplied card owns the decoration; only record data and controls are native.
struct JournalView: View {
    @ObservedObject var store: MemoryStore
    @EnvironmentObject private var diaryService: ObservationDiaryService
    @Binding var selection: Memory?
    var allowsBrowsing = true
    @State private var expandedMemory: Memory?
    @State private var reviewSession: AttachedObservationDraft?
    @State private var memoryToDelete: Memory?
    @State private var shareContent: MemoryShareContent?
    @State private var isPreparingShare = false
    @State private var shareFailed = false
    @State private var shareFileURL: URL?

    private var records: [Memory] {
        store.visibleMemories.filter { allowsBrowsing || $0.id == selection?.id }
            .sorted { $0.date > $1.date }
    }
    private var current: Memory? { store.visibleMemories.first { $0.id == selection?.id } }
    private var index: Int { records.firstIndex { $0.id == selection?.id } ?? 0 }

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width - 8, 500, (geometry.size.height - 24) * 804 / 1208)
            let height = width * 1208 / 804
            ZStack(alignment: .topLeading) {
                Image("MemoryDetailFrame").resizable().scaledToFit()
                    .frame(width: width, height: height).accessibilityHidden(true)
                if let memory = current {
                    VStack(spacing: width * 7 / 402) {
                        Text(memory.title)
                            .font(.jua(size: width * 24 / 402, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.orange).lineLimit(1).minimumScaleFactor(0.75)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .accessibilityIdentifier("detailMemoryTitle")
                        Text(memory.date.formatted(.dateTime.month().day().weekday(.wide).locale(Locale(identifier: "ko_KR"))))
                            .font(.system(size: width * 12 / 402, weight: .semibold))
                            .foregroundStyle(Palette.ink.opacity(0.8))
                    }
                    .frame(width: width * 0.65)
                    .position(x: width * 0.5, y: height * 354 / 1208)

                    Button { expandedMemory = memory } label: {
                        OrbView(memory: memory)
                            .frame(width: width * 220 / 804, height: width * 220 / 804)
                            .overlay(alignment: .bottomTrailing) {
                                if store.isFavorite(memory) {
                                    Image(systemName: "heart.fill")
                                        .font(.system(size: width * 28 / 804))
                                        .foregroundStyle(.white)
                                        .frame(width: width * 56 / 804, height: width * 56 / 804)
                                        .background(Palette.orange, in: Circle())
                                        .accessibilityHidden(true)
                                }
                            }
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .position(x: width * 0.5, y: height * 574 / 1208)
                    .accessibilityLabel("기억 구슬 크게 보기")
                    .accessibilityIdentifier("expand-journal-memory-orb")
                    if allowsBrowsing {
                        navigationArrow(previous: true, width: width, height: height)
                        navigationArrow(previous: false, width: width, height: height)
                    }

                    Text("구슬을 터치해 확인해보세요")
                        .font(.system(size: width * 24 / 804, weight: .medium))
                        .foregroundStyle(Palette.ink.opacity(0.45))
                        .position(x: width * 0.5, y: height * 725 / 1208)

                    diaryText(memory, width: width, height: height)
                    footer(memory, width: width, height: height)

                } else {
                    Text("기억을 찾을 수 없어요")
                        .position(x: width * 0.5, y: height * 0.45)
                }
                PageIconButton(symbol: "xmark", label: "기억 상세 닫기", identifier: "closeJournal", symbolSize: width * 40 / 804) {
                    selection = nil
                }
                .foregroundStyle(Color(red: 1, green: 0.58, blue: 0.37))
                .position(x: width * 654 / 804, y: height * 190 / 1208)

                if let memory = memoryToDelete {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { memoryToDelete = nil }
                        .accessibilityLabel("삭제 취소")
                    deleteConfirmation(memory, width: width)
                        .position(x: width * 235 / 402,
                                  y: height * 1075 / 1208 - width * 88 / 402)
                }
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
        .sheet(item: $shareContent, onDismiss: {
            if let shareFileURL {
                try? FileManager.default.removeItem(at: shareFileURL.deletingLastPathComponent())
            }
            shareFileURL = nil
        }) { content in
            MemoryShareSheet(items: content.items)
        }
        .overlay {
            if isPreparingShare {
                ProgressView("기억 카드를 만들고 있어요")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            }
        }
        .alert("공유 카드를 만들지 못했어요", isPresented: $shareFailed) {
            Button("확인", role: .cancel) { }
        } message: {
            Text("잠시 후 다시 시도해주세요.")
        }
        .task(id: current?.id) {
            if let memory = current {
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
        let font = UIFont.systemFont(ofSize: width * 28 / 804, weight: .medium)
        // The three rules in the 804 × 1208 artwork sit at y=858, 928, 998.
        let linePitch = height * 70 / 1208
        let lineSpacing = max(0, linePitch - font.lineHeight)
        let textHeight = font.lineHeight * 3 + lineSpacing * 2
        let firstBaseline = height * 842 / 1208
        let top = firstBaseline - font.ascender
        // Paragraph separators must not consume the three ruled writing lines.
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
            .lineLimit(3)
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
            if allowsBrowsing && available { selection = records[destination] }
        } label: {
            Image(systemName: previous ? "arrowtriangle.left.fill" : "arrowtriangle.right.fill")
                .font(.system(size: width * 35 / 804))
                .foregroundStyle(Palette.ink.opacity(available ? 0.45 : 0.12))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!available)
        .position(x: width * (previous ? 170 : 666) / 804, y: height * 574 / 1208)
        .accessibilityLabel(previous ? "이전 기억" : "다음 기억")
        .accessibilityIdentifier(previous ? "previousMemory" : "nextMemory")
    }

    private func deleteConfirmation(_ memory: Memory, width: CGFloat) -> some View {
        let scale = width / 402
        return VStack(spacing: 22 * scale) {
            Text("사진이 영구적으로 삭제됩니다.")
                .font(.system(size: 13 * scale, weight: .semibold))
                .foregroundStyle(Colors.Text.secondary)
            Button(role: .destructive) {
                let remaining = records.filter { $0.id != memory.id }
                let next = remaining.isEmpty ? nil : remaining[min(index, remaining.count - 1)]
                if store.deleteMemory(memory) {
                    selection = next
                }
                memoryToDelete = nil
            } label: {
                Text("삭제")
                    .font(.system(size: 14 * scale, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40 * scale)
                    .background(Colors.Orange.main, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("confirmDeleteJournal")
        }
        .padding(.horizontal, 13 * scale)
        .padding(.top, 25 * scale)
        .padding(.bottom, 10 * scale)
        .frame(width: 205 * scale)
        .background(.white, in: RoundedRectangle(cornerRadius: 28 * scale))
        .shadow(color: .black.opacity(0.3), radius: 22 * scale, y: 4 * scale)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { memoryToDelete = nil }
    }

    private func footer(_ memory: Memory, width: CGFloat, height: CGFloat) -> some View {
        let buttonSize = width * 38 / 402
        return HStack(spacing: 0) {
            footerButton(symbol: store.isFavorite(memory) ? "heart.fill" : "heart",
                label: store.isFavorite(memory) ? "좋아요 취소" : "좋아요",
                identifier: "favoriteJournal", width: width, size: buttonSize) {
                store.toggleFavorite(memory)
            }
            .foregroundStyle(store.isFavorite(memory) ? Palette.orange : Color(uiColor: .systemGray))

            footerButton(symbol: "square.and.arrow.down", label: "기억 공유",
                identifier: "shareJournal", width: width, size: buttonSize) {
                guard !isPreparingShare else { return }
                isPreparingShare = true
                Task { @MainActor in
                    defer { isPreparingShare = false }
                    do {
                        let photo = memory.isExample ? MemoryPhotoStorage.image(for: memory)
                            : memory.photoFilename.flatMap { MemoryPhotoStorage.image(filename: $0) }
                        let url = try await MemoryShareCardExporter.export(photo: photo)
                        shareFileURL = url
                        shareContent = MemoryShareContent(items: [url])
                    } catch {
                        shareFailed = true
                    }
                }
            }
            .disabled(isPreparingShare)
            Spacer(minLength: 0)
            footerButton(symbol: "trash", label: "기억 삭제", identifier: "deleteJournal",
                width: width, size: buttonSize) { memoryToDelete = memory }
        }
        .foregroundStyle(Color(uiColor: .systemGray))
        .frame(width: width * 244 / 402, height: buttonSize)
        .position(x: width * 197 / 402, y: height * 1075 / 1208)
    }

    private func footerButton(symbol: String, label: String, identifier: String,
                              width: CGFloat, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: width * 18 / 402, weight: .semibold))
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

}

private struct MemoryShareContent: Identifiable {
    let id = UUID()
    let items: [Any]
}

private struct MemoryShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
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
                    OrbView(memory: memory)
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
