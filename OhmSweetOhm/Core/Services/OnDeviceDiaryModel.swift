import Foundation
import FoundationModels

/// Only this adapter calls the on-device model. It has no storage or UI dependency.
@MainActor
final class OnDeviceDiaryModel {
    private let model = SystemLanguageModel.default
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

    func respond(instructions: String, input: String, tokens: Int) async throws -> String {
        let session = LanguageModelSession(model: model, instructions: instructions)
        do {
            let response = try await session.respond(to: input,
                options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: tokens))
            try Task.checkCancellation()
            return response.content
                .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”")))
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        } catch let error as LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation: throw DiaryModelFailure.guardrailViolation
            case .refusal: throw DiaryModelFailure.refusal
            case .unsupportedLanguageOrLocale: throw DiaryModelFailure.unsupportedLanguageOrLocale
            case .exceededContextWindowSize: throw DiaryModelFailure.exceededContextWindowSize
            case .assetsUnavailable: throw DiaryModelFailure.assetsUnavailable
            case .rateLimited: throw DiaryModelFailure.rateLimited
            case .concurrentRequests: throw DiaryModelFailure.concurrentRequests
            case .decodingFailure: throw DiaryModelFailure.decodingFailure
            case .unsupportedGuide: throw DiaryModelFailure.unsupportedGuide
            @unknown default: throw DiaryModelFailure.unknownGenerationError
            }
        }
    }

}
