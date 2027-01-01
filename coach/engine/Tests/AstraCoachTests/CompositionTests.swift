import CoreImage
import XCTest
@testable import AstraCoach

final class CompositionTests: XCTestCase {
    func testRetapSelectsOnlyTheHitSubject() {
        let triangle = [CGPoint(x: 0,y: 1),CGPoint(x: 0.5,y: 0),CGPoint(x: 1,y: 1)]
        let regions: [(CGRect,[CGPoint])] = [
            (CGRect(x: 0,y: 0,width: 0.5,height: 1), triangle),
            (CGRect(x: 0.6,y: 0,width: 0.4,height: 1), []),
            (CGRect(x: 0.7,y: 0.4,width: 0.1,height: 0.2), [])]
        XCTAssertEqual(FrameAnalysis.hit(CGPoint(x: 0.25,y: 0.6), in: regions),0)
        XCTAssertEqual(FrameAnalysis.hit(CGPoint(x: 0.9,y: 0.5), in: regions),1)
        XCTAssertEqual(FrameAnalysis.hit(CGPoint(x: 0.75,y: 0.5), in: regions),2)
        XCTAssertNil(FrameAnalysis.hit(CGPoint(x: 0.05,y: 0.1), in: regions))
        XCTAssertNil(FrameAnalysis.hit(CGPoint(x: 0.55,y: 0.4), in: regions))
    }

    func testSceneStructure() {
        var grid = [Int](repeating: 40, count: 1024)
        XCTAssertNil(FrameAnalysis.pattern(grid))
        var framed = grid
        for y in 5...26 {
            for x in 5...26 { framed[y*32+x] = 180 }
        }
        XCTAssertEqual(FrameAnalysis.pattern(framed), "프레임 속 프레임")
        for i in grid.indices where (8...23).contains(i%32) { grid[i] = 180 }
        XCTAssertEqual(FrameAnalysis.pattern(grid), "좌우 대칭")
        for d in 2...15 {
            let dx = Int(Double(d)*0.75)
            for x in (15-dx)...(16+dx) { grid[(16+d)*32+x] = 255 }
        }
        XCTAssertEqual(FrameAnalysis.pattern(grid), "소실점")
        let box = CGRect(x: 0.38,y: 0.38,width: 0.24,height: 0.24)
        XCTAssertEqual(Framing.recommend(box, structure: FrameAnalysis.pattern(grid)).first?.name, "소실점")
    }

    func testMaskSeparation() throws {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_OneComponent8, nil, &buffer)
        let mask = try XCTUnwrap(buffer)
        CVPixelBufferLockBaseAddress(mask, [])
        let bytes = try XCTUnwrap(CVPixelBufferGetBaseAddress(mask)).assumingMemoryBound(to: UInt8.self)
        for y in 0..<64 {
            for x in 0..<64 {
                let inside = (8..<56).contains(y) && (8..<56).contains(x)
                bytes[y*CVPixelBufferGetBytesPerRow(mask)+x] = inside ? (x < 32 ? 1 : 2) : 0
            }
        }
        CVPixelBufferUnlockBaseAddress(mask, [])
        let regions = FrameAnalysis.trace(mask)
        XCTAssertEqual(regions.count, 2)
        XCTAssertEqual(regions.first?.0.maxX, 0.5)
        XCTAssertEqual(regions.last?.0.minX, 0.5)
    }

    func testGuide() throws {
        XCTAssertNil(Guide.tilt(x: 0, y: 0))
        XCTAssertEqual(Guide.tilt(x: 1, y: 0), 0)
        XCTAssertEqual(Guide.scale(0.1), 2)
        XCTAssertEqual(Guide.scale(0.4), 1)
        XCTAssertLessThan(Guide.scale(0.8), 1)
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8,
            bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
        let box = CGRect(x: 0, y: 0, width: 1, height: 1)
        XCTAssertTrue(Guide.outline(try XCTUnwrap(ctx.makeImage()), box: box).isEmpty)
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.move(to: CGPoint(x: 32, y: 64))
        ctx.addLine(to: CGPoint(x: 4, y: 0))
        ctx.addLine(to: CGPoint(x: 60, y: 0))
        ctx.fillPath()
        XCTAssertTrue(Guide.tapered(Guide.outline(try XCTUnwrap(ctx.makeImage()), box: box)))
        XCTAssertEqual(Framing.recommend(box, tapered: true).first?.name, "원뿔")
    }

    func testLargeSubjectAndClipping() {
        XCTAssertEqual(Framing.recommend(CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)).map(\.name), ["중앙"])
        XCTAssertNil(SubjectFinder.primary([CGRect(x: -0.4, y: 0, width: 0.5, height: 0.5)]))
    }

    func testOptionsAndAlignment() throws {
        let options = Framing.recommend(CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2))
        XCTAssertGreaterThan(options.count, 1)
        let first = try XCTUnwrap(options.first)
        let p = CGPoint(x: first.target.x + 0.05, y: first.target.y)
        XCTAssertFalse(first.aligned(p, wasAligned: false))
        XCTAssertTrue(first.aligned(p, wasAligned: true))
        let ranked = Framing.recommend(CGRect(x: 0.18, y: 0.15, width: 0.2, height: 0.2))
        XCTAssertEqual(ranked.first?.name, "삼분할")
        XCTAssertTrue(ranked.contains { $0.name == "중앙" })
    }

    func testContrastRejectsBlankAndFollowsSubject() throws {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 96, height: 96, bitsPerComponent: 8,
            bytesPerRow: 96, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
        for x in [12, 50] {
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 96, height: 96))
            XCTAssertTrue(SubjectFinder.contrast(try XCTUnwrap(ctx.makeImage())).isEmpty)
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(CGRect(x: x, y: 50, width: 24, height: 24))
            let box = try XCTUnwrap(SubjectFinder.contrast(try XCTUnwrap(ctx.makeImage())).first)
            XCTAssertEqual(box.midX, Double(x + 12) / 96, accuracy: 0.03)
            XCTAssertEqual(box.midY, 34.0 / 96, accuracy: 0.03)
        }
    }
}

