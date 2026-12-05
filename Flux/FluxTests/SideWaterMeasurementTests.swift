import Testing
import UIKit
@testable import Flux

@MainActor
struct SideWaterMeasurementTests {
    private let size = CGSize(width: 180, height: 300)

    private func profile() throws -> SideWaterProfile {
        try #require(SideWaterProfile(heightCM: 20, capacityML: 600, heights: [0, 20], radii: [3, 3]))
    }

    private func geometry(tilted: Bool = false) throws -> SideWaterGeometry {
        try #require(SideWaterGeometry(bottom: CGPoint(x: 90, y: 260),
                                       top: CGPoint(x: tilted ? 112 : 90, y: 40), imageSize: size))
    }

    private func pixels(_ sample: (CGPoint) -> SIMD3<UInt8>) throws -> SideWaterPixels {
        var rgba: [UInt8] = []
        for y in 0..<Int(size.height) {
            for x in 0..<Int(size.width) {
                let v = sample(CGPoint(x: x, y: y))
                rgba.append(contentsOf: [v.x, v.y, v.z, 255])
            }
        }
        return try #require(SideWaterPixels(width: Int(size.width), height: Int(size.height), rgba: rgba))
    }

    @Test func onePhotoFindsClearWaterlineAndUsesKnownCapacity() throws {
        let g = try geometry()
        let p = try profile()
        let image = try pixels { SIMD3(repeating: g.fraction(at: $0) > 1.0 / 3 ? 174 : 112) }
        guard case .found(let fraction) = SideWaterLineDetector.detect(in: image, geometry: g, profile: p) else {
            Issue.record("Expected one waterline")
            return
        }
        #expect(abs(fraction - 1.0 / 3) < 0.018)
        let remaining = try #require(p.remaining(at: fraction))
        #expect(abs(remaining - 200) < 11)
    }

    @Test func highWaterWithVisibleLineWorksWithSmallCameraRoll() throws {
        let g = try geometry(tilted: true)
        let p = try profile()
        let image = try pixels { g.fraction(at: $0) > 0.95 ? SIMD3(110, 135, 210) : SIMD3(110, 135, 148) }
        guard case .found(let fraction) = SideWaterLineDetector.detect(in: image, geometry: g, profile: p) else {
            Issue.record("Expected near-full visible line")
            return
        }
        #expect(abs(fraction - 0.95) < 0.018)
        #expect(abs(g.fraction(at: g.point(at: fraction, lateral: 12)) - fraction) < 0.0001)
    }

    @Test func smoothGradientThinGlareAndPartiallyObscuredLineDoNotAutoEstimate() throws {
        let g = try geometry()
        let p = try profile()
        let noLine = try pixels { point in
            let value = abs(point.y - 150) < 1 ? 235 : 85 + Int(point.y) / 3
            return SIMD3(repeating: UInt8(value))
        }
        #expect(SideWaterLineDetector.detect(in: noLine, geometry: g, profile: p) == .noLine)
        let covered = try pixels { point in
            SIMD3(repeating: (point.x < 90 && point.y > 170) ? 186 : 98)
        }
        #expect(SideWaterLineDetector.detect(in: covered, geometry: g, profile: p) == .noLine)
    }

    @Test func competingRidgesDoNotGuessWhichIsWater() throws {
        let g = try geometry()
        let p = try profile()
        let two = try pixels { point in
            SIMD3(repeating: point.y < 97 ? 180 : (point.y < 185 ? 114 : 180))
        }
        #expect(SideWaterLineDetector.detect(in: two, geometry: g, profile: p) == .ambiguous)
    }

    @Test func requiresValidGeometryAndUsesProfileInsteadOfLinearCapacity() throws {
        #expect(SideWaterGeometry(bottom: CGPoint(x: 90, y: 260), top: CGPoint(x: 170, y: 40), imageSize: size) == nil)
        #expect(SideWaterGeometry(bottom: CGPoint(x: 90, y: 260), top: CGPoint(x: 90, y: 205), imageSize: size) == nil)
        #expect(SideWaterProfile(heightCM: 20, capacityML: 600, heights: [0, 0], radii: [3, 3]) == nil)
        let p = try #require(SideWaterProfile(heightCM: 20, capacityML: 600, heights: [0, 10, 20], radii: [4, 4, 1]))
        let belowHalf = try #require(p.remaining(at: 0.5))
        #expect(abs(belowHalf - 600 * 16 / 23) < 0.01)
        #expect(p.remaining(at: 1) == nil)
        #expect(p.remaining(at: .nan) == nil)
    }

    @Test func previewAndPixelCoordinatesShareTheSameUprightPhoto() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 100))
        let input = renderer.image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 60, height: 50))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 50, width: 60, height: 50))
        }
        let normal = try #require(SideWaterPhoto(input))
        let above = try #require(normal.pixels.rgb(at: CGPoint(x: 30, y: 25)))
        let below = try #require(normal.pixels.rgb(at: CGPoint(x: 30, y: 75)))
        #expect(above.x > above.z && below.x < below.z)
        let cgImage = try #require(input.cgImage)
        let rotated = try #require(SideWaterPhoto(UIImage(cgImage: cgImage, scale: input.scale, orientation: .down)))
        let rotatedAbove = try #require(rotated.pixels.rgb(at: CGPoint(x: 30, y: 25)))
        #expect(rotatedAbove.x < rotatedAbove.z)
    }
}
