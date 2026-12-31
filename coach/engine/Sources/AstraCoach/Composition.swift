import Foundation
import Vision

/// Top-left coordinates, normalized to the visible viewfinder.
public struct Framing: Equatable, Sendable {
    public let name: String
    public let target: CGPoint

    public static func recommend(_ box: CGRect, tapered: Bool = false, structure: String? = nil) -> [Self] {
        guard !box.isEmpty, CGRect(x: 0, y: 0, width: 1, height: 1).contains(box) else { return [] }
        let x = box.midX < 0.5 ? 1.0 / 3 : 2.0 / 3
        let y = box.midY < 0.5 ? 1.0 / 3 : 2.0 / 3
        let large = max(box.width, box.height)
        var ranked: [(Self, Double)] = []
        func add(_ name: String, _ px: Double, _ py: Double, _ weight: Double) {
            guard min(px, 1 - px) >= box.width / 2, min(py, 1 - py) >= box.height / 2 else { return }
            let distance = hypot(px - box.midX, py - box.midY)
            ranked.append((Self(name: name, target: CGPoint(x: px, y: py)), weight - distance))
        }
        if tapered { add("원뿔", 0.5, 0.5, large * 0.6 + 0.14) }
        if let structure {
            add(structure, 0.5, 0.5, large * 0.6 + 0.18)
        } else {
            add("중앙", 0.5, 0.5, large * 0.6)
        }
        add("삼분할", x, y, 0.32 - large * 0.25)
        add("좌우 여백", x, 0.5, 0.16 + (box.height - box.width) * 0.4)
        add("상하 여백", 0.5, y, 0.16 + (box.width - box.height) * 0.4)
        ranked.sort { $0.1 > $1.1 }
        guard let best = ranked.first else { return [] }
        return ranked.filter { best.1 - $0.1 <= 0.16 }.prefix(3).map { $0.0 }
    }

    public func aligned(_ point: CGPoint, wasAligned: Bool) -> Bool {
        hypot(point.x - target.x, point.y - target.y) <= (wasAligned ? 0.065 : 0.04)
    }
}

public enum SubjectFinder {
    public static func candidates(_ image: CGImage) -> [CGRect] {
        let request = VNGenerateObjectnessBasedSaliencyImageRequest()
        #if targetEnvironment(simulator)
        request.usesCPUOnly = true
        #endif
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let regions = request.results?.first?.salientObjects ?? []
        let boxes = regions.map {
            let b = $0.boundingBox
            return CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height)
        }.filter { $0.width * $0.height > 0.008 && $0.width * $0.height < 0.75 }
        let details = contrast(image)
        if boxes.isEmpty { return details }
        // A coarse Vision box can span several objects. Prefer a contained, compact region.
        return boxes.flatMap { box -> [CGRect] in
            guard max(box.width, box.height) > 0.55 else { return [box] }
            let inside = details.filter { box.contains(CGPoint(x: $0.midX, y: $0.midY)) &&
                $0.width * $0.height > box.width * box.height * 0.08 }
            return inside.isEmpty ? [box] : inside
        }
    }

    public static func primary(_ boxes: [CGRect], salient: CGRect? = nil) -> CGRect? {
        let viewport = CGRect(x: 0, y: 0, width: 1, height: 1)
        func score(_ b: CGRect) -> Double {
            let edge = min(b.minX, b.minY, 1 - b.maxX, 1 - b.maxY)
            var overlap: CGFloat = 0
            if let salient {
                let shared = b.intersection(salient)
                if !shared.isNull {
                    let area = shared.width * shared.height
                    overlap = area / (b.width*b.height + salient.width*salient.height - area)
                }
            }
            return 0.32 * overlap + sqrt(b.width * b.height) - 0.32 * hypot(b.midX - 0.5, b.midY - 0.5)
                - (edge < 0.015 ? 0.22 : 0)
        }
        return boxes.compactMap { b -> CGRect? in
            let visible = b.intersection(viewport)
            guard !visible.isEmpty, visible.width * visible.height >= 0.65 * b.width * b.height else { return nil }
            return visible
        }.max { score($0) < score($1) }
    }

    // Fallback for unsupported Vision backends. Reject flat scenes and isolated noise.
    static func contrast(_ image: CGImage) -> [CGRect] {
        let n = 48
        guard let context = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8,
            bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return [] }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
        guard let p = context.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        let mean = (0..<n*n).reduce(0) { $0 + Int(p[$1]) } / (n*n)
        // Separating bright and dark components prevents outlines from joining their shadows.
        func components(_ sign: Int) -> [CGRect] {
            var strong = (0..<n*n).map { (Int(p[$0]) - mean) * sign >= 30 }
            var regions: [CGRect] = []
            for seed in strong.indices where strong[seed] {
                var stack = [seed], count = 0
                strong[seed] = false
                var rect = CGRect.null
                while let i = stack.popLast() {
                    count += 1
                    rect = rect.union(CGRect(x: i % n, y: i / n, width: 1, height: 1))
                    for j in [i-n, i+n, i-1, i+1] where strong.indices.contains(j) && strong[j] && abs(j % n - i % n) <= 1 {
                        strong[j] = false
                        stack.append(j)
                    }
                }
                guard count >= 26, rect.width >= 5, rect.height >= 4,
                      max(rect.width, rect.height) < 2.35 * min(rect.width, rect.height), rect.width * rect.height < 1152,
                      Double(count) > rect.width * rect.height * 0.28 else { continue }
                regions.append(rect.applying(CGAffineTransform(scaleX: 1.0/48, y: 1.0/48)))
            }
            return regions
        }
        return components(1) + components(-1)
    }
}

/// One tracker per subject. The input and output share the sensor's top-left coordinate system.
public final class SubjectTrack {
    private let sequence = VNSequenceRequestHandler()
    private let request: VNTrackObjectRequest
    private var previous: CGPoint

    public init(seed: CGPoint) {
        previous = seed
        let side: CGFloat = 0.12
        let box = CGRect(x: max(0, min(1 - side, seed.x - side / 2)),
                         y: max(0, min(1 - side, 1 - seed.y - side / 2)), width: side, height: side)
        request = VNTrackObjectRequest(detectedObjectObservation: VNDetectedObjectObservation(boundingBox: box))
        request.trackingLevel = .accurate
    }

    public func next(_ pixels: CVPixelBuffer) -> CGPoint? {
        do {
            try sequence.perform([request], on: pixels, orientation: .up)
        } catch { return nil }
        guard let observation = request.results?.first as? VNDetectedObjectObservation,
              observation.confidence >= 0.35 else { return nil }
        let point = CGPoint(x: observation.boundingBox.midX, y: 1 - observation.boundingBox.midY)
        guard hypot(point.x - previous.x, point.y - previous.y) < 0.30 else { return nil }
        request.inputObservation = observation
        previous = point
        return point
    }
}
