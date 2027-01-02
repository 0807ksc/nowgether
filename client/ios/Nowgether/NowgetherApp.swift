import struct AstraCoach.SteadyShutter
import struct AstraCoach.DepthGrid
import Photos
import SwiftUI
import AVFoundation
import ImageIO
import CoreImage

private struct ControlAngleKey: EnvironmentKey {
    static let defaultValue = Angle.zero
}

extension EnvironmentValues {
    var controlAngle: Angle {
        get { self[ControlAngleKey.self] }
        set { self[ControlAngleKey.self] = newValue }
    }
}

@main
struct NowgetherApp: App {
    #if DEBUG
    static let entry = ProcessInfo.processInfo.systemUptime
    init() { _ = Self.entry }
    #endif
    var body: some Scene {
        WindowGroup { CameraScreen() }
    }
}

struct Shot: Codable, Identifiable {
    let id: UUID
    let date: Date
    // Optional fields preserve the original id/date-only library format.
    let fileName: String?
    let iso: Double?
    let exposureSeconds: Double?
    let zoom: Double?
    let virtualAperture: Double?
    let look: PhotoLook?

    init(date: Date, zoom: Double?, data: Data, virtualAperture: Double?, look: PhotoLook) {
        self.look = look
        id = UUID()
        self.date = date
        fileName = "photo.jpg"
        self.zoom = zoom
        self.virtualAperture = virtualAperture
        let source = CGImageSourceCreateWithData(data as CFData, nil)
        let properties = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [String: Any] }
        let exif = properties?[kCGImagePropertyExifDictionary as String] as? [String: Any]
        iso = (exif?[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue
        exposureSeconds = (exif?[kCGImagePropertyExifExposureTime as String] as? NSNumber)?.doubleValue
    }

    var exposureLabel: String {
        let gain = iso.map { ExposureControl.iso.label($0) } ?? "—"
        let time = exposureSeconds.flatMap { $0 > 0 ? ExposureControl.shutter.label($0) : nil } ?? "—"
        return "ISO " + gain + " · " + time + "초"
    }

    var folder: URL { Library.root.appendingPathComponent(id.uuidString) }
    var file: URL { folder.appendingPathComponent("photo.jpg") }
}

enum Library {
    static let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Captures", isDirectory: true)
    static let manager = FileManager.default

    static func read() throws -> (shots: [Shot], damaged: Int) {
        guard manager.fileExists(atPath: root.path) else { return ([], 0) }
        let folders = try manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        var damaged = 0
        let shots = folders.compactMap { folder -> Shot? in
            if folder.lastPathComponent.hasPrefix(".pending-") || folder.lastPathComponent.hasPrefix(".deleted-") {
                try? manager.removeItem(at: folder)
                return nil
            }
            guard UUID(uuidString: folder.lastPathComponent) != nil else { return nil }
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("info.json")),
                  let shot = try? JSONDecoder().decode(Shot.self, from: data),
                  shot.id.uuidString == folder.lastPathComponent,
                  UIImage(contentsOfFile: shot.file.path) != nil else {
                damaged += 1
                return nil
            }
            return shot
        }.sorted { $0.date > $1.date }
        return (shots, damaged)
    }

    static func save(_ data: Data, date: Date, zoom: Double?, virtualAperture: Double?, look: PhotoLook, original: Data?) throws -> Shot {
        var directory = root
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        let shot = Shot(date: date, zoom: zoom, data: data, virtualAperture: virtualAperture, look: look)
        let temp = root.appendingPathComponent(".pending-" + shot.id.uuidString)
        try manager.createDirectory(at: temp, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: temp) }
        try data.write(to: temp.appendingPathComponent("photo.jpg"))
        if look != .natural {
            let url = temp.appendingPathComponent("natural.jpg")
            guard let original else { throw CocoaError(.fileReadCorruptFile) }
            try original.write(to: url)
            guard UIImage(contentsOfFile: url.path) != nil else { throw CocoaError(.fileReadCorruptFile) }
        }
        try JSONEncoder().encode(shot).write(to: temp.appendingPathComponent("info.json"))
        guard UIImage(contentsOfFile: temp.appendingPathComponent("photo.jpg").path) != nil else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try manager.moveItem(at: temp, to: shot.folder)
        guard UIImage(contentsOfFile: shot.file.path) != nil else {
            try? manager.removeItem(at: shot.folder)
            throw CocoaError(.fileReadCorruptFile)
        }
        return shot
    }

    static func delete(_ shot: Shot) throws {
        let trash = root.appendingPathComponent(".deleted-" + shot.id.uuidString)
        try manager.moveItem(at: shot.folder, to: trash)
        try manager.removeItem(at: trash)
    }
}

