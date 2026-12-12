import Foundation

enum ExposureParameter: String, CaseIterable, Identifiable {
    case iso, aperture, shutter

    var id: String { rawValue }

    var title: String {
        switch self {
        case .iso: "ISO"
        case .aperture: "Aperture"
        case .shutter: "Shutter"
        }
    }
}

enum StopIncrement: Int, CaseIterable, Identifiable {
    case third = 3, half = 2, full = 1

    var id: Int { rawValue }

    /// Size of one step, in stops.
    var step: Double { 1 / Double(rawValue) }

    var title: String {
        switch self {
        case .third: "1/3 stop"
        case .half: "1/2 stop"
        case .full: "1 stop"
        }
    }
}

/// A marked value on a camera dial: the nominal number and how it is printed.
struct StopValue: Hashable {
    let value: Double
    let label: String
}

enum StopScale {
    static func values(for parameter: ExposureParameter, increment: StopIncrement) -> [StopValue] {
        switch (parameter, increment) {
        case (.iso, .third): isoThirds
        case (.iso, .half): isoHalves
        case (.iso, .full): everyThird(isoThirds)
        case (.aperture, .third): apertureThirds
        case (.aperture, .half): apertureHalves
        case (.aperture, .full): everyThird(apertureThirds)
        case (.shutter, .third): shutterThirds
        case (.shutter, .half): shutterHalves
        case (.shutter, .full): everyThird(shutterThirds)
        }
    }

    /// Index of the value closest to `target`, measured in stops.
    static func nearestIndex(in values: [StopValue], to target: Double) -> Int {
        var best = 0
        var bestDistance = Double.infinity
        for (index, candidate) in values.enumerated() {
            let distance = abs(log2(candidate.value / target))
            if distance < bestDistance {
                best = index
                bestDistance = distance
            }
        }
        return best
    }

    /// Label for a calculated value that is not on the dial.
    static func exactLabel(for parameter: ExposureParameter, value: Double) -> String {
        switch parameter {
        case .iso:
            return "\(Int(value.rounded()))"
        case .aperture:
            return "f/" + trimmed(value)
        case .shutter:
            if value >= 0.3 { return trimmed(value) + "s" }
            return "1/\(Int((1 / value).rounded()))"
        }
    }

    // MARK: - Dial values

    private static let isoThirds = [
        25, 32, 40, 50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640,
        800, 1000, 1250, 1600, 2000, 2500, 3200, 4000, 5000, 6400,
    ].map(iso)

    private static let isoHalves = [
        25, 35, 50, 70, 100, 140, 200, 280, 400, 560, 800, 1100, 1600, 2200, 3200, 4500, 6400,
    ].map(iso)

    private static let apertureThirds = [
        1, 1.1, 1.2, 1.4, 1.6, 1.8, 2, 2.2, 2.5, 2.8, 3.2, 3.5, 4, 4.5, 5, 5.6,
        6.3, 7.1, 8, 9, 10, 11, 13, 14, 16, 18, 20, 22, 25, 29, 32,
    ].map(aperture)

    private static let apertureHalves = [
        1, 1.2, 1.4, 1.7, 2, 2.4, 2.8, 3.3, 4, 4.8, 5.6, 6.7, 8, 9.5, 11, 13, 16, 19, 22, 27, 32,
    ].map(aperture)

    private static let shutterThirds =
        [30, 25, 20, 15, 13, 10, 8, 6, 5, 4, 3.2, 2.5, 2, 1.6, 1.3, 1, 0.8, 0.6, 0.5, 0.4, 0.3].map(seconds)
        + [
            4, 5, 6, 8, 10, 13, 15, 20, 25, 30, 40, 50, 60, 80, 100, 125, 160, 200, 250, 320,
            400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 4000, 5000, 6400, 8000,
        ].map(fraction)

    private static let shutterHalves =
        [30, 20, 15, 10, 8, 6, 4, 3, 2, 1.5, 1, 0.7, 0.5, 0.3].map(seconds)
        + [
            4, 6, 8, 10, 15, 20, 30, 45, 60, 90, 125, 180, 250, 350, 500, 750, 1000,
            1500, 2000, 3000, 4000, 6000, 8000,
        ].map(fraction)

    /// Full stops are every third value of the 1/3-stop lists.
    private static func everyThird(_ values: [StopValue]) -> [StopValue] {
        stride(from: 0, to: values.count, by: 3).map { values[$0] }
    }

    private static func iso(_ value: Double) -> StopValue {
        StopValue(value: value, label: "\(Int(value))")
    }

    private static func aperture(_ value: Double) -> StopValue {
        StopValue(value: value, label: "f/" + trimmed(value))
    }

    private static func seconds(_ value: Double) -> StopValue {
        StopValue(value: value, label: trimmed(value) + "s")
    }

    private static func fraction(_ denominator: Double) -> StopValue {
        StopValue(value: 1 / denominator, label: "1/" + trimmed(denominator))
    }

    private static func trimmed(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded() ? "\(Int(rounded))" : String(format: "%.1f", rounded)
    }
}
