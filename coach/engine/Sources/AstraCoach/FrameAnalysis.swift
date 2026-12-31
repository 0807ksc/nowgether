import Vision
import CoreGraphics

public struct FrameAnalysis {
    public let regions: [(CGRect, [CGPoint])]
    public let segmented: Bool
    public let salient: CGRect?
    private let luma: [UInt8]

    public init(_ image: CGImage) {
        var objects = [(CGRect, [CGPoint])]()
        if #available(iOS 17, macOS 14, *) {
            let request = VNGenerateForegroundInstanceMaskRequest()
            if (try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])) != nil,
               let mask = request.results?.first?.instanceMask {
                objects = Self.trace(mask)
            }
        }
        segmented = !objects.isEmpty
        let candidates = objects.count == 1 ? [] : SubjectFinder.candidates(image)
        salient = objects.count > 1 ? SubjectFinder.primary(candidates) : nil
        regions = segmented ? objects : candidates.map { ($0, Guide.outline(image, box: $0)) }
        var grid = [UInt8](repeating: 0, count: 64*64)
        grid.withUnsafeMutableBytes { bytes in
            guard let ctx = CGContext(data: bytes.baseAddress, width: 64, height: 64, bitsPerComponent: 8,
                bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0,y: 0,width: 64,height: 64))
        }
        luma = grid
    }

    /// Prefer the smallest silhouette under the finger, never a more salient neighbour.
    public static func hit(_ point: CGPoint, in regions: [(CGRect, [CGPoint])]) -> Int? {
        regions.indices.filter { index in
            let (box, points) = regions[index]
            guard !box.isEmpty, box.contains(point) else { return false }
            guard points.count >= 3 else { return true }
            let local = CGPoint(x: (point.x-box.minX)/box.width, y: (point.y-box.minY)/box.height)
            let path = CGMutablePath()
            path.addLines(between: points)
            path.closeSubpath()
            return path.contains(local)
        }.min { a,b in
            let x = regions[a].0, y = regions[b].0
            return x.width*x.height < y.width*y.height
        }
    }

    // Trace each label separately. Keep the largest closed outer loop, not holes or stray islands.
    static func trace(_ buffer: CVPixelBuffer) -> [(CGRect, [CGPoint])] {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent8,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return [] }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let data = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else { return [] }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let w = min(width, 192), h = min(height, 192), pitch = w + 1
        var labels = [UInt8](repeating: 0, count: (w+2)*(h+2))
        for y in 0..<h {
            for x in 0..<w { labels[(y+1)*(w+2)+x+1] = data[(y*height/h)*stride+x*width/w] }
        }
        var edges = [UInt8: [Int:Int]]()
        for y in 0..<h {
            for x in 0..<w {
                let i = (y+1)*(w+2)+x+1, a = y*pitch+x
                let id = labels[i]
                if id == 0 { continue }
                if labels[i-w-2] != id { edges[id, default: [:]][a] = a+1 }
                if labels[i+1] != id { edges[id, default: [:]][a+1] = a+pitch+1 }
                if labels[i+w+2] != id { edges[id, default: [:]][a+pitch+1] = a+pitch }
                if labels[i-1] != id { edges[id, default: [:]][a+pitch] = a }
            }
        }
        return edges.keys.sorted().compactMap { id in
            var next = edges[id]!, best = [CGPoint](), area = 0
            while let start = next.keys.first {
                var cursor = start, loop = [CGPoint](), sum = 0
                while let end = next.removeValue(forKey: cursor) {
                    let x = cursor%pitch, y = cursor/pitch
                    sum += x*(end/pitch) - y*(end%pitch)
                    loop.append(CGPoint(x: CGFloat(x)/CGFloat(w), y: CGFloat(y)/CGFloat(h)))
                    cursor = end
                    if cursor == start { break }
                }
                if cursor == start && sum > area { best = loop; area = sum }
            }
            guard area > w*h/100 else { return nil }
            let path = CGMutablePath()
            path.addLines(between: best)
            let box = path.boundingBox
            guard box.width*box.height < 0.85 else { return nil }
            let step = max(1, best.count/140)
            let points = Swift.stride(from: 0, to: best.count, by: step).map { i -> CGPoint in
                let a = best[(i+best.count-step)%best.count], b = best[i], c = best[(i+step)%best.count]
                return CGPoint(x: ((a.x+2*b.x+c.x)/4-box.minX)/box.width,
                               y: ((a.y+2*b.y+c.y)/4-box.minY)/box.height)
            }
            return (box, points)
        }
    }

    public func structure(origin: CGPoint, right: CGPoint, bottom: CGPoint) -> String? {
        var grid = [Int]()
        for y in 0..<32 {
            for x in 0..<32 {
                let u = (CGFloat(x)+0.5)/32, v = (CGFloat(y)+0.5)/32
                let px = origin.x + u*(right.x-origin.x) + v*(bottom.x-origin.x)
                let py = origin.y + u*(right.y-origin.y) + v*(bottom.y-origin.y)
                grid.append(Int(luma[min(63,max(0,Int(py*64)))*64+min(63,max(0,Int(px*64)))]))
            }
        }
        return Self.pattern(grid)
    }

    static func pattern(_ p: [Int]) -> String? {
        guard p.count == 1024 else { return nil }
        var error = 0, contrast = 0
        for y in 0..<32 {
            let row = y*32
            let mean = p[row..<row+32].reduce(0,+)/32
            for x in 0..<32 {
                error += abs(p[row+x]-p[row+31-x])
                contrast += abs(p[row+x]-mean)
            }
        }
        // Require two long, opposite edges converging near the centre.
        func ray(_ sign: Int) -> Bool {
            for slope in [0.35,0.55,0.75,0.95] {
                var hits = 0
                for d in 2...15 {
                    let x = (sign < 0 ? 15 : 16) + sign*Int(Double(d)*slope)
                    let i = (16+d)*32+x
                    if abs(p[i-1]-p[i+1]) > 42 { hits += 1 }
                }
                if hits >= 10 { return true }
            }
            return false
        }
        if ray(-1) && ray(1) { return "소실점" }
        // A continuous border on all four sides is stronger evidence than symmetry alone.
        func border(_ horizontal: Bool, _ high: Bool) -> Bool {
            for inset in 2...7 {
                let v = high ? 31-inset : inset
                var hits = 0
                for u in 6...25 {
                    let i = horizontal ? v*32+u : u*32+v
                    let delta = horizontal ? 32 : 1
                    if abs(p[i+delta]-p[i-delta]) > 46 { hits += 1 }
                }
                if hits >= 16 { return true }
            }
            return false
        }
        if border(true,false) && border(true,true) && border(false,false) && border(false,true) {
            return "프레임 속 프레임"
        }
        if contrast > 14000 && Double(error) < Double(contrast)*0.48 { return "좌우 대칭" }
        return nil
    }
}
