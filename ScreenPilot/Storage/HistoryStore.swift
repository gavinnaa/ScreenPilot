import Foundation
import Observation
import ScreenPilotCore

struct SavedQuestion: Codable, Identifiable, Sendable {
    let id: UUID
    let savedAt: Date
    let provider: String
    let model: String
    let question: QuestionAnswer
}

@MainActor @Observable
final class HistoryStore {
    private(set) var items: [SavedQuestion] = []
    private(set) var error: String?
    private let file: URL
    init() {
        let directory = URL.applicationSupportDirectory.appending(path: "ScreenPilot", directoryHint: .isDirectory)
        file = directory.appending(path: "saved-questions.json")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var excluded = directory
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try excluded.setResourceValues(values)
            if FileManager.default.fileExists(atPath: file.path) {
                items = Array(try JSONDecoder().decode([SavedQuestion].self, from: Data(contentsOf: file)).prefix(100))
            }
        } catch { self.error = "无法读取已保存的记录。" }
    }
    func save(_ question: QuestionAnswer, settings: SessionSettings) {
        let item = SavedQuestion(id: UUID(), savedAt: .now, provider: settings.provider.title,
                                model: settings.model, question: question)
        let next = Array(([item] + items).prefix(100))
        persist(next)
    }
    func remove(_ ids: Set<UUID>) { persist(items.filter { !ids.contains($0.id) }) }
    func clear() { persist([]) }
    private func persist(_ next: [SavedQuestion]) {
        do {
            let data = try JSONEncoder().encode(next)
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            items = next; error = nil
        } catch { self.error = "无法写入历史记录，原有记录保持不变。" }
    }
}
