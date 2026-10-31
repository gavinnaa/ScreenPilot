import Network

final class NetworkMonitor: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    init(changed: @escaping @Sendable (Bool) -> Void) {
        monitor.pathUpdateHandler = { path in changed(path.status == .satisfied) }
        monitor.start(queue: DispatchQueue(label: "ScreenPilot.network"))
    }
    deinit { monitor.cancel() }
}
