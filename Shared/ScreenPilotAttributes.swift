import ActivityKit
import Foundation

struct ScreenPilotAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var phase: String
        var summary: String
        var answer: String
        var explanation: String
        var questionCount: Int
        var requestCount: Int
        var paused: Bool
        var automatic: Bool
        var updatedAt: Date
        var busy: Bool { phase == "analyzing" || phase == "retrying" || phase == "waiting" }
        var symbol: String {
            if paused { return "pause.circle.fill" }
            switch phase {
            case "analyzing", "retrying", "waiting": return "sparkles"
            case "answer": return "checkmark.circle.fill"
            case "failed": return "exclamationmark.triangle.fill"
            case "stopped": return "stop.circle.fill"
            default: return "viewfinder"
            }
        }
        var title: String {
            if paused { return "传输已暂停" }
            switch phase {
            case "analyzing": return "正在分析"
            case "retrying": return "正在重试"
            case "waiting": return "等待发送"
            case "answer": return "参考答案"
            case "failed": return "需要处理"
            case "stopped": return "已停止共享"
            case "stabilizing": return "等待画面稳定"
            default: return automatic ? "等待新题目" : "点按钮分析当前屏幕"
            }
        }
        var compactAnswer: String {
            phase == "answer" ? String(answer.prefix(9)) : (paused ? "暂停" : (busy ? "识题中" : "待命"))
        }
        static func initial(automatic: Bool) -> Self {
            .init(phase: "ready", summary: "切到学习 App，长按灵动岛后点分析", answer: "", explanation: "",
                questionCount: 0, requestCount: 0, paused: false, automatic: automatic, updatedAt: .now)
        }
        func bounded() -> Self {
            var copy = self
            copy.summary = summary.limitedUTF8(360)
            copy.answer = answer.limitedUTF8(300)
            copy.explanation = explanation.limitedUTF8(720)
            return copy
        }
    }
    let sessionID: String
    let provider: String
}

private extension String {
    func limitedUTF8(_ limit: Int) -> String {
        var result = ""
        for character in self {
            guard result.utf8.count + String(character).utf8.count <= limit else { return result + "…" }
            result.append(character)
        }
        return result
    }
}
