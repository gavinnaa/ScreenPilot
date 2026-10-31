import SwiftUI

@main
struct ScreenPilotApp: App {
    @State private var model = SessionModel.shared
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .task { await model.prepare(); await model.refreshResources() }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    Task { await model.sceneChanged(phase) }
                }
                .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
                    Task { await model.refreshResources() }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    Task { await model.stop(); model.notice = "系统内存紧张，已停止共享。" }
                }
        }
    }
}

struct RootView: View {
    @Bindable var model: SessionModel
    var body: some View {
        TabView {
            Tab("助手", systemImage: "viewfinder") { DashboardView(model: model) }
            Tab("已保存", systemImage: "bookmark") { HistoryView(model: model) }
            Tab("设置", systemImage: "gearshape") { SettingsView(model: model) }
        }
        .tint(.teal)
        .overlay {
            if model.protectedUI {
                ZStack {
                    Rectangle().fill(.regularMaterial).ignoresSafeArea()
                    Label("ScreenPilot", systemImage: "viewfinder").font(.title2.weight(.semibold))
                }
                .accessibilityHidden(true)
            }
        }
    }
}
