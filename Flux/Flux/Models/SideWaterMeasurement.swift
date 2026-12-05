import CoreGraphics
import Foundation

/// The front-on photo is mapped onto the registered bottle's vertical axis.
struct SideWaterGeometry {
    let bottom: CGPoint
    let top: CGPoint
    let length: Double
    let ux: Double
    let uy: Double

    init?(bottom: CGPoint, top: CGPoint, imageSize: CGSize) {
        let dx = top.x - bottom.x
        let dy = top.y - bottom.y
        let length = hypot(dx, dy)
        let frame = CGRect(origin: .zero, size: imageSize)
        guard frame.contains(bottom), frame.contains(top), length.isFinite,
              length >= max(48, imageSize.height * 0.42),
              dy < 0, abs(dx) <= -dy * 0.27 else { return nil }
        self.bottom = bottom
        self.top = top
        self.length = length
        ux = dx / length
        uy = dy / length
    }

    func point(at fraction: Double, lateral: Double = 0) -> CGPoint {
        CGPoint(x: bottom.x + ux * length * fraction - uy * lateral,
                y: bottom.y + uy * length * fraction + ux * lateral)
    }

    func fraction(at point: CGPoint) -> Double {
        ((point.x - bottom.x) * ux + (point.y - bottom.y) * uy) / length
    }

    func lateral(at point: CGPoint) -> Double {
        -(point.x - bottom.x) * uy + (point.y - bottom.y) * ux
    }
}

struct SideWaterProfile {
    let heightCM: Double
    let capacityML: Double
    let points: [(height: Double, radius: Double)]
    private let total: Double

    init?(heightCM: Double, capacityML: Double, heights: [Double], radii: [Double]) {
        guard heightCM.isFinite, (1...100).contains(heightCM), capacityML.isFinite, (1...5_000).contains(capacityML),
              heights.count == radii.count, heights.count >= 2,
              heights.allSatisfy({ $0.isFinite && $0 >= 0 }),
              radii.allSatisfy({ $0.isFinite && (0...heightCM).contains($0) }) else { return nil }
        let samples = zip(heights, radii).sorted { $0.0 < $1.0 }
        let first = samples[0].0
        let span = samples[samples.count - 1].0 - first
        guard abs(first) <= heightCM * 0.05, abs(span - heightCM) <= heightCM * 0.08,
              zip(samples, samples.dropFirst()).allSatisfy({ $0.0.0 < $0.1.0 }) else { return nil }
        let points = samples.map { (height: ($0.0 - first) / span * heightCM, radius: $0.1) }
        let total = BottleVolumeCalculator.totalVolumeML(profile: points)
        guard total.isFinite, total > 0 else { return nil }
        self.heightCM = heightCM
        self.capacityML = capacityML
        self.points = points
        self.total = total
    }

    func radius(at fraction: Double) -> Double {
        let height = fraction * heightCM
        guard let index = points.firstIndex(where: { $0.height >= height }) else { return points.last!.radius }
        guard index > 0 else { return points[0].radius }
        let a = points[index - 1], b = points[index]
        return a.radius + (b.radius - a.radius) * (height - a.height) / (b.height - a.height)
    }

    func remaining(at fraction: Double) -> Double? {
        guard SideWaterLineDetector.measurableRange.contains(fraction) else { return nil }
        let partial = BottleVolumeCalculator.volumeBelowHeight(profile: points, waterHeightCM: fraction * heightCM)
        return min(max(0, partial / total * capacityML), capacityML)
    }

    func projectedRadius(at fraction: Double, in geometry: SideWaterGeometry) -> Double {
        radius(at: fraction) * geometry.length / heightCM
    }
}

struct SideWaterPixels {
    let width: Int
    let height: Int
    /// RGBA bytes, left-to-right from the top row.
    let rgba: [UInt8]

    init?(width: Int, height: Int, rgba: [UInt8]) {
        guard (1...1024).contains(width), (1...1024).contains(height),
              rgba.count == width * height * 4 else { return nil }
        self.width = width
        self.height = height
        self.rgba = rgba
    }

