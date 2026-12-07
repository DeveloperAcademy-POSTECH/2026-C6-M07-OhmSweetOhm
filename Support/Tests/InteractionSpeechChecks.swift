import Foundation

@main
struct InteractionSpeechChecks {
    static func main() {
        for text in ["사랑해", "사랑", "사랑한다", "i love you", "love you", "사랑합니다", "사랑해요", "양파카 사랑해", "I LOVE YOU!", "love, you"] {
            assert(InteractionSpeechRule.emotion(for: text) == .happy, text)
        }
        for text in ["바보", "바보야", "이 바보야", "양파카 바보야", "사랑해 바보야"] {
            assert(InteractionSpeechRule.emotion(for: text) == .angry, text)
        }
        for text in ["양파카", "안녕", "love yourself", "clove you", "love young", ""] {
            assert(InteractionSpeechRule.emotion(for: text) == nil, text)
        }
        print("Interaction speech checks passed")
    }
}
