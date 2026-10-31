import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct ScreenPilotWidgetBundle: WidgetBundle {
    var body: some Widget { ScreenPilotLiveActivity() }
}

struct ScreenPilotLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ScreenPilotAttributes.self) { context in
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("ScreenPilot", systemImage: context.state.symbol).font(.headline)
                    Spacer()
                    Text(context.isStale ? "状态可能已过期" : context.state.title).font(.caption).foregroundStyle(.secondary)
                }
                answer(context)
                controls(context)
            }
            .padding()
            .activityBackgroundTint(Color(.secondarySystemBackground))
            .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("ScreenPilot", systemImage: context.state.symbol).font(.caption.weight(.semibold))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.isStale ? "请检查会话" : context.state.title)
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        answer(context)
                        controls(context)
                    }
                }
            } compactLeading: {
                Image(systemName: context.isStale ? "clock.badge.exclamationmark" : context.state.symbol)
                    .foregroundStyle(context.state.paused ? .orange : .cyan)
            } compactTrailing: {
                Text(context.isStale ? "过期" : context.state.compactAnswer)
                    .font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            } minimal: {
                Image(systemName: context.isStale ? "clock" : context.state.symbol)
            }
            .keylineTint(.cyan)
        }
    }

    @ViewBuilder
    private func answer(_ context: ActivityViewContext<ScreenPilotAttributes>) -> some View {
        if context.state.phase == "answer" && !context.isStale {
            Text(context.state.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            Text(context.state.answer).font(.title3.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
            Text(context.state.explanation).font(.caption).lineLimit(2)
            Text("AI 参考 · 请核对\(context.state.questionCount > 1 ? " · 共 \(context.state.questionCount) 题，App 内查看全部" : "")")
                .font(.caption2).foregroundStyle(.secondary)
        } else {
            Text(context.isStale ? "状态可能已过期；会话中断时请重新授权。" : context.state.summary)
                .font(.caption).lineLimit(2).foregroundStyle(.secondary)
        }
    }

    private func controls(_ context: ActivityViewContext<ScreenPilotAttributes>) -> some View {
        HStack(spacing: 8) {
            Button(intent: ScreenPilotControlIntent(.capture, sessionID: context.attributes.sessionID)) {
                Label("分析", systemImage: "viewfinder")
            }
            .tint(.cyan)
            .disabled(context.state.busy || context.state.paused)
            Button(intent: ScreenPilotControlIntent(.pauseResume, sessionID: context.attributes.sessionID)) {
                Label(context.state.paused ? "恢复" : "暂停", systemImage: context.state.paused ? "play.fill" : "pause.fill")
            }
            Button(intent: ScreenPilotControlIntent(.stop, sessionID: context.attributes.sessionID)) {
                Label("停止", systemImage: "stop.fill")
            }
            .tint(.red)
        }
        .font(.caption.weight(.semibold))
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
}
