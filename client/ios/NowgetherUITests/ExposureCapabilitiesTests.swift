import XCTest

final class ExposureCapabilitiesTests: XCTestCase {
    func testBoundaryValues() {
        let limits = ExposureCapabilities(customExposure: true, minISO: 25, maxISO: 1600,
                                          minSeconds: 0.001, maxSeconds: 1,
                                          minBias: -2, maxBias: 2, depthDelivery: false)
        XCTAssertEqual(limits.iso, 25...1600)
        XCTAssertEqual(limits.shutterSeconds, 0.001...1)
        XCTAssertEqual(limits.biasEV, -2...2)
        XCTAssertFalse(limits.supportsDepthDelivery)
    }

    func testAutomaticOnlyCanStillOfferBiasAndDepth() {
        let limits = ExposureCapabilities(customExposure: false, minISO: 25, maxISO: 1600,
                                          minSeconds: 0.001, maxSeconds: 1,
                                          minBias: -1, maxBias: 1, depthDelivery: true)
        XCTAssertNil(limits.iso)
        XCTAssertNil(limits.shutterSeconds)
        XCTAssertEqual(limits.biasEV, -1...1)
        XCTAssertTrue(limits.supportsDepthDelivery)
    }

    func testInvalidOrFixedRangesDoNotExposeControls() {
        let limits = ExposureCapabilities(customExposure: true, minISO: 400, maxISO: 100,
                                          minSeconds: .nan, maxSeconds: 1,
                                          minBias: 0, maxBias: 0, depthDelivery: false)
        XCTAssertNil(limits.iso)
        XCTAssertNil(limits.shutterSeconds)
        XCTAssertNil(limits.biasEV)
    }
}
