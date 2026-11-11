import Foundation
import CoreML
import NaturalLanguage

@main
struct CreateMLModelComparisonChecks {
    static func main() async throws {
        var urls: [SpeechClassifierModel: URL] = [:]
        var references: [SpeechClassifierModel: NLModel] = [:]
        defer { for url in urls.values { try? FileManager.default.removeItem(at: url) } }
        let labels = Set(SpeechLabelReactionMapper.emotions.keys)
        for variant in SpeechClassifierModel.allCases {
            let source = URL(fileURLWithPath: "OhmSweetOhm/Resources/Models/\(variant.resourceName).mlmodel")
            let compiled = try await MLModel.compileModel(at: source)
            urls[variant] = compiled
            let model = try MLModel(contentsOf: compiled)
            precondition(model.modelDescription.inputDescriptionsByName["text"]?.type == .string)
            precondition(model.modelDescription.outputDescriptionsByName["label"]?.type == .string)
            precondition(Set(model.modelDescription.classLabels?.compactMap { $0 as? String } ?? []) == labels)
            references[variant] = try NLModel(mlModel: model)
        }
        let classifier = CreateMLSpeechClassifier()
        let texts = ["오늘 발표를 잘해서 칭찬받았어.", "친한 친구가 멀리 이사 가서 마음이 허전해.",
                     "친구가 화났대. 나는 그냥 얘기를 들었어.", "행복했지만 지금은 속상해.",
                     "오늘 점심으로 김밥을 먹었어.", "내일 발표가 걱정돼."]
        for text in texts {
            for variant in [SpeechClassifierModel.standard, .context, .standard] {
                let actual = try await classifier.predict(text, modelURL: urls[variant]!)
                let expected = references[variant]!.predictedLabelHypotheses(for: text, maximumCount: 6)
                precondition(Set(actual.keys) == labels)
                for label in labels {
                    precondition(abs(actual[label]! - expected[label]!) < 0.00001,
                                 "Switching model must not reuse another model's cached weights")
                }
                if variant == .standard && text != texts[0] { continue }
                let result = SpeechLabelReactionMapper.map(scores: actual, text: text, isFinal: true)
                print(String(format: "%@ | %@ | %@ %.1f%% | %@", variant.title, text,
                             result.label ?? "없음", result.score * 100, result.status))
            }
        }
        let baseline = try await classifier.predict(texts[0], modelURL: urls[.standard]!)
        let context = try await classifier.predict(texts[0], modelURL: urls[.context]!)
        precondition(abs(baseline["기쁨"]! - context["기쁨"]!) > 0.001)
        print("PASS: both model contracts, real Korean predictions, model switching cache isolation and existing reaction mapping")
    }
}
