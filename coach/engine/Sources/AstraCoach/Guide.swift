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
