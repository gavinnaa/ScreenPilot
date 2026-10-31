// ActivityKit's 27.1 Swift interface hasn't adopted Sendable on Activity yet.
// All ownership and update scheduling stay on MainActor; framework async APIs synchronize delivery.
@preconcurrency import ActivityKit
import Foundation

@MainActor
final class LiveActivityManager {
    private var activity: Activity<ScreenPilotAttributes>?
    private var observer: Task<Void, Never>?
    private var pending: Task<Void, Never>?
    private var lastState: ScreenPilotAttributes.ContentState?
    private var lastUpdate = Date.distantPast
    var onDismissed: (@MainActor () -> Void)?

    func clearOrphans() async {
        for existing in Activity<ScreenPilotAttributes>.activities {
            await existing.end(nil, dismissalPolicy: .immediate)
        }
    }

    func start(sessionID: String, provider: String, automatic: Bool) throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw ActivityError.disabled }
        let state = ScreenPilotAttributes.ContentState.initial(automatic: automatic)
        let attributes = ScreenPilotAttributes(sessionID: sessionID, provider: provider)
        let newActivity = try Activity.request(attributes: attributes,
            content: ActivityContent(state: state, staleDate: .now.addingTimeInterval(300)), pushType: nil)
        activity = newActivity; lastState = state; lastUpdate = .now
        observer?.cancel()
        observer = Task { [weak self] in
            for await state in newActivity.activityStateUpdates {
                if Task.isCancelled { break }
                if state == .dismissed || state == .ended {
                    self?.onDismissed?(); break
                }
            }
        }
    }

    func update(_ state: ScreenPilotAttributes.ContentState) {
        var value = state.bounded()
        // Compare content without causing a new render just because time passed.
        value.updatedAt = lastState?.updatedAt ?? .now
        guard value != lastState, let activity else { return }
        value.updatedAt = .now
        lastState = value
        pending?.cancel()
        let delay = max(0, 0.8 - Date.now.timeIntervalSince(lastUpdate))
        pending = Task { [weak self] in
            do { if delay > 0 { try await Task.sleep(for: .seconds(delay)) } }
            catch { return }
            guard !Task.isCancelled else { return }
            // Leave room for ActivityKit's envelope and static attributes, below the 4 KB total.
            guard let bytes = try? JSONEncoder().encode(value), bytes.count < 2_800 else { return }
            await activity.update(ActivityContent(state: value,
                staleDate: .now.addingTimeInterval(value.busy ? 60 : 300), relevanceScore: value.phase == "answer" ? 80 : 20))
            self?.lastUpdate = .now
        }
    }

    func end() async {
        pending?.cancel(); observer?.cancel(); pending = nil; observer = nil
        let current = activity; activity = nil
        if let current {
            var state = lastState ?? .initial(automatic: false)
            state.phase = "stopped"; state.answer = ""; state.explanation = ""; state.summary = "屏幕图像不再上传"
            await current.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .immediate)
        }
        lastState = nil
    }
}

enum ActivityError: Error, LocalizedError {
    case disabled
    var errorDescription: String? { "请在系统设置 → ScreenPilot 中允许实时活动，再开始共享。" }
}