    func rgb(at p: CGPoint) -> SIMD3<Double>? {
        guard p.x.isFinite, p.y.isFinite, p.x >= 0, p.y >= 0,
              p.x < Double(width), p.y < Double(height) else { return nil }
        let x = Int(p.x.rounded()), y = Int(p.y.rounded())
        guard (0..<width).contains(x), (0..<height).contains(y) else { return nil }
        let i = (y * width + x) * 4
        return SIMD3(Double(rgba[i]), Double(rgba[i + 1]), Double(rgba[i + 2]))
    }
}

enum SideWaterLineDetector {
    static let measurableRange = 0.02...0.98
    enum Result: Equatable { case found(fraction: Double), noLine, ambiguous }

    static func detect(in pixels: SideWaterPixels, geometry: SideWaterGeometry, profile: SideWaterProfile) -> Result {
        // Require a persistent cross-bottle change, not just a thin bright stripe.
        // The two sampling distances distinguish a step from a reflection/ridge.
        let columns: [Double] = [-0.72, -0.54, -0.36, -0.18, 0, 0.18, 0.36, 0.54, 0.72]
        let count = min(700, max(120, Int(geometry.length.rounded())))
        var candidates: [(fraction: Double, score: Double)] = []
        for i in 0...count {
            let f = Double(i) / Double(count)
            guard measurableRange.contains(f) else { continue }
            let far = min(0.021, min(f, 1 - f) * 0.55)
            let near = max(1.8 / geometry.length, far * 0.35)
            guard near < far else { continue }
            let radius0 = profile.projectedRadius(at: f - far, in: geometry)
            let radius1 = profile.projectedRadius(at: f + far, in: geometry)
            let radius = min(radius0, radius1, profile.projectedRadius(at: f, in: geometry))
            guard radius >= 8 else { continue }
            var differences: [(SIMD3<Double>, SIMD3<Double>)] = []
            for x in columns {
                let lateral = x * radius
                guard let a = pixels.rgb(at: geometry.point(at: f - near, lateral: lateral)),
                      let b = pixels.rgb(at: geometry.point(at: f + near, lateral: lateral)),
                      let c = pixels.rgb(at: geometry.point(at: f - far, lateral: lateral)),
                      let d = pixels.rgb(at: geometry.point(at: f + far, lateral: lateral)) else { break }
                differences.append((b - a, d - c))
            }
            guard differences.count == columns.count else { continue }
            var score = 0.0
            for channel in 0..<3 {
                let sign = differences.map { $0.0[channel] }.sorted()[4] >= 0 ? 1.0 : -1.0
                let support = differences.enumerated().compactMap { index, delta -> (Int, Double)? in
                    let small = sign * delta.0[channel]
                    let large = sign * delta.1[channel]
                    guard small >= 9, large >= max(9, small * 0.55), small >= large * 0.53 else { return nil }
                    return (index, min(small, large, 64))
                }
                guard support.count >= 6, support.filter({ $0.0 < 4 }).count >= 2,
                      support.filter({ $0.0 > 4 }).count >= 2 else { continue }
                let mid = support.map(\.1).sorted()[support.count / 2]
                score = max(score, mid * Double(support.count) / Double(columns.count))
            }
            if score >= 9 { candidates.append((f, score)) }
        }
        guard let best = candidates.max(by: { $0.score < $1.score }) else { return .noLine }
        // Ignore neighbouring responses to the same boundary, not a second line.
        let nearby = candidates.filter { abs($0.fraction - best.fraction) <= 0.023 && $0.score >= best.score * 0.78 }
        let weight = nearby.reduce(0) { $0 + $1.score }
        let center = nearby.reduce(0) { $0 + $1.fraction * $1.score } / weight
        if candidates.contains(where: { abs($0.fraction - center) >= 0.045 && $0.score >= best.score * 0.70 }) {
            return .ambiguous
        }
        return .found(fraction: center)
    }
}
