import XCTest

final class ExposureCapabilitiesTests: XCTestCase {
    func testWideApertureSteps() {
        XCTAssertEqual(ExposureSettings.blurStrength(1.8), 1)
        XCTAssertEqual(ExposureSettings.blurStrength(16), 0)
        var settings = ExposureSettings()
        for (wide, narrow) in [(1.2, 1.4), (1.4, 1.6), (1.6, 1.8)] {
            XCTAssertGreaterThan(ExposureSettings.blurStrength(wide), ExposureSettings.blurStrength(narrow))
            settings.virtualAperture = wide
            let ev = settings.digitalEV
            settings.virtualAperture = narrow
            XCTAssertGreaterThan(ev, settings.digitalEV)
        }
    }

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

final class ExposureSettingsTests: XCTestCase {
    let limits = ExposureCapabilities(customExposure: true, minISO: 50, maxISO: 800,
                                      minSeconds: 0.001, maxSeconds: 0.25,
                                      minBias: -2, maxBias: 2, depthDelivery: false)

    func target(_ value: ExposureSettings, offset: Double = 0) -> ExposureSettings.Target? {
        value.target(in: limits, currentISO: 100, duration: 0.01, meterOffset: offset, activeBias: 0)
    }

    func testIndependentLocksAndReset() {
        var value = ExposureSettings()
        XCTAssertEqual(target(value), .automatic(bias: 0))
        value[.iso] = 200
        XCTAssertEqual(target(value), .manual(iso: 200, seconds: 0.005))
        value[.shutter] = 0.01
        XCTAssertEqual(value.mode, "M")
        XCTAssertEqual(target(value, offset: 4), .manual(iso: 200, seconds: 0.01))
        value[.iso] = nil
        XCTAssertEqual(value.mode, "S")
        XCTAssertEqual(target(value, offset: -1), .manual(iso: 200, seconds: 0.01))
        value[.bias] = 1
        XCTAssertEqual(target(value), .manual(iso: 200, seconds: 0.01))
        value[.shutter] = nil
        XCTAssertEqual(target(value), .automatic(bias: 1))
        value = ExposureSettings()
        XCTAssertEqual(value.mode, "AUTO")
        XCTAssertEqual(target(value), .automatic(bias: 0))
    }

    func testBoundaryAndUnsupportedValues() {
        XCTAssertEqual(target(.init(iso: 800), offset: 5), .manual(iso: 800, seconds: 0.001))
        XCTAssertEqual(target(.init(seconds: 0.001)), .manual(iso: 800, seconds: 0.001))
        XCTAssertNil(target(.init(iso: 900)))
        XCTAssertNil(target(.init(seconds: .nan)))
        XCTAssertNil(target(.init(bias: 3)))
        XCTAssertNil(target(.init(seconds: 0.01), offset: .nan))
        XCTAssertEqual(ExposureControl.shutter.values(in: limits).last, 0.001)
        XCTAssertEqual(ExposureControl.iso.values(in: limits).first, 50)
        XCTAssertEqual(ExposureControl.bias.values(in: limits).last, 2)
    }
}

extension ExposureSettingsTests {
    func testSavedExposureChecksOnlyLocksAndDistinguishesMissingExif() {
        let automatic = ExposureSettings(bias: 0.7)
        XCTAssertFalse(automatic.needsCustomExposure)
        let fixed = ExposureSettings(iso: 200, seconds: 1.0 / 125)
        XCTAssertTrue(fixed.needsCustomExposure)
        XCTAssertEqual(fixed.matchesPhoto(iso: 198, seconds: 0.0081), true)
        XCTAssertEqual(fixed.matchesPhoto(iso: 100, seconds: 0.008), false)
        XCTAssertEqual(fixed.matchesPhoto(iso: 200, seconds: 0.016), false)
        XCTAssertNil(fixed.matchesPhoto(iso: 200, seconds: nil))
        XCTAssertEqual(ExposureSettings(iso: 200).matchesPhoto(iso: 200, seconds: nil), true)
        XCTAssertEqual(ExposureSettings(seconds: 0.01).matchesPhoto(iso: nil, seconds: 0.01), true)
    }
}
