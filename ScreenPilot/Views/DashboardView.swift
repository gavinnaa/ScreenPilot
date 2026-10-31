import SwiftUI
import ScreenPilotCore

struct DashboardView: View {
    @Bindable var model: SessionModel
    @State private var showPrivacy = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "viewfinder.circle.fill")
                            .font(.system(size: 44)).foregroundStyle(.teal).accessibilityHidden(true)
                        Text("让思路留在题目上").font(.title2.weight(.semibold))
                        Text("共享屏幕后，在学习 App 内长按灵动岛，点一下分析，无需截屏。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 10)
                }
                Section("当前会话") {
                    LabeledContent("屏幕共享") {
                        Text(model.status).font(.subheadline).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("AI 服务", value: model.settings.provider.title + " · " + model.connection)
                    if model.sharing == .idle {
                        Button { showPrivacy = true } label: {
                            Label("开始屏幕共享", systemImage: "play.circle.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(model.testingConnection || model.isStopping)
                    } else {
                        if model.sharing == .sharing {
                            Button {
                                Task { await model.togglePause() }
                            } label: {
                                Label(model.userPaused ? "恢复传输" : "暂停传输", systemImage: model.userPaused ? "play.fill" : "pause.fill")
                            }
                        }
                        Button("停止共享", systemImage: "stop.circle.fill", role: .destructive) {
                            Task { await model.stop() }
                        }
                        Text("灵动岛：长按展开 → 分析。暂停只停止图像传输；停止会结束系统共享。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let error = model.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                        Button("关闭提示") { model.errorMessage = nil }
                    }
                }
                if let notice = model.notice {
                    Section {
                        Text(notice).font(.subheadline)
                        Button("知道了") { model.notice = nil }
                    }
                }
                Section("本次分析") {
                    if let result = model.result, !result.questions.isEmpty {
                        ForEach(result.questions) { question in
                            AnswerCard(question: question) {
                                model.history.save(question, settings: model.activeSettings)
                                model.notice = "已保存题目与解析。"
                            }
                        }
                    } else {
                        ContentUnavailableView("等待题目", systemImage: "sparkle.magnifyingglass",
                            description: Text(model.result?.message.isEmpty == false ? model.result!.message : "题目不完整时会提示补充上下文，不猜测答案。"))
                    }
                }
                Section("会话用量") {
                    LabeledContent("请求次数（含重试）", value: "\(model.requests) / 120")
                    LabeledContent("估算上传量", value: ByteCountFormatter.string(fromByteCount: Int64(model.bytes), countStyle: .file))
                    LabeledContent("已返回 Token", value: "\(model.inputTokens) 输入 · \(model.outputTokens) 输出")
                    LabeledContent("估算费用（USD）") {
                        if model.activeSettings.inputPrice != nil && model.activeSettings.outputPrice != nil {
                            Text(model.estimatedCost, format: .currency(code: "USD").precision(.fractionLength(5)))
                        } else { Text("请在设置中填写单价") }
                    }
                    Text("按服务返回用量和自填单价估算，不代表账单。失败、取消及未返回用量的请求也可能计费。")
                        .font(.caption).foregroundStyle(.secondary)
                    if model.hasUnpricedRequests {
                        Text("部分请求费用未知，估算可能不完整。").font(.caption).foregroundStyle(.orange)
                    }
                }
                Section {
                    Label("图像直接交给视觉模型，设备端不进行文字识别。", systemImage: "eye.slash")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("ScreenPilot")
            .sheet(isPresented: $showPrivacy) {
                PrivacyConsentView(provider: model.settings.provider.title, automatic: model.settings.automaticAnalysis) {
                    showPrivacy = false
                    Task { await model.begin() }
                }
            }
        }
    }
}

struct AnswerCard: View {
    let question: QuestionAnswer
    var onSave: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(question.questionSummary).font(.headline)
            Text(question.displayAnswer).font(.title3.weight(.semibold)).textSelection(.enabled)
            Text(question.explanation).font(.subheadline).textSelection(.enabled)
            Label("AI 参考 · 模型自评 \(question.confidence.rawValue) · 并非正确率", systemImage: "info.circle")
                .font(.caption).foregroundStyle(.secondary)
            if let onSave { Button("保留此题与解析", systemImage: "bookmark", action: onSave) }
        }
        .padding(.vertical, 6)
        .privacySensitive()
    }
}

struct PrivacyConsentView: View {
    let provider: String
    let automatic: Bool
    let start: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("由你控制的屏幕共享", systemImage: "hand.raised.fill").font(.headline)
                    Text("共享期间，\(automatic ? "稳定的新画面会自动" : "只有你点灵动岛的分析按钮后，当前一帧才会")发送给 \(provider)。图像可能包含题目以外的个人信息。")
                    Text("ScreenPilot 不保存屏幕图片、不录视频、不使用本地 OCR、不访问麦克风或摄像头。第三方服务的数据处理规则由服务商决定。")
                }
                Section("开始前请留意") {
                    Text("请开启勿扰模式，避免打开密码、支付、私密聊天或其他敏感页面。设备端无法保证自动识别或遮挡敏感信息。")
                    Text("灵动岛可暂停传输或停止共享，也可通过系统屏幕共享控制随时结束。已发出的图像无法从服务端撤回。")
                    Text("模型可能答错。仅用于获准使用 AI 的自学和练习，并核对关键步骤。")
                }
                Button("同意并打开系统共享面板", action: start)
                    .buttonStyle(.borderedProminent).frame(maxWidth: .infinity)
            }
            .navigationTitle("共享与隐私")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
    }
}
