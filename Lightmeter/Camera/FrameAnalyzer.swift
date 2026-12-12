import CoreGraphics
import CoreVideo
import Foundation

struct RegionStats {
    /// Mean linear luminance, 0...1.
    var luminance: Double
    var highlightFraction: Double
    var shadowFraction: Double
}

struct FrameStats {
    /// Mean linear luminance of each zone in a `gridSize` × `gridSize` grid, row by row.
    var zones: [Double]
    var frame: RegionStats
    var spot: RegionStats
}

/// Reads the brightness of BGRA video frames.
enum FrameAnalyzer {
    static let gridSize = 5

    /// sRGB byte to linear light.
    fileprivate static let linearTable: [Double] = (0..<256).map { value in
        let c = Double(value) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    /// `spotCenter` is in normalized buffer coordinates. `spotRadius` is a fraction of the buffer width.
    static func analyze(_ buffer: CVPixelBuffer, spotCenter: CGPoint, spotRadius: Double) -> FrameStats? {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }

        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let pixels = base.assumingMemoryBound(to: UInt8.self)

        // Zones: every 4th pixel is enough for an average.
        var zoneSums = [Double](repeating: 0, count: gridSize * gridSize)
        var zoneCounts = [Int](repeating: 0, count: gridSize * gridSize)
        var frame = RegionCounter()
        for y in stride(from: 0, to: height, by: 4) {
            let row = pixels + y * rowBytes
            let zoneRow = y * gridSize / height
            for x in stride(from: 0, to: width, by: 4) {
                let p = row + x * 4
                let luminance = frame.add(blue: p[0], green: p[1], red: p[2])
                let zone = zoneRow * gridSize + x * gridSize / width
                zoneSums[zone] += luminance
                zoneCounts[zone] += 1
            }
        }
        let zones = zip(zoneSums, zoneCounts).map { $1 > 0 ? $0 / Double($1) : 0 }

        // Spot: every pixel inside the circle.
        var spot = RegionCounter()
        let cx = spotCenter.x * Double(width)
        let cy = spotCenter.y * Double(height)
        let radius = max(2, spotRadius * Double(width))
        let minX = max(0, Int(cx - radius)), maxX = min(width - 1, Int(cx + radius))
        let minY = max(0, Int(cy - radius)), maxY = min(height - 1, Int(cy + radius))
        if minX <= maxX && minY <= maxY {
            for y in minY...maxY {
                let dy = Double(y) - cy
                let row = pixels + y * rowBytes
                for x in minX...maxX {
                    let dx = Double(x) - cx
                    guard dx * dx + dy * dy <= radius * radius else { continue }
                    let p = row + x * 4
                    _ = spot.add(blue: p[0], green: p[1], red: p[2])
                }
            }
        }

        return FrameStats(zones: zones, frame: frame.stats, spot: spot.stats)
    }

    /// Center-weighted average of the zones: center 3, inner ring 2, outer ring 1.
    static func centerWeighted(_ zones: [Double]) -> Double {
        let center = gridSize / 2
        var sum = 0.0
        var weights = 0.0
        for (index, luminance) in zones.enumerated() {
            let ring = max(abs(index % gridSize - center), abs(index / gridSize - center))
            let weight = Double(3 - min(ring, 2))
            sum += luminance * weight
            weights += weight
        }
        return weights > 0 ? sum / weights : 0
    }
}

private struct RegionCounter {
    private var sum = 0.0
    private var count = 0
    private var highlights = 0
    private var shadows = 0

    mutating func add(blue: UInt8, green: UInt8, red: UInt8) -> Double {
        let table = FrameAnalyzer.linearTable
        let luminance = 0.2126 * table[Int(red)] + 0.7152 * table[Int(green)] + 0.0722 * table[Int(blue)]
        let brightest = max(red, green, blue)
        if brightest >= 250 { highlights += 1 }
        if brightest <= 8 { shadows += 1 }
        sum += luminance
        count += 1
        return luminance
    }

    var stats: RegionStats {
        guard count > 0 else { return RegionStats(luminance: 0, highlightFraction: 0, shadowFraction: 0) }
        let total = Double(count)
        return RegionStats(
            luminance: sum / total,
            highlightFraction: Double(highlights) / total,
            shadowFraction: Double(shadows) / total
        )
    }
}
