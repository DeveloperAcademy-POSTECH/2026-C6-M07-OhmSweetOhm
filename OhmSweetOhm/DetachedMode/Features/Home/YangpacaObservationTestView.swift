import SwiftUI

struct YangpacaObservationTestView: View {
    private static let example = "나 오늘 카페 가서 커피 마셨는데 맛있었고 요즘 삼성이 이겨서 기분이 좋아."
    private let attachedSession: AttachedObservationDraft?
    private let savedDiary: String?
    private var onDiaryGenerated: (String, String, String?) -> Void
    @StateObject private var generator = ObservationDiaryGenerator()
    @State private var story = Self.example
    @State private var memory = ""
    @State private var testStoryEmotion: Emotion = .idle
    @State private var requestID: UUID?
    @FocusState private var focusedField: Field?
    @Environment(\.scenePhase) private var scenePhase

    private enum Field: Hashable { case story, memory }
    private var trimmedStory: String { story.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isInputTooLong: Bool { memory.count > 1000 }
    private var hasDiaryContent: Bool { !trimmedStory.isEmpty || (attachedSession?.hasInteractions ?? false) }
    private var canGenerate: Bool {
        hasDiaryContent && !isInputTooLong && (trimmedStory.isEmpty || generator.isAvailable)
    }

    init(attachedSession: AttachedObservationDraft? = nil, savedDiary: String? = nil, onDiaryGenerated: @escaping (String, String, String?) -> Void = { _, _, _ in }) {
        self.onDiaryGenerated = onDiaryGenerated
        self.attachedSession = attachedSession
        self.savedDiary = savedDiary
        _story = State(initialValue: attachedSession?.storyText ?? Self.example)
    }

    var body: some View {
        Form {
            if let savedDiary, !savedDiary.isEmpty {
                Section("저장된 전체 관찰 일지") {
                    Text(savedDiary).lineSpacing(6).textSelection(.enabled)
                }
            }
            if let attachedSession {
                Section("이번 교감에서 들은 이야기") {
                    if attachedSession.storyText.isEmpty {
                        Text(attachedSession.hasInteractions
                             ? "이번 교감에서 양파카가 겪은 인터랙션과 그때의 기분으로 일지를 만들어요."
                             : "인식된 발화가 없어요. 마이크와 음성 인식 권한을 확인해 주세요.")
                    } else {
                        Text("이번 교감에서 인식된 모든 발화를 보관했어요. 전체 내용을 읽고 일지를 만들어요. 잘못 들은 말은 아래에서 고칠 수 있어요.")
                    }
                    if attachedSession.hasUnfinishedSpeech {
                        Text("마지막에 인식 중이던 말도 종료 시점의 내용으로 보관하고 함께 읽어요.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("인식된 발화 \(attachedSession.utterances.count)개 · 전체 \(attachedSession.text.count)자")
                        .font(.caption).foregroundStyle(.secondary)
                    if !attachedSession.text.isEmpty {
                        DisclosureGroup("음성 인식 원문") {
                            Text(attachedSession.text).textSelection(.enabled)
                        }
                    }
                }
                if attachedSession.hasInteractions {
                    Section("양파카가 겪은 인터랙션") {
                        ForEach(Array(ObservationInteractionNarration.summaries(events: attachedSession.events).enumerated()), id: \.offset) { _, summary in
                            Text("\(ObservationInteractionNarration.title(for: summary.source)) · \(summary.count)회 · \(ObservationInteractionNarration.emotionTitle(summary.emotion))")
                        }
                        if !attachedSession.dizzyEvents.isEmpty {
                            Text("흔들기 · \(attachedSession.dizzyEvents.count)회 · 어지러움")
                        }
                    }
                }
            }
            Section {
                Label(generator.availabilityMessage,
                      systemImage: generator.isAvailable ? "checkmark.circle" : "exclamationmark.circle")
                    .font(.subheadline)
                Button("모델 준비 상태 다시 확인") { generator.refreshAvailability() }
                    .disabled(generator.isGenerating)
            } header: {
                Text("양파카의 시선으로 듣는 하루")
            } footer: {
                Text("직접 입력한 테스트는 저장하지 않아요. 실제 교감에서 만든 일지는 구슬에 저장돼요.")
            }

            Section(attachedSession == nil ? "오늘 들려줄 이야기" : "들려준 이야기 · 수정 가능") {
                TextEditor(text: $story)
                    .frame(minHeight: 130)
                    .focused($focusedField, equals: .story)
                    .accessibilityLabel("오늘 들려줄 이야기")
                    .accessibilityIdentifier("observation-story-input")
                if attachedSession == nil {
                    Button("카페와 삼성 예시 넣기") { story = Self.example }
                }
            }
            .disabled(generator.isGenerating)

            Section {
                Picker("직접 입력·수정한 이야기의 감정", selection: $testStoryEmotion) {
                    ForEach([Emotion.idle, .happy, .disappointed, .expectation, .angry, .surprised, .questioned], id: \.self) { emotion in
                        Text(ObservationInteractionNarration.emotionTitle(emotion)).tag(emotion)
                    }
                }
                if let attachedSession {
                    ForEach(Array(attachedSession.events.filter { $0.source == .story }.enumerated()), id: \.offset) { _, event in
                        Text("\(event.utterance ?? event.evidence ?? "이야기") · \(ObservationInteractionNarration.emotionTitle(event.emotion))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("기록된 감정과 선택한 감정은 참고값이에요. 마지막 검토에서 원문과 맞는지 다시 확인하고, 모순이 있으면 일지의 감정을 수정해요.")
            }
            .disabled(generator.isGenerating)

            Section {
                TextField("예: 삼성은 내가 좋아하는 야구팀이야.", text: $memory, axis: .vertical)
                    .lineLimit(3...6)
                    .focused($focusedField, equals: .memory)
                    .accessibilityLabel("양파카가 이미 배운 것")
                Button("삼성에 대해 알려주기") {
                    memory = "삼성은 사용자가 좋아하는 야구팀이다."
                }
                Button("참고 기억 비우기") { memory = "" }
            } header: {
                Text("양파카가 이미 배운 것 · 선택")
            } footer: {
                Text("직접 알려준 사실을 넣어 보세요. 비워 둔 결과와 비교할 수 있어요. 생성된 추측은 자동으로 기억하지 않아요.")
            }
            .disabled(generator.isGenerating)

            Section {
                Button {
                    focusedField = nil
                    requestID = UUID()
                } label: {
                    HStack {
                        if generator.isGenerating { ProgressView() }
                        Text(generator.isGenerating ? generator.activityMessage : "관찰 일지 만들기")
                    }
                }
                .disabled(generator.isGenerating || !canGenerate)
                .accessibilityIdentifier("generate-observation-diary")
                if isInputTooLong {
                    Text("참고 기억은 1,000자 이내로 입력해 주세요. 이야기 원문은 길어도 나누어 읽어요.")
                        .foregroundStyle(.red)
                }
                if let error = generator.errorMessage {
                    Text(error).foregroundStyle(.red)
                }
            }

            if let result = generator.result {
                Section("양파카의 관찰 일지") {
                    Text(result.observation.title).font(.headline)
                    if !result.observation.diary.isEmpty {
                        Text(result.observation.diary)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("observation-diary-result")
                    }
                    if result.observation.usedSafeWording {
                        Text("일부 내용을 검토에서 확인하지 못해 일지를 완성하지 못했어요. 발화 원문은 모두 보관돼 있으며 다시 만들 수 있어요.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if !result.story.isEmpty {
                        Text("이번 교감 전체를 바탕으로 양파카의 생각을 적었어요.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if !result.observation.diary.isEmpty {
                        ShareLink(item: result.observation.title + "\n\n" + result.observation.diary) {
                            Label("일지 공유", systemImage: "square.and.arrow.down")
                        }
                    }
                }
                Section("이번 일지에 사용한 이야기") {
                    Text(result.story)
                    if !result.memory.isEmpty { Text("참고 기억: \(result.memory)") }
                    Text(String(format: "생성 시간 %.1f초", result.elapsed))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(attachedSession == nil ? "관찰 일지 테스트" : "양파카의 관찰 일지")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .task {
            generator.refreshAvailability()
            if attachedSession != nil, savedDiary == nil, requestID == nil, canGenerate {
                requestID = UUID()
            }
        }
        .task(id: requestID) {
            guard requestID != nil else { return }
            await generator.generate(story: trimmedStory,
                                     rawTranscript: attachedSession?.storyText.trimmingCharacters(in: .whitespacesAndNewlines) == trimmedStory
                                         ? (attachedSession?.text ?? trimmedStory) : trimmedStory,
                                     memory: memory.trimmingCharacters(in: .whitespacesAndNewlines),
                                     events: attachedSession?.events ?? [],
                                     dizzyEvents: attachedSession?.dizzyEvents ?? [],
                                     variation: attachedSession?.wordingVariation ?? 0,
                                     fallbackEmotion: testStoryEmotion)
            if let result = generator.result {
                onDiaryGenerated(result.observation.title, result.observation.diary, result.observation.cardDiary)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { generator.refreshAvailability() }
        }
    }
}

#Preview {
    NavigationStack { YangpacaObservationTestView() }
}
