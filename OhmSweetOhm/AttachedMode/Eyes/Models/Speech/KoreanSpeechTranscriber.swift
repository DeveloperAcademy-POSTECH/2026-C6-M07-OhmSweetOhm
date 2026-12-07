import AVFoundation
import Foundation
import Speech

/// Range replacements are essential: volatile results revise text, not append it.
nonisolated struct SpeechTranscriptAccumulator {
    private struct Segment { let start: Double; let end: Double; let text: String; let isFinal: Bool }
    private var segments: [Segment] = []

    mutating func update(text: String, start: Double, end: Double, isFinal: Bool = false) -> String {
        segments.removeAll { $0.start == start || ($0.start < end && $0.end > start) }
        segments.append(Segment(start: start, end: end, text: text.trimmingCharacters(in: .whitespacesAndNewlines), isFinal: isFinal))
        segments.sort { $0.start < $1.start }
        return segments.map(\.text).joined(separator: " ")
    }

    var finalizedPrefix: String {
        segments.prefix(while: \.isFinal).map(\.text).joined(separator: " ")
    }
}

/// The converter is owned by a single serial consumer, preserving resampler state.
nonisolated final class SpeechPCMConverter {
    enum Failure: Error { case invalidFormat, conversion }
    private let converter: AVAudioConverter
    private let source: AVAudioFormat
    private let target: AVAudioFormat

    init(source: AVAudioFormat, target: AVAudioFormat) throws {
        guard source.sampleRate > 0, target.sampleRate > 0,
              let converter = AVAudioConverter(from: source, to: target) else { throw Failure.invalidFormat }
        self.source = source
        self.target = target
        self.converter = converter
        converter.primeMethod = .none
    }

    func convert(_ buffer: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
        guard buffer.format == source else { throw Failure.invalidFormat }
        let capacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * target.sampleRate / source.sampleRate)) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { throw Failure.conversion }
        var supplied = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, state in
            if supplied { state.pointee = .noDataNow; return nil }
            supplied = true
            state.pointee = .haveData
            return buffer
        }
        guard status != .error, error == nil else { throw Failure.conversion }
        return output
    }
}

/// Owned, immutable-after-copy microphone data. This is deliberately NOT an
/// AnalyzerInput: microphone/voice-processing formats may violate Speech's
/// input preconditions and trap before the converter ever sees the buffer.
nonisolated struct CapturedSpeechAudio: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer

    init?(copying buffer: AVAudioPCMBuffer) {
        guard buffer.frameLength > 0,
              let copy = SpeechAudioInput.copyBuffer(buffer) else { return nil }
        self.buffer = copy
    }
}

/// One analyzer per microphone generation. Audio is copied before leaving the tap;
/// conversion and model input run asynchronously, never against a reused tap buffer.
@MainActor
final class KoreanSpeechTranscriber {
    enum Failure: Error { case unsupportedKorean, audioFormat }
    private var analyzer: SpeechAnalyzer?
    private var source: AsyncStream<CapturedSpeechAudio>.Continuation?
    private var converted: AsyncStream<AnalyzerInput>.Continuation?
    private var tasks: [Task<Void, Never>] = []
    private var isFinishing = false
    private(set) var finalizationCompleted = false
    private(set) var finalizationSucceeded = false

    func start(format: AVAudioFormat, vocabulary: [String],
               onText: @escaping @MainActor (String, String) -> Void,
               onFailure: @escaping @MainActor () -> Void) async throws -> @Sendable (AVAudioPCMBuffer) -> Void {
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "ko-KR")),
              locale.language.languageCode?.identifier == "ko" else { throw Failure.unsupportedKorean }
        isFinishing = false
        finalizationCompleted = false
        finalizationSucceeded = false
        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        if let installation = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await installation.downloadAndInstall()
        }
        try Task.checkCancellation()
        guard let target = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber], considering: format) else { throw Failure.audioFormat }
        let converter = try SpeechPCMConverter(source: format, target: target)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        self.analyzer = analyzer
        let context = AnalysisContext()
        context.contextualStrings[.general] = vocabulary
        try await analyzer.setContext(context)
        try await analyzer.prepareToAnalyze(in: target)
        try Task.checkCancellation()
        let raw = AsyncStream<CapturedSpeechAudio>.makeStream(bufferingPolicy: .bufferingOldest(128))
        let input = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .bufferingOldest(128))
        source = raw.continuation
        converted = input.continuation
        try await analyzer.start(inputSequence: input.stream)
        tasks.append(Task {
            do {
                var transcript = SpeechTranscriptAccumulator()
                for try await result in transcriber.results {
                    try Task.checkCancellation()
                    let range = result.range
                    let text = transcript.update(text: String(result.text.characters),
                        start: range.start.seconds, end: range.end.seconds, isFinal: result.isFinal)
                    onText(text, transcript.finalizedPrefix)
                }
                if !Task.isCancelled && !self.isFinishing { onFailure() }
            } catch { if !Task.isCancelled && !self.isFinishing { onFailure() } }
        })
        tasks.append(Task {
            for await item in raw.stream {
                if Task.isCancelled { return }
                let output: AVAudioPCMBuffer
                do { output = try converter.convert(item.buffer) }
                catch { onFailure(); return }
                if output.frameLength > 0,
                   case .dropped = input.continuation.yield(AnalyzerInput(buffer: output)) {   
                    onFailure(); return
                }
            }
            input.continuation.finish()
        })
        return { buffer in
            guard buffer.frameLength > 0 else { return }
            guard let captured = CapturedSpeechAudio(copying: buffer) else {
                Task { @MainActor in onFailure() }; return
            }
            if case .dropped = raw.continuation.yield(captured) {
                Task { @MainActor in onFailure() }
            }
        }
    }

    /// Stop input, drain conversion, then await the recognizer's final results.
    func finish() async {
        guard let analyzer, !isFinishing else { return }
        isFinishing = true
        let resultTask = tasks.first
        let conversionTask = tasks.last
        defer { finalizationCompleted = true }
        source?.finish()
        source = nil
        await conversionTask?.value
        do {
            try await analyzer.finalizeAndFinishThroughEndOfInput()
            await resultTask?.value
            finalizationSucceeded = true
            self.analyzer = nil
            converted = nil
            tasks.removeAll()
        } catch {
            DiaryFlowAudit.record("recognizer_finalization_failed", fields: ["domain": (error as NSError).domain,
                "code": String((error as NSError).code)])
            stop()
        }
    }

    func stop() {
        isFinishing = true
        finalizationCompleted = true
        source?.finish(); source = nil
        converted?.finish(); converted = nil
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        if let analyzer {
            self.analyzer = nil
            Task { await analyzer.cancelAndFinishNow() }
        }
    }
    deinit {
        source?.finish()
        converted?.finish()
        tasks.forEach { $0.cancel() }
        if let analyzer { Task { await analyzer.cancelAndFinishNow() } }
    }

}
