import Foundation

public enum AnalysisPhase: String, Sendable {
    case ready, stabilizing, analyzing, waiting, retrying, paused, failed
}

public enum AnalysisEvent: Sendable {
    case phase(AnalysisPhase)
    case attempt(imageBytes: Int)
    case answer(VisionResponse, cached: Bool)
    case failure(PilotError)
}

/// Single in-flight request, one replaceable pending frame, bounded cache and session budget.
public actor AnalysisCoordinator {
    private let service: any VisionModelService
    private let automatic: Bool
    private let minimumSpacing: Double
    private let emit: @Sendable (AnalysisEvent) async -> Void
    private var detector = FrameChangeDetector()
    private var pending: SampledFrame?
    private var pendingManual = false
    private var latest: FrameFingerprint?
    private var latestDigest: Data?
    private var worker: Task<Void, Never>?
    private var workerID: UUID?
    private var enabled = true
    private var lastRequest: Date = .distantPast
    private var attempts = 0
    private var sentBytes = 0
    private var cache: [(Data, FrameFingerprint, VisionResponse)] = []
    private var summaries: [String] = []
    private var failureCooldown: Date = .distantPast

    public init(service: any VisionModelService, automatic: Bool, minimumSpacing: Double = 4,
                emit: @escaping @Sendable (AnalysisEvent) async -> Void) {
        self.service = service; self.automatic = automatic
        self.minimumSpacing = max(0, minimumSpacing); self.emit = emit
    }

    public func submit(_ frame: SampledFrame, manual: Bool = false) async {
        guard enabled else { return }
        if manual, Date.now < failureCooldown {
            await emit(.failure(.rateLimited(failureCooldown.timeIntervalSinceNow)))
            return
        }
        latest = frame.fingerprint
        latestDigest = frame.digest
        if !manual {
            guard automatic else { return }
            guard detector.observe(frame.fingerprint) == .stable else {
                pending = nil
                if worker == nil { await emit(.phase(.stabilizing)) }
                return
            }
            guard Date.now >= failureCooldown else { return }
        }
        // Ignore repeated taps while the same image is being processed.
        if let pending, pending.digest == frame.digest { return }
        pending = frame; pendingManual = manual
        guard worker == nil else { return }
        let id = UUID()
        workerID = id
        worker = Task { [weak self] in await self?.drain(id: id) }
    }

    public func setEnabled(_ value: Bool) async {
        guard value != enabled else { return }
        enabled = value
        if !value {
            worker?.cancel(); worker = nil; workerID = nil
            pending = nil; latest = nil; latestDigest = nil; detector.reset()
            await emit(.phase(.paused))
        } else { await emit(.phase(.ready)) }
    }

    public func stop() async {
        await setEnabled(false)
        cache.removeAll(); summaries.removeAll()
    }

    private func drain(id: UUID) async {
        defer { if workerID == id { worker = nil; workerID = nil } }
        while enabled, !Task.isCancelled, workerID == id, let frame = pending {
            let manual = pendingManual
            pending = nil
            // A manual tap never reuses a merely similar thumbnail (a changed digit matters).
            if let cached = cache.last(where: { manual ? $0.0 == frame.digest : $0.1.distance(to: frame.fingerprint) < 0.002 }) {
                var result = cached.2.result
                for index in result.questions.indices { result.questions[index].isNewQuestion = false }
                await emit(.answer(VisionResponse(result: result, usage: cached.2.usage), cached: true))
                continue
            }
            let wait = minimumSpacing - Date.now.timeIntervalSince(lastRequest)
            do {
                if wait > 0 {
                    await emit(.phase(.waiting))
                    try await Task.sleep(for: .seconds(wait))
                }
                try Task.checkCancellation()
                guard enabled, workerID == id else { return }
                // If another frame arrived while rate-limited, send the newest one only.
                if pending != nil { continue }
                guard Date.now.timeIntervalSince(frame.capturedAt) < 20 else { throw PilotError.staleFrame }
                var response: VisionResponse?
                for retry in 0...1 {
                    try Task.checkCancellation()
                    guard attempts < 120, sentBytes + frame.jpeg.count <= 50 * 1_048_576 else {
                        throw PilotError.sessionLimit
                    }
                    lastRequest = .now; attempts += 1; sentBytes += frame.jpeg.count
                    await emit(.attempt(imageBytes: frame.jpeg.count))
                    await emit(.phase(.analyzing))
                    do {
                        response = try await service.analyze(jpeg: frame.jpeg, previousSummaries: summaries)
                        break
                    } catch let error as PilotError {
                        guard retry == 0, let delay = error.retryDelay else { throw error }
                        await emit(.phase(.retrying))
                        try await Task.sleep(for: .seconds(max(minimumSpacing, delay)))
                        // Don't retry an obsolete screen after the user has requested a newer one.
                        if manual && latestDigest != frame.digest { break }
                        if let latest, latest.distance(to: frame.fingerprint) > 0.012 { break }
                    }
                }
                try Task.checkCancellation()
                guard enabled, workerID == id, let response else { continue }
                var result = response.result
                for index in result.questions.indices {
                    let summary = result.questions[index].questionSummary
                    // The model's isNewQuestion flag isn't authoritative.
                    result.questions[index].isNewQuestion = !summaries.contains(summary)
                    if !summaries.contains(summary) { summaries.append(summary) }
                }
                summaries = Array(summaries.suffix(32))
                let checked = VisionResponse(result: result, usage: response.usage)
                cache.append((frame.digest, frame.fingerprint, checked)); cache = Array(cache.suffix(12))
                // Usage must still be counted when the user switched questions during a request.
                if (manual && latestDigest != frame.digest) || (latest.map { $0.distance(to: frame.fingerprint) > 0.012 } ?? false) {
                    await emit(.answer(VisionResponse(result: AnalysisResult(hasQuestion: false, questions: [],
                        needMoreContext: false, message: "画面已改变，已忽略上一帧答案。"), usage: response.usage), cached: false))
                } else { await emit(.answer(checked, cached: false)) }
            } catch is CancellationError { return }
            catch {
                guard workerID == id, enabled else { return }
                let failure = error as? PilotError ?? .serviceUnavailable
                failureCooldown = .now.addingTimeInterval(failure.retryDelay ?? 15)
                await emit(.failure(failure))
                if failure.isFatal { enabled = false; pending = nil }
            }
        }
    }
}
