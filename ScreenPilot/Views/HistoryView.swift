import SwiftUI

struct HistoryView: View {
    @Bindable var model: SessionModel
    var body: some View {
        NavigationStack {
            List {
                if let error = model.history.error { Text(error).foregroundStyle(.orange) }
                if model.history.items.isEmpty {
                    ContentUnavailableView("只留下值得回看的题", systemImage: "bookmark",
                        description: Text("分析结果不会自动保存。在助手页点「保留此题与解析」即可加入这里。"))
                }
                ForEach(model.history.items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        AnswerCard(question: item.question)
                        Text("\(item.provider) · \(item.model)").font(.caption).foregroundStyle(.secondary)
                        Text(item.savedAt, format: .dateTime.year().month().day().hour().minute())
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .onDelete { offsets in
                    let ids = Set(offsets.compactMap { model.history.items.indices.contains($0) ? model.history.items[$0].id : nil })
                    model.history.remove(ids)
                }
            }
            .navigationTitle("已保存")
            .toolbar { EditButton().disabled(model.history.items.isEmpty) }
        }
    }
}
