import Foundation

/// Presentation coordinates only. Does not change the tracker, camera focus or metering.
public struct GuideMotion {
    private var point: CGPoint
    private var time: Double?
    private var roll: Double?
    private var horizontal: Bool?
    private var sector: CGPoint?
    private var guiding = false

    public init(seed: CGPoint) { point = seed }

    public mutating func follow(_ next: CGPoint, at now: Double) -> CGPoint {
        let dt = now - (time ?? (now - 0.1))
        guard dt > 0 else { return point }
        time = now
        let dx = next.x - point.x, dy = next.y - point.y
        let distance = hypot(dx, dy)
        if dt > 0.45 || distance >= 48 { point = next }
        else if distance > 3 {
            let speed = min(1, (distance - 3) / 22)
            let tau = 0.19 - 0.145 * speed
            let weight = 1 - exp(-dt / tau)
            point.x += dx * weight
            point.y += dy * weight
        }
        return point
    }

    public mutating func level(_ value: Double?) -> Double? {
        guard let value else { roll = nil; return nil }
        let previous = roll ?? value
        let diff = value - previous
        var filtered = abs(diff) > 7 ? value : previous + diff * 0.34
        if abs(filtered) < (previous == 0 ? 1.2 : 0.6) { filtered = 0 }
        if filtered != 0 && abs(filtered - previous) < 0.25 { filtered = previous }
        roll = filtered
        return filtered
    }

    public mutating func useHorizontal(x: CGFloat, y: CGFloat) -> Bool {
        if horizontal == nil || abs(abs(x)-abs(y)) > 0.018 {
            horizontal = abs(x) > abs(y)
        }
        return horizontal == true
    }

    // Hold the chosen thirds intersection across small excursions around the midlines.
    public mutating func framingPoint(_ p: CGPoint) -> CGPoint {
        let previous = sector ?? p
        func axis(_ v: CGFloat, _ old: CGFloat) -> CGFloat {
            guard abs(v-0.5) < 0.025 else { return v }
            return old <= 0.5 ? min(v,0.5) : max(v,0.5001)
        }
        let q = CGPoint(x: axis(p.x,previous.x), y: axis(p.y,previous.y))
        sector = q
        let tx = q.x <= 0.5 ? 1.0/3 : 2.0/3
        let ty = q.y <= 0.5 ? 1.0/3 : 2.0/3
        let d = hypot(q.x-tx, q.y-ty)
        let threshold = guiding ? 0.07 : 0.09
        guiding = d >= threshold
        if !guiding { return CGPoint(x: tx,y: ty) }
        if d >= 0.08 { return q }
        return CGPoint(x: tx+(q.x-tx)*0.081/d, y: ty+(q.y-ty)*0.081/d)
    }
}
