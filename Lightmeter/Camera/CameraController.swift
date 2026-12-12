import AVFoundation
import Observation

enum ExposureWarning {
    case tooBright, tooDark

    var title: String {
        switch self {
        case .tooBright: "Too bright"
        case .tooDark: "Too dark"
        }
    }
}

enum CameraLens {
    case main, telephoto
}

/// Runs the camera and turns each frame into an EV100 reading.
@Observable
final class CameraController: NSObject, @unchecked Sendable {
    enum Status { case idle, running, denied, unavailable }

    private(set) var status: Status = .idle
    /// Smoothed EV100 of the metered region, without calibration.
    private(set) var ev100: Double?
    private(set) var warning: ExposureWarning?
    private(set) var lens: CameraLens = .main
    private(set) var isLowLightFallback = false
    /// Zoom compared with the main camera, for example 5 for the telephoto.
    private(set) var effectiveZoom: Double = 1
    /// Spot radius as a fraction of the buffer width (the long side of the image).
    private(set) var spotRadius: Double = 0.02
    /// Changes after each session reconfiguration, so the preview can reset its rotation.
    private(set) var configurationID = 0

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let sessionQueue = DispatchQueue(label: "lightmeter.session")
    @ObservationIgnored private let videoQueue = DispatchQueue(label: "lightmeter.video")
    @ObservationIgnored private let videoOutput = AVCaptureVideoDataOutput()
    @ObservationIgnored private let mainDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    @ObservationIgnored private let telephotoDevice = AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
    /// Zoom of the telephoto compared with the main camera.
    @ObservationIgnored private let telephotoZoom: Double = 5

    // Shared between the session queue and the video queue.
    @ObservationIgnored private let lock = NSLock()
    @ObservationIgnored private var config = Config()
    @ObservationIgnored private var activeDevice: AVCaptureDevice?
    @ObservationIgnored private var activeLens: CameraLens = .main
    @ObservationIgnored private var lowLight = false

    // Video queue only.
    @ObservationIgnored private var smoothed: Double?
    @ObservationIgnored private var lowLightFrames = 0

    private struct Config {
        var mode: MeteringMode = .average
        /// Normalized device (buffer) coordinates.
        var spotPoint = CGPoint(x: 0.5, y: 0.5)
        var spotAngle: Double = 2
        /// Extra zoom in spot mode, 1...3.
        var spotZoom: Double = 1
    }

