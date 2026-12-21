import AstraCoach
import AVFoundation
import CoreMotion
import SwiftUI

/// The camera queue installs this output once. Frame sampling only runs during a focus tap.
final class CoachingMeter: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let output = AVCaptureVideoDataOutput()
    private let motion = CMMotionManager()
    private let queue = DispatchQueue(label: "nowgether.meter", qos: .utility)
    private var sample: ((Double, Double, Double?) -> Void)?

    func install(on session: AVCaptureSession) {
        guard session.canAddOutput(output) else { return }
        output.alwaysDiscardsLateVideoFrames = true
        session.addOutput(output)
        // Leave video in native rear-sensor orientation for captureDevicePointConverted.
        let format = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        guard output.availableVideoPixelFormatTypes.contains(format) else {
            session.removeOutput(output)
            return
        }
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: format]
        output.setSampleBufferDelegate(self, queue: queue)
    }

    func stop() {
        queue.async { [self] in
            sample = nil
            motion.stopGyroUpdates()
        }
    }

    func start(point: CGPoint, sensor: CGPoint, device: AVCaptureDevice,
               limits: ExposureCapabilities, biasLocked: Bool, onHint: @escaping (String) -> Void) {
        queue.async { [self] in
            if motion.isGyroAvailable {
                motion.gyroUpdateInterval = 1.0 / 30
                motion.startGyroUpdates()
            }
            var previous: Double?
            var stable = 0
            var lastHint = ""
            func publish(_ text: String) {
                guard text != lastHint else { return }
                lastHint = text
                onHint(text)
            }
            sample = { luma, clipped, shake in
                guard !device.isAdjustingExposure, !device.isAdjustingFocus else {
                    stable = 0
                    publish("")
                    return
                }
                stable = abs((previous ?? luma) - luma) < 0.04 ? stable + 1 : 1
                previous = luma
                guard stable >= 3 else {
                    publish("")
                    return
                }
                var scene = Self.scene(point: point, stable: stable)
                scene.subjectLuma = luma
                scene.clippedFraction = clipped
                scene.shakeSpeed = shake
                if let shake, shake > 0 { scene.supported = false }
                if let seconds = limits.shutterSeconds, let iso = limits.iso, let bias = limits.biasEV {
                    let manual = device.exposureMode == .custom || device.exposureMode == .locked
                    scene.exposure = Exposure(
                        seconds: Dial(value: device.exposureDuration.seconds, min: seconds.lowerBound,
                                      max: seconds.upperBound, locked: manual),
                        iso: Dial(value: Double(device.iso), min: iso.lowerBound, max: iso.upperBound, locked: manual),
                        ev: Dial(value: Double(device.exposureTargetBias), min: bias.lowerBound, max: bias.upperBound,
                                 locked: biasLocked || manual || abs(device.exposureTargetBias) > 0.01)
                    )
                    if !biasLocked && !manual && abs(device.exposureTargetBias) <= 0.01 { scene.intent.light = .subject }
                }
                publish(Astra.decide(scene).shortMessage)
            }
            focus = sensor
            lens = device
        }
    }

    private var focus = CGPoint.zero
    private weak var lens: AVCaptureDevice?

    static func scene(point: CGPoint, stable: Int) -> AstraCoach.Scene {
        var intent = Intent()
        intent.frame = .thirds
        var scene = AstraCoach.Scene(enabled: true, confidence: 1, stableFrames: stable, intent: intent)
        scene.tapX = point.x
        scene.tapY = point.y
        return scene
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let sample, let lens, let pixels = CMSampleBufferGetImageBuffer(buffer),
              CVPixelBufferLockBaseAddress(pixels, .readOnly) == kCVReturnSuccess else { return }
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let address = CVPixelBufferGetBaseAddressOfPlane(pixels, 0) else { return }
        let bytes = address.assumingMemoryBound(to: UInt8.self)
        let width = CVPixelBufferGetWidthOfPlane(pixels, 0)
        let height = CVPixelBufferGetHeightOfPlane(pixels, 0)
        let row = CVPixelBufferGetBytesPerRowOfPlane(pixels, 0)
        guard width > 0, height > 0 else { return }
        var clipped = 0
        var sum = 0
        for i in 0..<32 {
            for j in 0..<32 {
                let x = min(width - 1, max(0, Int(focus.x * CGFloat(width)) + i - 16))
                let y = min(height - 1, max(0, Int(focus.y * CGFloat(height)) + j - 16))
                sum += Int(bytes[y * row + x])
                if bytes[(i * height / 32) * row + j * width / 32] >= 250 { clipped += 1 }
            }
        }
        let radians = Double(lens.activeFormat.videoFieldOfView) * .pi / 180
        // Convert angular speed to pixels per second on a 1080-pixel reference frame.
        let shake = motion.gyroData.map { data in
            let rate = data.rotationRate
            return hypot(rate.x, rate.y) * 540 * Double(lens.videoZoomFactor) / tan(radians / 2)
        }
        sample(Double(sum) / (1024 * 255), Double(clipped) / 1024, shake)
    }
}