final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let coaching = CoachingMeter()
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "nowgether.camera", qos: .userInitiated)
    enum State { case idle, denied, restricted, starting, ready, interrupted, failed }
    @Published var state = State.idle

    override init() {
        super.init()
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-authorizedCameraLaunch") { resume() }
        #else
        if AVCaptureDevice.authorizationStatus(for: .video) == .authorized {
            resume()
        }
        #endif
    }
    @Published var busy = false
    @Published var shots = [Shot]()
    private var activeExposure: ExposureCapabilities?
    var exposureCapabilities: ExposureCapabilities? {
        state == .ready ? activeExposure : nil
    }

    @Published var damaged = 0
    @Published var error: String?
    @Published private(set) var lensStops: [CGFloat] = [1]
    @Published private(set) var zoomFactor: CGFloat = 1
    @Published private(set) var meteredExposure = MeteredExposure(iso: 100, seconds: 1 / 60, bias: 0)
    private var active = false
    private var attempt = 0
    // These two values are accessed on the session queue.
    // Session queue only. Virtual cameras support automatic switching but not custom exposure.
    private var automaticInput: AVCaptureDeviceInput?
    private var manualInput: AVCaptureDeviceInput?
    private var depthInput: AVCaptureDeviceInput?
    private var checkedDepthInput = false
    private var appliedZoom: CGFloat = 1
    private var pinchStartZoom: CGFloat?

    @Published private(set) var sensorCenter = CGPoint(x: 0.5, y: 0.5)
    @Published private(set) var orientation = AVCaptureVideoOrientation.portrait

    func rotate(to direction: UIDeviceOrientation) {
        let next: AVCaptureVideoOrientation
        switch direction {
        case .landscapeLeft: next = .landscapeRight
        case .landscapeRight: next = .landscapeLeft
        case .portrait: next = .portrait
        default: return
        }
        guard next != orientation else { return }
        // The preview and all touch targets stay in the phone's physical coordinates.
        cancelHold()
        needsNewSubject = true
        orientation = next
    }

    weak var previewLayer: AVCaptureVideoPreviewLayer?
    @Published private(set) var focusRevision = 0
    @Published private(set) var focusPoint: CGPoint?
    @Published private(set) var focusUnavailable = false
    private var focusRequest = 0
    private var restoreFocus: DispatchWorkItem?
    private var focusPending = false

    @Published private(set) var autoShutter = true
    @Published private(set) var remaining: Int?
    @Published private(set) var needsNewSubject = true
    private var gate = SteadyShutter()

    func cancelHold() {
        gate = SteadyShutter()
        if remaining != nil { remaining = nil }
    }

    func compositionChanged() {
        cancelHold()
        needsNewSubject = true
    }

    func toggleHold() {
        cancelHold()
        autoShutter.toggle()
        needsNewSubject = true
    }

    func framingSample(at time: Double, point: CGPoint, settled: Bool, rate: Double, exposure: ExposureSettings) {
        guard state == .ready, !busy, !focusPending, autoShutter, !needsNewSubject,
              ProcessInfo.processInfo.systemUptime - time < 0.35,
              UIApplication.shared.applicationState == .active else { cancelHold(); return }
        switch gate.sample(at: time, point: point, settled: settled, rotationRate: rate) {
        case .waiting, .cancel: cancelHold()
        case .countdown(let seconds):
            if remaining != seconds { remaining = seconds }
        case .fire: shoot(exposure: exposure)
        }
    }

    func focus(at point: CGPoint, in size: CGSize) {
        guard state == .ready, !busy, size.width > 0, size.height > 0 else { return }
        #if targetEnvironment(simulator)
        let image = Self.sample(for: orientation).size
        let scale = max(size.width / image.width, size.height / image.height) * zoomFactor
        let sensor = CGPoint(x: 0.5 + (point.x - size.width / 2) / (image.width * scale),
                             y: 0.5 + (point.y - size.height / 2) / (image.height * scale))
        #else
        guard let layer = previewLayer, layer.bounds.contains(point) else { return }
        let sensor = layer.captureDevicePointConverted(fromLayerPoint: point)
        #endif
        guard (0...1).contains(sensor.x), (0...1).contains(sensor.y) else { return }
        cancelHold()
        needsNewSubject = true
        focusRequest += 1
        focusPending = true
        let request = focusRequest
        restoreFocus?.cancel()
        queue.async { [self] in
            let applied = applyFocus(sensor, restoring: false)
            DispatchQueue.main.async { [self] in
                guard request == focusRequest, state == .ready else { return }
                focusPending = false
                if applied {
                    sensorCenter = sensor
                }
                focusPoint = applied ? point : nil
                if applied { focusRevision += 1 }
                focusUnavailable = !applied
                if applied { needsNewSubject = false }
                let restore = DispatchWorkItem { [weak self] in
                    guard let self, request == self.focusRequest else { return }
                    self.clearFocus(returningTo: sensor)
                }
                restoreFocus = restore
                DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: restore)
            }
        }
    }

    // Called on the capture queue. Exposure and metering are independent.
    private func applyFocus(_ point: CGPoint, restoring: Bool) -> Bool {
        #if targetEnvironment(simulator)
        return !ProcessInfo.processInfo.arguments.contains("-unsupportedFocus")
        #else
        guard let device = (session.inputs.first as? AVCaptureDeviceInput)?.device,
              device.isFocusPointOfInterestSupported,
              device.isFocusModeSupported(.continuousAutoFocus) else { return false }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            device.focusPointOfInterest = point
            device.focusMode = !restoring && device.isFocusModeSupported(.autoFocus) ? .autoFocus : .continuousAutoFocus
            return true
        } catch {
            return false
        }
        #endif
    }

    private func clearFocus(returningTo point: CGPoint = CGPoint(x: 0.5,y: 0.5)) {
        let needsReset = focusPoint != nil || focusPending
        focusPending = false
        focusRequest += 1
        restoreFocus?.cancel()
        restoreFocus = nil
        focusPoint = nil
        focusUnavailable = false
        if needsReset {
            queue.async { [self] in
                _ = applyFocus(point, restoring: true)
            }
        }
    }

    func resume() {
        if active && (state == .ready || state == .starting) { return }
        active = true
        attempt += 1
        #if targetEnvironment(simulator)
        activeExposure = ExposureCapabilities(customExposure: true, minISO: 25, maxISO: ProcessInfo.processInfo.arguments.contains("-wideISO") ? 25600 : 1600,
            minSeconds: 0.000125, maxSeconds: 0.25, minBias: -3, maxBias: 3, depthDelivery: false)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-simulateLensStops") { lensStops = [0.5, 1, 2.5] }
        switch ProcessInfo.processInfo.environment["NOW_CAMERA_ACCESS"] {
        case "denied": state = .denied
        case "restricted": state = .restricted
        default: state = .ready
        }
        #else
        state = .ready
        #endif
        if state == .ready { resetZoom() }
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined:
            state = .starting
            AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, self.active, self.state == .starting else { return }
                    self.state = .idle
                    self.resume()
                }
            }
        case .restricted: state = .restricted
        case .denied: state = .denied
        case .authorized:
            let ticket = attempt
            state = .starting
            queue.async { [self] in
                if session.inputs.isEmpty {
                    guard let input = rearInput() else { return fail(ticket) }
                    session.beginConfiguration()
                    session.sessionPreset = .photo
                    session.addInput(input)
                    automaticInput = input
                    if input.device.isVirtualDevice, !input.device.isExposureModeSupported(.custom),
                       let wide = input.device.constituentDevices.first(where: {
                           $0.deviceType == .builtInWideAngleCamera && $0.isExposureModeSupported(.custom)
                       }) {
                        manualInput = try? AVCaptureDeviceInput(device: wide)
                    }
                    guard session.canAddOutput(output) else {
                        session.removeInput(input)
                        session.commitConfiguration()
                        return fail(ticket)
                    }
                    session.addOutput(output)
                    coaching.install(on: session)
                    session.commitConfiguration()
                }
                if !session.isRunning { session.startRunning() }
                let capabilities = (manualInput ?? automaticInput).map {
                    ExposureCapabilities(device: $0.device, output: self.output)
                }
                let result: State = session.isInterrupted ? .interrupted : (session.isRunning ? .ready : .failed)
                if result == .ready {
                    pinchStartZoom = nil
                    applyZoom(1)
                }
                let stops = availableStops()
                let zoom = appliedZoom
                DispatchQueue.main.async {
                    guard self.active, self.attempt == ticket else { return }
                    self.activeExposure = capabilities
                    self.lensStops = stops
                    self.zoomFactor = zoom
                    self.state = result
                }
            }
        @unknown default: state = .failed
        }
        #endif
    }

    private func fail(_ ticket: Int) {
        DispatchQueue.main.async {
            if self.active && self.attempt == ticket { self.state = .failed }
        }
    }

    func interruptionBegan() {
        cancelHold()
        guard active, state == .ready || state == .starting else { return }
        attempt += 1
        clearFocus()
        state = .interrupted
        queue.async { self.cancelExposureWait() }
    }

    func sessionFailed() {
        cancelHold()
        clearFocus()
        // A runtime failure can end a capture without a usable photo. Ignore
        // late callbacks for that request while allowing committed saves to finish.
        queue.async { [self] in
            cancelExposureWait()
            if pending != nil {
                pending = nil
                finish(nil)
            }
            session.stopRunning()
        }
        guard active else { return }
        attempt += 1
        state = .failed
    }

    func pause() {
        needsNewSubject = true
        cancelHold()
        clearFocus()
        active = false
        state = .idle
        queue.async { self.cancelExposureWait(); self.session.stopRunning() }
    }

    func updatePinch(_ scale: CGFloat?) {
        if scale != nil { cancelHold() }
        guard state == .ready, scale == nil || !busy else { return }
        let ticket = attempt
        queue.async { [self] in
            guard let scale else {
                pinchStartZoom = nil
                return
            }
            guard scale.isFinite, scale > 0 else { return }
            #if !targetEnvironment(simulator)
            if pinchStartZoom == nil, let lens = (session.inputs.first as? AVCaptureDeviceInput)?.device {
                appliedZoom = lens.videoZoomFactor / wideReference(lens)
            }
            #endif
            let start = pinchStartZoom ?? appliedZoom
            pinchStartZoom = start
            applyZoom(start * scale)
            publishZoom(ticket)
        }
    }

    func resetZoom() {
        guard state == .ready else { return }
        let ticket = attempt
        queue.async { [self] in
            pinchStartZoom = nil
            applyZoom(1)
            publishZoom(ticket)
        }
    }

    // Virtual camera zoom starts at its widest constituent. The UI uses the wide lens as 1×.
    private func wideReference(_ lens: AVCaptureDevice) -> CGFloat {
        guard lens.deviceType == .builtInTripleCamera || lens.deviceType == .builtInDualWideCamera,
              let factor = lens.virtualDeviceSwitchOverVideoZoomFactors.first else { return 1 }
        return max(1, CGFloat(factor.doubleValue))
    }

    private func availableStops() -> [CGFloat] {
        guard let lens = (session.inputs.first as? AVCaptureDeviceInput)?.device else { return [1] }
        let reference = wideReference(lens)
        var stops: [CGFloat] = [1]
        for factor in lens.virtualDeviceSwitchOverVideoZoomFactors {
            let raw = CGFloat(factor.doubleValue)
            if raw >= lens.minAvailableVideoZoomFactor && raw <= lens.maxAvailableVideoZoomFactor {
                stops.append(raw)
            }
        }
        return stops.map { $0 / reference }
    }

    private var depthRequested = false

    private func configureDepth(_ lens: AVCaptureDevice, requested: Bool) {
        depthRequested = requested
        coaching.configureDepth(session, enabled: requested && !lens.activeFormat.supportedDepthDataFormats.isEmpty)
        if output.isDepthDataDeliverySupported { output.isDepthDataDeliveryEnabled = requested }
    }

    private func prepareInput(for settings: ExposureSettings) -> Bool {
        guard let active = session.inputs.first as? AVCaptureDeviceInput,
              let standard = settings.needsCustomExposure ? (manualInput ?? automaticInput) : automaticInput
        else { return false }
        let needsDepth = (settings.virtualAperture ?? 16) < 16
        var target = standard
        // Triple cameras may advertise no depth formats despite supporting seamless zoom.
        if needsDepth && !settings.needsCustomExposure && standard.device.activeFormat.supportedDepthDataFormats.isEmpty {
            if !checkedDepthInput {
                checkedDepthInput = true
                for kind: AVCaptureDevice.DeviceType in [.builtInDualWideCamera, .builtInLiDARDepthCamera, .builtInDualCamera] {
                    guard let lens = AVCaptureDevice.default(kind, for: .video, position: .back),
                          !lens.activeFormat.supportedDepthDataFormats.isEmpty,
                          let input = try? AVCaptureDeviceInput(device: lens) else { continue }
                    depthInput = input
                    break
                }
            }
            if let depthInput {
                let factor = appliedZoom * wideReference(depthInput.device)
                if factor >= depthInput.device.minAvailableVideoZoomFactor &&
                    factor <= depthInput.device.maxAvailableVideoZoomFactor { target = depthInput }
            }
        }
        if active === target && depthRequested == needsDepth { return true }
        guard pending == nil, waitingForExposure == nil else { return false }
        session.beginConfiguration()
        if active === target {
            configureDepth(active.device, requested: needsDepth)
            session.commitConfiguration()
            return true
        }
        if depthRequested { configureDepth(active.device, requested: false) }
        session.removeInput(active)
        guard session.canAddInput(target) else {
            if session.canAddInput(active) { session.addInput(active) }
            session.commitConfiguration()
            return false
        }
        session.addInput(target)
        configureDepth(target.device, requested: needsDepth)
        session.commitConfiguration()
        pinchStartZoom = nil
        applyZoom(appliedZoom)
        let stops = availableStops()
        let zoom = appliedZoom
        DispatchQueue.main.async {
            self.lensStops = stops
            self.zoomFactor = zoom
            self.clearFocus()
            self.refreshMeteredExposure()
        }
        return true
    }

    private func rearInput() -> AVCaptureDeviceInput? {
        let types: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera,
                                                   .builtInDualCamera, .builtInWideAngleCamera]
        for type in types {
            guard let lens = AVCaptureDevice.default(type, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: lens), session.canAddInput(input) else { continue }
            return input
        }
        return nil
    }

    func selectZoom(_ factor: CGFloat) {
        cancelHold()
        guard state == .ready, !busy else { return }
        let ticket = attempt
        queue.async { [self] in
            pinchStartZoom = nil
            applyZoom(factor, smooth: true)
            publishZoom(ticket, smooth: true)
        }
    }

    private func applyZoom(_ requested: CGFloat, smooth: Bool = false) {
        #if targetEnvironment(simulator)
        appliedZoom = min(max(requested, ProcessInfo.processInfo.arguments.contains("-simulateLensStops") ? 0.5 : 1), 5)
        #else
        guard let lens = (session.inputs.first as? AVCaptureDeviceInput)?.device else { return }
        do {
            try lens.lockForConfiguration()
            defer { lens.unlockForConfiguration() }
            let target = min(max(requested * wideReference(lens), lens.minAvailableVideoZoomFactor), lens.maxAvailableVideoZoomFactor)
            if lens.isRampingVideoZoom { lens.cancelVideoZoomRamp() }
            if smooth && lens.videoZoomFactor != target {
                lens.ramp(toVideoZoomFactor: target, withRate: 4.5)
                // Show the destination immediately. Capture reads the live hardware factor.
                appliedZoom = target / wideReference(lens)
                return
            }
            if lens.videoZoomFactor != target { lens.videoZoomFactor = target }
            appliedZoom = lens.videoZoomFactor / wideReference(lens)
        } catch {
            appliedZoom = lens.videoZoomFactor / wideReference(lens)
        }
        #endif
    }

    private func publishZoom(_ ticket: Int, smooth: Bool = false) {
        let zoom = appliedZoom
        DispatchQueue.main.async {
            guard self.state == .ready, self.attempt == ticket, self.zoomFactor != zoom else { return }
            #if targetEnvironment(simulator)
            let duration = abs(log2(Double(zoom / self.zoomFactor))) / 4.5
            withAnimation(smooth ? .linear(duration: duration) : nil) { self.zoomFactor = zoom }
            #else
            self.zoomFactor = zoom
            #endif
        }
    }

    func refreshMeteredExposure() {
        #if targetEnvironment(simulator)
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        let reading = MeteredExposure(
            iso: Double(environment["NOW_AUTO_ISO"] ?? "") ?? 100,
            seconds: Double(environment["NOW_AUTO_SECONDS"] ?? "") ?? 1 / 60,
            bias: Double(environment["NOW_AUTO_BIAS"] ?? "") ?? 0)
        DispatchQueue.main.async { if self.meteredExposure != reading { self.meteredExposure = reading } }
        #endif
        #else
        let ticket = attempt
        queue.async { [weak self] in
            guard let self, self.state == .ready,
                  let device = (self.session.inputs.first as? AVCaptureDeviceInput)?.device else { return }
            let lockedWB = device.whiteBalanceMode == .locked && device.supportsKelvin
            let sample = MeteredExposure(iso: Double(device.iso),
                                          seconds: device.exposureDuration.seconds,
                                          bias: Double(device.exposureTargetBias),
                                          temperature: lockedWB ? 5500 : device.measuredKelvin,
                                          nativeWB: device.supportsKelvin)
            DispatchQueue.main.async {
                var reading = sample
                if lockedWB { reading.temperature = self.meteredExposure.temperature }
                guard self.attempt == ticket, self.state == .ready,
                      self.meteredExposure != reading else { return }
                self.meteredExposure = reading
            }
        }
        #endif
    }

    func refresh() {
        queue.async {
            do {
                let items = try Library.read()
                DispatchQueue.main.async {
                    #if DEBUG
                    let remaining = Set(items.shots.map(\.id))
                    self.saveTimes = self.saveTimes.filter { remaining.contains($0.key) }
                    #endif
                    self.shots = items.shots
                    self.damaged = items.damaged
                }
            } catch {
                DispatchQueue.main.async { self.error = "보관함을 열 수 없어요." }
            }
        }
    }

    // Only accessed on the session queue. A processing callback is provisional
    // until the matching capture has also completed without an error.
    private struct PendingCapture {
        let id: Int64
        let date: Date
        let zoom: Double?
        let effects: CaptureEffects
        var depth: DepthGrid?
        var data: Data?
    }
    private var pending: PendingCapture?
    #if DEBUG && targetEnvironment(simulator)
    private var failNextSave = ProcessInfo.processInfo.arguments.contains("-failFirstSave")
    #endif

    // Only touched on the session queue. Invalidating this token also invalidates
    // late AVFoundation completion callbacks after an interruption or timeout.
    private var waitingForExposure: Int64?
    private var captureExposure: ExposureSettings?
    @Published private(set) var lastSaved: UUID?
    @Published private(set) var exposureNotice: String?

    #if DEBUG
    private var shutterTime: ContinuousClock.Instant?
    @Published private(set) var saveTimes = [UUID: Int]()
    #endif

    func shoot(exposure: ExposureSettings) {
        cancelHold()
        guard !busy, state == .ready else { return }
        #if DEBUG
        shutterTime = .now
        #endif
        lastSaved = nil
        needsNewSubject = true
        busy = true
        exposureNotice = nil
        let captureOrientation = orientation
        let date = Date()
        let effects = CaptureEffects(look: exposure.look, kelvin: exposure.whiteBalance, aperture: exposure.virtualAperture,
                                     ev: exposure.digitalEV, center: sensorCenter)
        #if targetEnvironment(simulator)
        queue.async { [self] in
            let sample = Self.sample(for: captureOrientation).jpegData(compressionQuality: 0.9)
            var capture = PendingCapture(id: 0, date: date, zoom: Double(appliedZoom), effects: effects, data: sample)
            #if DEBUG
            if failNextSave {
                failNextSave = false
                capture.data = Data("invalid image".utf8)
            }
            #endif
            finish(capture)
        }
        #else
        queue.async { [self] in
            guard session.isRunning, !session.isInterrupted, prepareInput(for: exposure) else { return finish(nil) }
            if let connection = output.connection(with: .video), connection.isVideoOrientationSupported {
                connection.videoOrientation = captureOrientation
            }
            let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            guard let lens = (session.inputs.first as? AVCaptureDeviceInput)?.device else { return finish(nil) }
            var photoEffects = effects
            if lens.supportsKelvin { photoEffects.kelvin = nil }
            else { photoEffects.reference = lens.measuredKelvin }
            let finalizedEffects = photoEffects
            let limits = ExposureCapabilities(device: lens, output: output)
            // Balanced photo fusion can override both ISO and duration in low light.
            if exposure.needsCustomExposure { settings.photoQualityPrioritization = .speed }
            if depthRequested && output.isDepthDataDeliveryEnabled {
                settings.isDepthDataDeliveryEnabled = true
                settings.embedsDepthDataInPhoto = false
            }
            let id = settings.uniqueID
            waitingForExposure = id
            let balanceReady = DispatchGroup()
            let applied = configureExposure(exposure, limits, balanceReady: balanceReady) { [weak self] timestamp in
                guard let self else { return }
                balanceReady.notify(queue: self.queue, work: DispatchWorkItem {
                    guard self.waitingForExposure == id else { return }
                    guard timestamp.isValid, self.session.isRunning, !self.session.isInterrupted,
                          exposure.whiteBalance == nil || !lens.supportsKelvin || lens.whiteBalanceMode == .locked,
                          !exposure.needsCustomExposure || lens.exposureMode == .custom else {
                        self.cancelExposureWait()
                        return
                    }
                    self.waitingForExposure = nil
                    self.captureExposure = exposure
                    self.pending = PendingCapture(id: id, date: date, zoom: Double(lens.videoZoomFactor / self.wideReference(lens)), effects: finalizedEffects)
                    self.output.capturePhoto(with: settings, delegate: self)
                })
            }
            guard applied else { return cancelExposureWait() }
            queue.asyncAfter(deadline: .now() + 3) { [self] in
                if waitingForExposure == id { cancelExposureWait() }
            }
        }
        #endif
    }

    private func cancelExposureWait() {
        guard waitingForExposure != nil else { return }
        waitingForExposure = nil
        DispatchQueue.main.async {
            #if DEBUG
            self.shutterTime = nil
            #endif
            self.busy = false
            self.error = "노출을 적용하지 못해 촬영을 멈췄어요. 전체 자동으로 재시도해 주세요."
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let id = photo.resolvedSettings.uniqueID
        let data = error == nil ? photo.fileDataRepresentation() : nil
        let depth = photo.depthData.flatMap {
            DepthGrid($0.converting(toDepthDataType: kCVPixelFormatType_DisparityFloat32).depthDataMap, limit: 256)
        }
        queue.async { [self] in
            guard pending?.id == id else { return }
            pending?.data = data
            pending?.depth = depth
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor settings: AVCaptureResolvedPhotoSettings, error: Error?) {
        let id = settings.uniqueID
        let succeeded = error == nil
        queue.async { [self] in
            guard let capture = pending, capture.id == id else { return }
            pending = nil
            finish(succeeded ? capture : nil)
        }
    }

    private func finish(_ capture: PendingCapture?) {
        var saved: Shot?
        if let capture, let data = capture.data, let result = capture.effects.render(data, depth: capture.depth) {
            var base = capture.effects
            base.look = .natural
            let original = capture.effects.look == .natural ? nil : base.render(data, depth: capture.depth)
            saved = try? Library.save(result, date: capture.date, zoom: capture.zoom,
                                      virtualAperture: capture.effects.aperture, look: capture.effects.look, original: original)
        }
        let missingPlane: Bool
        #if targetEnvironment(simulator)
        missingPlane = false
        #else
        if let capture, (capture.effects.aperture ?? 16) < 16 {
            missingPlane = capture.depth?.mask(center: capture.effects.center) == nil
        } else {
            missingPlane = false
        }
        #endif
        let request = captureExposure
        captureExposure = nil
        DispatchQueue.main.async { [saved] in
            if let saved, let request, request.needsCustomExposure {
                let result = request.matchesPhoto(iso: saved.iso, seconds: saved.exposureSeconds)
                let prefix = result == false ? "설정과 다르게 저장됨" : "저장"
                self.exposureNotice = result == nil ? "저장 완료 · EXIF 확인 불가" : prefix + " · " + saved.exposureLabel
            }
            if saved != nil && missingPlane {
                self.exposureNotice = (self.exposureNotice ?? "저장 완료") + " · 깊이 정보 없음, 흐림 미적용"
            }
            self.busy = false
            #if DEBUG
            defer { self.shutterTime = nil }
            #endif
            if let saved {
                self.shots.insert(saved, at: 0)
                self.lastSaved = saved.id
                #if DEBUG
                if let start = self.shutterTime {
                    let elapsed = start.duration(to: .now).components
                    self.saveTimes[saved.id] = Int(elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000)
                }
                #endif
            }
            else { self.error = "저장하지 못했어요. 저장 공간과 카메라를 확인하고 다시 찍어 주세요." }
        }
    }

    func remove(_ shot: Shot) {
        queue.async {
            do { try Library.delete(shot) }
            catch { DispatchQueue.main.async { self.error = "삭제를 완료하지 못했어요." } }
            self.refresh()
        }
    }

    #if targetEnvironment(simulator)
    private static let landscapeSample: UIImage = {
        guard let image = sample.cgImage else { return sample }
        let height = image.width * 3 / 4
        let rect = CGRect(x: 0, y: (image.height - height) / 2, width: image.width, height: height)
        guard let crop = image.cropping(to: rect) else { return sample }
        return UIImage(cgImage: crop)
    }()

    static func sample(for orientation: AVCaptureVideoOrientation) -> UIImage {
        orientation == .portrait ? sample : landscapeSample
    }

    static let sample = UIImage(contentsOfFile: Bundle.main.bundleURL.appendingPathComponent("cafe.png").path)
        ?? UIImage(systemName: "photo")!
    #endif
}

struct Preview: UIViewRepresentable {
    final class Surface: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        #if DEBUG
        private var observation: NSKeyValueObservation?
        private static var recorded = false
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !Self.recorded else { observation = nil; return }
            observation = (layer as! AVCaptureVideoPreviewLayer).observe(\.isPreviewing, options: [.initial, .new]) { [weak self] _, change in
                guard change.newValue == true else { return }
                DispatchQueue.main.async {
                    guard let self, self.window != nil, !Self.recorded else { return }
                    Self.recorded = true
                    let ms = Int((ProcessInfo.processInfo.systemUptime - NowgetherApp.entry) * 1000)
                    print("Nowgether first preview (app init to previewing): \(ms) ms")
                    self.observation = nil
                }
            }
        }
        #endif
    }
    let camera: Camera
    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        let layer = view.layer as! AVCaptureVideoPreviewLayer
        layer.session = camera.session
        if let connection = layer.connection, connection.isVideoOrientationSupported {
            connection.videoOrientation = .portrait
        }
        camera.previewLayer = layer
        layer.videoGravity = .resizeAspectFill
        return view
    }
    func updateUIView(_ view: Surface, context: Context) {}
}

