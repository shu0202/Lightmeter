import Foundation
import Testing
@testable import Lightmeter

struct ExposureTests {
    @Test func sunny16GivesOneOver128() {
        let shutter = Exposure.shutter(ev100: 15, aperture: 16, iso: 100)
        #expect(abs(shutter - 1.0 / 128) < 1e-9)
    }

    @Test func ev100FromCameraSettings() {
        let ev = Exposure.ev100(aperture: 8, shutter: 1.0 / 125, iso: 100)
        #expect(abs(ev - log2(64 * 125)) < 1e-9)
        let atIso400 = Exposure.ev100(aperture: 8, shutter: 1.0 / 125, iso: 400)
        #expect(abs(ev - atIso400 - 2) < 1e-9)
    }

    @Test func formulasRoundTrip() {
        let ev = 11.3
        let shutter = Exposure.shutter(ev100: ev, aperture: 5.6, iso: 200)
        #expect(abs(Exposure.aperture(ev100: ev, shutter: shutter, iso: 200) - 5.6) < 1e-9)
        #expect(abs(Exposure.iso(ev100: ev, aperture: 5.6, shutter: shutter) - 200) < 1e-9)
    }

    @Test func calculatorSolvesShutter() {
        var calculator = ExposureCalculator()
        calculator.select(100, for: .iso)
        calculator.select(16, for: .aperture)
        let result = calculator.result(ev100: 15)
        #expect(result.parameter == .shutter)
        #expect(calculator.values(for: .shutter)[result.index].label == "1/125")
        #expect(!result.isOutOfRange)
        #expect(abs(result.offset - log2(128.0 / 125)) < 1e-9)
    }

    @Test func lockingTheResultUnlocksTheOldest() {
        var calculator = ExposureCalculator()
        calculator.select(100, for: .iso)
        calculator.select(16, for: .aperture)
        calculator.lock(.shutter, ev100: 15)
        #expect(calculator.locks == [.aperture, .shutter])
        #expect(calculator.calculated == .iso)
        #expect(calculator.values(for: .shutter)[calculator.index(for: .shutter)].label == "1/125")
        let result = calculator.result(ev100: 15)
        #expect(calculator.values(for: .iso)[result.index].label == "100")
    }

    @Test func unlockingMakesTheValueCalculated() {
        var calculator = ExposureCalculator()
        calculator.select(100, for: .iso)
        calculator.select(16, for: .aperture)
        calculator.unlock(.iso, ev100: 15)
        #expect(calculator.locks == [.aperture, .shutter])
        #expect(calculator.calculated == .iso)
        #expect(calculator.values(for: .shutter)[calculator.index(for: .shutter)].label == "1/125")

        calculator.unlock(.shutter, ev100: 15)
        #expect(calculator.locks == [.aperture, .iso])
        #expect(calculator.values(for: .iso)[calculator.index(for: .iso)].label == "100")
    }

    @Test func calculatorSolvesApertureAndIso() {
        var calculator = ExposureCalculator()
        calculator.select(100, for: .iso)
        calculator.select(1.0 / 125, for: .shutter)
        calculator.lock(.shutter, ev100: nil)
        // Locks are now aperture and shutter, so ISO is calculated.
        calculator.select(8, for: .aperture)
        let iso = calculator.result(ev100: 12)
        #expect(iso.parameter == .iso)
        #expect(calculator.values(for: .iso)[iso.index].label == "200")

        calculator.lock(.iso, ev100: 12)
        let aperture = calculator.result(ev100: 15)
        #expect(aperture.parameter == .aperture)
        #expect(calculator.values(for: .aperture)[aperture.index].label == "f/22")
    }

    @Test func resultOutsideTheDialIsOutOfRange() {
        var calculator = ExposureCalculator()
        calculator.select(6400, for: .iso)
        calculator.select(1, for: .aperture)
        let result = calculator.result(ev100: 16)
        #expect(result.isOutOfRange)
        #expect(calculator.values(for: .shutter)[result.index].label == "1/8000")
    }

    @Test func snappingUsesNearestStop() {
        let values = StopScale.values(for: .iso, increment: .third)
        #expect(values[StopScale.nearestIndex(in: values, to: 3000)].label == "3200")
        #expect(values[StopScale.nearestIndex(in: values, to: 90)].label == "100")
    }

    @Test func fullStopsAreStandardValues() {
        let shutter = StopScale.values(for: .shutter, increment: .full).map(\.label)
        #expect(shutter.contains("1/125"))
        #expect(shutter.contains("1/8000"))
        let aperture = StopScale.values(for: .aperture, increment: .full).map(\.label)
        #expect(aperture == ["f/1", "f/1.4", "f/2", "f/2.8", "f/4", "f/5.6", "f/8", "f/11", "f/16", "f/22", "f/32"])
    }

    @Test func changingIncrementKeepsValues() {
        var calculator = ExposureCalculator()
        calculator.select(400, for: .iso)
        calculator.increment = .half
        #expect(calculator.value(for: .iso) == 400)
        calculator.increment = .full
        #expect(calculator.value(for: .iso) == 400)
    }
}