struct CoachingOverlay: View {
    @ObservedObject var camera: Camera
    let exposure: ExposureSettings
    let adjusting: Bool
    @AppStorage("coachEnabled") private var enabled = true
    @State private var hint = ""
    @State private var ticket = UUID()

    var body: some View {
        GeometryReader { geometry in
            if enabled {
                Path { path in
                    for fraction in [CGFloat(1)/3, CGFloat(2)/3] {
                        let x = geometry.size.width * fraction
                        let y = geometry.size.height * fraction
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: geometry.size.height))
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                    }
                }
                .stroke(.white.opacity(0.45), lineWidth: 0.7)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            HStack {
                if enabled && !adjusting && !hint.isEmpty {
                    Text(hint)
                        .font(.footnote.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(9)
                        .background(.black.opacity(0.75), in: Capsule())
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("coach-hint")
                }
                Spacer()
                Button { enabled.toggle() } label: {
                    Label("코칭", systemImage: enabled ? "sparkles" : "sparkle")
                        .font(.footnote.bold())
                        .padding(10)
                        .background(.black.opacity(0.75), in: Capsule())
                }
                .foregroundStyle(enabled ? .mint : .white)
                .accessibilityValue(enabled ? "켜짐" : "꺼짐")
                .accessibilityIdentifier("coach-toggle")
            }
            .padding(10)
            .offset(y: adjusting ? max(0, geometry.size.height - 68) : 0)
            .onChange(of: camera.focusPoint) { point in
                update(point: point, size: geometry.size)
            }
            .onChange(of: enabled) { _ in update(point: camera.focusPoint, size: geometry.size) }
            .onChange(of: camera.zoomFactor) { _ in clear() }
            .onChange(of: exposure) { _ in clear() }
            .onDisappear { clear() }
        }
    }

    private func clear() {
        ticket = UUID()
        hint = ""
        camera.coaching.stop()
    }

    private func update(point: CGPoint?, size: CGSize) {
        clear()
        guard enabled, let point, size.width > 0, size.height > 0 else { return }
        let normalized = CGPoint(x: point.x / size.width, y: point.y / size.height)
        #if targetEnvironment(simulator)
        #if DEBUG
        guard !ProcessInfo.processInfo.arguments.contains("-noCoachAnalysis") else { return }
        #endif
        hint = Astra.decide(CoachingMeter.scene(point: normalized, stable: 3)).shortMessage
        #else
        guard let layer = camera.previewLayer, let limits = camera.exposureCapabilities,
              let device = (layer.session?.inputs.first as? AVCaptureDeviceInput)?.device else { return }
        let sensor = layer.captureDevicePointConverted(fromLayerPoint: point)
        let current = ticket
        camera.coaching.start(point: normalized, sensor: sensor, device: device, limits: limits,
                              biasLocked: exposure.bias != nil) { text in
            DispatchQueue.main.async {
                if ticket == current && hint != text { hint = text }
            }
        }
        #endif
    }
}