// Coordinates refer to the encoded image before applying its EXIF orientation.
// Only a valid depth plane can drive synthetic blur. Never overwrite the physical EXIF f-number.
private extension AVCaptureDevice {
    var supportsKelvin: Bool {
        isLockingWhiteBalanceWithCustomDeviceGainsSupported && isWhiteBalanceModeSupported(.locked)
            && isWhiteBalanceModeSupported(.continuousAutoWhiteBalance)
    }

    var measuredKelvin: Double {
        let gains = deviceWhiteBalanceGains
        guard [gains.redGain, gains.greenGain, gains.blueGain].allSatisfy({ $0.isFinite && $0 >= 1 && $0 <= maxWhiteBalanceGain }) else { return 5500 }
        let value = Double(temperatureAndTintValues(for: gains).temperature)
        return value.isFinite && value > 0 ? min(10000, max(2500, (value / 100).rounded() * 100)) : 5500
    }
}

private struct CaptureEffects: Equatable {
    var look: PhotoLook
    var kelvin: Double? = nil
    var reference: Double = 5500
    let aperture: Double?
    let ev: Double
    let center: CGPoint
    private static let context = CIContext(options: [.cacheIntermediates: false])

    func render(_ data: Data, depth: DepthGrid?) -> Data? {
        let strength = aperture.map(ExposureSettings.blurStrength) ?? 0
        guard look != .natural || strength > 0 || ev != 0 || kelvin != nil else { return data }
        #if !targetEnvironment(simulator)
        if look == .natural && kelvin == nil && ev == 0 && depth?.mask(center: center) == nil { return data }
        #endif
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let raw = CIImage(data: data, options: [.applyOrientationProperty: false]),
              var metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else { return nil }
        let result = NSMutableData()
        guard let image = filtered(raw, depth: depth, limit: 256),
              let destination = CGImageDestinationCreateWithData(result, "public.jpeg" as CFString, 1, nil)
        else { return nil }
        metadata[kCGImageDestinationLossyCompressionQuality as String] = 0.98
        metadata[kCGImageDestinationEmbedThumbnail as String] = true
        CGImageDestinationAddImage(destination, image, metadata as CFDictionary)
        return CGImageDestinationFinalize(destination) ? result as Data : nil
    }