#if os(macOS)
extension CompositionTests {
    func testCameraFixtureMotion() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let url = root.appendingPathComponent("client/ios/SimulatorPreview/cafe.png")
        let source = try XCTUnwrap(CIImage(contentsOf: url))
        let image = source.transformed(by: CGAffineTransform(scaleX: 288 / source.extent.width, y: 384 / source.extent.height))
        let ctx = CIContext()
        let first = try XCTUnwrap(ctx.createCGImage(image, from: image.extent))
        let scene = FrameAnalysis(first)
        print("Scene fixture", scene.segmented, scene.regions.map { $0.0 })
        let selected = try XCTUnwrap(SubjectFinder.primary(scene.regions.map { $0.0 }, salient: scene.salient))
        XCTAssertEqual(selected.midX, 0.32, accuracy: 0.09)
        XCTAssertEqual(selected.midY, 0.43, accuracy: 0.09)
        let start = ProcessInfo.processInfo.systemUptime
        let box = try XCTUnwrap(SubjectFinder.primary(SubjectFinder.candidates(first)))
        let seed = CGPoint(x: box.midX, y: box.midY)
        XCTAssertEqual(seed.x, 0.32, accuracy: 0.09)
        XCTAssertEqual(seed.y, 0.43, accuracy: 0.09)
        let track = SubjectTrack(seed: seed)
        let detection = ProcessInfo.processInfo.systemUptime - start
        var timings = [Double]()
        for frame in 0..<12 {
            var buffer: CVPixelBuffer?
            let attrs = [kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: String]] as CFDictionary
            XCTAssertEqual(CVPixelBufferCreate(nil, 288, 384, kCVPixelFormatType_32BGRA, attrs, &buffer), kCVReturnSuccess)
            let pixels = try XCTUnwrap(buffer)
            let dx = CGFloat(frame * 3), dy = CGFloat(frame * 2)
            ctx.render(image.transformed(by: CGAffineTransform(translationX: dx, y: dy)), to: pixels)
            let now = ProcessInfo.processInfo.systemUptime
            let result = try XCTUnwrap(track.next(pixels))
            timings.append((ProcessInfo.processInfo.systemUptime - now) * 1000)
            XCTAssertEqual(result.x, seed.x + dx / 288, accuracy: 0.03)
            XCTAssertEqual(result.y, seed.y - dy / 384, accuracy: 0.03)
        }
        print("Fixture detection ms", detection * 1000, "tracking median ms", timings.sorted()[6])
    }
}
#endif

extension CompositionTests {
    func testDisplayContourPreservesNotchAndRejectsMissingEdges() {
        let shape = [CGPoint.zero, CGPoint(x: 50,y: 1), CGPoint(x: 100,y: 0),
                     CGPoint(x: 100,y: 100), CGPoint(x: 50,y: 55), CGPoint(x: 0,y: 100)]
        let display = Guide.displayContour(shape)
        XCTAssertEqual(display.count, 5)
        XCTAssertTrue(display.contains(shape[4]))
        XCTAssertFalse(display.contains(shape[1]))
        XCTAssertTrue(Guide.displayContour([]).isEmpty)
        XCTAssertTrue(Guide.displayContour([.zero, CGPoint(x:1,y:1), CGPoint(x:2,y:2)]).isEmpty)
        let circle = (0..<120).map { i -> CGPoint in
            let angle = Double(i) * .pi / 60
            return CGPoint(x: cos(angle), y: sin(angle))
        }
        XCTAssertTrue((5...14).contains(Guide.displayContour(circle).count))
    }
}
