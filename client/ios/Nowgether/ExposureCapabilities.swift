import AVFoundation

/// A snapshot for the currently configured lens and photo output.
struct ExposureCapabilities {
    let iso: ClosedRange<Double>?
    let shutterSeconds: ClosedRange<Double>?
    let biasEV: ClosedRange<Double>?
    let supportsDepthDelivery: Bool

    init(customExposure: Bool, minISO: Double, maxISO: Double,
         minSeconds: Double, maxSeconds: Double,
         minBias: Double, maxBias: Double, depthDelivery: Bool) {
        iso = customExposure && minISO > 0 ? Self.range(minISO, maxISO) : nil
        shutterSeconds = customExposure && minSeconds > 0 ? Self.range(minSeconds, maxSeconds) : nil
        biasEV = Self.range(minBias, maxBias)
        supportsDepthDelivery = depthDelivery
    }

    private static func range(_ low: Double, _ high: Double) -> ClosedRange<Double>? {
        guard low.isFinite, high.isFinite, low < high else { return nil }
        return low...high
    }

    init(device: AVCaptureDevice, output: AVCapturePhotoOutput) {
        let format = device.activeFormat
        self.init(customExposure: device.isExposureModeSupported(.custom),
                  minISO: Double(format.minISO), maxISO: Double(format.maxISO),
                  minSeconds: format.minExposureDuration.seconds,
                  maxSeconds: format.maxExposureDuration.seconds,
                  minBias: Double(device.minExposureTargetBias),
                  maxBias: Double(device.maxExposureTargetBias),
                  depthDelivery: output.isDepthDataDeliverySupported)
    }
}
