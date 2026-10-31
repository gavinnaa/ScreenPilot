import Foundation

public struct AnswerParser: Sendable {
    public init() {}
    public func parse(_ text: String) throws -> AnalysisResult {
        guard text.utf8.count <= 65_536 else { throw PilotError.invalidResponse }
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: "\n")
            guard lines.count >= 3, lines.last?.trimmingCharacters(in: .whitespaces) == "```" else {
                throw PilotError.invalidResponse
            }
            cleaned = lines.dropFirst().dropLast().joined(separator: "\n")
        }
        guard let data = cleaned.data(using: .utf8) else { throw PilotError.invalidResponse }
        let decoder = JSONDecoder()
        let result: AnalysisResult
        if let multi = try? decoder.decode(AnalysisResult.self, from: data) {
            result = multi
        } else if let single = try? decoder.decode(LegacyAnswer.self, from: data) {
            result = AnalysisResult(hasQuestion: single.hasQuestion,
                questions: single.hasQuestion ? [single.answer] : [],
                needMoreContext: single.needMoreContext, message: "")
        } else { throw PilotError.invalidResponse }
        guard result.questions.count <= 4,
              result.hasQuestion == !result.questions.isEmpty,
              result.message.count <= 1_000 else { throw PilotError.invalidResponse }
        var validated = result
        validated.questions = try result.questions.map { q in
            guard !q.questionSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  q.questionSummary.count <= 600, q.shortAnswer.count <= 800,
                  q.explanation.count <= 2_000, q.questionType.count <= 60,
                  q.needMoreContext || result.needMoreContext || !q.shortAnswer.isEmpty else {
                throw PilotError.invalidResponse
            }
            var safe = q
            if q.needMoreContext || result.needMoreContext {
                safe.needMoreContext = true
                safe.shortAnswer = "信息不足"
                safe.confidence = .uncertain
            }
            return safe
        }
        var seen = Set<String>()
        validated.questions = validated.questions.filter { seen.insert($0.id).inserted }
        return validated
    }

    private struct LegacyAnswer: Decodable {
        let hasQuestion: Bool
        let questionSummary: String?
        let questionType: String?
        let shortAnswer: String?
        let explanation: String?
        let confidence: Confidence?
        let needMoreContext: Bool
        let isNewQuestion: Bool?
        var answer: QuestionAnswer {
            QuestionAnswer(questionSummary: questionSummary ?? "", questionType: questionType ?? "unknown",
                shortAnswer: shortAnswer ?? "", explanation: explanation ?? "",
                confidence: confidence ?? .uncertain, needMoreContext: needMoreContext,
                isNewQuestion: isNewQuestion ?? true)
        }
    }
}
