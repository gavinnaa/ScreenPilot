import Foundation
@preconcurrency import ScreenCaptureKit

@MainActor
final class ScreenCaptureController: NSObject {
    private let picker = SCContentSharingPicker.shared
    private var stream: SCStream?
    private var sampler: FrameSampler?
    private var acceptingSelection = false
    private var selectionID = UUID()
    var onStarted: (@MainActor () -> Void)?
    var onStopped: (@MainActor (String?) -> Void)?
    var isCapturing: Bool { stream?.isCapturing == true }

    override init() {
        super.init()
        picker.add(self)
    }

    func requestSharing(sampler: FrameSampler) throws {
        guard picker.isAvailable else { throw CaptureError.unavailable }
        self.sampler = sampler
        acceptingSelection = true; selectionID = UUID()
        var config = SCContentSharingPickerConfiguration()
        config.showsMicrophoneControl = false
        config.showsCameraControl = false
        picker.defaultConfiguration = config
        picker.isActive = true
        // iOS full-display picker; macOS-only allowedPickerModes must not be used.
        picker.present()
    }

    func stop() async {
        acceptingSelection = false; selectionID = UUID()
        let current = stream; stream = nil
        picker.isActive = false
        if let current { try? await current.stopCapture() }
        sampler = nil
    }

    private func selected(_ filter: SCContentFilter) async {
        guard acceptingSelection, let sampler else { return }
        let id = selectionID
        acceptingSelection = false
        let config = SCStreamConfiguration()
        config.capturesAudio = false
        // Keep native aspect ratio; do not use unavailable macOS throttling APIs.
        let scale = CGFloat(filter.pointPixelScale)
        let size = filter.contentRect.size
        if size.width > 0, size.height > 0 {
            let ratio = min(1, 2048 / max(size.width * scale, size.height * scale))
            config.width = max(2, Int(size.width * scale * ratio) / 2 * 2)
            config.height = max(2, Int(size.height * scale * ratio) / 2 * 2)
        }
        let newStream = SCStream(filter: filter, configuration: config, delegate: self)
        stream = newStream
        do {
            try newStream.addStreamOutput(sampler, type: .screen, sampleHandlerQueue: sampler.queue)
            try await newStream.startCapture()
            guard selectionID == id, stream === newStream else {
                try? await newStream.stopCapture(); return
            }
            onStarted?()
        } catch {
            guard selectionID == id else { return }
            stream = nil; picker.isActive = false
            onStopped?("屏幕共享启动失败，请重新授权。")
        }
    }
}

extension ScreenCaptureController: SCContentSharingPickerObserver, SCStreamDelegate {
    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor [weak self] in
            guard let self, acceptingSelection else { return }
            acceptingSelection = false; self.picker.isActive = false
            onStopped?(nil)
        }
    }
    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter,
                              for stream: SCStream?) {
        let selection = CaptureCallbackObjects(filter: filter, stream: nil)
        Task { @MainActor [weak self] in
            guard let filter = selection.filter else { return }
            await self?.selected(filter)
        }
    }
    nonisolated func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        Task { @MainActor [weak self] in
            guard let self, acceptingSelection else { return }
            acceptingSelection = false; picker.isActive = false
            onStopped?("无法打开系统屏幕共享面板。")
        }
    }
    nonisolated func stream(_ stream: SCStream, didStopWithError error: any Error) {
        let stopped = CaptureCallbackObjects(filter: nil, stream: stream)
        Task { @MainActor [weak self] in
            guard let self, self.stream === stopped.stream else { return }
            self.stream = nil; picker.isActive = false
            onStopped?("系统已终止屏幕共享。可能是撤销授权、设备锁定或资源限制。")
        }
    }
}

/// Immutable callback references are only dereferenced on MainActor after this handoff.
private struct CaptureCallbackObjects: @unchecked Sendable {
    let filter: SCContentFilter?
    let stream: SCStream?
}