    var active: Bool { look != .natural || kelvin != nil || ev != 0 || (aperture ?? 16) < 16 }

    // Preview and capture operate in the same unrotated sensor coordinate system.
    func filtered(_ raw: CIImage, depth: DepthGrid?, limit: Int) -> CGImage? {
        let strength = aperture.map(ExposureSettings.blurStrength) ?? 0
        let bounds = raw.extent
        var output = raw
        if let kelvin {
            output = output.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: kelvin, y: 0),
                "inputTargetNeutral": CIVector(x: reference, y: 0)
            ])
        }
        if ev != 0 {
            output = output.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: ev])
        }
        if strength > 0 {
            #if targetEnvironment(simulator)
            // Synthetic near table, focus plane and distant wall. No depth hardware in Simulator.
            let grid = DepthGrid(width: 256, height: 192, limit: limit) { _, row in
                row < 78 ? 0.12 : (row > 145 ? 1.85 : 1)
            }
            #else
            let grid = depth
            #endif
            if let grid {
                output = grid.blur(output, center: center, radius: min(bounds.width,bounds.height) * 0.016 * strength)
            }
        }
        switch look {
        case .natural: break
        case .warm:
            output = output.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1.09, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0.82, w: 0),
                "inputBiasVector": CIVector(x: 0.015, y: 0.004, z: 0, w: 0)
            ])
        case .film:
            output = output.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0.82, kCIInputContrastKey: 0.91
            ])
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        return Self.context.createCGImage(output, from: bounds, format: .RGBA8, colorSpace: colorSpace)
    }

}

private struct FilteredPreview: View {
    let meter: CoachingMeter
    let effects: CaptureEffects
    let zoom: CGFloat
    let orientation: AVCaptureVideoOrientation
    private struct LiveFrame {
        let image: UIImage
        let expires: UInt64?
    }
    @State private var frame: LiveFrame?
    @State private var generation = UUID()

