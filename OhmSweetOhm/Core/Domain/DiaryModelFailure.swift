import Foundation

/// Framework-independent failures passed from the on-device adapter to the pipeline.
nonisolated enum DiaryModelFailure: String, Error {
    case guardrailViolation, refusal, unsupportedLanguageOrLocale, exceededContextWindowSize
    case assetsUnavailable, rateLimited, concurrentRequests, decodingFailure, unsupportedGuide, unknownGenerationError
}
