import Foundation
import SwiftData
import Testing
@testable import Flux

@MainActor
struct HydrationCoreTests {
    private func fixture() throws -> (ModelContainer, UserSettings, BottleProfile, BottleProfile) {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: WaterRecord.self, UserSettings.self, BottleProfile.self, configurations: configuration
        )
        let settings = UserSettings()
        let a = BottleProfile(name: "A", totalVolumeMl: 500)
        let b = BottleProfile(name: "B", totalVolumeMl: 600)
        container.mainContext.insert(settings)
        container.mainContext.insert(a)
        container.mainContext.insert(b)
        try container.mainContext.save()
        return (container, settings, a, b)
    }

    private func daytime() -> Date {
        Calendar.current.startOfDay(for: Date()).addingTimeInterval(-12 * 3600)
    }

    @Test func onlyExplicitDrinkCreatesARecordAndChangingBottlesDoesNotShareBaselines() throws {
        let (container, settings, a, b) = try fixture()
        let context = container.mainContext
        let date = daytime()
        let seed = BottleScanBaseline(remainingML: 500, capacityML: 500, capturedAt: date)
        try settings.setScanBaseline(seed, for: a.measurementID)
        try HydrationRecordStore.recordScan(
            remaining: 300, capturedAt: date.addingTimeInterval(10), heightCM: nil, outerRadius: nil,
            bottle: a, settings: settings, expectedBaseline: seed, intent: .remainingOnly, in: context
        )
        #expect(try context.fetch(FetchDescriptor<WaterRecord>()).isEmpty)
        let aBaseline = settings.scanBaseline(for: a.measurementID)
        #expect(aBaseline?.remainingML == 300)
        #expect(settings.scanBaseline(for: b.measurementID) == nil)
        try HydrationRecordStore.recordScan(
            remaining: 550, capturedAt: date.addingTimeInterval(11), heightCM: nil, outerRadius: nil,
            bottle: b, settings: settings, expectedBaseline: nil, intent: .remainingOnly, in: context
        )
        #expect(settings.scanBaseline(for: a.measurementID) == aBaseline)
        let captureTime = date.addingTimeInterval(20)
        try HydrationRecordStore.recordScan(
            remaining: 200, capturedAt: captureTime, heightCM: nil, outerRadius: nil,
            bottle: a, settings: settings, expectedBaseline: aBaseline, intent: .recordDrink, in: context
        )
        let result = try #require(context.fetch(FetchDescriptor<WaterRecord>()).first)
        #expect(result.amountML == 100)
        #expect(result.timestamp == captureTime)
        #expect(throws: HydrationRecordStore.RecordError.self) {
            try HydrationRecordStore.recordScan(
                remaining: 200, capturedAt: captureTime, heightCM: nil, outerRadius: nil,
                bottle: a, settings: settings, expectedBaseline: aBaseline, intent: .recordDrink, in: context
            )
        }
        #expect(try context.fetchCount(FetchDescriptor<WaterRecord>()) == 1)
    }

    @Test func crossingMidnightRejectsDrinkingButAllowsNewBaseline() throws {
        let (container, settings, bottle, _) = try fixture()
        let midnight = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-86_400)
        let first = BottleScanBaseline(remainingML: 450, capacityML: 500, capturedAt: midnight.addingTimeInterval(-1))
        try settings.setScanBaseline(first, for: bottle.measurementID)
        let context = container.mainContext
        #expect(throws: HydrationRecordStore.RecordError.self) {
            try HydrationRecordStore.recordScan(
                remaining: 100, capturedAt: midnight.addingTimeInterval(1), heightCM: nil, outerRadius: nil,
                bottle: bottle, settings: settings, expectedBaseline: first, intent: .recordDrink, in: context
            )
        }
        try HydrationRecordStore.recordScan(
            remaining: 100, capturedAt: midnight.addingTimeInterval(1), heightCM: nil, outerRadius: nil,
            bottle: bottle, settings: settings, expectedBaseline: first, intent: .remainingOnly, in: context
        )
        #expect(settings.scanBaseline(for: bottle.measurementID)?.remainingML == 100)
        #expect(try context.fetchCount(FetchDescriptor<WaterRecord>()) == 0)
    }

    @Test func offlineScanFallbackRecordsOneDrinkAndOnlyInvalidatesTheAffectedBottle() throws {
        let (container, settings, a, b) = try fixture()
        let date = daytime()
        try settings.setScanBaseline(.init(remainingML: 300, capacityML: 500, capturedAt: date), for: a.measurementID)
        try settings.setScanBaseline(.init(remainingML: 550, capacityML: 600, capturedAt: date), for: b.measurementID)
        try HydrationRecordStore.recordManualDrink(
            amount: 200, at: date.addingTimeInterval(1), in: container.mainContext,
            invalidatingBottle: a.measurementID, settings: settings
        )
        #expect(settings.scanBaseline(for: a.measurementID) == nil)
        #expect(settings.scanBaseline(for: b.measurementID)?.remainingML == 550)
        let all = try container.mainContext.fetch(FetchDescriptor<WaterRecord>())
        #expect(all.map(\.amountML) == [200])
        #expect(throws: HydrationRecordStore.RecordError.self) {
            try HydrationRecordStore.recordManualDrink(amount: 0, at: date, in: container.mainContext)
        }
    }

    @Test func approximateScanIsSavedButNeverCountsAsDrinkingOrCalibratesRim() throws {
        let (container, settings, bottle, _) = try fixture()
        let context = container.mainContext
        let date = daytime()
        let start = BottleScanBaseline(remainingML: 450, capacityML: 500, capturedAt: date)
        try settings.setScanBaseline(start, for: bottle.measurementID)
        #expect(throws: HydrationRecordStore.RecordError.self) {
            try HydrationRecordStore.recordScan(
                remaining: 250, capturedAt: date.addingTimeInterval(1), heightCM: 10, outerRadius: 240,
                bottle: bottle, settings: settings, expectedBaseline: start, intent: .recordDrink,
                isApproximate: true, in: context
            )
        }
        try HydrationRecordStore.recordScan(
            remaining: 250, capturedAt: date.addingTimeInterval(1), heightCM: 10, outerRadius: 240,
            bottle: bottle, settings: settings, expectedBaseline: start, intent: .remainingOnly,
            isApproximate: true, in: context
        )
        let saved = try #require(settings.scanBaseline(for: bottle.measurementID))
        #expect(saved.remainingML == 250 && saved.isApproximate == true)
        #expect(saved.comparison(at: date.addingTimeInterval(2), capacity: 500) == nil)
        #expect(bottle.calibrationOuterRadiusPx == 0)
        #expect(throws: HydrationRecordStore.RecordError.self) {
            try HydrationRecordStore.recordScan(
                remaining: 100, capturedAt: date.addingTimeInterval(2), heightCM: 5, outerRadius: nil,
                bottle: bottle, settings: settings, expectedBaseline: saved, intent: .recordDrink, in: context
            )
        }
        #expect(try context.fetchCount(FetchDescriptor<WaterRecord>()) == 0)
    }

    @Test func editingKeepsIdentityAndUndoRemovesOnlyConfirmedRow() throws {
        let (container, settings, bottle, _) = try fixture()
        let context = container.mainContext
        let date = daytime()
        try settings.setScanBaseline(.init(remainingML: 300, capacityML: 500, capturedAt: date), for: bottle.measurementID)
        let toCorrect = WaterRecord(amountML: 500, timestamp: date)
        let unrelated = WaterRecord(amountML: 150, timestamp: date)
        context.insert(toCorrect)
        context.insert(unrelated)
        try context.save()
        let id = toCorrect.id
        let newTime = date.addingTimeInterval(3600)
        try HydrationRecordStore.update(id: id, amount: 200, date: newTime, in: context)
        #expect(toCorrect.id == id && toCorrect.amountML == 200)
        #expect(toCorrect.timestamp == newTime && toCorrect.healthSyncVersion == 2)
        try HydrationRecordStore.update(id: id, amount: 200, date: newTime, in: context)
        #expect(toCorrect.healthSyncVersion == 2)
        try HydrationRecordStore.delete(id: id, in: context)
        #expect(try context.fetch(FetchDescriptor<WaterRecord>()).map(\.id) == [unrelated.id])
        #expect(settings.scanBaseline(for: bottle.measurementID)?.remainingML == 300)
    }

    @Test func healthCorrectionsExportOnlyHigherVersionsAndExcludeForeignOrDeletedSamples() {
        let id = UUID()
        let earliest = Date()
        let date = earliest.addingTimeInterval(-3600)
        let corrected = HealthSyncFilter.ExportCandidate(id: id, amountML: 200, timestamp: date, version: 2)
        let old = HealthSyncFilter.ExportCandidate(id: id, amountML: 500, timestamp: date, version: 1)
        let known = Set([id.uuidString])
        #expect(HealthSyncFilter.exportableRecords([old, corrected], enabledAt: earliest, syncedIDs: known, inFlightIDs: []) == [corrected])
        #expect(HealthSyncFilter.exportableRecords([corrected], enabledAt: earliest, syncedIDs: known,
                                                   inFlightIDs: [], syncedVersions: [id.uuidString: 2]).isEmpty)
        #expect(HealthSyncFilter.exportableRecords([corrected], enabledAt: earliest, syncedIDs: known,
                                                   inFlightIDs: [], excludedIDs: known).isEmpty)
    }
}
