import Foundation

public enum ModelProvider: String, Codable, CaseIterable, Sendable, Identifiable {
    case openAI, deepSeek
    public var id: String { rawValue }
    public var title: String { self == .openAI ? "OpenAI" : "DeepSeek" }
    public var defaultModel: String { self == .openAI ? "gpt-4.1-mini" : "deepseek-flash" }
}

public enum AnswerDetail: String, Codable, CaseIterable, Sendable, Identifiable {
    case brief, standard
    public var id: String { rawValue }
    public var title: String { self == .brief ? "简短" : "标准" }
}

public struct SessionSettings: Codable, Sendable, Equatable {
    public var automaticAnalysis = false
    public var provider: ModelProvider = .openAI
    public var openAIModel = "gpt-4.1-mini"
    public var deepSeekModel = "deepseek-flash"
    public var samplingInterval: Double = 2
    public var jpegQuality: Double = 0.72
    public var answerDetail: AnswerDetail = .brief
    // User-supplied USD / million tokens. No unverified prices are embedded.
    public var inputPrice: Double? = nil
    public var outputPrice: Double? = nil
    public var model: String { provider == .openAI ? openAIModel : deepSeekModel }
    public init() {}
    public func validated() -> SessionSettings {
        var copy = self
        copy.samplingInterval = samplingInterval.isFinite ? min(5, max(1, samplingInterval)) : 2
        copy.jpegQuality = jpegQuality.isFinite ? min(0.9, max(0.35, jpegQuality)) : 0.72
        copy.openAIModel = String(openAIModel.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        copy.deepSeekModel = String(deepSeekModel.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        if copy.openAIModel.isEmpty { copy.openAIModel = ModelProvider.openAI.defaultModel }
        if copy.deepSeekModel.isEmpty { copy.deepSeekModel = ModelProvider.deepSeek.defaultModel }
        if let price = copy.inputPrice, !price.isFinite || price < 0 { copy.inputPrice = nil }
        if let price = copy.outputPrice, !price.isFinite || price < 0 { copy.outputPrice = nil }
        return copy
    }
}

public enum Confidence: String, Codable, Sendable { case low, medium, high, uncertain }

public struct QuestionAnswer: Codable, Sendable, Equatable, Identifiable {
    public var questionSummary: String
    public var questionType: String
    public var shortAnswer: String
    public var explanation: String
    public var confidence: Confidence
    public var needMoreContext: Bool
    public var isNewQuestion: Bool
    public var id: String { questionSummary + "|" + questionType }
    public var displayAnswer: String {
        if needMoreContext { return "需要更多上下文" }
        if confidence == .low || confidence == .uncertain { return "不确定：" + shortAnswer }
        return shortAnswer
    }
}

public struct AnalysisResult: Codable, Sendable, Equatable {
    public var hasQuestion: Bool
    public var questions: [QuestionAnswer]
    public var needMoreContext: Bool
    public var message: String
}

public struct TokenUsage: Sendable, Equatable {
    public let input: Int
    public let output: Int
    public init(input: Int, output: Int) { self.input = max(0, input); self.output = max(0, output) }
    public func estimatedUSD(settings: SessionSettings) -> Double? {
        guard let i = settings.inputPrice, let o = settings.outputPrice else { return nil }
        return (Double(input) * i + Double(output) * o) / 1_000_000
    }
}

public struct VisionResponse: Sendable {
    public let result: AnalysisResult
    public let usage: TokenUsage?
    public init(result: AnalysisResult, usage: TokenUsage? = nil) { self.result = result; self.usage = usage }
}

public enum PilotError: Error, Sendable, Equatable, LocalizedError {
    case missingKey, invalidKey, insufficientBalance, unsupportedModel, invalidResponse, refused
    case rateLimited(Double), serviceUnavailable, network, timeout, invalidConfiguration, oversizedImage
    case sessionLimit, staleFrame
    public var errorDescription: String? {
        switch self {
        case .missingKey: "请先在设置中保存 API Key。"
        case .invalidKey: "API Key 无效或没有访问权限，请在设置中检查。"
        case .insufficientBalance: "服务余额或配额不足，请检查服务商账户。"
        case .unsupportedModel: "模型不可用或不支持图片 / 结构化输出，请更换视觉模型。"
        case .invalidResponse: "模型返回的数据不完整或格式错误，未显示猜测答案。"
        case .refused: "模型拒绝回答此画面。"
        case .rateLimited: "请求过于频繁，正在等待服务限流解除。"
        case .serviceUnavailable: "AI 服务暂时不可用，请稍后重试。"
        case .network: "网络不可用，恢复连接后继续。"
        case .timeout: "模型响应超时。"
        case .invalidConfiguration: "模型或代理配置无效。"
        case .oversizedImage: "画面数据超过上限，已跳过。"
        case .sessionLimit: "本次会话已达到请求或流量上限，请停止后重新开始。"
        case .staleFrame: "这帧画面已过期，请在灵动岛重新点分析。"
        }
    }
    public var isFatal: Bool {
        switch self {
        case .missingKey, .invalidKey, .insufficientBalance, .unsupportedModel, .invalidConfiguration, .sessionLimit: true
        default: false
        }
    }
    public var retryDelay: Double? {
        switch self {
        case .rateLimited(let delay): min(300, max(2, delay))
        case .serviceUnavailable, .network, .timeout: 3
        default: nil
        }
    }
}
