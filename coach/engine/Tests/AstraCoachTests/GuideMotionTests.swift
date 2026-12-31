import XCTest
@testable import AstraCoach

final class GuideMotionTests: XCTestCase {
    func testJitterPanAndRetap() {
        let seed = CGPoint(x: 100, y: 200)
        var m = GuideMotion(seed: seed)
        for i in 1...20 {
            let input = CGPoint(x: 100 + (i.isMultiple(of: 2) ? 2 : -2), y: 201)
            XCTAssertEqual(m.follow(input, at: Double(i)/10),seed)
        }
        let pan = m.follow(CGPoint(x: 130,y: 200),at: 2.1)
        XCTAssertGreaterThan(pan.x,126)
        XCTAssertLessThan(pan.x,130)
        let jump = CGPoint(x: 300,y: 500)
        XCTAssertEqual(m.follow(jump, at: 2.2),jump)
        m = GuideMotion(seed: seed)
        XCTAssertEqual(m.follow(seed, at: 2.3),seed)
    }

    func testDirectionAndLevel() {
        var m = GuideMotion(seed: .zero)
        XCTAssertTrue(m.useHorizontal(x: 0.11,y: 0.1))
        XCTAssertTrue(m.useHorizontal(x: 0.1,y: 0.11))
        XCTAssertFalse(m.useHorizontal(x: 0.1,y: 0.14))
        XCTAssertEqual(m.level(0.1),0)
        XCTAssertEqual(m.level(-0.8),0)
        XCTAssertEqual(m.level(12),12)
        XCTAssertNil(m.level(nil))
        XCTAssertLessThanOrEqual(m.framingPoint(CGPoint(x: 0.49,y: 0.5)).x,0.5)
        XCTAssertLessThanOrEqual(m.framingPoint(CGPoint(x: 0.51,y: 0.5)).x,0.5)
        XCTAssertGreaterThan(m.framingPoint(CGPoint(x: 0.55,y: 0.5)).x,0.5)
    }
}
