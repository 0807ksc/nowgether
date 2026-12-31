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
              let ctx = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8,
                                  bytesPerRow: 32, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0),
              let data = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: 32, height: 32))
        var left = [CGPoint](), right = [CGPoint]()
        for row in stride(from: 1, to: 31, by: 2) {
            func edge(_ columns: [Int]) -> Int? {
                columns.first { i in
                    let k = row * 32 + i
                    return abs(Int(data[k+1]) - Int(data[k-1])) > 20
                }
            }
            guard let a = edge(Array(1...15)), let b = edge(Array((16...30).reversed())), b-a >= 3 else { continue }
            left.append(CGPoint(x: CGFloat(a)/32, y: CGFloat(row)/32))
            right.append(CGPoint(x: CGFloat(b)/32, y: CGFloat(row)/32))
        }
        return left.count >= 7 ? left + right.reversed() : []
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
