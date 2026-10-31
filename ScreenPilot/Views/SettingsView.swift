import SwiftUI
import ScreenPilotCore

struct SettingsView: View {
    @Bindable var model: SessionModel
    @State private var keyDraft = ""
    @State private var keySaved = false
    @State private var confirmClear = false
    var body: some View {
        NavigationStack {
            Form {
                Section("视觉模型") {
                    Picker("提供商", selection: $model.settings.provider) {
                        ForEach(ModelProvider.allCases) { Text($0.title).tag($0) }
                    }
                    if model.settings.provider == .openAI {
                        TextField("模型名称", text: $model.settings.openAIModel)
                    } else { TextField("模型名称", text: $model.settings.deepSeekModel) }
                    Text("OpenAI 默认 gpt-4.1-mini；DeepSeek 默认 deepseek-flash。自填模型须支持图片和所选接口的 JSON 输出。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .disabled(model.isSharing || model.testingConnection)
                Section {
                    SecureField("粘贴 API Key", text: $keyDraft)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().privacySensitive()
                    LabeledContent("钥匙串状态", value: keySaved ? "已保存（不会回显）" : "未保存")
                    Button("保存 API Key") {
                        model.saveKey(keyDraft, provider: model.settings.provider)
                        keyDraft = ""; keySaved = model.hasKey(model.settings.provider)
                    }.disabled(keyDraft.isEmpty)
                    Button("删除当前提供商 Key", role: .destructive) {
                        model.deleteKey(model.settings.provider); keySaved = model.hasKey(model.settings.provider)
                    }
                    Button {
                        model.saveSettings()
                        Task { await model.testConnection() }
                    } label: {
                        HStack {
                            Text("测试视觉连接（会发送测试图片并计费）")
                            if model.testingConnection { ProgressView() }
                        }
                    }.disabled(!keySaved || model.testingConnection)
                    Text(model.connection).font(.caption).foregroundStyle(.secondary)
                } header: { Text("自己的 API Key") }
                footer: { Text("仅保存在此设备钥匙串；不写入源码、日志或历史记录。请先保存 Key 再测试。") }
                .disabled(model.isSharing || model.testingConnection)
                Section("取帧与答案") {
                    Toggle("自动分析新画面", isOn: $model.settings.automaticAnalysis)
                    Text(model.settings.automaticAnalysis ? "稳定的变化画面会自动发送；灵动岛仍可手动触发。" : "默认手动：在灵动岛展开面板点分析后才上传一帧。")
                        .font(.caption).foregroundStyle(.secondary)
                    VStack(alignment: .leading) {
                        Text("自动采样间隔：\(Int(model.settings.samplingInterval)) 秒")
                        Slider(value: $model.settings.samplingInterval, in: 1...5, step: 1)
                            .accessibilityLabel("采样间隔")
                    }.disabled(!model.settings.automaticAnalysis)
                    VStack(alignment: .leading) {
                        Text("JPEG 质量：\(Int(model.settings.jpegQuality * 100))%")
                        Slider(value: $model.settings.jpegQuality, in: 0.35...0.9, step: 0.05)
                            .accessibilityLabel("JPEG 压缩质量")
                    }
                    Picker("解析长度", selection: $model.settings.answerDetail) {
                        ForEach(AnswerDetail.allCases) { Text($0.title).tag($0) }
                    }
                    Text("图片最长边 2048 像素。连续请求至少间隔 4 秒；每会话最多 120 次、50 MiB 原图，最长 1 小时。")
                        .font(.caption).foregroundStyle(.secondary)
                }.disabled(model.isSharing)
                Section("费用估算 · USD / 百万 Token") {
                    TextField("输入单价", value: $model.settings.inputPrice, format: .number).keyboardType(.decimalPad)
                    TextField("输出单价", value: $model.settings.outputPrice, format: .number).keyboardType(.decimalPad)
                    Text("根据账户实际价格填写；更换提供商时会清空。缓存折扣等可能导致估算与账单不同。")
                        .font(.caption).foregroundStyle(.secondary)
                }.disabled(model.isSharing)
                if let error = model.errorMessage { Section { Text(error).foregroundStyle(.orange) } }
                if let notice = model.notice { Section { Text(notice) } }
                Section("隐私与数据") {
                    Text("默认只在内存中保留当前结果与少量图像指纹。已保存页只包含你主动保留的题目及解析，最多 100 条。")
                    Text("系统屏幕共享指示无法由 App 隐藏。灵动岛的展示时机及展开方式由 iOS 控制。")
                    Button("清除全部本地数据与 API Key", role: .destructive) { confirmClear = true }
                }
            }
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .navigationTitle("设置")
            .onAppear { keySaved = model.hasKey(model.settings.provider) }
            .onDisappear { keyDraft = ""; model.saveSettings() }
            .onChange(of: model.settings.provider) {
                keyDraft = ""; keySaved = model.hasKey(model.settings.provider)
                model.settings.inputPrice = nil; model.settings.outputPrice = nil
                model.modelConfigurationChanged()
                model.saveSettings()
            }
            .onChange(of: model.settings.openAIModel) { model.modelConfigurationChanged() }
            .onChange(of: model.settings.deepSeekModel) { model.modelConfigurationChanged() }
            .confirmationDialog("将停止共享并删除所有已保存的题目、设置及两家的 API Key。", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("清除全部数据", role: .destructive) {
                    Task { await model.clearLocalData(); keySaved = false; keyDraft = "" }
                }
            }
        }
    }
}
