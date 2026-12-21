import Foundation
import SwiftData

@MainActor
enum HydrationRecordStore {
    enum RecordError: LocalizedError {
        case invalidInput, missing, scanChanged, noDrinkDifference
        var errorDescription: String? {
            switch self {
            case .invalidInput: "請輸入 1–5,000 mL，時間不得晚於現在。"
            case .missing: "這筆紀錄已不存在。"
            case .scanChanged: "水瓶或起始水量有變更，請重新拍攝。"
            case .noDrinkDifference: "目前沒有可確認的飲水差額，可改成只更新瓶內水量。"
            }
        }
    }

    static func recordManualDrink(amount: Int, at date: Date, in context: ModelContext,
                                  invalidatingBottle bottleID: UUID? = nil, settings: UserSettings? = nil) throws {
        guard (1...5000).contains(amount), date <= Date() else { throw RecordError.invalidInput }
        try save(in: context) {
            if let bottleID { try settings?.clearScanBaseline(for: bottleID) }
            context.insert(WaterRecord(amountML: amount, timestamp: date))
        }
    }

    static func recordScan(remaining: Double, capturedAt: Date, heightCM: Double?, outerRadius: Double?,
                           bottle: BottleProfile, settings: UserSettings, expectedBaseline: BottleScanBaseline?,
                           intent: ScanSaveIntent, isApproximate: Bool = false, in context: ModelContext) throws {
        let capacity = bottle.totalVolumeMl
        let current = settings.scanBaseline(for: bottle.measurementID)
        guard current == expectedBaseline, capturedAt <= Date(), current.map({ $0.capturedAt < capturedAt }) ?? true,
              capacity.isFinite, capacity > 0, remaining.isFinite, (0...capacity).contains(remaining) else {
            throw RecordError.scanChanged
        }
        let prior = current?.comparison(at: capturedAt, capacity: capacity)
        if isApproximate, intent == .recordDrink { throw RecordError.noDrinkDifference }
        let amount = intent.recordedAmount(previous: prior, remaining: remaining, capacity: capacity)
        if intent == .recordDrink, amount == nil { throw RecordError.noDrinkDifference }
        try save(in: context) {
            let baseline = BottleScanBaseline(remainingML: remaining, capacityML: capacity, capturedAt: capturedAt,
                                              isApproximate: isApproximate ? true : nil)
            try settings.setScanBaseline(baseline,
                                         for: bottle.measurementID, heightCM: heightCM)
            if let amount { context.insert(WaterRecord(amountML: amount, timestamp: capturedAt)) }
            if !isApproximate, let outerRadius, outerRadius.isFinite, outerRadius > 0, bottle.calibrationOuterRadiusPx <= 0 {
                bottle.calibrationOuterRadiusPx = outerRadius
            }
        }
    }

    static func save(in context: ModelContext, changes: () throws -> Void) throws {
        // Commit any unrelated pending changes before starting this transaction.
        if context.hasChanges { try context.save() }
        do {
            try changes()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    static func update(id: UUID, amount: Int, date: Date, in context: ModelContext) throws {
        guard (1...5000).contains(amount), date <= Date() else { throw RecordError.invalidInput }
        let record = try fetch(id: id, in: context)
        guard record.amountML != amount || record.timestamp != date else { return }
        try save(in: context) {
            record.amountML = amount
            record.timestamp = date
            record.healthSyncVersion = max(1, record.healthSyncVersion ?? 1) + 1
        }
    }

    static func delete(id: UUID, in context: ModelContext) throws {
        let record = try fetch(id: id, in: context)
        try save(in: context) { context.delete(record) }
    }

    private static func fetch(id: UUID, in context: ModelContext) throws -> WaterRecord {
        var descriptor = FetchDescriptor<WaterRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let record = try context.fetch(descriptor).first else { throw RecordError.missing }
        return record
    }
}
