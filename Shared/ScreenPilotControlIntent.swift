import AppIntents
import Foundation

enum ScreenPilotCommand: String, AppEnum {
    case capture, pauseResume, stop
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "共享控制" }
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        [.capture: "分析当前屏幕", .pauseResume: "暂停或恢复传输", .stop: "停止共享"]
    }
}

/// LiveActivityIntent is executed in the host app process, without opening the app.
/// No key, pixel buffer or image is passed through the widget extension.
struct ScreenPilotControlIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "控制 ScreenPilot" }
    static var description: IntentDescription { "对已经授权的屏幕共享会话取帧、暂停或停止。" }
    static var openAppWhenRun: Bool { false }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "操作") var command: ScreenPilotCommand
    @Parameter(title: "会话") var sessionID: String
    init() {}
    init(_ command: ScreenPilotCommand, sessionID: String) {
        self.command = command; self.sessionID = sessionID
    }
    @MainActor
    func perform() async throws -> some IntentResult {
        guard let handler = ScreenPilotCommandRouter.shared.handler else { throw ControlError.noSession }
        try await handler(command, sessionID)
        return .result()
    }
}

@MainActor
final class ScreenPilotCommandRouter {
    static let shared = ScreenPilotCommandRouter()
    var handler: (@MainActor @Sendable (ScreenPilotCommand, String) async throws -> Void)?
}

enum ControlError: Error, LocalizedError {
    case noSession
    var errorDescription: String? { "共享会话已结束，请打开 ScreenPilot 重新开始。" }
}
