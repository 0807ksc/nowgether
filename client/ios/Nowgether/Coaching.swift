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
    var tilt: Double? = nil
    var frameTime: Double?
    var rotationRate: Double = 0
    var settled = false
    var clearOfPeople = false
}

final class CoachingMeter: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureDepthDataOutputDelegate {
    private let output = AVCaptureVideoDataOutput()
    private let motion = CMMotionManager()
    private let queue = DispatchQueue(label: "nowgether.meter", qos: .utility)
    private var sample: ((Double, Double, Double?) -> Void)?
    private var adviceHandler: ((CoachingAdvice) -> Void)?
    private var latestMessage = ""
    private var latestTarget: CGPoint?
    private var tracker: SubjectTrack?
    private var lastTrackTime = 0.0
    private var lastGoodTrack = -Double.infinity
    private var trackedPoint = CGPoint(x: 0.5, y: 0.5)
    private var tracking = false
    private var lastPublishedAt = 0.0

    // Keep Core Image off the video/depth delegate queue. Never retain a backlog of sensor buffers.
    private let renderQueue = DispatchQueue(label: "nowgether.preview", qos: .userInitiated)
    private let renderSlot = DispatchSemaphore(value: 1)
    private var preview: ((CVPixelBuffer, DepthGrid?) -> Void)?
    private let depthQueue = DispatchQueue(label: "nowgether.depth", qos: .userInitiated)
    private var depthOutput: AVCaptureDepthDataOutput?
    private var latestDepth: (CMTime, DepthGrid)?
    private var currentDepth: AVCaptureDepthDataOutput?

    // Called on the session queue inside begin/commitConfiguration.
    func configureDepth(_ session: AVCaptureSession, enabled: Bool) {
        if let old = depthOutput {
            old.setDelegate(nil, callbackQueue: nil)
            session.removeOutput(old)
            depthOutput = nil
        }
        if enabled {
            let depth = AVCaptureDepthDataOutput()
            if session.canAddOutput(depth) {
                session.addOutput(depth)
                depth.isFilteringEnabled = true
                depth.alwaysDiscardsLateDepthData = true
                depth.setDelegate(self, callbackQueue: depthQueue)
                depthOutput = depth
            }
        }
        queue.async { [self, depthOutput] in
            currentDepth = depthOutput
            latestDepth = nil
        }
    }

    func depthDataOutput(_ output: AVCaptureDepthDataOutput, didOutput depthData: AVDepthData,
                         timestamp: CMTime, connection: AVCaptureConnection) {
        let map = depthData.converting(toDepthDataType: kCVPixelFormatType_DisparityFloat32).depthDataMap
        guard let grid = DepthGrid(map, limit: 128, preview: true) else { return }
        queue.async { [self] in
            guard currentDepth === output, preview != nil else { return }
            latestDepth = (timestamp, grid)
        }
    }

    private var lastPreviewTime = 0.0

    func setPreview(_ handler: ((CVPixelBuffer, DepthGrid?) -> Void)?) {
        queue.async { [self] in
            preview = handler
            if handler == nil { latestDepth = nil }
            lastPreviewTime = 0
        }
    }

    // Detection never queues a backlog of camera frames. Tracking takes over after acquisition.
    private let detector = DispatchQueue(label: "nowgether.subject", qos: .userInitiated)
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var detection: ((FrameAnalysis) -> Void)?
    // Single in-flight check. Missing, failed or stale observations never authorize capture.
    private var inspecting = false
    private var inspectionID = UUID()
    private var inspectOrientation: CGImagePropertyOrientation?
    private var lastInspection = -Double.infinity
    private var lastClear = -Double.infinity

    func inspectPeople(_ orientation: AVCaptureVideoOrientation?) {
        queue.async { [self] in
            inspectionID = UUID()
            lastClear = -.infinity
            switch orientation {
            case .portrait: inspectOrientation = .right
            case .landscapeRight: inspectOrientation = .up
            case .landscapeLeft: inspectOrientation = .down
            default: inspectOrientation = nil
            }
        }
    }