    var body: some View {
        GeometryReader { geometry in
            if effects.active, let frame {
                Image(uiImage: frame.image)
                    .resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .scaleEffect(zoom)
                    .clipped()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        // If depth/input reconfiguration stops delivery, expose the live preview underneath.
        .task(id: frame?.expires) {
            guard let deadline = frame?.expires else { return }
            let now = DispatchTime.now().uptimeNanoseconds
            if deadline > now {
                do { try await Task.sleep(nanoseconds: deadline - now) } catch { return }
            }
            if !Task.isCancelled, frame?.expires == deadline { frame = nil }
        }
        .onAppear { update(effects) }
        .onChange(of: effects) { update($0) }
        .onChange(of: orientation) { _ in frame = nil; update(effects) }
        .onDisappear { update(nil) }
    }

    private func update(_ next: CaptureEffects?) {
        let ticket = UUID()
        generation = ticket
        guard let next, next.active else {
            frame = nil
            meter.setPreview(nil)
            return
        }
        // Render at preview resolution. Discard queued frames after changes or dismissal.
        func render(_ raw: CIImage, orientation: UIImage.Orientation, depth: DepthGrid? = nil) {
            #if targetEnvironment(simulator)
            // A static simulator sample normally has no next frame.
            let expires: UInt64? = ProcessInfo.processInfo.arguments.contains("-previewStall") && next.aperture == 5.6
                ? DispatchTime.now().uptimeNanoseconds + 3_000_000_000 : nil
            #else
            let expires: UInt64? = DispatchTime.now().uptimeNanoseconds + 250_000_000
            #endif
            let scale = min(1, 1280 / max(raw.extent.width, raw.extent.height))
            let small = raw.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            guard let output = next.filtered(small, depth: depth, limit: 128) else { return }
            DispatchQueue.main.async {
                guard generation == ticket else { return }
                if let expires, DispatchTime.now().uptimeNanoseconds >= expires { return }
                frame = LiveFrame(image: UIImage(cgImage: output, scale: 1, orientation: orientation), expires: expires)
            }
        }
        #if targetEnvironment(simulator)
        DispatchQueue.global(qos: .userInitiated).async {
            if let raw = CIImage(image: Camera.sample(for: orientation)) { render(raw, orientation: .up) }
        }
        #else
        meter.setPreview { pixels, depth in
            render(CIImage(cvPixelBuffer: pixels), orientation: .right, depth: depth)
        }
        #endif
    }
}

struct FocusPreview: View {
    @Environment(\.controlAngle) private var controlAngle
    @ObservedObject var camera: Camera
    @Binding var exposure: ExposureSettings
    @Binding var selected: ExposureControl?
    private var coachingBrightness: Bool { selected == .bias }
    private var dialOpen: Bool { selected != nil && !coachingBrightness }
    private struct BrightnessAnchor: Equatable {
        let point: CGPoint?
        let angle: Angle
    }
    @State private var sunPoint: CGPoint?
    @State private var compositionStep = 0
    @GestureState private var pinchScale: CGFloat?

    private func brightnessPosition(_ point: CGPoint?, size: CGSize) -> CGPoint {
        let w = size.width, h = size.height
        if controlAngle == .zero {
            guard let point else { return CGPoint(x: w - 34, y: h / 2) }
            return CGPoint(x: point.x + (point.x > w - 76 ? -54 : 54),
                           y: max(72, min(h - 72, point.y)))
        }
        // Screen-right follows the phone's long axis. Keep the track below the coach.
        let right: CGFloat = controlAngle.degrees > 0 ? 1 : -1
        let anchor = point ?? CGPoint(x: w / 2, y: right > 0 ? h - 88 : 88)
        let preferred = anchor.y + right * 54
        let y = (22...(h - 22)).contains(preferred) ? preferred : anchor.y - right * 54
        let x = max(right > 0 ? 72 : 148, min(w - (right > 0 ? 148 : 72), anchor.x))
        return CGPoint(x: x, y: y)
    }

    private var previewScale: CGFloat {
        #if targetEnvironment(simulator)
        return camera.zoomFactor
        #else
        return 1 // The video output already includes optical and digital zoom.
        #endif
    }

    var body: some View {
        let zoomLabel = "\(Double(camera.zoomFactor).formatted(.number.precision(.fractionLength(0...1))))×"
        GeometryReader { geometry in
            ZStack {
                #if targetEnvironment(simulator)
                Image(uiImage: Camera.sample(for: camera.orientation))
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .scaleEffect(camera.zoomFactor)
                    .clipped()
                #else
                Preview(camera: camera)
                #endif
                FilteredPreview(meter: camera.coaching,
                                effects: CaptureEffects(look: exposure.look, kelvin: camera.meteredExposure.nativeWB ? nil : exposure.whiteBalance,
                                                        reference: exposure.whiteBalance == nil || camera.meteredExposure.nativeWB ? 5500 : camera.meteredExposure.temperature,
                                                        aperture: exposure.virtualAperture,
                                                        ev: exposure.digitalEV, center: camera.sensorCenter),
                                zoom: previewScale, orientation: camera.orientation)
                #if targetEnvironment(simulator)
                Text("시뮬레이터 · 샘플 촬영")
                    .font(.caption2.weight(.medium))
                    .padding(7).background(.black.opacity(0.56), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(12).allowsHitTesting(false)
                    .opacity(dialOpen || controlAngle != .zero ? 0 : 1)
                #endif
                if let point = camera.focusPoint {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(.yellow, lineWidth: 2)
                        .shadow(radius: 2)
                        .frame(width: 62, height: 62)
                        .position(point)
                        .accessibilityElement()
                        .accessibilityLabel("초점 지점")
                        .accessibilityIdentifier("focus-marker")
                        .allowsHitTesting(false)
                } else if camera.focusUnavailable {
                    Text("초점을 조절할 수 없어요.")
                        .padding(10)
                        .background(.black.opacity(0.65), in: Capsule())
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                camera.focus(at: tap.location, in: geometry.size)
            })
            .simultaneousGesture(DragGesture(minimumDistance: 36).onEnded { drag in
                guard pinchScale == nil, selected == nil, !camera.busy else { return }
                let v = drag.translation
                let sign: CGFloat = controlAngle.degrees > 0 ? 1 : -1
                let dx = controlAngle == .zero ? v.width : sign * v.height
                let dy = controlAngle == .zero ? v.height : -sign * v.width
                compositionStep += abs(dx) > abs(dy) ? (dx < 0 ? 1 : -1) : (dy > 0 ? 1 : -1)
            })
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("focus-preview")
            .onChange(of: camera.focusPoint) { point in
                if let point { sunPoint = point }
            }
            .task(id: BrightnessAnchor(point: sunPoint, angle: controlAngle)) {
                guard sunPoint != nil else { return }
                try? await Task.sleep(for: .seconds(5))
                if !Task.isCancelled { sunPoint = nil }
            }
            .overlay {
                if let limits = camera.exposureCapabilities, limits.biasEV != nil,
                   sunPoint != nil || coachingBrightness {
                    FocusBrightness(ev: $exposure.bias, pinching: pinchScale != nil, values: ExposureControl.bias.values(in: limits))
                        .id(controlAngle.degrees)
                        .position(brightnessPosition(sunPoint, size: geometry.size))
                        .disabled(camera.busy)
                }
            }
            .overlay(alignment: .top) {
                CoachingOverlay(camera: camera, exposure: exposure, selected: $selected, compositionStep: compositionStep)
            }
            // Both pinch contacts must share a recognizer, including the coach swipe area.
            .simultaneousGesture(
                MagnificationGesture().updating($pinchScale) { scale, value, _ in value = scale }
            )
            .onChange(of: pinchScale) { camera.updatePinch($0) }
            .overlay(alignment: .bottom) {
                if !dialOpen {
                    HStack(spacing: 5) {
                        ForEach(camera.lensStops, id: \.self) { stop in
                            let title = Double(stop).formatted(.number.precision(.fractionLength(0...1))) + "×"
                            Button { camera.selectZoom(stop) } label: {
                                Text(stop == 1 && camera.lensStops.count == 1 ? zoomLabel : title)
                                    .rotationEffect(controlAngle)
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(abs(camera.zoomFactor - stop) < 0.01 ? Color.mint : .white)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .background(.ultraThinMaterial, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(stop == 1 ? "줌 초기화" : title)
                            .accessibilityValue(zoomLabel)
                            .accessibilityIdentifier(stop == 1 ? "camera.zoom" : "camera.zoom." + title)
                            .disabled(camera.zoomFactor == stop || camera.busy)
                        }
                        if camera.lensStops.count > 1 && !camera.lensStops.contains(camera.zoomFactor) {
                            Text(zoomLabel).font(.caption.monospacedDigit()).foregroundStyle(.mint).rotationEffect(controlAngle)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }
}

private struct RecentComparison: View {
    let shots: [Shot]

    var body: some View {
        if shots.isEmpty {
            Text("사진을 찍으면 여기에 저장돼요.")
        } else if shots.count == 1 {
            Text("한 장 더 찍으면 최근 두 장을 비교할 수 있어요.")
        } else {
            DisclosureGroup("최근 두 장 비교") {
                HStack(alignment: .top, spacing: 12) {
                    comparisonColumn(shots[1], title: "이전 사진")
                    comparisonColumn(shots[0], title: "최근 사진")
                }
                .padding(.vertical, 6)
            }
        }
    }

    private func comparisonColumn(_ shot: Shot, title: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            if let look = shot.look { Text(look.rawValue) }
            ComparisonImage(shot: shot)
            Text(shot.date, format: .dateTime.hour().minute().second())
                .foregroundStyle(.secondary)
            Text("ISO " + (shot.iso?.formatted() ?? "—"))
            Text("셔터 " + shutterLabel(shot.exposureSeconds))
            if let aperture = shot.virtualAperture {
                Text("가상 " + ExposureControl.aperture.label(aperture))
            }
            Text("배율 " + (shot.zoom.map { $0.formatted(.number.precision(.fractionLength(0...2))) + "×" } ?? "—"))
        }
        .font(.caption.monospacedDigit())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func shutterLabel(_ seconds: Double?) -> String {
        guard let seconds, seconds > 0 else { return "—" }
        if seconds < 0.5 { return "1/" + (1 / seconds).rounded().formatted() + "초" }
        return seconds.formatted(.number.precision(.fractionLength(0...3))) + "초"
    }
}

private struct ComparisonImage: View {
    let shot: Shot
    var compact = false
    @State private var thumbnail: UIImage?

    var body: some View {
        Color.black.aspectRatio(compact ? 1 : 3.0 / 4, contentMode: .fit)
            .overlay {
                if let thumbnail {
                    Image(uiImage: thumbnail).resizable().aspectRatio(contentMode: compact ? .fill : .fit)
                        .accessibilityLabel(compact ? "보관함 미리보기" : "비교 사진")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .task(id: shot.id) {
                thumbnail = nil
                let url = shot.file
                let maximumSize = compact ? 160 : 840
                let image = await Task.detached(priority: .userInitiated) {
                    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil as UIImage? }
                    let options: [CFString: Any] = [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: maximumSize
                    ]
                    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
                        .map { UIImage(cgImage: $0) }
                }.value
                if !Task.isCancelled { thumbnail = image }
            }
    }
}

private struct SavedLookImage: View {
    let shot: Shot
    let image: UIImage
    @State private var original: UIImage?

    var body: some View {
        Image(uiImage: original ?? image).resizable().scaledToFit()
        if let look = shot.look, look != .natural {
            Text(original == nil ? look.rawValue + " · 길게 눌러 원래 색감" : "원래 색감")
                .font(.subheadline).padding(12).contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 0.15, pressing: { pressing in
                    original = pressing ? UIImage(contentsOfFile: shot.folder.appendingPathComponent("natural.jpg").path) : nil
                }, perform: {})
        }
    }
}

private struct ShotExplanation: View {
    let shot: Shot
    @State private var expanded = false
    var body: some View {
        Button {
            expanded.toggle()
        } label: {
            Label("촬영 정보와 팁", systemImage: expanded ? "chevron.up" : "chevron.down")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }.buttonStyle(.borderless)
        if expanded {
            switch shot.look ?? .natural {
            case .natural: Text("추가 색감 효과 없이 촬영했어요.")
            case .warm: Text("붉은 기운을 더하고 파란빛을 줄여 따뜻하게 표현했어요.")
            case .film: Text("채도와 대비를 낮춰 밝고 어두운 부분의 차이를 부드럽게 만들었어요.")
            }
            if let aperture = shot.virtualAperture {
                Text("가상 조리개 " + ExposureControl.aperture.label(aperture) + " 설정 · 깊이 정보가 있을 때 조리개 숫자를 낮추면 배경이 더 흐려져요.")
            }
            if let time = shot.exposureSeconds, time > 1.0 / 60 {
                Text("움직임이 흐릿하면 셔터 시간을 더 짧게 설정해 보세요.")
            }
            Text("구도를 비교하려면 색감을 그대로 두고 피사체 위치만 바꿔 한 장 더 찍어 보세요.")
        }
    }
}

private struct CountdownOverlay: View {
    let seconds: Int
    let rotation: Angle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private var corner: Alignment {
        if rotation.degrees > 0 { return .bottomTrailing }
        if rotation.degrees < 0 { return .topLeading }
        return .topTrailing
    }

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0/30, paused: reduceMotion)) { tick in
                let t = tick.date.timeIntervalSince(start).truncatingRemainder(dividingBy: 1)
                let first = exp(-pow((t-0.10)/0.085,2))
                let second = exp(-pow((t-0.34)/0.10,2))
                let pulse = reduceMotion ? 0.75 : 0.28 + 0.70 * first + 0.45 * second
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .strokeBorder(Color.mint.opacity(pulse), lineWidth: 2.5)
                    .shadow(color: .mint.opacity(pulse*0.65),radius: 4)
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
            Text("\(seconds)")
                .font(.system(size: 25,weight: .bold,design: .rounded).monospacedDigit())
                .foregroundStyle(.black).frame(width: 38,height: 38)
                .background(.mint,in: Circle()).rotationEffect(rotation)
                .accessibilityIdentifier("steady-status")
                .accessibilityValue("자동 촬영까지 \(seconds)초")
                .padding(.horizontal,10)
                .padding(.vertical,4)
                .frame(maxWidth: .infinity,maxHeight: .infinity,alignment: corner)
        }
    }
}

struct CameraScreen: View {
    @State private var exposure = ExposureSettings()
    @State private var showingDetails = false
    @State private var showingSave = false
    @State private var selectedControl: ExposureControl?

    @StateObject private var camera = Camera()
    @Environment(\.scenePhase) private var phase
    @State private var entered = false
    @State private var album = false
    @State private var deletion: Shot?
    @State private var exporting: UUID?
    @State private var exportMessage: String?

    @MainActor private func exportPhoto(_ shot: Shot) async {
        guard exporting == nil else { return }
        exporting = shot.id
        defer { exporting = nil }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            exportMessage = "사진 추가 권한이 필요해요. 설정에서 Nowgether의 사진 접근을 허용해 주세요."
            return
        }
        let file = shot.file
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.creationDate = shot.date
                request.addResource(with: .photo, fileURL: file, options: nil)
            }
            exportMessage = "사진 앱에 저장했어요."
        } catch {
            exportMessage = "사진을 저장하지 못했어요. 저장 공간과 사진 접근 권한을 확인해 주세요."
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    private func simulate(_ name: Notification.Name) {
        NotificationCenter.default.post(name: name, object: camera.session)
    }
    #endif

    private var rotation: Angle {
        switch camera.orientation {
        case .landscapeRight: return .degrees(90)
        case .landscapeLeft: return .degrees(-90)
        default: return .zero
        }
    }

    @ViewBuilder private var modes: some View {
        if let limits = camera.exposureCapabilities {
            HStack(spacing: 4) {
                if showingDetails {
                    ModeSelector(limits: limits, reading: camera.meteredExposure,
                                 settings: $exposure, selected: $selectedControl)
                } else {
                    Spacer()
                    if showingSave && !camera.busy && rotation == .zero {
                        Button {
                            showingSave = false
                            camera.cancelHold()
                            album = true
                        } label: {
                            Label("저장됨 · 보기", systemImage: "checkmark.circle.fill")
                                .font(.subheadline.bold()).foregroundStyle(.mint)
                                .frame(minHeight: 44)
                        }.accessibilityIdentifier("saved-result")
                    }
                    Text(exposure.mode).bold().foregroundStyle(.mint)
                        .rotationEffect(rotation)
                        .accessibilityIdentifier("capture-mode")
                    if let kelvin = exposure.whiteBalance {
                        Text(ExposureControl.wb.label(kelvin)).font(.caption.monospacedDigit())
                            .rotationEffect(rotation)
                    }
                    Spacer()
                }
                Button {
                    camera.cancelHold()
                    selectedControl = nil
                    showingDetails.toggle()
                } label: {
                    Image(systemName: showingDetails ? "xmark" : "slider.horizontal.3")
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.12), in: Circle())
                        .rotationEffect(rotation)
                }
                .accessibilityLabel(showingDetails ? "상세 조절 닫기" : "상세 조절")
                .accessibilityIdentifier("capture-details")
            }
            .padding(.horizontal, 8)
            .disabled(camera.busy)
            .task(id: exposure) { await camera.meter(exposure, limits: limits) }
        } else {
            Text("nowgether").font(.title.bold())
        }
    }

    private var cameraPanel: some View {
        VStack(spacing: 8) {
            modes
            #if DEBUG && targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-simulateCaptureEvents") {
                HStack {
                    Button("중단") { simulate(AVCaptureSession.wasInterruptedNotification) }
                    Button("복구") { simulate(AVCaptureSession.interruptionEndedNotification) }
                    Button("오류") { simulate(AVCaptureSession.runtimeErrorNotification) }
                }
            }
            #endif
            ZStack {
                Color.black
                switch camera.state {
                case .idle:
                    VStack(spacing: 18) {
                        Image(systemName: "viewfinder").font(.system(size: 48)).foregroundStyle(.mint)
                        Text("간직하고 싶은 한 장").font(.title2.bold())
                        Text("색감을 고르고 원하는 순간에 찍어 보세요.\n사진은 이 기기의 보관함에 저장돼요.")
                            .multilineTextAlignment(.center).foregroundStyle(.secondary)
                        Button("카메라 열기") { entered = true; camera.resume() }
                            .buttonStyle(.borderedProminent).tint(.mint).foregroundStyle(.black)
                            .controlSize(.large)
                    }
                case .starting: Color.black
                case .interrupted: Text("카메라 사용이 잠시 중단됐어요.")
                case .ready:
                    FocusPreview(camera: camera, exposure: $exposure, selected: $selectedControl)
                        .overlay {
                            if let notice = camera.exposureNotice {
                                Text(notice).font(.caption.bold()).padding(6)
                                    .background(.black.opacity(0.55), in: Capsule())
                                    .rotationEffect(rotation).allowsHitTesting(false)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .overlay(alignment: .bottom) {
                            if let limits = camera.exposureCapabilities, let control = selectedControl, control != .bias {
                                let values = control.values(in: limits)
                                if !values.isEmpty {
                                    VStack(spacing: 4) {
                                        ExposureScale(control: control, values: values,
                                                      automaticValue: camera.meteredExposure.value(for: control),
                                                      settings: $exposure)
                                            .id(control)
                                        Button {
                                            exposure[control] = nil
                                            if control == .shutter { exposure.iso = nil }
                                        } label: { Text("자동").rotationEffect(rotation) }
                                            .font(.subheadline.bold()).frame(minWidth: 72, minHeight: 44)
                                            .foregroundStyle(.mint)
                                    }
                                    .padding(.vertical, 6)
                                    .background(.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 18))
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .padding(8)
                                    .padding(rotation.degrees < 0 ? .leading : .trailing, rotation == .zero ? 0 : 76)
                                    .disabled(camera.busy)
                                }
                            }
                        }
                case .denied, .restricted:
                    VStack(spacing: 24) {
                        if camera.state == .denied {
                            Text("사진을 찍으려면 카메라 접근을 허용해 주세요.")
                            Button("설정 열기") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                        } else {
                            Text("기기에서 카메라 사용이 제한되어 있어요.")
                        }
                        Button("닫기") {
                            entered = false
                            camera.pause()
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding()
                case .failed: Button("카메라 다시 열기") { camera.resume() }
                }
            }
            if showingDetails {
                exposurePanel
            } else if camera.state == .ready {
                HStack(spacing: 8) {
                    ForEach(PhotoLook.allCases, id: \.self) { look in
                        let active = exposure.look == look
                        Button { exposure.look = look } label: {
                            Text(look.rawValue).font(.subheadline.bold())
                                .rotationEffect(rotation)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .foregroundStyle(active ? Color.mint : .white)
                                .background(active ? Color.mint.opacity(0.18) : .white.opacity(0.07),
                                            in: RoundedRectangle(cornerRadius: 16))
                        }
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }.padding(.horizontal, 14).disabled(camera.busy)
            }
        }
        .onChange(of: exposure) { _ in camera.clearExposureNotice() }
    }

    @ViewBuilder private var exposurePanel: some View {
        if let limits = camera.exposureCapabilities {
            ExposurePanel(limits: limits, settings: $exposure, selected: $selectedControl,
                          reading: camera.meteredExposure)
                .disabled(camera.busy)
        }
    }

    private var holdButton: some View {
        let armed = camera.autoShutter
        let counting = camera.remaining != nil
        return Button { camera.toggleHold() } label: {
            VStack(spacing: 1) {
                Image(systemName: counting ? "xmark" : "timer").font(.system(size: 17,weight: .semibold))
                Text(counting ? "취소" : "3초").font(.caption2.bold())
            }
            .frame(width: 44,height: 44)
            .foregroundStyle(armed ? Color.black : .white)
            .background(armed ? Color.yellow : .white.opacity(0.12), in: Circle())
            .rotationEffect(rotation)
        }
        .accessibilityIdentifier("steady-shutter")
        .accessibilityLabel(armed ? "구도 자동 촬영 끄기" : "구도 자동 촬영 켜기")
        .accessibilityValue(armed ? "켜짐" : "꺼짐")
        .disabled(camera.state != .ready || camera.busy)
    }

    private var captureBar: some View {
        HStack {
            Button { camera.cancelHold(); album = true } label: {
                Group {
                    if let shot = camera.shots.first {
                        ComparisonImage(shot: shot, compact: true).rotationEffect(rotation).accessibilityHidden(true)
                    } else {
                        Image(systemName: "photo.on.rectangle").font(.title2)
                    }
                }
                .frame(width: 48, height: 48).background(.white.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.5)))
            }.foregroundStyle(.white).accessibilityLabel("보관함 \(camera.shots.count)")
            Spacer()
            Button { camera.shoot(exposure: exposure) } label: {
                Circle().fill(.white).frame(width: 64, height: 64).padding(5).overlay(Circle().stroke(.white, lineWidth: 2))
            }.accessibilityLabel("촬영").disabled(camera.state != .ready || camera.busy)
                .opacity(camera.state == .ready && !camera.busy ? 1 : 0.35)
            Spacer().overlay { holdButton }
            Group {
                if camera.busy { ProgressView().accessibilityLabel("저장 중") }
                else {
                    Button { camera.cancelHold(); exposure = ExposureSettings(); selectedControl = nil } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .rotationEffect(rotation)
                            .font(.title3).frame(width: 48, height: 48)
                            .background(.white.opacity(0.12), in: Circle())
                    }.foregroundStyle(.mint).accessibilityLabel("전체 자동")
                        .disabled(camera.state != .ready)
                }
            }.frame(width: 48)
        }
        .padding(.horizontal, 26).padding(.bottom, 6)
    }

    var body: some View {
        VStack(spacing: 8) {
            cameraPanel
            captureBar
        }
        .task(id: camera.lastSaved) {
            showingSave = camera.lastSaved != nil && !album
            guard showingSave else { return }
            do { try await Task.sleep(nanoseconds: 4_000_000_000) } catch { return }
            showingSave = false
        }
        .onChange(of: album) { if $0 { showingSave = false } }
        .environment(\.controlAngle, rotation)
        .onChange(of: exposure) { _ in camera.cancelHold() }
        .onChange(of: selectedControl) { if $0 != nil { camera.cancelHold() } }
        .onChange(of: camera.zoomFactor) { _ in camera.cancelHold() }
        .overlay {
            if let seconds = camera.remaining {
                CountdownOverlay(seconds: seconds, rotation: rotation)
                    .allowsHitTesting(false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            camera.rotate(to: UIDevice.current.orientation)
        }
        .background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
        .onAppear {
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            camera.rotate(to: UIDevice.current.orientation)
            #if !targetEnvironment(simulator)
            if AVCaptureDevice.authorizationStatus(for: .video) == .authorized && !entered {
                entered = true
                camera.resume()
            }
            #else
            entered = camera.state == .ready
            #endif
            // Queue library validation after session startup, never ahead of it.
            camera.refresh()
        }
        .onDisappear { camera.cancelHold(); UIDevice.current.endGeneratingDeviceOrientationNotifications() }
        .onChange(of: phase) { value in
            if value == .active && entered && !album { camera.resume() }
            else if value != .active { camera.pause() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.wasInterruptedNotification, object: camera.session)
            .receive(on: DispatchQueue.main)) { _ in camera.interruptionBegan() }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.interruptionEndedNotification, object: camera.session)
            .receive(on: DispatchQueue.main)) { _ in
            if camera.state == .interrupted && entered && !album && phase == .active { camera.resume() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification, object: camera.session)
            .receive(on: DispatchQueue.main)) { _ in camera.sessionFailed() }
        .sheet(isPresented: $album, onDismiss: { if entered && phase == .active { camera.resume() } }) {
            NavigationStack {
                if camera.damaged > 0 {
                    Text("읽을 수 없는 사진 \(camera.damaged)장은 원본을 보관 중입니다.")
                }
                List {
                    RecentComparison(shots: camera.shots)
                    ForEach(camera.shots) { shot in
                        if let image = UIImage(contentsOfFile: shot.file.path) {
                            SavedLookImage(shot: shot, image: image)
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(shot.date.formatted())
                                    #if DEBUG
                                    if let ms = camera.saveTimes[shot.id] {
                                        Text("저장 소요 \(ms) ms")
                                            .font(.caption.monospacedDigit())
                                            .accessibilityIdentifier("debug-save-time")
                                    }
                                    #endif
                                    if shot.iso != nil || shot.exposureSeconds != nil {
                                        Text(shot.exposureLabel).font(.caption.monospacedDigit())
                                    }
                                }
                                Spacer()
                                Button {
                                    Task { await exportPhoto(shot) }
                                } label: {
                                    Label(exporting == shot.id ? "저장 중" : "사진에 저장", systemImage: "square.and.arrow.down")
                                        .font(.subheadline).fixedSize()
                                }
                                .accessibilityIdentifier("export-photo")
                                .disabled(exporting != nil)
                                Button("삭제", role: .destructive) { deletion = shot }
                                    .disabled(exporting != nil)
                            }
                            .buttonStyle(.borderless)
                            ShotExplanation(shot: shot)
                        }
                    }
                }
                .navigationTitle("보관함 · \(camera.shots.count)")
                .alert(exportMessage ?? "", isPresented: Binding(
                    get: { exportMessage != nil },
                    set: { if !$0 { exportMessage = nil } })) {
                    Button("확인") { exportMessage = nil }
                }
                .interactiveDismissDisabled(exporting != nil)
                .toolbar { Button("닫기") { album = false }.disabled(exporting != nil) }
                .alert("이 사진을 삭제할까요?", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), presenting: deletion) { item in
                    Button("삭제", role: .destructive) { camera.remove(item) }
                    Button("취소", role: .cancel) {}
                }
            }.onAppear { camera.pause() }
        }
        .alert(camera.error ?? "", isPresented: Binding(get: { camera.error != nil }, set: { if !$0 { camera.error = nil } })) { Button("확인") {} }
        .task {
            while !Task.isCancelled {
                if camera.state == .ready { camera.refreshMeteredExposure() }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
    }
}

extension Camera {
    func clearExposureNotice() { exposureNotice = nil }

    @MainActor func meter(_ settings: ExposureSettings, limits: ExposureCapabilities) async {
        #if !targetEnvironment(simulator)
        let ticket = attempt
        // Coalesce intermediate ticks. The shutter always submits its own snapshot.
        try? await Task.sleep(nanoseconds: 45_000_000)
        repeat {
            guard !Task.isCancelled, attempt == ticket, state == .ready else { return }
            if !busy {
                let ok: Bool = await withCheckedContinuation { continuation in
                    queue.async(execute: DispatchWorkItem { [self] in
                        guard prepareInput(for: settings),
                              let input = session.inputs.first as? AVCaptureDeviceInput else {
                            continuation.resume(returning: false)
                            return
                        }
                        let current = ExposureCapabilities(device: input.device, output: output)
                        continuation.resume(returning: configureExposure(settings, current))
                    })
                }
                guard !Task.isCancelled, attempt == ticket else { return }
                if !ok {
                    error = "노출 설정을 적용할 수 없어요. 전체 자동으로 돌아가 주세요."
                    return
                }
                if (settings.iso == nil) == (settings.seconds == nil) { return }
            }
            try? await Task.sleep(nanoseconds: 400_000_000)
        } while !Task.isCancelled
        #endif
    }

    private func configureExposure(_ settings: ExposureSettings, _ limits: ExposureCapabilities,
                                   balanceReady: DispatchGroup? = nil,
                                   completion: ((CMTime) -> Void)? = nil) -> Bool {
        guard let device = (session.inputs.first as? AVCaptureDeviceInput)?.device,
              let target = settings.target(in: limits, currentISO: Double(device.iso),
                  duration: device.exposureDuration.seconds, meterOffset: Double(device.exposureTargetOffset),
                  activeBias: Double(device.exposureTargetBias)) else { return false }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if device.supportsKelvin {
                if let kelvin = settings.whiteBalance {
                    let gains = device.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                        temperature: Float(kelvin), tint: 0))
                    guard gains.redGain.isFinite, gains.greenGain.isFinite, gains.blueGain.isFinite else { return false }
                    func clamp(_ gain: Float) -> Float { min(device.maxWhiteBalanceGain, max(1, gain)) }
                    let safe = AVCaptureDevice.WhiteBalanceGains(redGain: clamp(gains.redGain),
                        greenGain: clamp(gains.greenGain), blueGain: clamp(gains.blueGain))
                    if let balanceReady {
                        balanceReady.enter()
                        device.setWhiteBalanceModeLocked(with: safe) { _ in balanceReady.leave() }
                    } else {
                        device.setWhiteBalanceModeLocked(with: safe, completionHandler: nil)
                    }
                } else if device.whiteBalanceMode != .continuousAutoWhiteBalance {
                    device.whiteBalanceMode = .continuousAutoWhiteBalance
                }
            }
            switch target {
            case .automatic(let bias):
                if device.exposureMode != .continuousAutoExposure {
                    guard device.isExposureModeSupported(.continuousAutoExposure) else { return false }
                    device.exposureMode = .continuousAutoExposure
                }
                if limits.biasEV?.contains(bias) == true {
                    device.setExposureTargetBias(Float(bias), completionHandler: completion)
                } else if bias == 0 {
                    completion?(.zero)
                } else { return false }
            case .manual(let iso, let seconds):
                guard device.isExposureModeSupported(.custom) else { return false }
                let format = device.activeFormat
                let time = CMTime(seconds: seconds, preferredTimescale: 1_000_000_000)
                device.setExposureModeCustom(duration: min(format.maxExposureDuration,
                    max(format.minExposureDuration, time)), iso: Float(iso), completionHandler: completion)
            }
            return true
        } catch { return false }
    }
}

