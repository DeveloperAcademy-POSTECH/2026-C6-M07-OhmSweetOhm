import Combine
import Foundation

/// One occasional response to a recent utterance. Everything stays in memory.
@MainActor
final class CompanionReplyController: ObservableObject {
    struct Reply: Equatable {
        let text: String
        let emotion: Emotion
        let revision: UInt64
    }
    typealias Generate = @MainActor (String, [String]) async throws -> String
    @Published private(set) var subtitle: String?
    var onReply: (@MainActor (Reply) -> Bool)?
    private let generate: Generate
    private let silenceDuration: TimeInterval
    private let minimumInterval: TimeInterval
    private let prepareDelay: TimeInterval
    private var generationTask: Task<Void, Never>?
    private var silenceTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var dismissTask: Task<Void, Never>?
    private var revision: UInt64 = 0
    private var utteranceID: UInt64?
    private var transcript = ""
    private var finalized = false
    private var isSpeaking = false
    private var isActive = false
    private var silenceBegan: TimeInterval?
    private var prepared: String?
    private var silenceElapsed = false
    private var lastReplyAt: TimeInterval = -.infinity
    private var lastAnsweredID: UInt64?
    private var emotion: (id: UInt64, value: Emotion)?
    private var previousTurns: [(id: UInt64, text: String)] = []

    init(silenceDuration: TimeInterval = 2, minimumInterval: TimeInterval = 25,
         prepareDelay: TimeInterval = 0.35, generate: @escaping Generate) {
        self.silenceDuration = silenceDuration
        self.minimumInterval = minimumInterval
        self.prepareDelay = prepareDelay
        self.generate = generate
    }

    func start() { isActive = true }

    func observeVoice(_ active: Bool, at time: TimeInterval = ProcessInfo.processInfo.systemUptime,
                      speechEndedAt: TimeInterval? = nil) {
        guard isActive, active != isSpeaking else { return }
        isSpeaking = active
        if active {
            if finalized, let id = utteranceID, !transcript.isEmpty {
                previousTurns.removeAll { $0.id == id }
                previousTurns.append((id, String(transcript.suffix(240))))
                previousTurns = Array(previousTurns.suffix(3))
            }
            invalidate()
            subtitle = nil
            // New speech may extend the same recognizer turn. Wait for its next hypothesis.
            transcript = ""
            finalized = false
            silenceBegan = nil
        } else {
            silenceBegan = min(time, speechEndedAt ?? time)
            scheduleSilence(at: time)
        }
    }

    func observeTranscript(_ raw: String, isFinal: Bool, id: UInt64,
                           at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isActive, text.contains(where: { $0.isLetter || $0.isNumber }) else { return }
        if utteranceID == id, finalized, !isFinal { return }
        if utteranceID == id, transcript == text {
            if isFinal { finalized = true }
            return
        }
        if let previousID = utteranceID, previousID != id, !transcript.isEmpty {
            previousTurns.removeAll { $0.id == previousID }
            previousTurns.append((previousID, String(transcript.suffix(240))))
            previousTurns = Array(previousTurns.suffix(3))
        }
        invalidate()
        utteranceID = id
        transcript = text
        finalized = isFinal
        if !isSpeaking, silenceBegan == nil || !isFinal { silenceBegan = time }
        guard id != lastAnsweredID, time - lastReplyAt >= minimumInterval else { return }
        let ticket = revision
        let history = previousTurns.filter { $0.id != id }.map(\.text)
        let source = String(text.suffix(600))
        generationTask = Task { [weak self] in
            guard let self else { return }
            do { try await Task.sleep(for: .seconds(self.prepareDelay)) } catch { return }
            let generated: String?
            do { generated = try await self.generate(source, history) }
            catch { generated = nil }
            guard !Task.isCancelled, self.revision == ticket else { return }
            self.prepared = Self.shortReply(generated, source: source) ?? self.fallback(for: id)
            self.deliverIfReady(ticket: ticket)
        }
        if !isSpeaking { scheduleSilence(at: time) }
    }

    func observeEmotion(_ emotion: Emotion?, id: UInt64?) {
        guard isActive, let id, let emotion, emotion != .idle else { return }
        self.emotion = (id, emotion)
    }

    func show(_ reply: Reply) {
        guard isActive, revision == reply.revision, !isSpeaking else { return }
        subtitle = reply.text
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
            guard let self, self.revision == reply.revision else { return }
            self.subtitle = nil
        }
    }

    func stop() {
        isActive = false
        invalidate()
        subtitle = nil
        transcript = ""
        utteranceID = nil
        previousTurns.removeAll()
        emotion = nil
        isSpeaking = false
        silenceBegan = nil
        lastAnsweredID = nil
        lastReplyAt = -.infinity
    }

    private func scheduleSilence(at time: TimeInterval) {
        guard !isSpeaking, !transcript.isEmpty, utteranceID != lastAnsweredID,
              let began = silenceBegan, time - lastReplyAt >= minimumInterval else { return }
        silenceTask?.cancel()
        let ticket = revision
        let remaining = max(0, silenceDuration - (time - began))
        silenceTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
            guard let self, !self.isSpeaking, self.revision == ticket else { return }
            self.silenceElapsed = true
            self.deliverIfReady(ticket: ticket)
        }
    }

    private func deliverIfReady(ticket: UInt64) {
        guard isActive, revision == ticket, silenceElapsed, !isSpeaking, let text = prepared,
              let id = utteranceID, id != lastAnsweredID,
              let began = silenceBegan,
              ProcessInfo.processInfo.systemUptime - began <= silenceDuration + 4 else { return }
        let currentEmotion = emotion?.id == id ? emotion?.value : nil
        let reply = Reply(text: text, emotion: currentEmotion ?? .questioned, revision: ticket)
        guard onReply?(reply) == true else {
            // Another short sound may occupy the speaker at the two-second mark.
            // Retry only while this utterance remains current and recent.
            retryTask?.cancel()
            retryTask = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                self?.deliverIfReady(ticket: ticket)
            }
            return
        }
        lastReplyAt = ProcessInfo.processInfo.systemUptime
        lastAnsweredID = id
        prepared = nil
    }

    private func fallback(for id: UInt64) -> String {
        switch emotion?.id == id ? emotion?.value : nil {
        case .happy: "기분이 좋았구나."
        case .disappointed: "속상했겠다."
        case .angry: "화가 났구나."
        case .surprised: "깜짝 놀랐겠다."
        case .expectation: "기대되는구나."
        default: "그랬구나."
        }
    }

    static func shortReply(_ raw: String?, source: String) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”'")))
        guard !trimmed.contains(where: \.isNewline) else { return nil }
        let text = trimmed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard (2...24).contains(text.count), text.range(of: "[가-힣]", options: .regularExpression) != nil,
              !text.contains("\n"), !text.contains("```"),
              !["죄송", "도와드릴 수", "답변할 수", "사용자", "양파카:", "지시"].contains(where: text.contains),
              text.filter({ ".!?。！？".contains($0) }).count <= 1,
              text != source.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        return text
    }

    private func invalidate() {
        revision &+= 1
        generationTask?.cancel()
        silenceTask?.cancel()
        retryTask?.cancel()
        dismissTask?.cancel()
        subtitle = nil
        generationTask = nil
        silenceTask = nil
        retryTask = nil
        prepared = nil
        silenceElapsed = false
    }
}
