import Foundation
import SwiftData

struct BottleScanBaseline: Codable, Equatable {
    let remainingML: Double
    let capacityML: Double
    let capturedAt: Date
    // Preserve metadata written by earlier local no-refill builds, without
    // using it as evidence of today's measured water.
    var isManualStart: Bool?
    var session: StoredSession?
    var isApproximate: Bool?

    struct StoredSession: Codable, Equatable {
        let startedAt: Date
        let ceilingML: Double
    }

    func comparison(at date: Date, capacity: Double, calendar: Calendar = .current) -> Double? {
        guard isApproximate != true, capacity.isFinite, capacity > 0, capacityML.isFinite, capacityML > 0,
              abs(capacity - capacityML) <= max(1, capacity * 0.01),
              capturedAt <= date, calendar.isDate(capturedAt, inSameDayAs: date),
              remainingML.isFinite, (0...capacity).contains(remainingML) else { return nil }
        return remainingML
    }

    static func suggestedDrink(previous: Double?, remaining: Double, capacity: Double) -> Int? {
        guard let previous, capacity.isFinite, capacity > 0, previous.isFinite, remaining.isFinite,
              (0...capacity).contains(previous), (0...capacity).contains(remaining) else { return nil }
        let delta = (previous - remaining).rounded()
        return (1...5000).contains(delta) ? Int(delta) : nil
    }
}

enum ScanSaveIntent: Equatable {
    case remainingOnly, recordDrink

    func recordedAmount(previous: Double?, remaining: Double, capacity: Double) -> Int? {
        guard self == .recordDrink else { return nil }
        return BottleScanBaseline.suggestedDrink(previous: previous, remaining: remaining, capacity: capacity)
    }
}

@Model
final class UserSettings {
    var baseGoalML: Int
    var currentStreak: Int
    var longestStreak: Int
    var isRoastModeEnabled: Bool
    var mascotHP: Double
    var streakFreezeTokens: Int

    /// Nil for older records: never infer bottle identity from equal capacities.
    var lastScanBottleID: UUID?
    var lastScanRemainingML: Double
    var lastScanBottleCapacityML: Double
    var lastScanTimestamp: Date?
    var lastScanWaterHeightCM: Double
    // Compatible with the optional column in previous local builds.
    var bottleScanBaselinesData: Data?

    init(
        baseGoalML: Int = 2000,
        currentStreak: Int = 0,
        longestStreak: Int = 0,
        isRoastModeEnabled: Bool = false,
        mascotHP: Double = 100.0,
        streakFreezeTokens: Int = 0,
        lastScanRemainingML: Double = 0,
        lastScanBottleCapacityML: Double = 500,
        lastScanTimestamp: Date? = nil,
        lastScanWaterHeightCM: Double = 0
    ) {
        self.baseGoalML = baseGoalML
        self.currentStreak = currentStreak
        self.longestStreak = longestStreak
        self.isRoastModeEnabled = isRoastModeEnabled
        self.mascotHP = mascotHP
        self.streakFreezeTokens = streakFreezeTokens
        self.lastScanRemainingML = lastScanRemainingML
        self.lastScanBottleCapacityML = lastScanBottleCapacityML
        self.lastScanTimestamp = lastScanTimestamp
        self.lastScanWaterHeightCM = lastScanWaterHeightCM
    }

    var bottleFillFraction: Float {
        guard lastScanBottleCapacityML > 0 else { return 0 }
        return Float(min(lastScanRemainingML / lastScanBottleCapacityML, 1.0))
    }

    private var bottleBaselines: [UUID: BottleScanBaseline] {
        guard let bottleScanBaselinesData else { return [:] }
        return (try? JSONDecoder().decode([UUID: BottleScanBaseline].self, from: bottleScanBaselinesData)) ?? [:]
    }

    func scanBaseline(for id: UUID) -> BottleScanBaseline? {
        if let saved = bottleBaselines[id] { return saved }
        guard lastScanBottleID == id, let lastScanTimestamp else { return nil }
        return BottleScanBaseline(remainingML: lastScanRemainingML, capacityML: lastScanBottleCapacityML,
                                  capturedAt: lastScanTimestamp)
    }

    func setScanBaseline(_ baseline: BottleScanBaseline, for id: UUID, heightCM: Double? = nil) throws {
        var values = bottleBaselines
        if let legacyID = lastScanBottleID, !values.keys.contains(legacyID) {
            values[legacyID] = scanBaseline(for: legacyID)
        }
        values[id] = baseline
        bottleScanBaselinesData = try JSONEncoder().encode(values)
        lastScanBottleID = id
        lastScanRemainingML = baseline.remainingML
        lastScanBottleCapacityML = baseline.capacityML
        lastScanTimestamp = baseline.capturedAt
        lastScanWaterHeightCM = heightCM ?? 0
    }

    func clearScanBaseline(for id: UUID) throws {
        var values = bottleBaselines
        values.removeValue(forKey: id)
        bottleScanBaselinesData = try JSONEncoder().encode(values)
        if lastScanBottleID == id {
            lastScanBottleID = nil
            lastScanTimestamp = nil
            lastScanRemainingML = 0
            lastScanWaterHeightCM = 0
        }
    }
}
