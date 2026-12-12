import Foundation

/// Exposure value formulas. `ev100` is the exposure value at ISO 100.
enum Exposure {
    static func ev100(aperture: Double, shutter: Double, iso: Double) -> Double {
        log2(aperture * aperture / shutter) - log2(iso / 100)
    }

    static func shutter(ev100: Double, aperture: Double, iso: Double) -> Double {
        aperture * aperture / pow(2, ev100 + log2(iso / 100))
    }

    static func aperture(ev100: Double, shutter: Double, iso: Double) -> Double {
        (shutter * pow(2, ev100 + log2(iso / 100))).squareRoot()
    }

    static func iso(ev100: Double, aperture: Double, shutter: Double) -> Double {
        100 * aperture * aperture / (shutter * pow(2, ev100))
    }
}

struct ExposureResult: Equatable {
    let parameter: ExposureParameter
    /// The calculated value before snapping to the dial.
    let exactValue: Double
    /// Index of the nearest dial value.
    let index: Int
    /// Exposure of the dial value minus the exact exposure, in stops. Positive means more light on the film.
    let offset: Double
    let isOutOfRange: Bool
}

/// The user locks two of ISO, aperture and shutter. The calculator gives the third.
struct ExposureCalculator {
    var increment: StopIncrement = .third {
        didSet {
            guard increment != oldValue else { return }
            for parameter in ExposureParameter.allCases {
                let old = StopScale.values(for: parameter, increment: oldValue)[index(for: parameter)].value
                indices[parameter] = StopScale.nearestIndex(in: values(for: parameter), to: old)
            }
        }
    }

    private var indices: [ExposureParameter: Int] = [:]

    /// The two locked parameters, oldest first.
    private(set) var locks: [ExposureParameter] = [.iso, .aperture]

    init() {
        select(400, for: .iso)
        select(8, for: .aperture)
        select(1.0 / 125, for: .shutter)
    }

    var calculated: ExposureParameter {
        ExposureParameter.allCases.first { !locks.contains($0) } ?? .shutter
    }

    func values(for parameter: ExposureParameter) -> [StopValue] {
        StopScale.values(for: parameter, increment: increment)
    }

    func index(for parameter: ExposureParameter) -> Int {
        min(indices[parameter] ?? 0, values(for: parameter).count - 1)
    }

    func value(for parameter: ExposureParameter) -> Double {
        values(for: parameter)[index(for: parameter)].value
    }

    mutating func setIndex(_ index: Int, for parameter: ExposureParameter) {
        indices[parameter] = min(max(index, 0), values(for: parameter).count - 1)
    }

    mutating func select(_ value: Double, for parameter: ExposureParameter) {
        indices[parameter] = StopScale.nearestIndex(in: values(for: parameter), to: value)
    }

    /// Locks `parameter` and unlocks the oldest lock. The new lock keeps the value it shows now.
    mutating func lock(_ parameter: ExposureParameter, ev100: Double?) {
        guard !locks.contains(parameter) else { return }
        if let ev100 {
            indices[parameter] = result(ev100: ev100).index
        }
        locks.removeFirst()
        locks.append(parameter)
    }

    /// Unlocks `parameter` so it becomes the calculated value. The value calculated now becomes locked.
    mutating func unlock(_ parameter: ExposureParameter, ev100: Double?) {
        guard locks.contains(parameter) else { return }
        let previous = calculated
        if let ev100 {
            indices[previous] = result(ev100: ev100).index
        }
        locks.removeAll { $0 == parameter }
        locks.append(previous)
    }

    func result(ev100: Double) -> ExposureResult {
        let parameter = calculated
        let exact: Double
        switch parameter {
        case .shutter:
            exact = Exposure.shutter(ev100: ev100, aperture: value(for: .aperture), iso: value(for: .iso))
        case .aperture:
            exact = Exposure.aperture(ev100: ev100, shutter: value(for: .shutter), iso: value(for: .iso))
        case .iso:
            exact = Exposure.iso(ev100: ev100, aperture: value(for: .aperture), shutter: value(for: .shutter))
        }

        let dial = values(for: parameter)
        let index = StopScale.nearestIndex(in: dial, to: exact)
        let ratio = log2(dial[index].value / exact)
        let offset = parameter == .aperture ? -2 * ratio : ratio
        let isAtEnd = index == 0 || index == dial.count - 1
        return ExposureResult(
            parameter: parameter,
            exactValue: exact,
            index: index,
            offset: offset,
            isOutOfRange: isAtEnd && abs(offset) > increment.step / 2
        )
    }
}
