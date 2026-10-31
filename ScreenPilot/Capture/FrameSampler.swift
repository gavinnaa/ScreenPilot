import CoreImage
import CoreMedia
import ImageIO
import ScreenCaptureKit
import ScreenPilotCore
import UniformTypeIdentifiers

/// All pixel buffers, timer state, and CIContext access are confined to `queue`.
/// Only immutable JPEG Data + luminance values cross into Swift concurrency.
final class FrameSampler: NSObject, SCStreamOutput, @unchecked Sendable {
    let queue = DispatchQueue(label: "ScreenPilot.frames", qos: .utility)
    let frames: AsyncStream<SampledFrame>
    private let continuation: AsyncStream<SampledFrame>.Continuation
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var latest: CVPixelBuffer?
    private var orientation: Int32 = 1
    private var timer: DispatchSourceTimer?
    private var allowed = false
    private var quality = 0.72
    private var interrupted = false
    var onInterruption: (@Sendable (Bool) -> Void)?

    override init() {
        let stream = AsyncStream<SampledFrame>.makeStream(bufferingPolicy: .bufferingNewest(1))
        frames = stream.stream; continuation = stream.continuation
        super.init()
    }

    func configure(_ settings: SessionSettings) {
        queue.async { [self] in
            quality = settings.jpegQuality
            timer?.cancel(); timer = nil
            guard settings.automaticAnalysis else { return }
            let source = DispatchSource.makeTimerSource(queue: queue)
            source.schedule(deadline: .now() + settings.samplingInterval,
                            repeating: settings.samplingInterval, leeway: .milliseconds(150))
            source.setEventHandler { [weak self] in
                guard let self, self.allowed else { return }
                autoreleasepool {
                    if let frame = try? self.makeFrame() { self.continuation.yield(frame) }
                }
            }
            timer = source; source.resume()
        }
    }

    func setAllowed(_ value: Bool) async {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                allowed = value
                if !value { latest = nil }
                continuation.resume()
            }
        }
    }

    func snapshot() async throws -> SampledFrame {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                let result: Result<SampledFrame, Error> = autoreleasepool { Result { try makeFrame() } }
                continuation.resume(with: result)
            }
        }
    }

    func shutdown() async {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                timer?.cancel(); timer = nil; allowed = false; latest = nil
                self.continuation.finish()
                continuation.resume()
            }
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                of type: SCStreamOutputType) {
        dispatchPrecondition(condition: .onQueue(queue))
        guard type == .screen, allowed, sampleBuffer.isValid else { return }
        let info = (CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                    as? [[SCStreamFrameInfo: Any]])?.first
        let status = (info?[.status] as? NSNumber).flatMap { SCFrameStatus(rawValue: $0.intValue) }
        if status == .blank || status == .suspended || status == .stopped {
            latest = nil
            if !interrupted { interrupted = true; onInterruption?(true) }
            return
        }
        guard status == nil || status == .complete || status == .started || status == .idle else { return }
        if let image = sampleBuffer.imageBuffer {
            latest = image
            orientation = (info?[.videoOrientation] as? NSNumber)?.int32Value ?? 1
            if interrupted { interrupted = false; onInterruption?(false) }
        }
    }

    private func makeFrame() throws -> SampledFrame {
        dispatchPrecondition(condition: .onQueue(queue))
        guard allowed, let latest else { throw CaptureError.noFrame }
        var image = CIImage(cvPixelBuffer: latest).oriented(forExifOrientation: orientation)
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { throw CaptureError.noFrame }
        let scale = min(1, 2048 / max(extent.width, extent.height))
        image = image.transformed(by: .init(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: .init(scaleX: scale, y: scale))
        guard let cg = context.createCGImage(image, from: image.extent,
                format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) else { throw CaptureError.noFrame }
        let fingerprint = try thumbnail(cg)
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw CaptureError.noFrame
        }
        CGImageDestinationAddImage(destination, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CaptureError.noFrame }
        let jpeg = output as Data
        guard jpeg.count <= 2_097_152 else { throw PilotError.oversizedImage }
        return SampledFrame(jpeg: jpeg, fingerprint: fingerprint)
    }

    private func thumbnail(_ image: CGImage) throws -> FrameFingerprint {
        // Exclude changing status / Dynamic Island and home indicator from comparison only.
        let rect = CGRect(x: 0, y: Double(image.height) * 0.12,
                          width: Double(image.width), height: Double(image.height) * 0.82)
        guard let crop = image.cropping(to: rect) else { throw CaptureError.noFrame }
        var bytes = [UInt8](repeating: 0, count: 32 * 32)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let canvas = CGContext(data: buffer.baseAddress, width: 32, height: 32,
                    bitsPerComponent: 8, bytesPerRow: 32, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return false }
            canvas.interpolationQuality = .low
            canvas.draw(crop, in: CGRect(x: 0, y: 0, width: 32, height: 32))
            return true
        }
        guard drawn else { throw CaptureError.noFrame }
        return FrameFingerprint(luminance: bytes)
    }
}

enum CaptureError: Error, LocalizedError {
    case unavailable, noFrame, noSession, foreground
    var errorDescription: String? {
        switch self {
        case .unavailable: "此设备的系统屏幕共享不可用。请检查设备限制，并使用 iOS 27 真机。"
        case .noFrame: "暂未收到有效屏幕画面。请稍等片刻，或重新授权全屏共享。"
        case .noSession: "共享会话已结束，请先打开 ScreenPilot 开始共享。"
        case .foreground: "请先切换到学习 App，再通过灵动岛点分析。"
        }
    }
}
