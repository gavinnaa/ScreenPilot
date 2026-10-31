import XCTest
@testable import ScreenPilotCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let validJSON = #"{"hasQuestion":true,"questions":[{"questionSummary":"计算 2+2","questionType":"calculation","shortAnswer":"4","explanation":"将两个 2 相加。","confidence":"high","needMoreContext":false,"isNewQuestion":true}],"needMoreContext":false,"message":""}"#

final class ParserTests: XCTestCase {
    func testStructuredAnswerAndFencedJSON() throws {
        let result = try AnswerParser().parse("```json\n" + validJSON + "\n```")
        XCTAssertEqual(result.questions.first?.shortAnswer, "4")
        XCTAssertTrue(result.hasQuestion)
    }
    func testMissingContextSuppressesGuessedAnswer() throws {
        let text = validJSON.replacingOccurrences(of: #""needMoreContext":false"#, with: #""needMoreContext":true"#)
        let result = try AnswerParser().parse(text)
        XCTAssertEqual(result.questions.first?.displayAnswer, "需要更多上下文")
        XCTAssertEqual(result.questions.first?.shortAnswer, "信息不足")
        XCTAssertEqual(result.questions.first?.confidence, .uncertain)
    }
    func testLegacySingleQuestionFormat() throws {
        let text = #"{"hasQuestion":true,"questionSummary":"求导 x²","questionType":"calculation","shortAnswer":"2x","explanation":"幂函数求导","confidence":"medium","needMoreContext":false}"#
        XCTAssertEqual(try AnswerParser().parse(text).questions.first?.shortAnswer, "2x")
    }
    func testMalformedAndInconsistentResponsesAreRejected() {
        for text in ["not json", "{}", validJSON.replacingOccurrences(of: "true,\"questions\"", with: "false,\"questions\""),
                     validJSON.replacingOccurrences(of: "high", with: "100%"), String(repeating: "x", count: 66_000)] {
            XCTAssertThrowsError(try AnswerParser().parse(text))
        }
    }
    func testNoQuestionDoesNotInventAnswer() throws {
        let result = try AnswerParser().parse(#"{"hasQuestion":false,"questions":[],"needMoreContext":false,"message":"没有题目"}"#)
        XCTAssertFalse(result.hasQuestion)
        XCTAssertTrue(result.questions.isEmpty)
    }
    func testMultipleQuestions() throws {
        let object = try JSONSerialization.jsonObject(with: Data(validJSON.utf8)) as! [String: Any]
        var multi = object
        var question = (object["questions"] as! [[String: Any]])[0]
        question["questionSummary"] = "计算 3+3"
        multi["questions"] = (object["questions"] as! [[String: Any]]) + [question]
        let text = String(decoding: try JSONSerialization.data(withJSONObject: multi), as: UTF8.self)
        XCTAssertEqual(try AnswerParser().parse(text).questions.count, 2)
    }
}

final class FrameTests: XCTestCase {
    func testTwoSimilarFramesRequiredAndScrollingResetsStability() {
        var detector = FrameChangeDetector()
        let a = FrameFingerprint(luminance: [10, 20, 30, 40])
        let b = FrameFingerprint(luminance: [200, 200, 200, 200])
        XCTAssertEqual(detector.observe(a), .moving)
        XCTAssertEqual(detector.observe(a), .stable)
        XCTAssertEqual(detector.observe(b), .moving)
        XCTAssertEqual(detector.observe(a), .moving)
        XCTAssertEqual(detector.observe(a), .stable)
        detector.reset()
        XCTAssertEqual(detector.observe(a), .moving)
    }
    func testFingerprintMismatchAndNormalizedDistance() {
        XCTAssertEqual(FrameFingerprint(luminance: [0]).distance(to: .init(luminance: [255])), 1)
        XCTAssertEqual(FrameFingerprint(luminance: []).distance(to: .init(luminance: [])), 1)
        XCTAssertEqual(FrameFingerprint(luminance: [1, 2]).distance(to: .init(luminance: [1, 2])), 0)
    }
    func testSettingsBoundsAndNoFabricatedCost() {
        var settings = SessionSettings()
        XCTAssertFalse(settings.automaticAnalysis)
        settings.samplingInterval = .infinity; settings.jpegQuality = -1
        let valid = settings.validated()
        XCTAssertEqual(valid.samplingInterval, 2)
        XCTAssertEqual(valid.jpegQuality, 0.35)
        XCTAssertNil(TokenUsage(input: 1_000, output: 100).estimatedUSD(settings: valid))
        settings.inputPrice = 1; settings.outputPrice = 2
        XCTAssertEqual(TokenUsage(input: 1_000_000, output: 500_000).estimatedUSD(settings: settings), 2)
    }
}

final class ProviderTests: XCTestCase, @unchecked Sendable {
    func testOpenAIUsesDirectImageResponsesAndStrictSchema() throws {
        let request = try VisionRequestBuilder.request(settings: SessionSettings(), key: "test-only", jpeg: Data([1, 2, 3]), previousSummaries: [])
        let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
        XCTAssertEqual(request.url?.absoluteString, "https://api.openai.com/v1/responses")
        XCTAssertEqual(body["store"] as? Bool, false)
        let content = ((body["input"] as! [[String: Any]])[0]["content"] as! [[String: Any]])
        XCTAssertEqual(content[1]["type"] as? String, "input_image")
        XCTAssertEqual(content[1]["image_url"] as? String, "data:image/jpeg;base64,AQID")
        let format = (body["text"] as! [String: Any])["format"] as! [String: Any]
        XCTAssertEqual(format["strict"] as? Bool, true)
    }
    func testDeepSeekUsesOfficialVisionFormat() throws {
        var settings = SessionSettings(); settings.provider = .deepSeek
        let request = try VisionRequestBuilder.request(settings: settings, key: "test-only", jpeg: Data([42]), previousSummaries: [])
        let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
        XCTAssertEqual(body["model"] as? String, "deepseek-flash")
        XCTAssertEqual((body["thinking"] as? [String: String])?["type"], "disabled")
        let messages = body["messages"] as! [[String: Any]]
        let content = messages[1]["content"] as! [[String: Any]]
        XCTAssertEqual((content[1]["image_url"] as! [String: Any])["url"] as? String, "data:image/jpeg;base64,Kg==")
        XCTAssertEqual(request.url?.host, "api.deepseek.com")
    }
    func testMissingKeyAndOversizedFramePreventRequest() {
        XCTAssertThrowsError(try VisionRequestBuilder.request(settings: .init(), key: "", jpeg: Data(), previousSummaries: []))
        XCTAssertThrowsError(try VisionRequestBuilder.request(settings: .init(), key: "test", jpeg: Data(count: 2_097_153), previousSummaries: []))
    }
    func testRealProviderDecodesWireResponseWithInjectedTransport() async throws {
        let data = try JSONSerialization.data(withJSONObject: ["status": "completed", "output": [["type": "message", "content": [["type": "output_text", "text": validJSON]]]], "usage": ["input_tokens": 400, "output_tokens": 50]])
        let service = OpenAIVisionService(settings: .init(), key: "test-only", transport: FixtureTransport(.init(data: data, status: 200)))
        let response = try await service.analyze(jpeg: Data([1]), previousSummaries: [])
        XCTAssertEqual(response.result.questions.first?.shortAnswer, "4")
        XCTAssertEqual(response.usage?.input, 400)
    }
    func testDeepSeekDecodesJSONModeWireResponse() async throws {
        let data = try JSONSerialization.data(withJSONObject: ["choices": [["finish_reason": "stop", "message": ["content": validJSON]]], "usage": ["prompt_tokens": 100, "completion_tokens": 30]])
        let response = try await DeepSeekVisionService(settings: .init(), key: "test-only", transport: FixtureTransport(.init(data: data, status: 200))).analyze(jpeg: Data([1]), previousSummaries: [])
        XCTAssertEqual(response.usage?.output, 30)
    }
    func testKeyQuotaAndRateLimitErrorsAreSafe() async {
        for (status, expected) in [(401, PilotError.invalidKey), (402, .insufficientBalance), (429, .rateLimited(12)), (400, .unsupportedModel)] {
            let service = OpenAIVisionService(settings: .init(), key: "test-only", transport: FixtureTransport(.init(data: Data(), status: status, retryAfter: 12)))
            do { _ = try await service.analyze(jpeg: Data(), previousSummaries: []); XCTFail("Should fail") }
            catch { XCTAssertEqual(error as? PilotError, expected) }
        }
    }
    func testRefusalAndTruncationAreRejected() async throws {
        for body: [String: Any] in [
            ["status": "incomplete", "output": []],
            ["status": "completed", "output": [["content": [["type": "refusal", "refusal": "Declined"]]]]]
        ] {
            let service = OpenAIVisionService(settings: .init(), key: "test-only", transport: FixtureTransport(.init(data: try JSONSerialization.data(withJSONObject: body), status: 200)))
            do { _ = try await service.analyze(jpeg: Data(), previousSummaries: []); XCTFail("Should fail") }
            catch { XCTAssertTrue(error is PilotError) }
        }
    }
}

private struct FixtureTransport: HTTPTransport {
    let result: HTTPResult
    init(_ result: HTTPResult) { self.result = result }
    func send(_ request: URLRequest) async throws -> HTTPResult { result }
}

private actor ControlledService: VisionModelService {
    var calls: [Data] = []
    var active = 0
    var maxActive = 0
    var continuations: [CheckedContinuation<VisionResponse, Error>] = []
    func analyze(jpeg: Data, previousSummaries: [String]) async throws -> VisionResponse {
        calls.append(jpeg); active += 1; maxActive = max(maxActive, active)
        defer { active -= 1 }
        return try await withCheckedThrowingContinuation { continuations.append($0) }
    }
    func complete() throws {
        guard !continuations.isEmpty else { return }
        continuations.removeFirst().resume(returning: VisionResponse(result: try AnswerParser().parse(validJSON)))
    }
    func count() -> Int { calls.count }
}
private actor EventLog {
    var events: [AnalysisEvent] = []
    func append(_ event: AnalysisEvent) { events.append(event) }
    func answers() -> Int { events.filter { if case .answer = $0 { true } else { false } }.count }
}

final class SchedulingTests: XCTestCase, @unchecked Sendable {
    private func frame(_ value: UInt8) -> SampledFrame {
        SampledFrame(jpeg: Data([value]), fingerprint: .init(luminance: [value]))
    }
    private func eventually(_ predicate: () async -> Bool) async throws {
        for _ in 0..<200 {
            if await predicate() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Async condition timed out")
    }
    func testManualModeNeverAutomaticallyUploads() async throws {
        let service = ControlledService()
        let worker = AnalysisCoordinator(service: service, automatic: false, minimumSpacing: 0) { _ in }
        await worker.submit(frame(1)); await worker.submit(frame(1))
        try await Task.sleep(for: .milliseconds(30))
        let count = await service.count()
        XCTAssertEqual(count, 0)
        await worker.stop()
    }
    func testSingleFlightCoalescesToNewestAndCaches() async throws {
        let service = ControlledService(); let log = EventLog()
        let worker = AnalysisCoordinator(service: service, automatic: false, minimumSpacing: 0) { await log.append($0) }
        await worker.submit(frame(10), manual: true)
        try await eventually { await service.count() == 1 }
        await worker.submit(frame(80), manual: true)
        await worker.submit(frame(160), manual: true)
        try await service.complete()
        try await eventually { await service.count() == 2 }
        let calls = await service.calls; let maxActive = await service.maxActive
        XCTAssertEqual(calls, [Data([10]), Data([160])]); XCTAssertEqual(maxActive, 1)
        try await service.complete()
        try await eventually { await log.answers() == 2 }
        await worker.submit(frame(160), manual: true)
        try await eventually { await log.answers() == 3 }
        let total = await service.count(); XCTAssertEqual(total, 2)
        await worker.stop()
    }
    func testPauseCancelsPendingAndSuppressesLateResponse() async throws {
        let service = ControlledService(); let log = EventLog()
        let worker = AnalysisCoordinator(service: service, automatic: false, minimumSpacing: 0) { await log.append($0) }
        await worker.submit(frame(10), manual: true)
        try await eventually { await service.count() == 1 }
        await worker.submit(frame(160), manual: true)
        await worker.setEnabled(false)
        try await service.complete()
        try await Task.sleep(for: .milliseconds(30))
        let count = await service.count(); let answers = await log.answers()
        XCTAssertEqual(count, 1); XCTAssertEqual(answers, 0)
        await worker.stop()
    }
    func testManualCaptureDoesNotReuseDifferentImageWithIdenticalThumbnail() async throws {
        let service = ControlledService(); let log = EventLog()
        let worker = AnalysisCoordinator(service: service, automatic: false, minimumSpacing: 0) { await log.append($0) }
        let fingerprint = FrameFingerprint(luminance: [100])
        await worker.submit(SampledFrame(jpeg: Data([1]), fingerprint: fingerprint), manual: true)
        try await eventually { await service.count() == 1 }
        try await service.complete()
        try await eventually { await log.answers() == 1 }
        await worker.submit(SampledFrame(jpeg: Data([2]), fingerprint: fingerprint), manual: true)
        try await eventually { await service.count() == 2 }
        try await service.complete()
        await worker.stop()
    }
    func testPausedManualCaptureCannotUpload() async throws {
        let service = ControlledService()
        let worker = AnalysisCoordinator(service: service, automatic: false, minimumSpacing: 0) { _ in }
        await worker.setEnabled(false)
        await worker.submit(frame(1), manual: true)
        try await Task.sleep(for: .milliseconds(30))
        let count = await service.count()
        XCTAssertEqual(count, 0)
        await worker.stop()
    }
}
