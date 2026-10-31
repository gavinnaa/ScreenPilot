import Foundation
import CryptoKit

/// A 32 × 32 luminance thumbnail, with system status / home areas omitted by the caller.
/// This contains no text recognition and no local ML.
public struct FrameFingerprint: Sendable, Equatable {
    public let luminance: [UInt8]
    public init(luminance: [UInt8]) { self.luminance = luminance }
    public func distance(to other: Self) -> Double {
        guard !luminance.isEmpty, luminance.count == other.luminance.count else { return 1 }
        return zip(luminance, other.luminance).reduce(0.0) { $0 + Double(abs(Int($1.0) - Int($1.1))) }
            / Double(luminance.count * 255)
    }
}

public struct FrameChangeDetector: Sendable {
    public enum Decision: Sendable, Equatable { case moving, stable }
    private var previous: FrameFingerprint?
    private var stableCount = 0
    public let stabilityThreshold: Double
    public init(stabilityThreshold: Double = 0.006) { self.stabilityThreshold = stabilityThreshold }
    public mutating func observe(_ fingerprint: FrameFingerprint) -> Decision {
        defer { previous = fingerprint }
        guard let previous, previous.distance(to: fingerprint) <= stabilityThreshold else {
            stableCount = 0
            return .moving
        }
        stableCount += 1
        return stableCount >= 1 ? .stable : .moving
    }
    public mutating func reset() { previous = nil; stableCount = 0 }
}

public struct SampledFrame: Sendable {
    public let jpeg: Data
    public let digest: Data
    public let fingerprint: FrameFingerprint
    public let capturedAt: Date
    public init(jpeg: Data, fingerprint: FrameFingerprint, capturedAt: Date = .now) {
        self.jpeg = jpeg; self.digest = Data(SHA256.hash(data: jpeg))
        self.fingerprint = fingerprint; self.capturedAt = capturedAt
    }
}
