import Testing
@testable import Flux

@MainActor
struct TopDownWaterEstimateTests {
    private func nearest(heights: [Double] = [0, 10, 20], radii: [Double] = [3.3, 1.5, 2.2],
                         observed: Double = 100) -> TopDownWaterEstimate? {
        TopDownWaterEstimate.closest(
            heights: heights, radii: radii, bottleHeightCM: 20, capacityML: 500,
            distanceCM: 10, focalPx: 1_000, observedPx: observed
        )
    }

    @Test func ambiguousCircleExposesBothPhysicalBranchesInsteadOfChoosingOne() throws {
        let estimate = try #require(nearest())
        let a = try #require(estimate.approximation)
        #expect(a.options.count == 2)
        let low = try #require(a.options.first)
        let high = try #require(a.options.last)
        #expect(abs(low.heightCM - 3.75) < 0.00001)
        #expect(abs(high.heightCM - 2200.0 / 170) < 0.00001)
        #expect(high.remainingML > low.remainingML)
        #expect(a.compatibleVolumeML == low.remainingML...high.remainingML)
        #expect(a.requiresChoice && a.radiusErrorPx == 0)
        #expect(estimate.confirmable(optionID: nil) == nil)
        // The original automatic path must still refuse this geometry.
        #expect(WaterCaptureGeometry.perspectiveHeight(
            profileHeightsCM: [0, 10, 20], profileRadiiCM: [3.3, 1.5, 2.2], bottleHeightCM: 20,
            distanceCM: 10, focalLengthPx: 1_000, observedRadiusPx: 100
        ) == nil)
    }

    @Test func large190Versus499GapNeverPresents499AsTheDefaultAndLowerCanBeSaved() throws {
        // A synthetic profile reproduces the two volumes visible in the
        // screenshot. It is not a reconstruction of the user's original photo.
        let estimate = try #require(nearest(heights: [0, 16, 20], radii: [3.53, 3.15, 1.37], observed: 143))
        let a = try #require(estimate.approximation)
        #expect(a.options.count == 2)
        #expect(a.options.map { Int($0.remainingML.rounded()) } == [190, 499])
        #expect(estimate.confirmable(optionID: nil) == nil)
        #expect(estimate.confirmable(optionID: 123) == nil)
        let low = try #require(a.options.first)
        let confirmed = try #require(estimate.confirmable(optionID: low.id))
        #expect(Int(confirmed.remainingML.rounded()) == 190)
        #expect(confirmed.approximation != nil)
    }

    @Test func flatProjectionOffersRepresentativePhysicalLevelsWithoutDefaultingToMidpoint() throws {
        let estimate = try #require(nearest(heights: [0, 10, 20], radii: [3, 2, 1]))
        let a = try #require(estimate.approximation)
        #expect(a.compatibleVolumeML == 0...500)
        #expect(a.options.map { Int($0.remainingML.rounded()) } == [0, 250, 500])
        #expect(estimate.confirmable(optionID: nil) == nil)
        let middle = try #require(a.options.dropFirst().first)
        let confirmed = try #require(estimate.confirmable(optionID: middle.id))
        #expect(confirmed.heightCM > 0 && confirmed.heightCM < 20)
        #expect(abs(confirmed.remainingML - 250) < 0.01)
    }

    @Test func onlySmallProjectionMismatchCanUseNearestModelPoint() throws {
        let result = try #require(nearest(radii: [2, 4, 1.4], observed: 205))
        #expect(abs(result.heightCM - 10) < 0.00001)
        #expect(result.approximation?.radiusErrorPx == 5)
        #expect(result.confirmable(optionID: nil)?.heightCM == result.heightCM)
        #expect(nearest(radii: [2, 4, 1.4], observed: 260) == nil)
        #expect(nearest(heights: [0, 0, 20]) == nil)
        #expect(nearest(observed: .nan) == nil)
    }

    @Test func nearbyBranchesStillGiveAQuickApproximateResult() throws {
        let estimate = try #require(nearest(radii: [3.3, 1.95, 2.2], observed: 98))
        let a = try #require(estimate.approximation)
        #expect(a.compatibleVolumeML.upperBound > a.compatibleVolumeML.lowerBound)
        #expect(!a.requiresChoice)
        #expect(estimate.confirmable(optionID: nil)?.remainingML == estimate.remainingML)
    }
}