private struct ModeSelector: View {
    let limits: ExposureCapabilities
    let reading: MeteredExposure
    @Binding var settings: ExposureSettings
    @Binding var selected: ExposureControl?
    @Namespace private var focus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlAngle) private var controlAngle
    private let modes = ["M", "AUTO", "S", "A"]
    private var current: Int { modes.firstIndex(of: settings.mode) ?? 0 }

    private func move(_ delta: Int) {
        guard modes.indices.contains(current + delta) else { return }
        let mode = modes[current + delta]
        var next = settings
        for item in [ExposureControl.iso, .shutter] {
            let lock = mode == "M" || (item == .shutter && mode == "S")
            let value = reading.value(for: item)
            next[item] = lock ? (settings[item] ?? item.values(in: limits).min { abs($0 - value) < abs($1 - value) }) : nil
        }
        if mode == "A" { next.virtualAperture = settings.virtualAperture ?? 5.6 }
        if mode == "AUTO" { next.virtualAperture = nil }
        guard next.mode == mode else { return }
        selected = nil
        settings = next
        UISelectionFeedbackGenerator().selectionChanged()
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(modes.indices, id: \.self) { index in
                let active = index == current
                Text(modes[index])
                    .font(.headline.bold())
                    .lineLimit(1).minimumScaleFactor(0.55)
                    .frame(width: controlAngle == .zero ? 68 : 36)
                    .rotationEffect(controlAngle)
                    .foregroundStyle(active ? Color.mint : .white.opacity(0.68))
                    .frame(maxWidth: 76, minHeight: 44)
                    .overlay(alignment: .bottom) {
                        if active {
                            Capsule().fill(.mint).frame(width: 32, height: 3)
                                .matchedGeometryEffect(id: "selection", in: focus)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { move(index - current) }
                    .accessibilityIdentifier(active ? "exposureMode" : "mode-\(modes[index])")
                    .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: current)
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { drag in
            let delta = drag.translation.width
            let cross = drag.translation.height
            if abs(delta) > max(30, abs(cross)) { move(delta < 0 ? 1 : -1) }
        })

    }
}

