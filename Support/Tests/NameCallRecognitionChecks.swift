import Foundation

@main struct NameCallRecognitionChecks {
    static func main() {
        for call in ["양파", "양파파", "양파파야", "양파카", "양 파 카", "양파까", "얌파까야", "저기 양파카야", "양파카야아아~", "양파카 양파카야"] {
            precondition(NameCallRecognition.matches(call), call)
        }
        for text in ["", "양", "야", "양파가 맛있어", "양파값", "알파카를 봤어", "왕양파카", "양파카는 귀여워"] {
            precondition(!NameCallRecognition.matches(text), text)
        }
        precondition(NameCallRecognition.matches(" 초 코 야! ", name: "초코"))
        precondition(NameCallRecognition.matches("MOCHI!", name: "Mochi"))
        precondition(!NameCallRecognition.matches("초코우유", name: "초코"))
        precondition(!NameCallRecognition.matches("양파", name: "초코"))
        precondition(!NameCallRecognition.matches("아무 말", name: ".*"))
        for name in ["양파카", "초코"] {
            precondition(NameCallRecognition.vocabulary(for: name).allSatisfy {
                NameCallRecognition.matches($0, name: name)
            }, "Recognition hints and matching must agree")
        }
        var detector = NameCallDetector()
        precondition(!detector.receive("양", utteranceID: 1, name: "양파카"))
        precondition(detector.receive("양파", utteranceID: 1, name: "양파카"))
        for revision in ["양파파", "양파카", "양파카야", "양파카", "양파카야!"] {
            precondition(!detector.receive(revision, utteranceID: 1, name: "양파카"))
        }
        precondition(detector.receive("양파파", utteranceID: 2, name: "양파카"))
        precondition(!detector.receive("양파카", utteranceID: 1, name: "양파카"), "Old revisions remain deduplicated")
        precondition(detector.receive("초코야", utteranceID: 3, name: "초코"))
        detector = NameCallDetector()
        precondition(detector.receive("양파카", utteranceID: 1, name: "양파카"), "A fresh session can reuse an ID")
        print("PASS: name vocabulary, aliases, early prefixes, renamed pets, non-calls, revisions and session reset")
    }
}