    // MARK: - Public

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            sessionQueue.async { self.configureSession() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    self.sessionQueue.async { self.configureSession() }
                } else {
                    self.publish { $0.status = .denied }
                }
            }
        default:
            status = .denied
        }
    }

    func update(mode: MeteringMode, spotPoint: CGPoint, spotAngle: Double, spotZoom: Double) {
        lock.withLock {
            config = Config(mode: mode, spotPoint: spotPoint, spotAngle: spotAngle, spotZoom: spotZoom)
        }
        sessionQueue.async { self.applyConfiguration() }
    }

    // MARK: - Session

    private func configureSession() {
        guard mainDevice != nil else {
            publish { $0.status = .unavailable }
            return
        }
        session.beginConfiguration()
        if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        }
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }
        session.commitConfiguration()

        applyConfiguration()
        session.startRunning()
        publish { $0.status = .running }
    }

    /// Selects the lens, zoom and exposure point for the current config. Runs on the session queue.
    private func applyConfiguration() {
        let (config, lowLight) = lock.withLock { (self.config, self.lowLight) }
        let useTelephoto = config.mode == .spot && telephotoDevice != nil && !lowLight
        let lens: CameraLens = useTelephoto ? .telephoto : .main
        guard let device = useTelephoto ? telephotoDevice : mainDevice else { return }

        if device != lock.withLock({ activeDevice }) {
            session.beginConfiguration()
            session.inputs.forEach { session.removeInput($0) }
            if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
            }
            session.commitConfiguration()
            lock.withLock {
                activeDevice = device
                activeLens = lens
            }
        }

        // In spot mode without the telephoto, crop the main camera to the same view.
        let baseZoom = config.mode == .spot && lens == .main ? telephotoZoom : 1
        let zoom = config.mode == .spot ? baseZoom * config.spotZoom : 1
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = min(CGFloat(zoom), device.activeFormat.videoMaxZoomFactor)
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = config.mode == .spot ? config.spotPoint : CGPoint(x: 0.5, y: 0.5)
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
        } catch {
            // The camera keeps its last settings.
        }

        let effectiveZoom = (lens == .telephoto ? telephotoZoom : 1) * Double(device.videoZoomFactor)
        let radius = Self.spotRadius(angle: config.spotAngle, device: device)
        publish {
            $0.lens = lens
            $0.isLowLightFallback = lowLight && config.mode == .spot
            $0.effectiveZoom = effectiveZoom
            $0.spotRadius = radius
            $0.configurationID += 1
        }
    }

    /// Spot radius as a fraction of the image width, for the current field of view and zoom.
    private static func spotRadius(angle: Double, device: AVCaptureDevice) -> Double {
        let fieldOfView = Double(device.activeFormat.videoFieldOfView) * .pi / 180
        let halfWidth = tan(fieldOfView / 2) / Double(device.videoZoomFactor)
        return 0.5 * tan(angle * .pi / 360) / halfWidth
    }

    private func publish(_ change: @escaping (CameraController) -> Void) {
        DispatchQueue.main.async { change(self) }
    }

    // MARK: - Metering

    private func process(_ buffer: CVPixelBuffer) {
        let (config, device, lens, lowLight) = lock.withLock { (self.config, activeDevice, activeLens, self.lowLight) }
        guard let device else { return }

        let radius = Self.spotRadius(angle: config.spotAngle, device: device)
        guard let stats = FrameAnalyzer.analyze(buffer, spotCenter: config.spotPoint, spotRadius: radius) else { return }

        let region: RegionStats
        switch config.mode {
        case .average:
            region = RegionStats(
                luminance: FrameAnalyzer.centerWeighted(stats.zones),
                highlightFraction: stats.frame.highlightFraction,
                shadowFraction: stats.frame.shadowFraction
            )
        case .spot:
            region = stats.spot
        }
        guard region.luminance > 0 else { return }

        // The camera settings give the EV that puts middle grey (18 %) at the center of the image.
        // The pixels tell how far the region is from middle grey.
        let settingsEV = Exposure.ev100(
            aperture: Double(device.lensAperture),
            shutter: device.exposureDuration.seconds,
            iso: Double(device.iso)
        )
        let ev = settingsEV + log2(region.luminance / 0.18)
        guard ev.isFinite else { return }

        if let previous = smoothed, abs(ev - previous) < 2 {
            smoothed = previous + 0.2 * (ev - previous)
        } else {
            smoothed = ev
        }

        let warning: ExposureWarning? =
            region.highlightFraction > 0.25 ? .tooBright : region.shadowFraction > 0.25 ? .tooDark : nil

        updateLowLight(ev: ev, mode: config.mode, lens: lens, lowLight: lowLight)

        let value = smoothed
        publish {
            $0.ev100 = value
            $0.warning = warning
        }
    }

    /// The telephoto is noisy in the dark. Below EV 3 the spot moves to a crop of the main camera,
    /// and above EV 4.5 it goes back. One second of frames must agree before a change.
    private func updateLowLight(ev: Double, mode: MeteringMode, lens: CameraLens, lowLight: Bool) {
        guard mode == .spot, telephotoDevice != nil else {
            lowLightFrames = 0
            return
        }
        let shouldChange = lowLight ? ev > 4.5 : (lens == .telephoto && ev < 3)
        lowLightFrames = shouldChange ? lowLightFrames + 1 : 0
        guard lowLightFrames >= 30 else { return }
        lowLightFrames = 0
        lock.withLock { self.lowLight = !lowLight }
        sessionQueue.async { self.applyConfiguration() }
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        process(buffer)
    }
}
