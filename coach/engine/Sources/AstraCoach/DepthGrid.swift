import Foundation
import CoreVideo
import CoreImage

/// Sensor raster, top row first. Input samples are inverse distance (disparity).
public struct DepthGrid: Sendable {
    public let width: Int
    public let height: Int
    private let samples: [Float]

    public init?(_ buffer: CVPixelBuffer, limit: Int, preview: Bool = false) {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_DisparityFloat32,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let data = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: Float.self) else { return nil }
        let stride = CVPixelBufferGetBytesPerRow(buffer)/MemoryLayout<Float>.stride
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        // Bound live work independently of sensor resolution. Photos keep the full tile median.
        if preview && min(w,h,limit) >= 3 {
            let scale = min(1, Double(limit)/Double(max(w,h)))
            let nx = max(1,Int((Double(w)*scale).rounded()))
            let ny = max(1,Int((Double(h)*scale).rounded()))
            // AVCaptureDepthDataOutput already filters the live map.
            var values = [Float](repeating: 0, count: nx * ny)
            for y in 0..<ny {
                let row = ((2*y+1)*h/(2*ny))*stride
                for x in 0..<nx {
                    let d = data[row + (2*x+1)*w/(2*nx)]
                    if d.isFinite && d > 0 { values[y*nx+x] = d }
                }
            }
            self.init(liveWidth: nx, height: ny, values: values)
            return
        }
        self.init(width: w, height: h, limit: limit) {
            data[$1*stride+$0]
        }
    }

    private init(liveWidth: Int, height: Int, values: [Float]) {
        width = liveWidth
        self.height = height
        samples = values
    }

    public init?(width w: Int, height h: Int, limit: Int, sample: (Int,Int) -> Float) {
        guard min(w,h,limit) >= 3 else { return nil }
        let scale = min(1, Double(limit)/Double(max(w,h)))
        let nx = max(1,Int((Double(w)*scale).rounded()))
        let ny = max(1,Int((Double(h)*scale).rounded()))
        width = nx
        height = ny
        var raw = [Float](repeating: 0, count: nx*ny)
        var values = [Float]()
        for y in 0..<ny {
            for x in 0..<nx {
                values.removeAll(keepingCapacity: true)
                for j in (y*h/ny)..<((y+1)*h/ny) {
                    for i in (x*w/nx)..<((x+1)*w/nx) {
                        let d = sample(i,j)
                        if d.isFinite && d > 0 { values.append(d) }
                    }
                }
                if !values.isEmpty {
                    values.sort()
                    raw[y*nx+x] = values[values.count/2]
                }
            }
        }
        // Do not average foreground with background. Fill tiny gaps from local neighbours.
        var result = raw
        for y in 0..<ny {
            for x in 0..<nx {
                let i = y*nx+x, center = raw[i]
                var total = center*2, weight: Float = 2
                values.removeAll(keepingCapacity: true)
                for row in max(0,y-1)...min(ny-1,y+1) {
                    for col in max(0,x-1)...min(nx-1,x+1) {
                        let d = raw[row*nx+col]
                        if d <= 0 { continue }
                        if center == 0 { values.append(d); continue }
                        let diff = (d-center)/(center*0.06)
                        let k = 1/(1+diff*diff)
                        total += k*d
                        weight += k
                    }
                }
                if center > 0 { result[i] = total/weight }
                else if values.count >= 4 {
                    values.sort()
                    result[i] = values[values.count/2]
                }
            }
        }
        samples = result
    }

    public func mask(center: CGPoint) -> [UInt8]? {
        guard center.x.isFinite, center.y.isFinite else { return nil }
        let x = Int(min(1,max(0,center.x))*CGFloat(width-1)+0.5)
        let y = Int(min(1,max(0,center.y))*CGFloat(height-1)+0.5)
        let focus = samples[y*width+x]
        guard focus > 0 else { return nil }
        return samples.map { d in
            guard d > 0 else { return 0 }
            let delta = abs(d-focus)/focus
            let t = min(1,max(0,(delta-0.04)/0.85))
            return UInt8((255*t*t*(3-2*t)).rounded())
        }
    }
}

extension DepthGrid {
    public func blur(_ image: CIImage, center: CGPoint, radius: CGFloat) -> CIImage {
        let bounds = image.extent
        guard radius > 0, let bytes = mask(center: center),
              let provider = CGDataProvider(data: Data(bytes) as CFData),
              let raster = CGImage(width: width, height: height, bitsPerComponent: 8,
                  bitsPerPixel: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                  bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider, decode: nil,
                  shouldInterpolate: true, intent: .defaultIntent) else { return image }
        let transform = CGAffineTransform(translationX: bounds.minX, y: bounds.minY)
            .scaledBy(x: bounds.width/CGFloat(width), y: bounds.height/CGFloat(height))
        let mask = CIImage(cgImage: raster, options: [.colorSpace: NSNull()])
            .clampedToExtent().transformed(by: transform).cropped(to: bounds)
        return image.clampedToExtent().applyingFilter("CIMaskedVariableBlur",
            parameters: ["inputMask": mask, kCIInputRadiusKey: radius]).cropped(to: bounds)
    }
}
