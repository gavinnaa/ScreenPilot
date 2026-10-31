import Foundation
import Observation
import ScreenPilotCore
import SwiftUI
import UIKit

@MainActor @Observable
final class SessionModel {
    static let shared = SessionModel()
    enum SharingState { case idle, authorizing, sharing }
    var settings: SessionSettings
    let history = HistoryStore()
    private(set) var sharing: SharingState = .idle
    private(set) var userPaused = false
    private(set) var isBackground = false
    private(set) var online = true
    private(set) var thermalLimited = false
    private(set) var phase = "ready"
    private(set) var connection = "尚未验证"
    private(set) var result: AnalysisResult?
    private(set) var requests = 0
    private(set) var bytes = 0
    private(set) var inputTokens = 0
    private(set) var outputTokens = 0
    private(set) var estimatedCost = 0.0
    private(set) var hasUnpricedRequests = false
    private(set) var testingConnection = false
    private(set) var isStopping = false
    private(set) var sessionID = ""
    var errorMessage: String?
    var notice: String?
    var protectedUI = false
    var isSharing: Bool { sharing != .idle }
    var status: String {
        if sharing == .idle { return "尚未共享" }
        if sharing == .authorizing { return "等待系统授权" }
        if userPaused { return "已暂停传输 · 屏幕共享仍开启" }
        if thermalLimited { return "设备温度较高 · 传输已暂停" }
        if !online { return "网络断开 · 传输已暂停" }
        if !isBackground { return "共享中 · 切到学习 App 后可分析" }
        return activeSettings.automaticAnalysis ? "共享中 · 自动检测" : "共享中 · 灵动岛手动取帧"
    }
    var activeSettings = SessionSettings()
    @ObservationIgnored private let keys = KeychainStore()
    @ObservationIgnored private let capture = ScreenCaptureController()
    @ObservationIgnored private let live = LiveActivityManager()
    @ObservationIgnored private var sampler: FrameSampler?
    @ObservationIgnored private var coordinator: AnalysisCoordinator?
    @ObservationIgnored private var consumer: Task<Void, Never>?
    @ObservationIgnored private var sessionDeadline: Task<Void, Never>?
    @ObservationIgnored private var monitor: NetworkMonitor?

    private init() {
        settings = UserDefaults.standard.data(forKey: "settings.v1")
            .flatMap { try? JSONDecoder().decode(SessionSettings.self, from: $0) }?.validated() ?? SessionSettings()
        capture.onStarted = { [weak self] in
            guard let self else { return }
            sharing = .sharing
            Task { await self.applyTransmissionState() }
        }
        capture.onStopped = { [weak self] message in
            guard let self, isSharing else { return }
            Task { await self.stop(); self.errorMessage = message }
        }
        live.onDismissed = { [weak self] in
            guard let self, isSharing else { return }
            Task { await self.stop(); self.notice = "实时活动已关闭，共享也已停止。" }
        }
        monitor = NetworkMonitor { [weak self] connected in
            Task { @MainActor in
                guard let self else { return }
                self.online = connected
                await self.applyTransmissionState()
            }
        }
        ScreenPilotCommandRouter.shared.handler = { [weak self] command, id in
            guard let self, self.sessionID == id, self.sharing == .sharing else { throw ControlError.noSession }
            switch command {
            case .capture: try await self.captureKeyFrame()
            case .pauseResume: await self.togglePause()
            case .stop: await self.stop()
            }
        }
    }

