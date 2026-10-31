import XCTest
@testable import ScreenPilot

final class NativeIntegrationTests: XCTestCase {
    func testActivityStateFitsCombinedFourKBBudgetWithUnicode() throws {
        var state = ScreenPilotAttributes.ContentState.initial(automatic: false)
        state.summary = String(repeating: "复杂公式🧮", count: 400)
        state.answer = String(repeating: "👨‍👩‍👧‍👦x²", count: 400)
        state.explanation = String(repeating: "关键推导", count: 1000)
        let content = try JSONEncoder().encode(state.bounded())
        let attributes = try JSONEncoder().encode(ScreenPilotAttributes(sessionID: UUID().uuidString, provider: "DeepSeek"))
        XCTAssertLessThan(content.count + attributes.count, 3_000)
    }
    func testIntentDoesNotOpenApp() {
        XCTAssertFalse(ScreenPilotControlIntent.openAppWhenRun)
    }
    @MainActor
    func testIntentRoutesSessionAndCommandToHost() async throws {
        let previous = ScreenPilotCommandRouter.shared.handler
        defer { ScreenPilotCommandRouter.shared.handler = previous }
        var routed = false
        ScreenPilotCommandRouter.shared.handler = { command, id in
            XCTAssertEqual(command, .capture)
            XCTAssertEqual(id, "native-test-session")
            routed = true
        }
        _ = try await ScreenPilotControlIntent(.capture, sessionID: "native-test-session").perform()
        XCTAssertTrue(routed)
    }
}
