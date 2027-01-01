import XCTest
@testable import AstraCoach

final class SteadyShutterTests: XCTestCase {
    func testContinuousHoldAndOneShot() {
        var gate = SteadyShutter()
        for i in 0...31 {
            let step = gate.sample(at: Double(i)/10, point: .zero, settled: true, rotationRate: 0)
            XCTAssertEqual(step, i < 30 ? .countdown(3-i/10) : (i == 30 ? .fire : .cancel))
        }
    }

    func testMovementFocusGapAndLoss() {
        var gate = SteadyShutter()
        func tick(_ i: Int, _ x: Double = 0.5, _ ready: Bool = true, _ speed: Double = 0) -> SteadyShutter.Step {
            gate.sample(at: Double(i)/10, point: CGPoint(x:x,y:0.5), settled: ready, rotationRate: speed)
        }
        for i in 0..<29 { _ = tick(i) }
        XCTAssertEqual(tick(29,0.55),.countdown(3))
        XCTAssertEqual(tick(30,0.55,false),.waiting)
        XCTAssertEqual(tick(31,0.55,true,0.2),.waiting)
        XCTAssertEqual(tick(32),.countdown(3))
        XCTAssertEqual(tick(65),.countdown(3))
        XCTAssertEqual(gate.sample(at: 6.6, point: nil, settled: true, rotationRate: 0),.cancel)
        XCTAssertEqual(tick(67),.cancel)
    }
}
