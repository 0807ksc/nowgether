import XCTest
import CoreImage
@testable import AstraCoach

final class DepthGridTests: XCTestCase {
    func testFocusPlaneAndOcclusion() throws {
        let grid = try XCTUnwrap(DepthGrid(width: 160,height: 120,limit: 80) { x,y in
            if x < 40 { return 2 }
            if x > 120 { return 0.25 }
            return y < 30 ? 0.7 : 1
        })
        let m = try XCTUnwrap(grid.mask(center: CGPoint(x: 0.5,y: 0.5)))
        XCTAssertEqual(m[58*80+22], 0)
        XCTAssertEqual(m[58*80+57], 0)
        XCTAssertGreaterThan(m[30*80+10], m[5*80+40])
        XCTAssertGreaterThan(m[30*80+70], m[5*80+40])
        XCTAssertGreaterThan(m[5*80+40], 0)
        let moved = try XCTUnwrap(grid.mask(center: CGPoint(x: 0.1,y: 0.5)))
        XCTAssertEqual(moved[30*80+10],0)
        XCTAssertGreaterThan(moved[30*80+40],0)
        let invalid = try XCTUnwrap(DepthGrid(width: 24,height: 32,limit: 16) { _,_ in .nan })
        XCTAssertNil(invalid.mask(center: .zero))
    }

    func testRenderedFocusPlane() throws {
        let grid = try XCTUnwrap(DepthGrid(width: 256,height: 192,limit: 128) { _,y in
            y < 64 ? 2 : (y < 128 ? 1 : 0.15)
        })
        let bounds = CGRect(x: 0,y: 0,width: 256,height: 192)
        let pattern = try XCTUnwrap(CIFilter(name: "CICheckerboardGenerator", parameters: [
            "inputWidth": 4.0, "inputSharpness": 1.0])?.outputImage?.cropped(to: bounds))
        let ctx = CIContext(options: [.useSoftwareRenderer: true])
        func contrast(_ center: CGPoint, _ x: Int, _ y: Int) -> Int {
            let output = grid.blur(pattern, center: center, radius: 12)
            var pixels = [UInt8](repeating: 0, count: 32*32*4)
            ctx.render(output, toBitmap: &pixels, rowBytes: 128, bounds: CGRect(x: x,y: y,width: 32,height: 32),
                       format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            let red = stride(from: 0,to: pixels.count,by: 4).map { Int(pixels[$0]) }
            return red.max()! - red.min()!
        }
        let focus = CGPoint(x: 0.1,y: 0.5)
        let left = contrast(focus, 10,80)
        XCTAssertGreaterThan(left, 100)
        XCTAssertEqual(contrast(focus, 210,80),left,accuracy: 4)
        XCTAssertLessThan(contrast(focus, 10,16),left/2)
        XCTAssertLessThan(contrast(focus, 10,144),left/2)
        // Top-left sensor coordinates must map to the top of the CI image.
        XCTAssertEqual(contrast(CGPoint(x: 0.1,y: 0.1),10,144),left,accuracy: 4)
    }
}

extension DepthGridTests {
    func testLiveSamplingKeepsPlanesAndPhotoResolution() throws {
        var buffer: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferCreate(nil, 640, 480, kCVPixelFormatType_DisparityFloat32,
                                           nil, &buffer), kCVReturnSuccess)
        let pixels = try XCTUnwrap(buffer)
        CVPixelBufferLockBaseAddress(pixels, [])
        let data = try XCTUnwrap(CVPixelBufferGetBaseAddress(pixels)).assumingMemoryBound(to: Float.self)
        let stride = CVPixelBufferGetBytesPerRow(pixels) / MemoryLayout<Float>.stride
        for y in 0..<480 {
            for x in 0..<640 { data[y*stride+x] = y < 240 ? 1 : 2 }
        }
        CVPixelBufferUnlockBaseAddress(pixels, [])
        let live = try XCTUnwrap(DepthGrid(pixels, limit: 128, preview: true))
        XCTAssertEqual([live.width,live.height], [128,96])
        let mask = try XCTUnwrap(live.mask(center: CGPoint(x: 0.5, y: 0.25)))
        XCTAssertEqual(mask.first, 0)
        XCTAssertEqual(mask.last, 255)
        let photo = try XCTUnwrap(DepthGrid(pixels, limit: 256))
        XCTAssertEqual([photo.width,photo.height], [256,192])
    }
}