    private func inspect(_ pixels: CVPixelBuffer, at now: Double) {
        guard let orientation = inspectOrientation, !inspecting, now - lastInspection >= 0.20 else { return }
        let id = inspectionID
        inspecting = true
        lastInspection = now
        detector.async { [self] in
            let clear = autoreleasepool {
                let faces = VNDetectFaceRectanglesRequest()
                let bodies = VNDetectHumanRectanglesRequest()
                let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: orientation)
                do {
                    try handler.perform([faces, bodies])
                    return faces.results?.isEmpty == true && bodies.results?.isEmpty == true
                } catch { return false }
            }
            queue.async { [self] in
                inspecting = false
                if inspectionID == id { lastClear = clear ? now : -.infinity }
            }
        }
    }

    private var detecting = false
    private var lastDetection = -Double.infinity

    func search(orientation: AVCaptureVideoOrientation, _ handler: @escaping (FrameAnalysis) -> Void) {
        queue.async { [self] in
            detection = handler
            #if targetEnvironment(simulator)
            detector.async {
                guard let image = Camera.sample(for: orientation).cgImage else { return }
                handler(FrameAnalysis(image))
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
            handler(FrameAnalysis(image))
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
            motion.stopDeviceMotionUpdates()
        }
    }

    func start(point: CGPoint, sensor: CGPoint, device: AVCaptureDevice,
               limits: ExposureCapabilities, biasLocked: Bool, onHint: @escaping (CoachingAdvice) -> Void) {
        queue.async { [self] in
            if motion.isDeviceMotionAvailable {
                motion.deviceMotionUpdateInterval = 1.0 / 15
                motion.startDeviceMotionUpdates()
            }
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
                onHint(CoachingAdvice(message: message, target: target, anchor: trackedPoint, tracking: tracking, tilt: motion.deviceMotion.flatMap { Guide.tilt(x: $0.gravity.x, y: $0.gravity.y) }))
            }
            func clearHint() {
                guard !lastHint.isEmpty else { return }
                lastHint = ""
                latestMessage = ""
                latestTarget = nil
                onHint(CoachingAdvice(message: "", target: nil, anchor: trackedPoint, tracking: tracking, tilt: motion.deviceMotion.flatMap { Guide.tilt(x: $0.gravity.x, y: $0.gravity.y) }))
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
            lastGoodTrack = -Double.infinity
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
        inspect(pixels, at: now)
        if adviceHandler != nil && now - lastTrackTime >= 1.0 / 10 {
            lastTrackTime = now
            if let tracker {
                if let point = tracker.next(pixels) {
                    trackedPoint = point
                    focus = point
                    tracking = true
                    lastGoodTrack = now
                } else if now - lastGoodTrack >= 0.24 {
                    self.tracker = nil
                    tracking = false
                }
            }
            let rate = motion.gyroData?.rotationRate
            let speed = rate.map { sqrt($0.x*$0.x + $0.y*$0.y + $0.z*$0.z) } ?? 0
            let settled = lastGoodTrack == now && lens?.isAdjustingFocus == false
            adviceHandler?(CoachingAdvice(message: latestMessage, target: latestTarget,
                anchor: trackedPoint, tracking: tracking,
                tilt: motion.deviceMotion.flatMap { Guide.tilt(x: $0.gravity.x, y: $0.gravity.y) },
                frameTime: now, rotationRate: speed, settled: settled, clearOfPeople: now - lastClear < 0.40))
        }
        if let preview {
            let time = ProcessInfo.processInfo.systemUptime
            if time - lastPreviewTime >= 1.0 / 24, renderSlot.wait(timeout: .now()) == .success {
                lastPreviewTime = time
                let stamp = CMSampleBufferGetPresentationTimeStamp(buffer)
                let depth = latestDepth.flatMap { abs(CMTimeSubtract(stamp, $0.0).seconds) <= 0.08 ? $0.1 : nil }
                renderQueue.async { [renderSlot] in
                    defer { renderSlot.signal() }
                    autoreleasepool { preview(pixels, depth) }
                }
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
    let compositionStep: Int
    @State private var previousStep = 0
    private enum Lesson: String {
        case wb = "화이트 밸런스"
        case frame = "1 / 4  구도", bias = "2 / 4  밝기"
        case aperture = "3 / 4  조리개", shutter = "4 / 4  셔터", ready = "촬영 준비"
    }
    @State private var page: Lesson = .frame

    private var lesson: Lesson {
        switch selected {
        case .iso: return .frame
        case .wb: return .wb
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
            if available(.bias) { selected = .bias; return }
            fallthrough
        case .bias: selected = .aperture
        case .aperture, .wb:
            if available(.shutter) { selected = .shutter; return }
            fallthrough
        case .shutter: selected = nil; page = .ready
        case .ready: page = .frame
        }
    }

    private var instruction: String {
        switch lesson {
        case .frame:
            if camera.autoShutter && camera.needsNewSubject && !camera.busy {
                return "정물을 탭하고 맞추면 3초 뒤 촬영해요."
            }
            if !hint.isEmpty { return hint }
            if pinned != nil { return "선택한 지점을 기준으로 구도를 잡아요." }
            if camera.zoomFactor > 1 { return "확대한 화면에서 피사체를 탭하면 구도를 살펴봐요." }
            return "피사체를 탭해 구도를 다시 잡으세요."
        case .wb: return "K를 낮추면 차갑게, 높이면 따뜻하게 보여요."
        case .bias:
            if hint.hasPrefix("밝기") { return hint }
            return exposure.mode == "M" ? "촬영 설정은 유지하고 사진 밝기만 보정해요." : "피사체가 어두울 때 자동 노출 여유를 확인해요."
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
    @State private var pinned: CGPoint?
    @State private var ticket = UUID()
    @State private var options = [Framing]()
    @State private var choice = 0
    @State private var motion = GuideMotion(seed: .zero)
    @State private var tilt: Double?
    @State private var contour: [CGPoint] = []
    @State private var extent = CGSize.zero
    @State private var aligned = false
    @State private var automatic = false
    @State private var analysisSize = CGSize.zero

    private func acceptSample(at time: Double, point: CGPoint, settled: Bool, rate: Double, clearOfPeople: Bool) {
        guard readyToCount && clearOfPeople else { camera.cancelHold(); return }
        camera.framingSample(at: time, point: point, settled: settled, rate: rate, exposure: exposure)
    }

    private var readyToCount: Bool {
        enabled && pinned != nil && automatic && selected == nil && lesson == .frame && aligned && trackingActive && camera.autoShutter &&
            !camera.needsNewSubject && !camera.busy && camera.state == .ready
    }

    private var stageTitle: String {
        guard lesson == .frame, !options.isEmpty else { return lesson.rawValue }
        let name = options[choice].name
        return options.count > 1 ? "구도 · \(name)  \(choice + 1)/\(options.count)  ↔ ↕" : "구도 · " + name
    }

    private func cycle(_ step: Int) {
        guard lesson == .frame, options.count > 1, let point = trackedAnchor else { return }
        camera.compositionChanged()
        choice = (choice + step % options.count + options.count) % options.count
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
            hint = "구도 위치 일치 ✓"
            return
        }
        hint = "화살표를 따라 피사체를 원에 맞추세요."
    }

    private func search(_ size: CGSize) {
        clear()
        guard enabled, lesson == .frame, size.width > 0, size.height > 0 else { return }
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-noCoachAnalysis") { return }
        #endif
        let tap = pinned
        if let tap {
            guideOrigin = tap
            trackedAnchor = tap
            analysisSize = size
        }
        let current = ticket
        #if DEBUG
        let started = ProcessInfo.processInfo.systemUptime
        #endif
        #if targetEnvironment(simulator)
        let imageSize = Camera.sample(for: camera.orientation).size
        let factor = max(size.width / imageSize.width, size.height / imageSize.height) * camera.zoomFactor
        let w = imageSize.width * factor, h = imageSize.height * factor
        #endif
        camera.coaching.search(orientation: camera.orientation) { scene in
            DispatchQueue.main.async {
                guard current == ticket, enabled, lesson == .frame else { return }
                func convert(_ box: CGRect) -> CGRect? {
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
                #if DEBUG && targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("-guideFixture") {
                    update(point: CGPoint(x: size.width/2, y: size.height/2), size: size,
                           subject: CGRect(x: 0.42, y: 0.42, width: 0.16, height: 0.16))
                    tilt = 8
                    return
                }
                #endif
                let regions = scene.regions
                func sensor(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
                    let x = u*size.width, y = v*size.height
                    #if targetEnvironment(simulator)
                    return CGPoint(x: (x-(size.width-w)/2)/w, y: (y-(size.height-h)/2)/h)
                    #else
                    return camera.previewLayer?.captureDevicePointConverted(fromLayerPoint: CGPoint(x: x,y: y)) ?? .zero
                    #endif
                }
                let structure: String?
                if rotation.degrees > 0 {
                    structure = scene.structure(origin: sensor(1,0), right: sensor(1,1), bottom: sensor(0,0))
                } else if rotation.degrees < 0 {
                    structure = scene.structure(origin: sensor(0,1), right: sensor(0,0), bottom: sensor(1,1))
                } else {
                    structure = scene.structure(origin: sensor(0,0), right: sensor(1,0), bottom: sensor(0,1))
                }
                let boxes = regions.compactMap { convert($0.0) }
                let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
                guard boxes.count == regions.count else { return }
                let index: Int
                let subject: CGRect
                if let tap {
                    let location = sensor(tap.x/size.width, tap.y/size.height)
                    guard let hit = FrameAnalysis.hit(location, in: regions),
                          let visible = SubjectFinder.primary([boxes[hit]]) else {
                        update(point: tap, size: size)
                        return
                    }
                    index = hit
                    subject = visible
                } else {
                    guard let primary = SubjectFinder.primary(boxes, salient: scene.salient.flatMap(convert)),
                          let match = boxes.firstIndex(where: { $0.intersection(unit) == primary }) else { return }
                    index = match
                    subject = primary
                }
                let (raw, contour) = regions[index]
                let offsets = contour.compactMap { v -> CGPoint? in
                    let dot = CGRect(x: raw.minX + v.x * raw.width, y: raw.minY + v.y * raw.height,
                                     width: 0.0001, height: 0.0001)
                    guard let mapped = convert(dot) else { return nil }
                    return CGPoint(x: (mapped.midX - subject.midX) * size.width,
                                   y: (mapped.midY - subject.midY) * size.height)
                }
                #if DEBUG
                print("Composition first result ms", Int((ProcessInfo.processInfo.systemUptime - started) * 1000))
                #endif
                update(point: CGPoint(x: subject.midX * size.width, y: subject.midY * size.height),
                       size: size, subject: subject, offsets: offsets, structure: structure)
            }
        }
    }

    var body: some View {
        GeometryReader { geometry in
            if enabled, let option = options.indices.contains(choice) ? options[choice] : nil,
               let anchor = trackedAnchor {
                CompositionLines(option: option, anchor: anchor, extent: extent, contour: contour,
                                 aligned: aligned, rotation: rotation, tilt: tilt,
                                 zoom: camera.zoomFactor, minimum: camera.lensStops.min() ?? 1)
                    .allowsHitTesting(false)
            } else if enabled {
                Canvas { context, size in
                    var grid = Path()
                    for fraction in [CGFloat(1)/3, CGFloat(2)/3] {
                        let x = size.width * fraction
                        let y = size.height * fraction
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: size.height))
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.strokeGuide(grid, width: 1)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            if enabled, let (origin, target) = guide(in: geometry.size) {
                ZStack(alignment: .topLeading) {
                    Circle().stroke(style: StrokeStyle(lineWidth: 2.5, dash: [5, 4]))
                        .frame(width: 34, height: 34).position(target)
                    GuideArrow(origin: origin, target: target)
                        .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round))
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
                        let v = value.translation
                        cycle(abs(v.width) > abs(v.height) ? (v.width < 0 ? 1 : -1) : (v.height > 0 ? 1 : -1))
                    })
                    .accessibilityAction(named: "이전 구도") { cycle(-1) }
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
            .onChange(of: readyToCount) { ready in
                camera.coaching.inspectPeople(ready ? camera.orientation : nil)
                if !ready { camera.cancelHold() }
            }
            #if targetEnvironment(simulator)
            .task(id: readyToCount ? ticket : nil) {
                guard readyToCount else { return }
                let current = ticket
                while !Task.isCancelled && current == ticket && readyToCount {
                    acceptSample(at: ProcessInfo.processInfo.systemUptime, point: .zero, settled: true, rate: 0,
                                 clearOfPeople: !ProcessInfo.processInfo.arguments.contains("-personFixture"))
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
            }
            #endif
            .onAppear { previousStep = compositionStep; search(geometry.size) }
            .onChange(of: compositionStep) { step in
                let delta = step - previousStep
                previousStep = step
                if enabled { cycle(delta) }
            }
            .onChange(of: lesson) { _ in search(geometry.size) }
            .onChange(of: selected) { control in if control != nil { page = .frame } }
            .onChange(of: camera.focusRevision) { _ in
                guard enabled, let point = camera.focusPoint else { return }
                let alreadyFraming = lesson == .frame
                pinned = point
                page = .frame
                selected = nil
                if alreadyFraming { search(geometry.size) }
            }
            .onChange(of: enabled) { _ in pinned = nil; search(geometry.size) }
            .onChange(of: camera.orientation) { _ in pinned = nil; search(geometry.size) }
            .onChange(of: camera.zoomFactor) { _ in pinned = nil; search(geometry.size) }
            .onDisappear { clear() }
        }
    }

    private func clear() {
        camera.cancelHold()
        camera.coaching.inspectPeople(nil)
        ticket = UUID()
        tilt = nil
        contour = []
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

    private func update(point: CGPoint?, size: CGSize, subject: CGRect? = nil, offsets: [CGPoint] = [], structure: String? = nil) {
        guard enabled, let point, size.width > 0, size.height > 0 else { return }
        clear()
        guideOrigin = point
        trackedAnchor = point
        motion = GuideMotion(seed: point)
        analysisSize = size
        if let subject {
            automatic = true
            contour = Guide.displayContour(offsets)
            extent = CGSize(width: subject.width * size.width, height: subject.height * size.height)
            let landscape = rotation != .zero
            let local = offsets.map { point -> CGPoint in
                let x = point.x / extent.width, y = point.y / extent.height
                if !landscape { return CGPoint(x: 0.5+x, y: 0.5+y) }
                return CGPoint(x: 0.5+y, y: rotation.degrees > 0 ? 0.5-x : 0.5+x)
            }
            options = Framing.recommend(subject, tapered: Guide.tapered(local), structure: structure)
            place(point)
        }
        let normalized = CGPoint(x: point.x / size.width, y: point.y / size.height)
        #if targetEnvironment(simulator)
        #if DEBUG
        guard !ProcessInfo.processInfo.arguments.contains("-noCoachAnalysis") else { return }
        #endif
        if automatic { trackingActive = true; return }
        trackingActive = true
        let decision = Astra.decide(CoachingMeter.scene(point: normalized, stable: 3))
        aligned = decision.action != .frameThirds
        if decision.action == .frameThirds, let x = decision.target?.x, let y = decision.target?.y {
            guideTarget = CGPoint(x: x, y: y)
            hint = "화살표를 따라 피사체를 원에 맞추세요."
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
                defer {
                    if let time = advice.frameTime {
                        acceptSample(at: time, point: advice.anchor, settled: advice.settled,
                                     rate: advice.rotationRate, clearOfPeople: advice.clearOfPeople)
                    }
                }
                let roll = motion.level(advice.tilt)
                withAnimation(.linear(duration: 0.1)) { tilt = roll }
                trackingActive = advice.tracking
                if let layer = camera.previewLayer {
                    let measured = layer.layerPointConverted(fromCaptureDevicePoint: advice.anchor)
                    let anchor = motion.follow(measured, at: ProcessInfo.processInfo.systemUptime)
                    let previous = trackedAnchor ?? anchor
                    let duration = hypot(previous.x-anchor.x, previous.y-anchor.y) > 35 ? 0.055 : 0.1
                    if automatic {
                        if !advice.tracking || !layer.bounds.contains(measured) {
                            if pinned != nil {
                                let last = trackedAnchor
                                clear()
                                trackedAnchor = last
                                hint = "피사체를 다시 탭해 주세요."
                            } else {
                                search(size)
                            }
                        } else {
                            withAnimation(.linear(duration: duration)) { place(anchor) }
                        }
                        return
                    }
                    withAnimation(.linear(duration: duration)) {
                        trackedAnchor = anchor
                        guideOrigin = anchor
                    }
                    let normalized = CGPoint(x: anchor.x / size.width, y: anchor.y / size.height)
                    let composition = Astra.decide(CoachingMeter.scene(point: motion.framingPoint(normalized), stable: 3))
                    guideTarget = composition.target.flatMap { target in
                        guard let x = target.x, let y = target.y else { return nil }
                        return CGPoint(x: x, y: y)
                    }
                    aligned = guideTarget == nil && advice.tracking
                    hint = guideTarget == nil ? "" : "화살표를 따라 피사체를 원에 맞추세요."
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

// Interpolate the starting point instead of rotating across the ±π discontinuity.
private struct GuideArrow: Shape {
    var origin: CGPoint
    let target: CGPoint
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(origin.x, origin.y) }
        set { origin = CGPoint(x: newValue.first, y: newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let dx = target.x-origin.x, dy = target.y-origin.y
        let length = hypot(dx,dy)-18
        guard length > 0 else { return Path() }
        var path = Path()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: length,y: 0))
        for y in [-6.0,6.0] {
            path.move(to: CGPoint(x: length,y: 0))
            path.addLine(to: CGPoint(x: max(0,length-8),y: y))
        }
        return path.applying(CGAffineTransform(translationX: origin.x,y: origin.y).rotated(by: atan2(dy,dx)))
    }
}

private enum GuideInk {
    static let line = Color(red: 0.22, green: 0.89, blue: 1)
    static let edge = Color.black.opacity(0.62)
}

private extension GraphicsContext {
    func strokeGuide(_ path: Path, width: CGFloat) {
        stroke(path, with: .color(GuideInk.edge), lineWidth: width + 1)
        stroke(path, with: .color(GuideInk.line), lineWidth: width)
    }
}

private struct CompositionLines: View, Animatable {
    let option: Framing
    var anchor: CGPoint
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(anchor.x, anchor.y) }
        set { anchor = CGPoint(x: newValue.first, y: newValue.second) }
    }
    let extent: CGSize
    let contour: [CGPoint]
    let aligned: Bool
    let rotation: Angle
    let tilt: Double?
    let zoom: CGFloat
    let minimum: CGFloat

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let target = CGPoint(x: w * option.target.x, y: h * option.target.y)
            let scale = max(minimum / zoom, Guide.scale(max(extent.width/w, extent.height/h)))
            let color = aligned ? Color.mint : Color.yellow
            let side = min(w,h) * 0.68
            Canvas { ctx, _ in
                var lines = Path()
                func line(_ a: CGPoint, _ b: CGPoint) {
                    lines.move(to: a)
                    lines.addLine(to: b)
                }
                if option.name == "프레임 속 프레임" {
                    lines.addRect(CGRect(x: w*0.16, y: h*0.16, width: w*0.68, height: h*0.68))
                } else if option.name == "좌우 대칭" {
                    if rotation == .zero {
                        line(CGPoint(x: w/2,y: 0), CGPoint(x: w/2,y: h))
                    } else {
                        line(CGPoint(x: 0,y: h/2), CGPoint(x: w,y: h/2))
                    }
                } else if option.name == "소실점" {
                    for x in [CGFloat.zero,w] {
                        for y in [CGFloat.zero,h] { line(target, CGPoint(x: x,y: y)) }
                    }
                } else if option.name == "원뿔" {
                    let points = [CGPoint(x: 0,y: -side/2), CGPoint(x: side/2,y: side/2),
                                  CGPoint(x: -side/2,y: side/2)]
                    lines.addLines(points.map {
                        let p = $0.applying(.init(rotationAngle: rotation.radians))
                        return CGPoint(x: target.x+p.x, y: target.y+p.y)
                    })
                    lines.closeSubpath()
                } else {
                    let thirds: [CGFloat] = [1/3, 2/3]
                    for f in option.name == "삼분할" || option.name == "좌우 여백" ? thirds : [0.5] {
                        line(CGPoint(x: w*f,y: 0), CGPoint(x: w*f,y: h))
                    }
                    for f in option.name == "삼분할" || option.name == "상하 여백" ? thirds : [0.5] {
                        line(CGPoint(x: 0,y: h*f), CGPoint(x: w,y: h*f))
                    }
                }
                ctx.strokeGuide(lines, width: 1.3)
                if contour.count >= 3 {
                    var shape = Path()
                    let n = contour.count
                    func inset(_ a: CGPoint, toward b: CGPoint) -> CGPoint {
                        CGPoint(x: a.x + 0.22*(b.x-a.x), y: a.y + 0.22*(b.y-a.y))
                    }
                    shape.move(to: inset(contour[0], toward: contour[n-1]))
                    for i in contour.indices {
                        let point = contour[i], next = contour[(i+1)%n]
                        shape.addQuadCurve(to: inset(point, toward: next), control: point)
                        shape.addLine(to: inset(next, toward: point))
                    }
                    shape.closeSubpath()
                    let border = shape.offsetBy(dx: anchor.x, dy: anchor.y)
                    ctx.stroke(border, with: .color(.black.opacity(0.35)), lineWidth: 3)
                    ctx.stroke(border, with: .color(color.opacity(0.88)), lineWidth: 1.5)
                }
                if abs(scale-1) > 0.05 {
                    let width = extent.width*scale, height = extent.height*scale
                    let rect = CGRect(x: target.x-width/2,y: target.y-height/2,width: width,height: height)
                    ctx.stroke(Path(roundedRect: rect, cornerRadius: 10), with: .color(.yellow),
                               style: StrokeStyle(lineWidth: 1.5, dash: [6,4]))
                }
            }
            if let tilt {
                ZStack {
                    Capsule().fill(GuideInk.edge).frame(width: 113,height: 2.3)
                    Capsule().fill(GuideInk.line).frame(width: 112,height: 1.3)
                    Capsule().fill(abs(tilt) < 2 ? .mint : .yellow).frame(width: 78,height: 3)
                        .rotationEffect(.degrees(tilt))
                }
                .rotationEffect(rotation).position(x: w/2, y: h/2)
            }
            if aligned {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 32))
                    .foregroundStyle(.black, .mint).rotationEffect(rotation).position(anchor)
            }
            let status = summary(scale)
            if !status.isEmpty {
                Text(status).font(.caption.bold()).monospacedDigit().foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5).background(.black.opacity(0.62), in: Capsule())
                    .rotationEffect(rotation)
                    .position(x: w/2 - sin(rotation.radians)*side*0.28,
                              y: h/2 + cos(rotation.radians)*side*0.28)
                    .accessibilityIdentifier("composition-status")
            }
        }
        .clipped()
    }

    private func summary(_ scale: CGFloat) -> String {
        var labels = aligned ? ["✓ 위치 일치"] : []
        if let tilt { labels.append(abs(tilt) < 2 ? "수평" : String(format: "%+.0f°", tilt)) }
        if abs(scale-1) > 0.05 { labels.append(String(format: "추천 %.1f×", zoom*scale)) }
        return labels.joined(separator: "  ·  ")
    }
}
