import Testing
@testable import Flux

@MainActor
struct TopDownWaterEstimateTests {
    private func nearest(heights: [Double] = [0, 10, 20], radii: [Double] = [3.3, 1.5, 2.2],
                         observed: Double = 100, previous: Double? = nil) -> TopDownWaterEstimate? {
        TopDownWaterEstimate.closest(
            heights: heights, radii: radii, bottleHeightCM: 20, capacityML: 500,
            distanceCM: 10, focalPx: 1_000, observedPx: observed, previousRemaining: previous
        )
    }

    @Test func ambiguousCircleUsesPriorToChooseOnePhysicalBranch() throws {
        let low = try #require(nearest(previous: 0))
        let high = try #require(nearest(previous: 499))
        let a = try #require(high.approximation)
        #expect(abs(low.heightCM - 3.75) < 0.00001)
        #expect(abs(high.heightCM - 2200.0 / 170) < 0.00001)
        #expect(high.remainingML > low.remainingML)
        #expect(a.compatibleVolumeML == low.remainingML...high.remainingML)
        #expect(a.usedPreviousRemaining && a.radiusErrorPx == 0)
        // The original automatic path must still refuse this geometry.
        #expect(WaterCaptureGeometry.perspectiveHeight(
            profileHeightsCM: [0, 10, 20], profileRadiiCM: [3.3, 1.5, 2.2], bottleHeightCM: 20,
            distanceCM: 10, focalLengthPx: 1_000, observedRadiusPx: 100
        ) == nil)
    }

    @Test func noPriorDoesNotInterpolateAcrossAnImpossibleBranchGap() throws {
        let estimate = try #require(nearest())
        let a = try #require(estimate.approximation)
        #expect(!a.usedPreviousRemaining)
        #expect(estimate.remainingML == a.compatibleVolumeML.lowerBound ||
                estimate.remainingML == a.compatibleVolumeML.upperBound)
        #expect(a.compatibleVolumeML.upperBound - a.compatibleVolumeML.lowerBound > 50)
    }

    @Test func flatProjectionChoosesInsideContinuousVolumeRange() throws {
        let withPrior = try #require(nearest(heights: [0, 20], radii: [3, 1], previous: 300))
        let withoutPrior = try #require(nearest(heights: [0, 20], radii: [3, 1]))
        #expect(abs(withPrior.remainingML - 300) < 0.01)
        #expect(abs(withoutPrior.remainingML - 250) < 0.01)
        #expect(withPrior.approximation?.compatibleVolumeML == 0...500)
        #expect(withPrior.heightCM > 0 && withPrior.heightCM < 20)
    }

    @Test func onlySmallProjectionMismatchCanUseNearestModelPoint() throws {
        let result = try #require(nearest(radii: [2, 4, 1.4], observed: 205))
        #expect(abs(result.heightCM - 10) < 0.00001)
        #expect(result.approximation?.radiusErrorPx == 5)
        #expect(nearest(radii: [2, 4, 1.4], observed: 260) == nil)
        #expect(nearest(heights: [0, 0, 20]) == nil)
        #expect(nearest(observed: .nan) == nil)
    }
}
