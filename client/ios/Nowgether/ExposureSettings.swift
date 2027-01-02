import Foundation

enum ExposureControl: CaseIterable {
    case iso, bias, shutter, aperture, wb

    var title: String {
        switch self {
        case .aperture: return "가상 조리개"
        case .wb: return "화이트 밸런스"
        case .iso: return "ISO"
        case .bias: return "밝기"
        case .shutter: return "셔터"
        }
    }

    func values(in limits: ExposureCapabilities) -> [Double] {
        switch self {
        case .aperture:
            return [1.2, 1.4, 1.6, 1.8, 2, 2.2, 2.5, 2.8, 3.2, 3.5, 4, 4.5, 5, 5.6, 6.3, 7.1, 8, 9, 10, 11, 13, 16]
        case .wb: return stride(from: 2500.0, through: 10000, by: 100).map { $0 }
        case .iso:
            guard let range = limits.iso, limits.shutterSeconds != nil else { return [] }
            return [25,32,40,50,64,80,100,125,160,200,250,320,400,500,640,800,1000,
                    1250,1600,2000,2500,3200,4000,5000,6400,8000,10000,12800,16000,20000,25600]
                .filter(range.contains)
        case .bias:
            guard let range = limits.biasEV else { return [] }
            return (-30...30).map { Double($0) / 10 }.filter(range.contains)
        case .shutter:
            guard let range = limits.shutterSeconds, limits.iso != nil else { return [] }
            let speeds: [Double] = [4,5,6,8,10,13,15,20,25,30,40,50,60,80,100,125,160,
                                    200,250,320,400,500,640,800,1000,1250,1600,2000,2500,
                                    3200,4000,5000,6400,8000]
            return speeds.map { 1 / $0 }.filter(range.contains)
        }
    }

    func label(_ value: Double) -> String {
        switch self {
        case .aperture: return String(format: "ƒ%.1f", value)
        case .wb: return String(format: "%.0fK", value)
        case .iso: return String(format: "%.0f", value)
        case .bias: return String(format: "%+.1f", value)
        case .shutter: return String(format: "1/%.0f", 1 / value)
        }
    }
}


struct MeteredExposure: Equatable {
    var iso: Double
    var seconds: Double
    var bias: Double
    var temperature: Double = 5500
    var nativeWB = false

    func value(for control: ExposureControl) -> Double {
        switch control {
        case .wb: return temperature
        case .iso: return iso
        case .shutter: return seconds
        case .bias: return bias
        // AUTO disables the simulated depth effect, equivalent to its zero-strength end.
        case .aperture: return 16
        }
    }
}

enum PhotoLook: String, CaseIterable, Codable {
    case natural = "자연"
    case warm = "따뜻한"
    case film = "필름"
}

struct ExposureSettings: Equatable {
    var look: PhotoLook = .natural
    var iso: Double?
    var seconds: Double?
    var bias: Double?
    var virtualAperture: Double?
    var whiteBalance: Double?

    // Keep the existing ƒ1.8 radius as the reference, extending the curve below it.
    static func blurStrength(_ aperture: Double) -> Double {
        max(0, log2(16 / max(1.2, aperture)) / log2(16 / 1.8))
    }

    // Hardware metering applies the bias unless both controls are locked.
    var digitalEV: Double {
        // Compress the optical two-stop-per-doubling curve to preserve highlights.
        let apertureEV = virtualAperture.map { 0.75 * log2(5.6 / $0) } ?? 0
        #if targetEnvironment(simulator)
        var value = (bias ?? 0) + apertureEV
        if let iso, let seconds, iso > 0, seconds > 0 {
            value += log2((iso / 100) * (seconds * 60))
        }
        return min(3, max(-3, value))
        #else
        let manualEV = iso != nil && seconds != nil ? (bias ?? 0) : 0
        return min(3, max(-3, manualEV + apertureEV))
        #endif
    }

    subscript(control: ExposureControl) -> Double? {
        get {
            switch control {
            case .aperture: return virtualAperture
            case .wb: return whiteBalance
            case .iso: return iso
            case .shutter: return seconds
            case .bias: return bias
            }
        }
        set {
            switch control {
            case .aperture: virtualAperture = newValue
            case .wb: whiteBalance = newValue
            case .iso: iso = newValue
            case .shutter: seconds = newValue
            case .bias: bias = newValue
            }
        }
    }

    var mode: String {
        if seconds != nil { return iso == nil ? "S" : "M" }
        if iso != nil { return "ISO 고정" }
        return virtualAperture == nil ? "AUTO" : "A"
    }

    enum Target: Equatable {
        case automatic(bias: Double)
        case manual(iso: Double, seconds: Double)
    }

    // The meter offset is relative to the active bias. Compensate the free
    // parameter only, keeping the user's fixed value and the device limits.
    func target(in limits: ExposureCapabilities, currentISO: Double, duration: Double,
                meterOffset: Double, activeBias: Double) -> Target? {
        if let bias, limits.biasEV?.contains(bias) != true { return nil }
        if iso == nil && seconds == nil { return .automatic(bias: bias ?? 0) }
        guard let isoRange = limits.iso, let timeRange = limits.shutterSeconds else { return nil }
        if let iso, !isoRange.contains(iso) { return nil }
        if let seconds, !timeRange.contains(seconds) { return nil }
        if let iso, let seconds { return .manual(iso: iso, seconds: seconds) }
        let adjustment = (bias ?? 0) - activeBias - meterOffset
        let product = currentISO * duration * exp2(adjustment)
        guard product.isFinite, product > 0 else { return nil }
        if let iso {
            let time = min(timeRange.upperBound, max(timeRange.lowerBound, product / iso))
            return .manual(iso: iso, seconds: time)
        }
        guard let seconds else { return nil }
        let sensitivity = min(isoRange.upperBound, max(isoRange.lowerBound, product / seconds))
        return .manual(iso: sensitivity, seconds: seconds)
    }
}

extension ExposureSettings {
    var needsCustomExposure: Bool { iso != nil || seconds != nil }

    // Sensor gain steps and EXIF rationals need not match a requested stop exactly.
    // A fifth of a stop is still smaller than one normal dial step.
    func matchesPhoto(iso actualISO: Double?, seconds actualTime: Double?) -> Bool? {
        var missing = false
        for (requested, actual) in [(iso, actualISO), (seconds, actualTime)] {
            guard let requested else { continue }
            guard let actual, actual.isFinite, actual > 0 else {
                missing = true
                continue
            }
            if abs(log2(actual / requested)) > 0.2 { return false }
        }
        return missing ? nil : true
    }
}
