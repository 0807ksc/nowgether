import Foundation

/// Only fresh, consecutive samples can advance the shutter. Coordinates are normalized.
public struct SteadyShutter {
    public enum Step: Equatable { case waiting, countdown(Int), fire, cancel }
    private var start: Double?
    private var last: Double?
    private var anchor = CGPoint.zero
    private var finished = false

    public init() {}

    public mutating func sample(at now: Double, point: CGPoint?, settled: Bool, rotationRate: Double) -> Step {
        guard !finished else { return .cancel }
        guard let point, (0...1).contains(point.x), (0...1).contains(point.y) else {
            finished = true
            return .cancel
        }
        if let last, now <= last || now-last > 0.35 { start = nil }
        last = now
        guard settled, abs(rotationRate) < 0.12 else {
            start = nil
            return .waiting
        }
        if start == nil || hypot(point.x-anchor.x, point.y-anchor.y) > 0.018 {
            anchor = point
            start = now
        }
        let elapsed = now - (start ?? now)
        if elapsed >= 3 {
            finished = true
            return .fire
        }
        return .countdown(3 - Int(elapsed))
    }
}
