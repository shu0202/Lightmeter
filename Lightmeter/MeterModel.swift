import CoreGraphics
import Foundation
import Observation

@Observable
@MainActor
final class MeterModel {
    let camera = CameraController()
    var calculator = ExposureCalculator()

    var mode: MeteringMode = .average {
        didSet {
            heldEV = nil
            updateCamera()
        }
    }

    /// Spot center in device (buffer) coordinates, for metering.
    private(set) var spotDevicePoint = CGPoint(x: 0.5, y: 0.5)
    /// Spot center as a fraction of the preview size, for drawing.
    private(set) var spotViewPoint = CGPoint(x: 0.5, y: 0.5)
    /// Extra zoom in spot mode.
    private(set) var spotZoom: Double = 1

    /// A frozen EV100 reading, without calibration.
    private(set) var heldEV: Double?
    private(set) var compensation: Double = 0

    var calibration: Double {
        didSet { defaults.set(calibration, forKey: Keys.calibration) }
    }

    var spotAngle: SpotAngle {
        didSet {
            defaults.set(spotAngle.rawValue, forKey: Keys.spotAngle)
            updateCamera()
        }
    }

    var increment: StopIncrement {
        didSet {
            defaults.set(increment.rawValue, forKey: Keys.increment)
            calculator.increment = increment
        }
    }

    @ObservationIgnored private let defaults = UserDefaults.standard

    private enum Keys {
        static let calibration = "calibration"
        static let spotAngle = "spotAngle"
        static let increment = "increment"
    }

    init() {
        calibration = defaults.double(forKey: Keys.calibration)
        spotAngle = SpotAngle(rawValue: defaults.double(forKey: Keys.spotAngle)) ?? .two
        increment = StopIncrement(rawValue: defaults.integer(forKey: Keys.increment)) ?? .third
        calculator.increment = increment
    }

    var isHeld: Bool { heldEV != nil }

    /// Measured EV100 with calibration.
    var measuredEV: Double? {
        (heldEV ?? camera.ev100).map { $0 + calibration }
    }

    /// EV100 for the calculator. Positive compensation gives more exposure, so it lowers the EV.
    var exposureEV: Double? {
        measuredEV.map { $0 - compensation }
    }

    var result: ExposureResult? {
        exposureEV.map(calculator.result)
    }

    func start() {
        updateCamera()
        camera.start()
    }

    func toggleHold() {
        heldEV = heldEV == nil ? camera.ev100 : nil
    }

    func toggleLock(_ parameter: ExposureParameter) {
        if calculator.locks.contains(parameter) {
            calculator.unlock(parameter, ev100: exposureEV)
        } else {
            calculator.lock(parameter, ev100: exposureEV)
        }
    }

    func adjustCompensation(by steps: Int) {
        let stepped = compensation + Double(steps) / 3
        compensation = min(3, max(-3, (stepped * 3).rounded() / 3))
    }

    func setSpot(devicePoint: CGPoint, viewPoint: CGPoint) {
        spotDevicePoint = devicePoint
        spotViewPoint = viewPoint
        heldEV = nil
        updateCamera()
    }

    func cycleSpotZoom() {
        spotZoom = spotZoom >= 3 ? 1 : spotZoom + 1
        updateCamera()
    }

    private func updateCamera() {
        camera.update(mode: mode, spotPoint: spotDevicePoint, spotAngle: spotAngle.rawValue, spotZoom: spotZoom)
    }
}
