import AstraCoach
import AVFoundation
import CoreMotion
import SwiftUI
import Vision
import CoreImage

/// The camera queue installs this output once. Coaching and preview share the camera output but have independent lifetimes.
struct CoachingAdvice {
    let message: String
    let target: CGPoint?
    let anchor: CGPoint
    let tracking: Bool
}

final class CoachingMeter: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let output = AVCaptureVideoDataOutput()
    private let motion = CMMotionManager()
    private let queue = DispatchQueue(label: "nowgether.meter", qos: .utility)
    private var sample: ((Double, Double, Double?) -> Void)?
    private var adviceHandler: ((CoachingAdvice) -> Void)?
    private var latestMessage = ""
    private var latestTarget: CGPoint?
    private var tracker: SubjectTrack?
    private var lastTrackTime = 0.0
    private var trackedPoint = CGPoint(x: 0.5, y: 0.5)
    private var tracking = false
    private var lastPublishedAt = 0.0

    private var preview: ((CVPixelBuffer) -> Void)?
    private var lastPreviewTime = 0.0

    func setPreview(_ handler: ((CVPixelBuffer) -> Void)?) {
        queue.async { [self] in
            preview = handler
            lastPreviewTime = 0
        }
    }

    // Detection never queues a backlog of camera frames. Tracking takes over after acquisition.
    private let detector = DispatchQueue(label: "nowgether.subject", qos: .userInitiated)
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var detection: (([CGRect]) -> Void)?
    private var detecting = false
    private var lastDetection = -Double.infinity

    func search(orientation: AVCaptureVideoOrientation, _ handler: @escaping ([CGRect]) -> Void) {
        queue.async { [self] in
            detection = handler
            #if targetEnvironment(simulator)
            detector.async {
                let boxes = Camera.sample(for: orientation).cgImage.map(SubjectFinder.candidates) ?? []
                handler(boxes)
            }
            #endif
        }
    }

    private func detect(_ pixels: CVPixelBuffer, now: Double) {
        guard let handler = detection, !detecting, now - lastDetection >= 0.45 else { return }
        detecting = true
        lastDetection = now
        detector.async { [self] in
            defer { queue.async { self.detecting = false } }
            let raw = CIImage(cvPixelBuffer: pixels)
            let factor = min(1, 384 / max(raw.extent.width, raw.extent.height))
            let small = raw.transformed(by: CGAffineTransform(scaleX: factor, y: factor))
            guard let image = context.createCGImage(small, from: small.extent) else { return }
            handler(SubjectFinder.candidates(image))
        }
    }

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
            detection = nil
            sample = nil
            adviceHandler = nil
            tracker = nil
            tracking = false
            motion.stopGyroUpdates()
        }
    }

    func start(point: CGPoint, sensor: CGPoint, device: AVCaptureDevice,
               limits: ExposureCapabilities, biasLocked: Bool, onHint: @escaping (CoachingAdvice) -> Void) {
        queue.async { [self] in
            if motion.isGyroAvailable {
                motion.gyroUpdateInterval = 1.0 / 30
                motion.startGyroUpdates()
            }
            var previous: Double?
            var stable = 0
            var lastHint = ""
            detection = nil
            adviceHandler = onHint
            latestMessage = ""
            latestTarget = nil
            func publish(_ decision: AstraCoach.Decision, now: Double) {
                let message = decision.shortMessage
                let target: CGPoint?
                if decision.action == .frameThirds, let x = decision.target?.x, let y = decision.target?.y {
                    target = CGPoint(x: x, y: y)
                } else {
                    target = nil
                }
                guard message != lastHint || now - lastPublishedAt >= 0.09 else { return }
                lastHint = message
                latestMessage = message
                latestTarget = target
                lastPublishedAt = now
                onHint(CoachingAdvice(message: message, target: target, anchor: trackedPoint, tracking: tracking))
            }
            func clearHint() {
                guard !lastHint.isEmpty else { return }
                lastHint = ""
                latestMessage = ""
                latestTarget = nil
                onHint(CoachingAdvice(message: "", target: nil, anchor: trackedPoint, tracking: tracking))
            }
            sample = { luma, clipped, shake in
                guard !device.isAdjustingExposure, !device.isAdjustingFocus else {
                    stable = 0
                    clearHint()
                    return
                }
                stable = abs((previous ?? luma) - luma) < 0.04 ? stable + 1 : 1
                previous = luma
                guard stable >= 3 else {
                    clearHint()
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
                publish(Astra.decide(scene), now: ProcessInfo.processInfo.systemUptime)
            }
            focus = sensor
            tracker = SubjectTrack(seed: sensor)
            trackedPoint = sensor
            tracking = false
            lastTrackTime = 0
            lastPublishedAt = 0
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
        guard let pixels = CMSampleBufferGetImageBuffer(buffer) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        detect(pixels, now: now)
        if adviceHandler != nil && now - lastTrackTime >= 1.0 / 10 {
            lastTrackTime = now
            if let tracker {
                if let point = tracker.next(pixels) {
                    trackedPoint = point
                    focus = point
                    tracking = true
                } else {
                    self.tracker = nil
                    tracking = false
                }
            }
            adviceHandler?(CoachingAdvice(message: latestMessage, target: latestTarget,
                                          anchor: trackedPoint, tracking: tracking))
        }
        if let preview {
            let time = ProcessInfo.processInfo.systemUptime
            if time - lastPreviewTime >= 1.0 / 24 {
                lastPreviewTime = time
                preview(pixels)
            }
        }
        guard let sample, let lens,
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
    @Environment(\.controlAngle) private var rotation
    private var lowerGuide: Bool { rotation == .zero && selected == .bias }
    @ObservedObject var camera: Camera
    let exposure: ExposureSettings
    @Binding var selected: ExposureControl?
    private enum Lesson: String {
        case frame = "1 / 5  구도", iso = "2 / 5  감도", bias = "3 / 5  밝기"
        case aperture = "4 / 5  조리개", shutter = "5 / 5  셔터", ready = "촬영 준비"
    }
    @State private var page: Lesson = .frame

    private var lesson: Lesson {
        switch selected {
        case .iso: return .iso
        case .bias: return .bias
        case .shutter: return .shutter
        case .aperture: return .aperture
        case nil: return page
        }
    }

    private func advance() {
        let limits = camera.exposureCapabilities
        func available(_ item: ExposureControl) -> Bool {
            limits.map { !item.values(in: $0).isEmpty } ?? false
        }
        switch lesson {
        case .frame:
            if available(.iso) { selected = .iso; return }
            fallthrough
        case .iso:
            if available(.bias) { selected = .bias; return }
            fallthrough
        case .bias: selected = .aperture
        case .aperture:
            if available(.shutter) { selected = .shutter; return }
            fallthrough
        case .shutter: selected = nil; page = .ready
        case .ready: page = .frame
        }
    }

    private var instruction: String {
        switch lesson {
        case .frame:
            if !hint.isEmpty { return hint }
            if camera.focusPoint != nil { return "이 장면은 구도 이동을 권하지 않아요." }
            if camera.zoomFactor > 1 { return "확대한 화면에서 피사체를 탭하면 구도를 살펴봐요." }
            return "피사체를 탭하면 구도와 밝기를 살펴봐요."
        case .iso:
            if hint.hasPrefix("감도") { return hint }
            return "ISO를 낮추면 노이즈가 줄고, 어두우면 셔터가 느려질 수 있어요."
        case .bias:
            if hint.hasPrefix("밝기") { return hint }
            return exposure.mode == "M" ? "ISO와 셔터는 유지하고 사진 밝기만 보정해요." : "피사체가 어두울 때 자동 노출 여유를 확인해요."
        case .aperture:
            if hint.hasPrefix("조리개") || hint.hasPrefix("심도 효과") { return hint }
            return "ƒ값을 낮추면 더 밝아지고 배경이 흐려져요."
        case .shutter:
            if hint.hasPrefix("셔터") { return hint }
            return "자동 셔터는 움직임과 흔들림을 함께 고려해요."
        case .ready: return "구도와 밝기를 확인하고 촬영하세요."
        }
    }

    private func guide(in size: CGSize) -> (CGPoint, CGPoint)? {
        guard lesson == .frame, size.width > 0, size.height > 0,
              let origin = guideOrigin, !hint.isEmpty,
              let target = guideTarget else { return nil }
        return (origin, CGPoint(x: size.width * target.x, y: size.height * target.y))
    }

    @AppStorage("coachEnabled") private var enabled = true
    @State private var hint = ""
    @State private var guideOrigin: CGPoint?
    @State private var guideTarget: CGPoint?
    @State private var trackedAnchor: CGPoint?
    @State private var trackingActive = false
    @State private var ticket = UUID()
    @State private var options = [Framing]()
    @State private var choice = 0
    @State private var aligned = false
    @State private var automatic = false
    @State private var analysisSize = CGSize.zero

    private var stageTitle: String {
        guard lesson == .frame, !options.isEmpty else { return lesson.rawValue }
        let name = options[choice].name
        return options.count > 1 ? "구도 · \(name)  \(choice + 1)/\(options.count)  ↔" : "구도 · " + name
    }

    private func cycle(_ step: Int) {
        guard lesson == .frame, options.count > 1, let point = trackedAnchor else { return }
        choice = (choice + step + options.count) % options.count
        aligned = false
        place(point)
    }

    private func place(_ point: CGPoint) {
        guard !options.isEmpty, analysisSize.width > 0, analysisSize.height > 0 else { return }
        let option = options[choice]
        let p = CGPoint(x: point.x / analysisSize.width, y: point.y / analysisSize.height)
        trackedAnchor = point
        guideOrigin = point
        aligned = option.aligned(p, wasAligned: aligned)
        guideTarget = aligned ? nil : option.target
        if aligned {
            hint = "구도가 맞았어요. 지금 촬영해 보세요."
            return
        }
        let dx = p.x - option.target.x, dy = p.y - option.target.y
        let x = rotation.degrees == 0 ? dx : (rotation.degrees > 0 ? dy : -dy)
        let y = rotation.degrees == 0 ? dy : (rotation.degrees > 0 ? -dx : dx)
        let direction = abs(x) > abs(y) ? (x > 0 ? "오른쪽" : "왼쪽") : (y > 0 ? "아래" : "위")
        hint = "카메라를 " + direction + "으로 움직여 원에 맞추세요."
    }

    private func search(_ size: CGSize) {
        clear()
        guard enabled, lesson == .frame, size.width > 0, size.height > 0 else { return }
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-noCoachAnalysis") { return }
        #endif
        let current = ticket
        #if DEBUG
        let started = ProcessInfo.processInfo.systemUptime
        #endif
        #if targetEnvironment(simulator)
        let imageSize = Camera.sample(for: camera.orientation).size
        let factor = max(size.width / imageSize.width, size.height / imageSize.height) * camera.zoomFactor
        let w = imageSize.width * factor, h = imageSize.height * factor
        #endif
        camera.coaching.search(orientation: camera.orientation) { regions in
            DispatchQueue.main.async {
                guard current == ticket, enabled, lesson == .frame else { return }
                let boxes: [CGRect] = regions.compactMap { box in
                    #if targetEnvironment(simulator)
                    let rect = CGRect(x: (size.width - w) / 2 + w * box.minX, y: (size.height - h) / 2 + h * box.minY,
                                      width: w * box.width, height: h * box.height)
                    #else
                    guard let layer = camera.previewLayer else { return nil }
                    let rect = layer.layerRectConverted(fromMetadataOutputRect: box)
                    #endif
                    return CGRect(x: rect.minX / size.width, y: rect.minY / size.height,
                                  width: rect.width / size.width, height: rect.height / size.height)
                }
                guard let subject = SubjectFinder.primary(boxes) else { return }
                #if DEBUG
                print("Composition first result ms", Int((ProcessInfo.processInfo.systemUptime - started) * 1000))
                #endif
                update(point: CGPoint(x: subject.midX * size.width, y: subject.midY * size.height),
                       size: size, subject: subject)
            }
        }
    }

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
            if enabled, let (origin, target) = guide(in: geometry.size) {
                let dx = target.x - origin.x
                let dy = target.y - origin.y
                let length = max(0, hypot(dx, dy) - 18)
                ZStack(alignment: .topLeading) {
                    Circle().stroke(style: StrokeStyle(lineWidth: 2.5, dash: [5, 4]))
                        .frame(width: 34, height: 34).position(target)
                    Path { path in
                        path.move(to: .zero)
                        path.addLine(to: CGPoint(x: length, y: 0))
                        for y in [-6.0, 6.0] {
                            path.move(to: CGPoint(x: length, y: 0))
                            path.addLine(to: CGPoint(x: length - 8, y: y))
                        }
                    }
                    .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.radians(atan2(dy, dx)), anchor: .topLeading)
                    .offset(x: origin.x, y: origin.y)
                }
                .foregroundStyle(.yellow).shadow(color: .black, radius: 2)
                .allowsHitTesting(false)
                .accessibilityElement().accessibilityLabel("구도 안내 화살표와 목표 지점")
                .accessibilityIdentifier("coach-target")
            }
            if enabled, lesson == .frame, let trackedAnchor {
                Circle().stroke(trackingActive ? .mint : .yellow, lineWidth: 2.5)
                    .background(Circle().fill(.black.opacity(0.25)))
                    .frame(width: 30, height: 30).position(trackedAnchor)
                    .allowsHitTesting(false).accessibilityElement()
                    .accessibilityLabel(trackingActive ? "추적 중인 피사체 위치" : "마지막으로 지정한 피사체 위치")
                    .accessibilityIdentifier("coach-subject-anchor")
            }
            HStack(spacing: 6) {
                if enabled {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(stageTitle).font(.caption.bold()).foregroundStyle(.mint)
                            .accessibilityIdentifier("coach-stage")
                        Text(instruction).shadow(color: .black, radius: 2).font(.footnote.bold()).lineLimit(2).minimumScaleFactor(0.8)
                            .accessibilityIdentifier(lesson == .frame && !hint.isEmpty ? "coach-hint" : "coach-instruction")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 10)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 20).onEnded { value in
                        if abs(value.translation.width) > abs(value.translation.height) {
                            cycle(value.translation.width < 0 ? 1 : -1)
                        }
                    })
                    .accessibilityAction(named: "다음 구도") { cycle(1) }
                    Button(action: advance) {
                        Image(systemName: lesson == .ready ? "arrow.counterclockwise" : "arrow.right")
                            .frame(width: 44, height: 44).background(.mint, in: Circle()).foregroundStyle(.black)
                    }
                    .accessibilityLabel(lesson == .ready ? "구도로 돌아가기" : "다음 코칭")
                    .accessibilityIdentifier("coach-next")
                    .id(lesson.rawValue)
                }
                Button { enabled.toggle() } label: {
                    Label("코칭", systemImage: enabled ? "sparkles" : "sparkle")
                        .font(.footnote.bold()).frame(minWidth: 66, minHeight: 44)
                }
                .foregroundStyle(enabled ? .yellow : .white)
                .accessibilityValue(enabled ? "켜짐" : "꺼짐")
                .accessibilityIdentifier("coach-toggle")
            }
            .foregroundStyle(.white)
            .padding(6).background(.black.opacity(0.46), in: RoundedRectangle(cornerRadius: 16))
            .padding(8)
            .padding(.bottom, lowerGuide ? 56 : 0)
            .frame(width: rotation == .zero ? nil : geometry.size.height)
            .rotationEffect(rotation)
            .frame(width: rotation == .zero ? geometry.size.width : 76,
                   height: geometry.size.height,
                   alignment: rotation != .zero ? .center : (lowerGuide ? .bottomTrailing : .topTrailing))
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: rotation.degrees < 0 ? .topLeading : .topTrailing)
            .onAppear { search(geometry.size) }
            .onChange(of: lesson) { _ in search(geometry.size) }
            .onChange(of: selected) { control in if control != nil { page = .frame } }
            .onChange(of: camera.focusPoint) { point in
                if let point { update(point: point, size: geometry.size) }
            }
            .onChange(of: enabled) { _ in search(geometry.size) }
            .onChange(of: camera.orientation) { _ in search(geometry.size) }
            .onChange(of: camera.zoomFactor) { _ in search(geometry.size) }
            .onChange(of: exposure) { _ in search(geometry.size) }
            .onDisappear { clear() }
        }
    }

    private func clear() {
        ticket = UUID()
        options = []
        choice = 0
        aligned = false
        automatic = false
        hint = ""
        guideOrigin = nil
        guideTarget = nil
        trackedAnchor = nil
        trackingActive = false
        camera.coaching.stop()
    }

    private func update(point: CGPoint?, size: CGSize, subject: CGRect? = nil) {
        guard enabled, let point, size.width > 0, size.height > 0 else { return }
        clear()
        guideOrigin = point
        trackedAnchor = point
        analysisSize = size
        if let subject {
            automatic = true
            options = Framing.recommend(subject)
            place(point)
        }
        let normalized = CGPoint(x: point.x / size.width, y: point.y / size.height)
        #if targetEnvironment(simulator)
        #if DEBUG
        guard !ProcessInfo.processInfo.arguments.contains("-noCoachAnalysis") else { return }
        #endif
        if automatic { trackingActive = true; return }
        let decision = Astra.decide(CoachingMeter.scene(point: normalized, stable: 3))
        hint = decision.shortMessage
        if decision.action == .frameThirds, let x = decision.target?.x, let y = decision.target?.y {
            guideTarget = CGPoint(x: x, y: y)
        }
        #else
        guard let layer = camera.previewLayer, let limits = camera.exposureCapabilities,
              let device = (layer.session?.inputs.first as? AVCaptureDeviceInput)?.device else { return }
        let sensor = layer.captureDevicePointConverted(fromLayerPoint: point)
        let current = ticket
        camera.coaching.start(point: normalized, sensor: sensor, device: device, limits: limits,
                              biasLocked: exposure.bias != nil) { advice in
            DispatchQueue.main.async {
                guard ticket == current else { return }
                hint = advice.message
                trackingActive = advice.tracking
                if let layer = camera.previewLayer {
                    let anchor = layer.layerPointConverted(fromCaptureDevicePoint: advice.anchor)
                    if automatic {
                        if !advice.tracking || !layer.bounds.contains(anchor) {
                            search(size)
                        } else {
                            place(anchor)
                        }
                        return
                    }
                    trackedAnchor = anchor
                    guideOrigin = anchor
                    let normalized = CGPoint(x: anchor.x / size.width, y: anchor.y / size.height)
                    let composition = Astra.decide(CoachingMeter.scene(point: normalized, stable: 3))
                    if advice.target != nil || advice.message.isEmpty {
                        guideTarget = composition.target.flatMap { target in
                            guard let x = target.x, let y = target.y else { return nil }
                            return CGPoint(x: x, y: y)
                        }
                        hint = composition.shortMessage
                    } else {
                        guideTarget = nil
                    }
                } else {
                    trackedAnchor = point
                    guideOrigin = point
                    guideTarget = nil
                }
                if !advice.tracking { guideTarget = nil; hint = "대상 추적을 놓쳤어요. 피사체를 다시 탭해 위치를 지정하세요." }
            }
        }
        #endif
    }
}