private struct FocusBrightness: View {
    @Environment(\.controlAngle) private var angle
    private var horizontal: Bool { angle != .zero }
    private var sign: CGFloat { angle.degrees > 0 ? 1 : -1 }
    @Binding var ev: Double?
    let pinching: Bool
    let values: [Double]
    @State private var origin: Double?
    private func set(_ value: Double) {
        let tick = values.min { abs($0 - value) < abs($1 - value) }
        ev = tick == 0 ? nil : tick
    }
    var body: some View {
        ZStack {
            Rectangle().frame(width: horizontal ? 120 : 1, height: horizontal ? 1 : 120).opacity(0.65)
            Image(systemName: "sun.max.fill").font(.title3)
                .shadow(radius: 2)
                .offset(x: horizontal ? sign * 20 * CGFloat(ev ?? 0) : 0, y: horizontal ? 0 : -20 * CGFloat(ev ?? 0))
        }
        .foregroundStyle(.yellow).frame(width: horizontal ? 144 : 44, height: horizontal ? 44 : 144)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 2).onChanged { drag in
            guard !pinching else { return }
            if origin == nil { origin = ev ?? 0 }
            let upward = horizontal ? sign * drag.translation.width : -drag.translation.height
            set((origin ?? 0) + Double(upward) / 40)
        }.onEnded { _ in origin = nil })
        .onTapGesture(count: 2) { ev = nil }
        .accessibilityElement().accessibilityLabel("밝기")
        .accessibilityIdentifier("focus-brightness")
        .accessibilityValue(ExposureControl.bias.label(ev ?? 0))
        .accessibilityAdjustableAction { direction in set((ev ?? 0) + (direction == .increment ? 0.1 : -0.1)) }
    }
}

