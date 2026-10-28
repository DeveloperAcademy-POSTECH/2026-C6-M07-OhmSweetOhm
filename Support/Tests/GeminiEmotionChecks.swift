import Foundation

private final class GeminiStub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (Int, Data))?
    nonisolated(unsafe) static var calls = 0

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.calls += 1
        do {
            let (code, data) = try Self.handler!(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

@main
struct GeminiEmotionChecks {
    @MainActor static func main() async throws {
        // Partial URLSession timestamps must identify the observed stage, not
        // misreport missing/reused connection measurements as zero latency.
        let base = Date(timeIntervalSince1970: 100)
        let absent = OSOGeminiNetworkSpan(start: nil, end: nil)
        func span(_ start: Double?, _ end: Double?) -> OSOGeminiNetworkSpan {
            .init(start: start.map { base.addingTimeInterval($0) }, end: end.map { base.addingTimeInterval($0) })
        }
        func transaction(dns: OSOGeminiNetworkSpan? = nil,
                         connection: OSOGeminiNetworkSpan? = nil,
                         tls: OSOGeminiNetworkSpan? = nil,
                         upload: OSOGeminiNetworkSpan? = nil,
                         firstByte: OSOGeminiNetworkSpan? = nil,
                         download: OSOGeminiNetworkSpan? = nil,
                         reused: Bool = false) -> OSOGeminiNetworkTransaction {
            .init(dns: dns ?? absent, connection: connection ?? absent, tls: tls ?? absent,
                  upload: upload ?? absent, firstByte: firstByte ?? absent, download: download ?? absent,
                  stoppedAt: base.addingTimeInterval(3), protocolName: "h2", reused: reused,
                  cellular: false, proxy: false, http: nil, fetchType: "네트워크")
        }
        assert(absent.description(at: base) == "미측정")
        assert(span(1, nil).description(at: base.addingTimeInterval(3)).contains("≥2.00s"))
        assert(transaction(dns: span(0, nil)).lastObservedStage.contains("DNS 완료 전"))
        assert(transaction(connection: span(0, nil), tls: span(0.1, nil)).lastObservedStage.contains("TLS 완료 전"))
        assert(transaction(connection: span(0, nil)).lastObservedStage.contains("연결 완료 전"))
        assert(transaction(upload: span(0.1, nil)).lastObservedStage.contains("업로드 완료 전"))
        let waiting = transaction(upload: span(0.1, 0.2), firstByte: span(0.2, nil), reused: true)
        assert(waiting.lastObservedStage.contains("전송 완료 후 첫 응답"))
        assert(waiting.lines.joined().contains("재사용") && waiting.lines.joined().contains("DNS 미측정"))
        assert(transaction(download: span(0.2, nil)).lastObservedStage.contains("본문 수신 완료 전"))
        assert(transaction(download: span(0.2, 0.5)).lastObservedStage == "응답 수신 완료")
        assert(transaction().lastObservedStage.contains("확정 불가"))
        assert(OSOGeminiNetworkMetrics(transactions: [], redirectCount: 0).lines.first!.contains("계측 없음"))

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GeminiStub.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let credentials = OSOGeminiEmotionReasoner.Configuration(apiKey: "test-key")
        let reasoner = OSOGeminiEmotionReasoner(configuration: credentials, session: session, minimumInterval: 0)
        var diagnosticEvents: [OSOGeminiEmotionReasoner.DiagnosticEvent] = []
        reasoner.onDiagnosticEvent = { diagnosticEvents.append($0) }
        assert(reasoner.diagnosticModel == "gemini-3.5-flash-lite")
        for (name, expected) in OSOEmotion.allCases.map({ ($0.modelName, $0) }) {
            GeminiStub.handler = { request in
                assert(request.url?.host == "generativelanguage.googleapis.com")
                assert(request.url?.path == "/v1beta/models/gemini-3.5-flash-lite:generateContent")
                assert(request.url?.query == nil)
                assert(request.value(forHTTPHeaderField: "x-goog-api-key") == "test-key")
                assert(request.httpMethod == "POST")
                assert(request.timeoutInterval == 8)
                assert(request.cachePolicy == .reloadIgnoringLocalCacheData)
                let body: Data
                if let data = request.httpBody { body = data }
                else {
                    let stream = request.httpBodyStream!
                    stream.open()
                    defer { stream.close() }
                    var data = Data()
                    var bytes = [UInt8](repeating: 0, count: 1024)
                    while stream.hasBytesAvailable {
                        let count = stream.read(&bytes, maxLength: bytes.count)
                        if count <= 0 { break }
                        data.append(contentsOf: bytes.prefix(count))
                    }
                    body = data
                }
                assert(body.count < 4000, "Emotion requests should not regain the duplicated multi-page instructions")
                let json = try JSONSerialization.jsonObject(with: body) as! [String: Any]
                let generation = json["generationConfig"] as! [String: Any]
                assert(generation["responseMimeType"] as? String == "application/json")
                assert(generation["maxOutputTokens"] as? Int == 128)
                assert((generation["thinkingConfig"] as? [String: String])?["thinkingLevel"] == "MINIMAL")
                let schema = generation["responseJsonSchema"] as! [String: Any]
                let properties = schema["properties"] as! [String: [String: Any]]
                assert(Set(properties["emotion"]!["enum"] as! [String]) == Set(OSOEmotion.allCases.map(\.modelName)))
                let contents = json["contents"] as! [[String: Any]]
                let parts = contents[0]["parts"] as! [[String: String]]
                assert(parts[0]["text"] == "{\"utterance\":\"안녕\"}")
                return (200, try response(emotion: name))
            }
            let result = try await reasoner.infer("{\"utterance\":\"안녕\"}")
            assert(result == expected)
        }

        assert(diagnosticEvents.filter { if case .sending(let bytes) = $0 { return bytes > 0 }; return false }.count == 12)
        assert(diagnosticEvents.filter { if case .response(let http, let bytes) = $0 { return http == 200 && bytes > 0 }; return false }.count == 12)

        // Compact wire decisions retain grounding and existing presentation gates.
        func storyResponse(state: String = "story", emotion: String = "disappointed",
                           confidence: Double = 0.9, evidence: String = "너무 창피했어") throws -> Data {
            let decision: [String: Any] = ["state": state, "emotion": emotion,
                                           "confidence": confidence, "evidence": evidence]
            let body = String(data: try JSONSerialization.data(withJSONObject: decision), encoding: .utf8)!
            return try JSONSerialization.data(withJSONObject: ["candidates": [["finishReason": "STOP", "content": ["parts": [["text": body]]]]]])
        }
        let utterance = "친구가 발표를 잘했다고 했지만 나는 너무 창피했어"
        let input: [String: Any] = ["utterance": utterance, "latestSegment": "너무 창피했어", "speechFinal": false,
            "hand": "unused hand context", "currentPetEmotion": "idle",
            "previousTurns": [["utterance": "오래된 이야기"], ["utterance": "발표했어"], ["utterance": "친구가 칭찬했어"]],
            "storyContext": ["summary": String(repeating: "중복", count: 240), "recentTurns": [utterance]]]
        let prompt = String(data: try JSONSerialization.data(withJSONObject: input), encoding: .utf8)!
        GeminiStub.handler = { request in
            let body: Data
            if let data = request.httpBody { body = data }
            else {
                let stream = request.httpBodyStream!
                stream.open()
                defer { stream.close() }
                var data = Data()
                var bytes = [UInt8](repeating: 0, count: 2048)
                while stream.hasBytesAvailable {
                    let count = stream.read(&bytes, maxLength: bytes.count)
                    if count <= 0 { break }
                    data.append(contentsOf: bytes.prefix(count))
                }
                body = data
            }
            assert(body.count < 3500, "Listening request grew beyond compact fixture budget")
            print("Compact listening fixture request: \(body.count) bytes")
            let json = try JSONSerialization.jsonObject(with: body) as! [String: Any]
            let generation = json["generationConfig"] as! [String: Any]
            assert(generation["maxOutputTokens"] as? Int == 128)
            let schema = generation["responseJsonSchema"] as! [String: Any]
            let properties = schema["properties"] as! [String: [String: Any]]
            assert(Set(properties.keys) == ["state", "emotion", "confidence", "evidence"])
            assert(properties["evidence"]?["maxLength"] as? Int == 24)
            assert(Set(schema["required"] as! [String]) == Set(properties.keys))
            let contents = json["contents"] as! [[String: Any]]
            let text = (contents[0]["parts"] as! [[String: String]])[0]["text"]!
            let compact = try JSONSerialization.jsonObject(with: Data(text.utf8)) as! [String: Any]
            assert(compact["utterance"] as? String == utterance)
            assert(compact["latestSegment"] as? String == "너무 창피했어")
            assert(compact["speechFinal"] as? Bool == false)
            assert(compact["hand"] == nil && compact["storyContext"] == nil)
            assert((compact["previousTurns"] as! [[String: String]]).map { $0["utterance"]! } == ["발표했어", "친구가 칭찬했어"])
            assert(request.timeoutInterval == 8)
            return (200, try storyResponse())
        }
        let listening = try await reasoner.inferListening(prompt)
        assert(listening.intent == .concern && listening.confidence == 0.9 && listening.expressiveIntent == .concern)
        assert(listening.evidence == "너무 창피했어" && listening.summary.isEmpty && listening.meaning == .clear)
        for emotion in ["happy", "expectation", "angry", "disappointed", "questioned", "surprised", "idle"] {
            GeminiStub.handler = { _ in (200, try storyResponse(emotion: emotion)) }
            let result = try await reasoner.inferListening(prompt)
            assert(result.isValid && result.petEmotion == emotion)
            assert((result.storyEmotion == nil) == (emotion == "idle"))
        }
        for state in ["unfinished", "uncertain"] {
            GeminiStub.handler = { _ in (200, try storyResponse(state: state, emotion: "happy")) }
            let result = try await reasoner.inferListening(prompt)
            assert(result.isValid && result.storyEmotion == nil && result.directEmotion == nil)
            assert(result.petEmotion == "idle" && result.intent == .deferReaction)
        }
        GeminiStub.handler = { _ in (200, try storyResponse(confidence: 0.69)) }
        let lowConfidence = try await reasoner.inferListening(prompt)
        assert(lowConfidence.storyEmotion == nil)
        for emotion in OSOEmotion.allCases {
            GeminiStub.handler = { _ in (200, try storyResponse(state: "petInteraction", emotion: emotion.modelName)) }
            let direct = try await reasoner.inferListening(prompt)
            assert(direct.directEmotion == (emotion == .idle ? nil : emotion))
        }
        for data in [try storyResponse(state: "unknown"), try storyResponse(emotion: "unknown"),
                     try storyResponse(confidence: 2), try storyResponse(evidence: String(repeating: "가", count: 25)),
                     try response(emotion: "happy")] {
            GeminiStub.handler = { _ in (200, data) }
            do { _ = try await reasoner.inferListening("test"); fatalError("Invalid story response accepted") }
            catch OSOGeminiEmotionReasoner.Failure.invalidResponse {}
        }

        // Reject malformed, blocked, incomplete and out-of-schema answers.
        for data in [
            Data("not JSON".utf8), Data("{}".utf8),
            try response(emotion: "unknown"),
            try response(emotion: "happy", finish: "MAX_TOKENS"),
            try response(emotion: "angry", finish: "SAFETY")
        ] {
            GeminiStub.handler = { _ in (200, data) }
            do { _ = try await reasoner.infer("test"); fatalError("Invalid response accepted") }
            catch OSOGeminiEmotionReasoner.Failure.invalidResponse {}
        }

        for (code, expected) in [(400, "요청"), (401, "키"), (403, "권한"), (404, "모델"), (500, "서버"), (503, "서버")] {
            GeminiStub.handler = { _ in (code, Data()) }
            do { _ = try await reasoner.infer("test"); fatalError("HTTP failure accepted") }
            catch let error as OSOGeminiEmotionReasoner.Failure { assert(error.status.contains(expected)) }
            assert(diagnosticEvents.contains {
                if case .apiFailure(let failure) = $0 { return failure.http == code && failure.status == nil }
                return false
            })
        }
        let unavailable = Data(#"{"error":{"code":503,"status":"UNAVAILABLE","message":"private transcript test-key"}}"#.utf8)
        GeminiStub.handler = { _ in (503, unavailable) }
        do { _ = try await reasoner.infer("test"); fatalError("HTTP failure accepted") }
        catch OSOGeminiEmotionReasoner.Failure.server(503) {}
        assert(diagnosticEvents.contains {
            if case .apiFailure(let failure) = $0 {
                return failure.http == 503 && failure.status == "UNAVAILABLE"
                    && failure.description.contains("HTTP 503 / UNAVAILABLE")
                    && !failure.description.contains("test-key")
                    && failure.guidance.contains("혼잡")
            }
            return false
        })
        for body in [Data(), Data("not JSON".utf8), Data(#"{"error":{"status":"private transcript test-key"}}"#.utf8)] {
            let failure = OSOGeminiEmotionReasoner.APIFailureDiagnostic(http: 429, data: body)
            assert(failure.status == nil && failure.description.contains("HTTP 429"))
        }
        GeminiStub.handler = { _ in throw URLError(.notConnectedToInternet) }
        do { _ = try await reasoner.infer("test"); fatalError("Network failure accepted") }
        catch let error as URLError { assert(error.code == .notConnectedToInternet) }
        assert(diagnosticEvents.contains { if case .networkError(-1009) = $0 { return true }; return false })

        GeminiStub.handler = { _ in (429, Data(#"{"error":{"status":"RESOURCE_EXHAUSTED"}}"#.utf8)) }
        do { _ = try await reasoner.infer("test"); fatalError("Quota failure accepted") }
        catch OSOGeminiEmotionReasoner.Failure.quota {}
        assert(diagnosticEvents.contains {
            if case .apiFailure(let failure) = $0 {
                return failure.http == 429 && failure.status == "RESOURCE_EXHAUSTED"
                    && failure.guidance.contains("일일")
            }
            return false
        })
        let before = GeminiStub.calls
        do { _ = try await reasoner.infer("test"); fatalError("Cooldown ignored") }
        catch OSOGeminiEmotionReasoner.Failure.quota {}
        assert(GeminiStub.calls == before)
        assert(diagnosticEvents.contains { if case .response(429, _) = $0 { return true }; return false })
        assert(diagnosticEvents.contains { if case .quotaCooldown(let remaining) = $0 { return remaining > 59 }; return false })
        let missing = OSOGeminiEmotionReasoner(configuration: .init(apiKey: "  "), session: session)
        do { _ = try await missing.infer("test"); fatalError("Missing key accepted") }
        catch OSOGeminiEmotionReasoner.Failure.missingKey {}
        assert(GeminiStub.calls == before)
        GeminiStub.handler = { _ in (200, try response(emotion: "happy")) }
        let throttled = OSOGeminiEmotionReasoner(configuration: credentials, session: session, minimumInterval: 0.15)
        var throttleEvents: [OSOGeminiEmotionReasoner.DiagnosticEvent] = []
        throttled.onDiagnosticEvent = { throttleEvents.append($0) }
        _ = try await throttled.infer("first")
        _ = try await throttled.infer("second")
        assert(throttleEvents.contains { if case .throttle(let delay) = $0 { return delay > 0 }; return false })
        assert(throttleEvents.filter { if case .sending = $0 { return true }; return false }.count == 2)
        print("PASS: transport diagnostics (partial DNS/connect/TLS/upload/first-byte/body timings, reused/missing metrics, HTTP, bytes, throttle, offline code, quota cooldown), all twelve expressions, REST input/authentication, invalid/blocked/truncated responses, HTTP/network failures, quota cooldown, and missing-key fallback (no live API calls)")
    }

    private static func response(emotion: String, finish: String = "STOP") throws -> Data {
        try JSONSerialization.data(withJSONObject: ["candidates": [[
            "finishReason": finish,
            "content": ["parts": [
                ["text": "internal thought ignored", "thought": true],
                ["text": "{\"emotion\":\"\(emotion)\"}"]
            ]]
        ]]])
    }
}
