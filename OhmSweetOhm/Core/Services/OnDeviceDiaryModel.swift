import Foundation
import FoundationModels

/// Only this adapter calls the on-device model. It has no storage or UI dependency.
@MainActor
final class OnDeviceDiaryModel {
    // A diary rewrites user-provided text. Use Apple's documented transformation
    // mode, rather than repeatedly reformulating benign speech after a block.
    // String refusals and our factual/output validation remain failures.
    private let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
    private(set) var isAvailable = false
    private(set) var availabilityMessage = "모델 준비 상태 확인 중"
    func refreshAvailability() {
        switch model.availability {
        case .available:
            isAvailable = model.supportsLocale(
                Locale(identifier: "ko-KR")
            )

            availabilityMessage = isAvailable
                ? "기기 내 모델로 관찰 일지를 만들 수 있어요."
                : "현재 모델은 한국어를 지원하지 않아요."

        case .unavailable(let reason):
            isAvailable = false

            switch reason {
            case .deviceNotEligible:
                availabilityMessage =
                    "Apple Intelligence를 지원하는 기기에서 테스트해 주세요."

            case .appleIntelligenceNotEnabled:
                availabilityMessage =
                    "설정에서 Apple Intelligence를 켜 주세요."

            case .modelNotReady:
                availabilityMessage =
                    "기기의 Apple Intelligence 모델이 아직 준비되지 않았어요. 설정에서 준비 상태를 확인해 주세요."

            @unknown default:
                availabilityMessage =
                    "지금은 모델을 사용할 수 없어요. 잠시 후 다시 확인해 주세요."
            }
        }
    }

    func respond(instructions: String, input: String, tokens: Int, deterministic: Bool = false) async throws -> String {
        let session = instructions.isEmpty
            ? LanguageModelSession(model: model)
            : LanguageModelSession(model: model, instructions: instructions)
        do {
            let options = deterministic
                ? GenerationOptions(samplingMode: .greedy, maximumResponseTokens: tokens)
                : GenerationOptions(temperature: 0.3, maximumResponseTokens: tokens)
            let response = try await session.respond(to: input, options: options)
            try Task.checkCancellation()
            return response.content
                .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”")))
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        } catch let error as LanguageModelSession.GenerationError {
            throw Self.failure(error)
        }
    }

    /// Keep the natural review wording: the physical model distinguishes a
    /// benign reaction from an invented event more reliably in this format.
    func review(instructions: String, input: String) async throws -> String {
        try await respond(instructions: instructions, input: input, tokens: 240, deterministic: true)
    }

    private static func failure(_ error: LanguageModelSession.GenerationError) -> DiaryModelFailure {
        switch error {
        case .guardrailViolation: return .guardrailViolation
        case .refusal: return .refusal
        case .unsupportedLanguageOrLocale: return .unsupportedLanguageOrLocale
        case .exceededContextWindowSize: return .exceededContextWindowSize
        case .assetsUnavailable: return .assetsUnavailable
        case .rateLimited: return .rateLimited
        case .concurrentRequests: return .concurrentRequests
        case .decodingFailure: return .decodingFailure
        case .unsupportedGuide: return .unsupportedGuide
        @unknown default: return .unknownGenerationError
        }
    }
}