private struct ExposurePanel: View {
    let limits: ExposureCapabilities
    @Binding var settings: ExposureSettings
    @Binding var selected: ExposureControl?
    let reading: MeteredExposure

    @Environment(\.controlAngle) private var controlAngle

    var body: some View {
        HStack(spacing: 8) {
            control(.aperture)
            control(.wb)
            control(.shutter)
        }.padding(.horizontal, 14)
    }

    private func control(_ item: ExposureControl) -> some View {
        let supported = !item.values(in: limits).isEmpty
        let value = settings[item].map(item.label) ?? (supported ? "AUTO" : "미지원")
        let accent: Color = .mint
        return Button { selected = selected == item ? nil : item } label: {
            VStack(spacing: 2) {
                Text(item == .wb ? "WB" : (item == .aperture ? "조리개" : item.title)).font(.caption).foregroundStyle(.secondary)
                Text(settings[item] == nil && supported && item != .aperture && item != .wb ? item.label(reading.value(for: item)) : value).font(.headline.monospacedDigit())
                    .foregroundStyle(selected == item || settings[item] != nil ? accent : .white)
            }
            .lineLimit(1).minimumScaleFactor(0.52).allowsTightening(true)
            .frame(width: controlAngle == .zero ? nil : 44)
            .rotationEffect(controlAngle)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(selected == item ? accent.opacity(0.18) : .white.opacity(0.055),
                        in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title + " " + value)
        .accessibilityIdentifier("exposure-\(item)")
        .disabled(!supported)
    }
}

private struct ExposureScale: View {
    @Environment(\.controlAngle) private var controlAngle
    let control: ExposureControl
    let values: [Double]
    let automaticValue: Double
    @Binding var settings: ExposureSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @State private var position: Double?
    @State private var dragOrigin: Double?
    @State private var settling: Task<Void, Never>?
    @State private var feedback = UISelectionFeedbackGenerator()

    private let arcStep = 24.0 / 486
    private var accent: Color { control != .shutter ? .mint : Color(red: 0.79, green: 0.71, blue: 1) }
    private var index: Int { nearest(to: settings[control] ?? automaticValue) }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let offset = position ?? Double(index)
            let baseline = nearest(to: automaticValue)
            ZStack {
                ForEach(values.indices, id: \.self) { i in
                    let relative = Double(i) - offset
                    if abs(relative) < 8.5 {
                        arcMark(i, relative: relative, baseline: baseline, size: size)
                    }
                }
                Capsule().fill(accent)
                    .frame(width: 3, height: 26)
                    .position(x: size.width / 2, y: 23)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 6)
                .onChanged { drag in dragChanged(drag, width: size.width) }
                .onEnded { _ in dragEnded() })
        }
        .frame(height: 112)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(control.title + " 조절 · AUTO 기준 " + control.label(values[nearest(to: automaticValue)]))
        .accessibilityValue(settings[control].map(control.label) ?? "AUTO")
        .accessibilityIdentifier("exposure-scale-\(control)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: choose(Int(bounded(Double(index + 1))))
            case .decrement: choose(Int(bounded(Double(index - 1))))
            @unknown default: break
            }
        }
        .onChange(of: settings[control]) { if $0 == nil { resetMotion() } }
        .onChange(of: automaticValue) { _ in if settings[control] == nil { resetMotion() } }
        .onChange(of: values) { _ in resetMotion() }
        .onChange(of: isEnabled) { if !$0 { resetMotion() } }
        .onDisappear { resetMotion() }
    }

    private func arcMark(_ i: Int, relative: Double, baseline: Int, size: CGSize) -> some View {
        let angle = relative * arcStep
        let radius = min(size.width, 420) * 486 / 390
        let pivotY = 15 + radius
        let major: Bool
        if control == .wb {
            major = (i - baseline).isMultiple(of: 5)
        } else if control == .aperture {
            major = [1.2, 1.8, 2.8, 4, 5.6, 8, 11, 16].contains(values[i])
        } else {
            major = i == 0 || i == values.count - 1
                || ((i - baseline).isMultiple(of: 3) && i > 1 && i < values.count - 2)
                || i == baseline
        }
        return VStack(spacing: 1) {
            Capsule()
                .fill(i == index ? accent : .white.opacity(major ? 0.90 : 0.55))
                .frame(width: major ? 2 : 1, height: major ? 15 : 8)
                .accessibilityHidden(true)
            if major {
                Button { choose(i) } label: {
                    Text(control.label(values[i]))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: controlAngle == .zero ? 50 : 40)
                        .rotationEffect(.radians(controlAngle == .zero ? 0 : controlAngle.radians - angle))
                        .font(.caption.monospacedDigit().weight(i == index ? .bold : .medium))
                        .frame(width: 52, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(i == index ? accent : .white)
            }
        }
        .frame(width: 52, height: 60, alignment: .top)
        .rotationEffect(.radians(angle), anchor: .top)
        .position(x: size.width / 2 + sin(angle) * radius, y: pivotY - cos(angle) * radius + 30)
        .opacity(min(1, max(0, 8.5 - abs(relative))))
        .accessibilityHidden(abs(relative) > 7)
    }

    private func nearest(to value: Double) -> Int {
        values.indices.min { abs(values[$0] - value) < abs(values[$1] - value) } ?? 0
    }

    private func bounded(_ value: Double) -> Double {
        min(Double(max(0, values.count - 1)), max(0, value))
    }

    private func select(_ next: Int) {
        guard values.indices.contains(next), settings[control] != values[next] else { return }
        settings[control] = values[next]
        feedback.selectionChanged()
        feedback.prepare()
    }

    private func travel(_ translation: CGSize, width: CGFloat) -> Double {
        -translation.width / max(1, min(width, 420) * 24 / 390)
    }

    private func dragChanged(_ drag: DragGesture.Value, width: CGFloat) {
        if dragOrigin == nil {
            let horizontal = abs(drag.translation.width)
            let verticalDistance = abs(drag.translation.height)
            guard horizontal > verticalDistance else { return }
            settling?.cancel()
            dragOrigin = position ?? Double(index)
            feedback.prepare()
        }
        guard let origin = dragOrigin else { return }
        let current = bounded(origin + travel(drag.translation, width: width))
        position = current
        select(Int(current.rounded()))
    }

    private func dragEnded() {
        guard dragOrigin != nil, let current = position else { return }
        dragOrigin = nil
        // The last displayed selection is authoritative. Only animate the marks.
        settle(from: current, to: index)
    }

    private func choose(_ target: Int) {
        let current = position ?? Double(index)
        select(target)
        settle(from: current, to: target)
    }

    private func settle(from start: Double, to target: Int) {
        settling?.cancel()
        let distance = Double(target) - start
        if reduceMotion || abs(distance) < 0.01 {
            position = nil
            return
        }

        let duration = min(0.36, 0.16 + abs(distance) * 0.045)
        position = start
        settling = Task { @MainActor in
            let started = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled {
                let elapsed = ProcessInfo.processInfo.systemUptime - started
                if elapsed >= duration {
                    position = nil
                    settling = nil
                    return
                }
                let progress = 1 - pow(1 - elapsed / duration, 3)
                let current = start + distance * progress
                position = current
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func resetMotion() {
        settling?.cancel()
        settling = nil
        dragOrigin = nil
        position = nil
    }
}
