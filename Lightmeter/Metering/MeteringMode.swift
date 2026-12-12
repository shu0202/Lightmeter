import Foundation

enum MeteringMode: String, CaseIterable, Identifiable {
    case average, spot

    var id: String { rawValue }

    var title: String {
        switch self {
        case .average: "Average"
        case .spot: "Spot"
        }
    }
}

enum SpotAngle: Double, CaseIterable, Identifiable {
    case one = 1, two = 2, four = 4

    var id: Double { rawValue }
    var title: String { "\(Int(rawValue))°" }
}
