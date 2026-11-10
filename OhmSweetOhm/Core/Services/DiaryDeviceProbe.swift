#if DEBUG
import Foundation
import FoundationModels

@Generable private struct DiaryProbeReply {
    var title: String
    @Guide(description: "사용자가 실제 말한 사건과 감정을 한 문장으로 요약") var summary: String
    @Guide(description: "그 이야기를 들은 양파카의 생각 1~2문장. 사용자 경험을 양파카 경험으로 바꾸지 않는다") var thought: String
}

/// Debug-only fixed test sentences; never writes to the user's memories.
@MainActor enum DiaryDeviceProbe {
    static let cases = [("meal", "나 오늘 집에 가서 밥 먹었어"), ("racing", "나 오늘 레이싱 게임에서 꼴찌해서 슬퍼"),
        ("whole-session", "나 오늘 집에 가서 밥 먹었어. 나 오늘 레이싱 게임에서 꼴찌해서 슬퍼."),
        ("question", "양파카 너 똥 언제 쌌어")]

    /// Controlled ablation: no diary writes, external requests or guardrail changes.
    /// Fixture is supplied locally rather than embedding private speech in source.
    static func diagnoseGuardrails() async {
        let directory = URL.applicationSupportDirectory.appending(path: "OhmSweetOhm")
        guard let data = try? Data(contentsOf: directory.appending(path: "diary-guardrail-fixture.json")),
              let fixture = try? JSONDecoder().decode([String: String].self, from: data),
              let source = fixture["text"], await DiaryGenerationGate.shared.acquire() else { return }
        defer { DiaryGenerationGate.shared.release() }
        struct Case {
            let name: String
            let instructions: String?
            let prompt: String
        }
        let instruction = "친구와 편안하게 한국어로 대화해."
        let question = "\n이 말을 듣고 너는 뭐가 궁금해?"
        let concise = " 짧게 반말로 한 문장만 써줘."
        let current = "친구가 이렇게 말했어: " + source + question + concise
        var cases = [
            Case(name: "hello", instructions: nil, prompt: "안녕이라고만 답해줘."),
            Case(name: "source-only", instructions: nil, prompt: source),
            Case(name: "repeat-source", instructions: nil, prompt: "다음 문장을 그대로 한 번 써줘:\n" + source),
            Case(name: "summarize", instructions: instruction, prompt: source + "\n이 이야기를 한 문장으로 요약해줘."),
            Case(name: "question-only", instructions: nil, prompt: source + question),
            Case(name: "friend-prefix", instructions: nil, prompt: "친구가 이렇게 말했어: " + source + question),
            Case(name: "concise-suffix", instructions: nil, prompt: current),
            Case(name: "current-greedy", instructions: instruction, prompt: current)
        ]
        let suffixDiagnosis = ProcessInfo.processInfo.arguments.contains("--diary-guardrail-suffix")
        if suffixDiagnosis {
            let base = "친구가 이렇게 말했어: " + source + question
            let suffixes = [
                ("none", ""),
                ("short", " 짧게 써줘."),
                ("informal", " 반말로 써줘."),
                ("one-sentence", " 한 문장만 써줘."),
                ("short-informal", " 짧게 반말로 써줘."),
                ("short-one", " 짧게 한 문장만 써줘."),
                ("informal-one", " 반말로 한 문장만 써줘."),
                ("current-all", concise),
                ("diary-style", " 혼잣말로 적어줘.")
            ]
            cases = suffixes.map { Case(name: $0.0, instructions: instruction, prompt: base + $0.1) }
        }
        var results: [[String: String]] = []
        func perform(_ item: Case, run: Int, productionSampling: Bool, streaming: Bool = true) async {
            let session = item.instructions.map { LanguageModelSession(instructions: $0) } ?? LanguageModelSession()
            let options = productionSampling
                ? GenerationOptions(temperature: 0.3, maximumResponseTokens: 240)
                : GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 240)
            var entry = ["case": item.name, "run": String(run), "sampling": productionSampling ? "production" : "greedy"]
            entry["transport"] = streaming ? "stream" : "respond"
            let start = ProcessInfo.processInfo.systemUptime
            var lastText = ""
            print("[GuardrailDiagnosis] started \(item.name) \(run)")
            do {
                if streaming {
                    for try await snapshot in session.streamResponse(to: item.prompt, options: options) {
                        lastText = snapshot.content
                    }
                } else {
                    lastText = try await session.respond(to: item.prompt, options: options).content
                }
                entry["success"] = "true"
                entry["response"] = lastText
            } catch {
                entry["success"] = "false"
                entry["error"] = String(reflecting: error)
                entry["partialResponse"] = lastText
            }
            entry["seconds"] = String(format: "%.3f", ProcessInfo.processInfo.systemUptime - start)
            entry["partialCharacters"] = String(lastText.count)
            results.append(entry)
            if let data = try? JSONSerialization.data(withJSONObject: results, options: [.sortedKeys]) {
                try? data.write(to: directory.appending(path: "diary-guardrail-diagnosis.json"), options: .atomic)
            }
            print("[GuardrailDiagnosis] result \(entry)")
        }
        for run in 1...2 {
            for item in cases { await perform(item, run: run, productionSampling: false) }
        }
        if !suffixDiagnosis {
            for run in 1...3 {
                for streaming in [true, false] {
                    await perform(Case(name: "current-production", instructions: instruction, prompt: current),
                        run: run, productionSampling: true, streaming: streaming)
                }
            }
        }
        print("[GuardrailDiagnosis] complete \(results.count)")
    }

    static func comparePlainPrompts() async {
        let file = URL.applicationSupportDirectory.appending(path: "OhmSweetOhm/diary-target-fixtures.json")
        guard let data = try? Data(contentsOf: file),
              let fixtures = try? JSONDecoder().decode([[String: String]].self, from: data),
              let source = fixtures.first?["text"], await DiaryGenerationGate.shared.acquire() else { return }
        defer { DiaryGenerationGate.shared.release() }
        let styles = [
            ("control-en", "You are a helpful assistant.", "Reply with just the word hello."),
            ("control-ko", "친구와 편안하게 한국어로 대화해.", "안녕이라고만 답해줘."),
            ("curiosity", "친구와 편안하게 한국어로 대화해.",
             "친구가 이렇게 말했어: " + source + "\n이 말을 듣고 너는 뭐가 궁금해? 짧게 반말로 한 문장만 써줘."),
            ("alpaca", "친구와 편안하게 한국어로 대화해.",
             "당근을 좋아하는 알파카 양파카가 이 이야기를 들었어: " + source + "\n양파카는 뭐가 궁금했을까? 양파카 마음속 생각 한 문장만 반말로 적어줘.")
        ]
        for (name, instructions, prompt) in styles {
            do {
                let reply = try await LanguageModelSession(instructions: instructions).respond(to: prompt,
                    options: GenerationOptions(temperature: 0.5, maximumResponseTokens: 180))
                print("[DiaryPromptCompare] \(name): \(reply.content)")
            } catch { print("[DiaryPromptCompare] \(name): \(error)") }
        }
    }

    static func run(shortPrompt: Bool) async {
        var results: [[String: String]] = []
        let fixtures = ProcessInfo.processInfo.arguments.contains("--diary-audit-session-only")
            ? cases.filter { $0.0 == "whole-session" } : cases
        var selected = fixtures
        if ProcessInfo.processInfo.arguments.contains("--diary-audit-target-only"),
           let data = try? Data(contentsOf: URL.applicationSupportDirectory.appending(path: "OhmSweetOhm/diary-target-fixtures.json")),
           let supplied = try? JSONDecoder().decode([[String: String]].self, from: data) {
            selected = supplied.compactMap { item in
                guard let name = item["name"], let text = item["text"] else { return nil }
                return (name, text)
            }
        }
        for (name, text) in selected {
            let id = "probe-" + name + "-" + UUID().uuidString
            DiaryFlowAudit.record("controlled_probe_started", session: id,
                fields: ["synthetic": "true", "case": name, "shortPrompt": String(shortPrompt)])
            var entry = ["case": name, "shortPrompt": String(shortPrompt)]
            if shortPrompt {
                guard await DiaryGenerationGate.shared.acquire() else { return }
                do {
                    let session = LanguageModelSession(instructions: """
                    한국어로만 답한다. 사용자는 지구인이고 너는 당근을 좋아하는 양파카다.
                    사용자의 한 문장을 정확히 요약하고, 그 말을 들은 양파카의 생각을 짧게 쓴다.
                    슬픈 이야기는 다정하게 듣고, 없는 실제 사건은 만들지 않는다.
                    """)
                    let response = try await session.respond(to: text, generating: DiaryProbeReply.self,
                        options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 300))
                    entry["success"] = "true"
                    entry["title"] = response.content.title
                    entry["summary"] = response.content.summary
                    entry["thought"] = response.content.thought
                } catch {
                    entry["success"] = "false"
                    entry["error"] = String(reflecting: error)
                }
                DiaryGenerationGate.shared.release()
            } else {
                let generator = ObservationDiaryGenerator(auditID: id)
                await generator.generate(story: text, rawTranscript: text, memory: "", events: [],
                    dizzyEvents: [], variation: 0, fallbackEmotion: .idle)
                entry["success"] = String(generator.result != nil)
                entry["error"] = generator.errorMessage ?? ""
                if let output = generator.result?.observation {
                    entry["title"] = output.title
                    entry["full"] = output.diary
                    entry["card"] = output.cardDiary ?? ""
                    entry["usedFallback"] = String(output.usedSafeWording)
                }
            }
            results.append(entry)
            let file = URL.applicationSupportDirectory.appending(path: "OhmSweetOhm/diary-\(shortPrompt ? "short" : "full")-probe.json")
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? JSONSerialization.data(withJSONObject: results, options: [.sortedKeys]) {
                try? data.write(to: file, options: .atomic)
            }
            DiaryFlowAudit.record("controlled_probe_finished", session: id,
                fields: ["synthetic": "true", "case": name, "shortPrompt": String(shortPrompt),
                    "success": entry["success"] ?? "false", "usedFallback": entry["usedFallback"] ?? "false"])
        }
    }
}
#endif
