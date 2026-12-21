import Foundation

/// Review-only fallback; automatic scans still require a unique geometric solution.
struct TopDownWaterEstimate {
    let heightCM: Double
    let depthCM: Double
    let remainingML: Double
    var approximation: Approximation? = nil

    struct Option: Identifiable {
        let heightCM: Double
        let remainingML: Double
        var id: Double { heightCM }
    }

    struct Approximation {
        let compatibleVolumeML: ClosedRange<Double>
        let options: [Option]
        let requiresChoice: Bool
        let radiusErrorPx: Double
    }

    /// A wide ambiguity has no default, even when one option matches history.
    func confirmable(optionID: Double?) -> TopDownWaterEstimate? {
        guard let approximation, approximation.requiresChoice else { return self }
        guard let option = approximation.options.first(where: { $0.id == optionID }) else { return nil }
        return TopDownWaterEstimate(heightCM: option.heightCM,
                                    depthCM: max(0, heightCM + depthCM - option.heightCM),
                                    remainingML: option.remainingML, approximation: approximation)
    }

    static func closest(
        heights: [Double], radii: [Double], bottleHeightCM: Double, capacityML: Double,
        distanceCM: Double, focalPx: Double, observedPx: Double
    ) -> TopDownWaterEstimate? {
        guard heights.count >= 2, heights.count == radii.count,
              bottleHeightCM.isFinite, (1...100).contains(bottleHeightCM),
              capacityML.isFinite, (1...5_000).contains(capacityML),
              distanceCM.isFinite, (0.1...100).contains(distanceCM),
              focalPx.isFinite, focalPx > 0, observedPx.isFinite, observedPx > 0,
              let first = heights.first, let last = heights.last,
              first == 0, abs(last - bottleHeightCM) <= 0.10001,
              zip(heights, heights.dropFirst()).allSatisfy({ $0.0.isFinite && $0.0 < $0.1 }),
              radii.allSatisfy({ $0.isFinite && (0...bottleHeightCM).contains($0) }) else { return nil }

        let profile = zip(heights, radii).map { (height: $0, radius: $1) }
        let total = BottleVolumeCalculator.totalVolumeML(profile: profile)
        guard total.isFinite, total > 0 else { return nil }
        func volume(_ height: Double) -> Double {
            guard height > first else { return 0 }
            let partial = BottleVolumeCalculator.volumeBelowHeight(profile: profile, waterHeightCM: height)
            return min(capacityML, max(0, partial / total * capacityML))
        }
        let projected = profile.map { focalPx * $0.radius / (distanceCM + bottleHeightCM - $0.height) }
        guard projected.allSatisfy(\.isFinite) else { return nil }
        let epsilon = 1e-6
        var exact: [ClosedRange<Double>] = []
        var nearest: [(span: ClosedRange<Double>, error: Double)] = []
        for i in 0..<(profile.count - 1) {
            let a = heights[i], b = heights[i + 1]
            let da = projected[i] - observedPx
            let db = projected[i + 1] - observedPx
            if abs(da - db) <= epsilon {
                nearest.append((a...b, min(abs(da), abs(db))))
                if max(abs(da), abs(db)) <= epsilon { exact.append(a...b) }
                continue
            }
            nearest.append((a...a, abs(da)))
            nearest.append((b...b, abs(db)))
            if abs(da) <= epsilon { exact.append(a...a) }
            if abs(db) <= epsilon { exact.append(b...b) }
            if (da < -epsilon && db > epsilon) || (da > epsilon && db < -epsilon) {
                // Solve by interpolating the cross-multiplied residual, not pixels.
                let ra = da * (distanceCM + bottleHeightCM - a)
                let rb = db * (distanceCM + bottleHeightCM - b)
                let h = min(b, max(a, a + (b - a) * ra / (ra - rb)))
                exact.append(h...h)
            }
        }

        let spans: [ClosedRange<Double>]
        let error: Double
        if exact.isEmpty {
            guard let best = nearest.map(\.error).min(), best <= max(3, observedPx * 0.04) else { return nil }
            spans = nearest.filter { abs($0.error - best) <= epsilon }.map(\.span)
            error = best
        } else {
            spans = exact
            error = 0
        }
        guard let lo = spans.map(\.lowerBound).min(), let hi = spans.map(\.upperBound).max() else { return nil }
        let minML = volume(lo), maxML = volume(hi)
        let target = (minML + maxML) / 2
        // This is a UX guardrail, not a measurement-accuracy claim.
        let requiresChoice = maxML - minML > max(30, capacityML * 0.10)

        // Pick a feasible branch nearest the reference, never interpolate across
        // a gap between two heights that project to the same apparent radius.
        func closestHeight(in span: ClosedRange<Double>, to target: Double) -> Double {
            var a = span.lowerBound, b = span.upperBound
            if target <= volume(a) { return a }
            if target >= volume(b) { return b }
            for _ in 0..<20 {
                let mid = (a + b) / 2
                if volume(mid) < target { a = mid } else { b = mid }
            }
            return (a + b) / 2
        }
        var choice: (height: Double, ml: Double)?
        for span in spans {
            let height = closestHeight(in: span, to: target)
            let ml = volume(height)
            if let current = choice {
                let delta = abs(ml - target) - abs(current.ml - target)
                guard delta < -epsilon || (abs(delta) <= epsilon && height < current.height) else { continue }
            }
            choice = (height, ml)
        }
        guard let choice else { return nil }
        var options: [Option] = []
        if requiresChoice {
            // Adjacent matching segments can form one continuous interval.
            // Merge them so a sampled profile does not produce dozens of buttons.
            var merged: [ClosedRange<Double>] = []
            for span in spans.sorted(by: { $0.lowerBound < $1.lowerBound }) {
                if let last = merged.last, span.lowerBound <= last.upperBound + epsilon {
                    merged[merged.count - 1] = last.lowerBound...max(last.upperBound, span.upperBound)
                } else {
                    merged.append(span)
                }
            }
            for span in merged {
                let lower = volume(span.lowerBound), upper = volume(span.upperBound)
                if upper - lower > max(30, capacityML * 0.10) {
                    let mid = (lower + upper) / 2
                    let height = closestHeight(in: span, to: mid)
                    options.append(.init(heightCM: min(bottleHeightCM, span.lowerBound), remainingML: lower))
                    options.append(.init(heightCM: min(bottleHeightCM, height), remainingML: volume(height)))
                    options.append(.init(heightCM: min(bottleHeightCM, span.upperBound), remainingML: upper))
                } else {
                    let height = closestHeight(in: span, to: (lower + upper) / 2)
                    options.append(.init(heightCM: min(bottleHeightCM, height), remainingML: volume(height)))
                }
            }
            // De-duplicate practically indistinguishable labels while retaining
            // the represented branch, rather than fabricating interpolated roots.
            var distinct: [Option] = []
            for option in options {
                guard distinct.last.map({ abs($0.remainingML - option.remainingML) >= 1 && $0.id != option.id }) ?? true else { continue }
                distinct.append(option)
            }
            options = distinct
        }
        return TopDownWaterEstimate(
            heightCM: min(bottleHeightCM, choice.height),
            depthCM: max(0, bottleHeightCM - choice.height), remainingML: choice.ml,
            approximation: .init(compatibleVolumeML: minML...max(minML, maxML),
                                 options: options, requiresChoice: requiresChoice, radiusErrorPx: error)
        )
    }
}