    func prepare() async { if !isSharing { await live.clearOrphans() } }
    func saveSettings() {
        settings = settings.validated()
        if let data = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(data, forKey: "settings.v1") }
    }
    func hasKey(_ provider: ModelProvider) -> Bool { (try? keys.load(provider)) != nil }
    func modelConfigurationChanged() { connection = "尚未验证" }
    func saveKey(_ key: String, provider: ModelProvider) {
        do { try keys.save(key, for: provider); connection = "Key 已保存，尚未验证"; notice = "API Key 已保存到设备钥匙串。" }
        catch { errorMessage = error.localizedDescription }
    }
    func deleteKey(_ provider: ModelProvider) {
        do { try keys.delete(provider); connection = "尚未验证" }
        catch { errorMessage = error.localizedDescription }
    }

    func begin() async {
        guard !isSharing, !testingConnection, !isStopping else { return }
        do {
            saveSettings()
            let key = try keys.load(settings.provider) ?? ""
            guard !key.isEmpty else { throw PilotError.missingKey }
            activeSettings = settings
            let id = UUID().uuidString
            sessionID = id; requests = 0; bytes = 0; inputTokens = 0; outputTokens = 0
            estimatedCost = 0; hasUnpricedRequests = false; result = nil; userPaused = false
            errorMessage = nil; notice = nil; phase = "ready"
            try live.start(sessionID: id, provider: settings.provider.title, automatic: settings.automaticAnalysis)
            sharing = .authorizing
            let frames = FrameSampler()
            frames.configure(activeSettings)
            frames.onInterruption = { [weak self] interrupted in
                Task { @MainActor in
                    guard let self, self.sessionID == id, self.isSharing else { return }
                    if interrupted {
                        self.errorMessage = "系统暂时无法提供画面；可能有受保护内容、设备锁定或共享中断。"
                        self.phase = "failed"; self.publishActivity()
                    }
                }
            }
            sampler = frames
            let service = makeService(settings: activeSettings, key: key)
            let worker = AnalysisCoordinator(service: service, automatic: activeSettings.automaticAnalysis) { [weak self] event in
                await self?.receive(event, session: id)
            }
            coordinator = worker
            await worker.setEnabled(false)
            consumer = Task {
                for await frame in frames.frames {
                    if Task.isCancelled { break }
                    await worker.submit(frame)
                }
            }
            try capture.requestSharing(sampler: frames)
            sessionDeadline = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(3600)) } catch { return }
                guard let self, self.sessionID == id else { return }
                await self.stop(); self.notice = "一小时会话已结束，可重新开始共享。"
            }
        } catch {
            await stop()
            errorMessage = error.localizedDescription
        }
    }

    func stop() async {
        guard !isStopping, isSharing || sampler != nil else { return }
        isStopping = true
        defer { isStopping = false }
        sharing = .idle; sessionID = ""; userPaused = false; phase = "ready"
        sessionDeadline?.cancel(); sessionDeadline = nil; consumer?.cancel(); consumer = nil
        let previousSampler = sampler; sampler = nil
        let previousWorker = coordinator; coordinator = nil
        await previousSampler?.shutdown()
        await previousWorker?.stop()
        await capture.stop()
        await live.end()
    }

    func togglePause() async {
        guard sharing == .sharing else { return }
        userPaused.toggle()
        await applyTransmissionState()
    }

    func sceneChanged(_ scene: ScenePhase) async {
        protectedUI = scene != .active
        isBackground = scene == .background
        await applyTransmissionState()
    }

    func refreshResources() async {
        thermalLimited = ProcessInfo.processInfo.thermalState == .serious || ProcessInfo.processInfo.thermalState == .critical
        await applyTransmissionState()
    }

    private func applyTransmissionState() async {
        guard isSharing else { return }
        let id = sessionID
        let enabled = sharing == .sharing && isBackground && !userPaused && online && !thermalLimited
        await sampler?.setAllowed(enabled)
        await coordinator?.setEnabled(enabled)
        guard sessionID == id else { return }
        if !enabled { phase = userPaused ? "paused" : "ready" }
        publishActivity()
    }

    func captureKeyFrame() async throws {
        do {
            guard sharing == .sharing, capture.isCapturing, let sampler, let coordinator else { throw CaptureError.noSession }
            guard isBackground else { throw CaptureError.foreground }
            guard !userPaused else { throw CaptureError.noFrame }
            guard online else { throw PilotError.network }
            guard !thermalLimited else { throw CaptureError.noFrame }
            let id = sessionID
            let frame = try await sampler.snapshot()
            guard sessionID == id, !userPaused, isBackground else { throw CaptureError.noSession }
            try Task.checkCancellation()
            await coordinator.submit(frame, manual: true)
        } catch {
            errorMessage = error.localizedDescription; phase = "failed"; publishActivity()
            throw error
        }
    }

    private func receive(_ event: AnalysisEvent, session: String) {
        guard sessionID == session, isSharing else { return }
        switch event {
        case .phase(let state):
            phase = state.rawValue
        case .attempt(let imageBytes):
            requests += 1; bytes += (imageBytes * 4 + 2) / 3 + 3000
        case .failure(let error):
            phase = "failed"; errorMessage = error.localizedDescription; hasUnpricedRequests = true
            if error.isFatal {
                userPaused = true
                Task { await self.applyTransmissionState() }
            }
        case .answer(let response, let cached):
            result = response.result
            phase = response.result.hasQuestion ? "answer" : "ready"
            connection = "已连接"; errorMessage = nil
            if !cached {
                if let usage = response.usage {
                    inputTokens += usage.input; outputTokens += usage.output
                    if let cost = usage.estimatedUSD(settings: activeSettings) { estimatedCost += cost }
                    else { hasUnpricedRequests = true }
                } else { hasUnpricedRequests = true }
            }
        }
        publishActivity()
    }

    private func publishActivity() {
        guard isSharing else { return }
        var state = ScreenPilotAttributes.ContentState.initial(automatic: activeSettings.automaticAnalysis)
        state.phase = phase; state.requestCount = requests; state.paused = userPaused
        if let first = result?.questions.first, phase == "answer" {
            state.summary = first.questionSummary; state.answer = first.displayAnswer
            state.explanation = first.explanation; state.questionCount = result?.questions.count ?? 0
        } else if let errorMessage, phase == "failed" { state.summary = errorMessage }
        else if userPaused { state.summary = "暂停期间不上传画面，点恢复继续。" }
        else if !online { state.summary = "网络已断开，恢复后继续。" }
        else if thermalLimited { state.summary = "设备温度较高，已暂停传输。" }
        else if !isBackground { state.summary = "请切换到学习 App，再长按灵动岛点分析。" }
        else if let message = result?.message, !message.isEmpty { state.summary = message }
        else { state.summary = activeSettings.automaticAnalysis ? "只分析稳定的新画面" : "长按灵动岛，点分析当前屏幕" }
        live.update(state)
    }

    func testConnection() async {
        guard !isSharing, !testingConnection else { return }
        testingConnection = true; errorMessage = nil; connection = "验证视觉输入中…"
        defer { testingConnection = false }
        do {
            let key = try keys.load(settings.provider) ?? ""
            guard !key.isEmpty else { throw PilotError.missingKey }
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 700, height: 400))
            let image = renderer.image { context in
                UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: 700, height: 400))
                ("Self-study test\nWhat is 2 + 2?" as NSString).draw(in: CGRect(x: 50, y: 100, width: 600, height: 250),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 36), .foregroundColor: UIColor.black])
            }
            guard let jpeg = image.jpegData(compressionQuality: 0.8) else { throw CaptureError.noFrame }
            let response = try await makeService(settings: settings.validated(), key: key).analyze(jpeg: jpeg, previousSummaries: [])
            guard response.result.hasQuestion else { throw PilotError.invalidResponse }
            connection = "视觉输入已验证"
            notice = "测试图片已发送；模型回复：\(response.result.questions.first?.displayAnswer ?? "")。本次测试可能产生 API 费用。"
        } catch { connection = "连接失败"; errorMessage = error.localizedDescription }
    }

    private func makeService(settings: SessionSettings, key: String) -> any VisionModelService {
        switch settings.provider {
        case .openAI: OpenAIVisionService(settings: settings, key: key)
        case .deepSeek: DeepSeekVisionService(settings: settings, key: key)
        }
    }

    func clearLocalData() async {
        await stop()
        history.clear(); result = nil; notice = nil
        for provider in ModelProvider.allCases { deleteKey(provider) }
        settings = SessionSettings(); saveSettings()
        requests = 0; bytes = 0; inputTokens = 0; outputTokens = 0; estimatedCost = 0
        connection = "尚未验证"
    }
}
