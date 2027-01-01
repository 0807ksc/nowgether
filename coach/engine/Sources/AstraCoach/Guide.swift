import Foundation
import CoreGraphics

public enum Guide {
    public static func tilt(x: Double, y: Double) -> Double? {
        guard hypot(x,y) > 0.35 else { return nil }
        return (atan2(x, -y) * 180 / .pi).remainder(dividingBy: 90)
    }

    public static func scale(_ span: CGFloat) -> CGFloat {
        guard span > 0, span < 0.22 || span > 0.65 else { return 1 }
        return min(2, max(0.5, (span < 0.22 ? 0.32 : 0.52) / span))
    }

    // Estimate two edges per scanline. Reject flat crops instead of inventing a silhouette.
    public static func outline(_ image: CGImage, box: CGRect) -> [CGPoint] {
        let pixels = box.applying(.init(scaleX: CGFloat(image.width), y: CGFloat(image.height)))
        guard let crop = image.cropping(to: pixels),
              let ctx = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8,
                                  bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0),
              let data = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: 64, height: 64))
        var left = [CGPoint](), right = [CGPoint]()
        for row in stride(from: 1, to: 63, by: 2) {
            func edge(_ columns: [Int]) -> Int? {
                columns.first { i in
                    let k = row * 64 + i
                    return abs(Int(data[k+1]) - Int(data[k-1])) > 20
                }
            }
            guard let a = edge(Array(1...31)), let b = edge(Array((32...62).reversed())), b-a >= 3 else { continue }
            left.append(CGPoint(x: CGFloat(a)/64, y: CGFloat(row)/64))
            right.append(CGPoint(x: CGFloat(b)/64, y: CGFloat(row)/64))
        }
        guard left.count >= 12 else { return [] }
        func smooth(_ edge: [CGPoint]) -> [CGPoint] {
            edge.indices.map { i in
                let sample = edge[max(0,i-2)...min(edge.count-1,i+2)].map { $0.x }.sorted()
                return CGPoint(x: sample[sample.count/2], y: edge[i].y)
            }
        }
        return smooth(left) + smooth(right).reversed()
    }

    public static func tapered(_ points: [CGPoint]) -> Bool {
        guard points.count >= 14 else { return false }
        func width(_ group: [CGPoint]) -> CGFloat {
            (group.map(\.x).max() ?? 0) - (group.map(\.x).min() ?? 0)
        }
        let top = width(points.filter { $0.y < 0.35 })
        let bottom = width(points.filter { $0.y > 0.65 })
        return top > 0 && bottom > 0.45 && top < bottom * 0.7
    }
}

extension Guide {
    /// Simplify the closed display contour once per detection, never the hit-test mask.
    public static func displayContour(_ points: [CGPoint]) -> [CGPoint] {
        guard points.count >= 3, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return [] }
        var loop = points
        let path = CGMutablePath()
        path.addLines(between: loop)
        let box = path.boundingBox
        let span = min(box.width, box.height)
        guard span > 0 else { return [] }
        if points.count > 14 {
            // Equal arc lengths keep densely sampled areas from dominating the smoothing.
            let ring = points + [points[0]]
            var distances: [CGFloat] = [0]
            for i in points.indices {
                let a = ring[i], b = ring[i+1]
                distances.append(distances[i] + hypot(b.x-a.x, b.y-a.y))
            }
            let count = 48
            let step = distances[points.count] / CGFloat(count)
            var edge = 0
            var samples = [CGPoint]()
            for i in 0..<count {
                let d = CGFloat(i) * step
                while edge+1 < points.count && distances[edge+1] <= d { edge += 1 }
                let t = (d-distances[edge]) / max(.ulpOfOne, distances[edge+1]-distances[edge])
                let a = ring[edge], b = ring[edge+1]
                samples.append(CGPoint(x: a.x+t*(b.x-a.x), y: a.y+t*(b.y-a.y)))
            }
            loop = samples.indices.map { i in
                var sum = CGPoint.zero
                for j in -3...3 {
                    let weight = CGFloat(4-abs(j))/16
                    let point = samples[(i+j+count)%count]
                    sum.x += point.x * weight
                    sum.y += point.y * weight
                }
                return sum
            }
        }
        let tolerance = span * 0.055
        // Remove the least visible bend first, including across the seam.
        while loop.count > 3 {
            var least = CGFloat.infinity
            var index = 0
            for i in loop.indices {
                let a = loop[(i+loop.count-1)%loop.count], b = loop[i], c = loop[(i+1)%loop.count]
                let dx = c.x-a.x, dy = c.y-a.y
                let length = hypot(dx,dy)
                let error = length == 0 ? 0 : abs(dx*(b.y-a.y)-dy*(b.x-a.x))/length
                if error < least { least = error; index = i }
            }
            if loop.count <= 14 && least > tolerance { break }
            loop.remove(at: index)
        }
        var area: CGFloat = 0
        for i in loop.indices {
            let a = loop[i], b = loop[(i+1)%loop.count]
            area += a.x*b.y - b.x*a.y
        }
        return abs(area) > box.width * box.height * 0.12 ? loop : []
    }
}
