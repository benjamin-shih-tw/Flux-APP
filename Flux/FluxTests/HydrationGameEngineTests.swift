import Testing
import Foundation
@testable import Flux

/// Rules for the hydration mini-game. All dates are in Asia/Taipei so the
/// day boundaries do not depend on the machine running the tests.
struct HydrationGameEngineTests {
    private let goal = 2000

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func entry(_ ml: Int, day: Int, hour: Int = 12, minute: Int = 0) -> HydrationEntry {
        HydrationEntry(amountML: ml, timestamp: date(day, hour, minute))
    }

    /// One goal-sized drink at noon on each of the given days.
    private func goalDays(_ days: ClosedRange<Int>) -> [HydrationEntry] {
        days.map { entry(goal, day: $0) }
    }

    /// Rare drops are off by default so streak-species tests don't depend on
    /// which dates happen to roll a rare tree.
    private func state(_ entries: [HydrationEntry], now: Date, rareDropPercent: Int = 0) -> HydrationGameState {
        HydrationGameEngine.state(entries: entries, baseGoalML: goal, now: now, calendar: calendar,
                                  rareDropPercent: rareDropPercent)
    }

    @Test @MainActor func emptyHistoryStartsFresh() {
        let game = state([], now: date(10))
        #expect(game.level == 1)
        #expect(game.totalXP == 0)
        #expect(game.forest.isEmpty)
        #expect(game.currentStreak == 0)
        #expect(game.todayQuests.count == HydrationGameEngine.questsPerDay)
        #expect(game.todaySpecies == .sapling)
    }

    @Test @MainActor func eachGoalDayPlantsOneTreeAndUnfinishedTodayKeepsStreak() {
        let game = state(goalDays(1...3), now: date(4, 9))
        #expect(game.forest.map(\.day) == [1, 2, 3].map { calendar.startOfDay(for: date($0)) })
        #expect(game.currentStreak == 3)
        #expect(!game.hasTreeToday)
    }

    @Test @MainActor func meetingTheGoalTodayPlantsTodaysTree() {
        let game = state(goalDays(1...2) + [entry(1500, day: 3, hour: 9), entry(500, day: 3, hour: 11)],
                         now: date(3, 20))
        #expect(game.forest.count == 3)
        #expect(game.hasTreeToday)
        #expect(game.currentStreak == 3)
    }

    @Test @MainActor func missedDayWithoutFreezeResetsStreak() {
        let game = state(goalDays(1...2) + goalDays(4...4), now: date(4, 20))
        #expect(game.forest.count == 3)
        #expect(game.currentStreak == 1)
        #expect(game.frozenDays.isEmpty)
    }

    @Test @MainActor func sevenDayStreakEarnsAFreezeThatCoversOneMissedDay() {
        let game = state(goalDays(1...7) + goalDays(9...9), now: date(9, 20))
        #expect(game.frozenDays == [calendar.startOfDay(for: date(8))])
        // The frozen day keeps the streak alive but does not extend it.
        #expect(game.currentStreak == 8)
        #expect(game.freezesAvailable == 0)
        #expect(game.forest.count == 8)
    }

    @Test @MainActor func freezesAreCappedAtTwo() {
        let game = state(goalDays(1...21), now: date(21, 20))
        #expect(game.freezesAvailable == HydrationGameEngine.maxFreezes)
    }

    @Test @MainActor func streakSpeciesUpgradeAtSevenDays() {
        let game = state(goalDays(1...7), now: date(7, 20))
        #expect(game.forest.prefix(6).allSatisfy { $0.species == .sapling })
        #expect(game.forest.last?.species == .spruce)
    }

    @Test @MainActor func drinkingXPStopsAtTheGoal() {
        // One drink each, same time, so quest outcomes are identical.
        let atGoal = state([entry(goal, day: 5)], now: date(5, 20))
        let wayOver = state([entry(goal * 3, day: 5)], now: date(5, 20))
        #expect(atGoal.totalXP == wayOver.totalXP)
        #expect(atGoal.todayXP == wayOver.todayXP)
    }

    @Test @MainActor func deletingARecordRollsRewardsBack() {
        let full = goalDays(1...3)
        let before = state(full, now: date(4, 9))
        let after = state(Array(full.dropLast()), now: date(4, 9))
        #expect(after.forest.count == before.forest.count - 1)
        #expect(after.totalXP < before.totalXP)
    }

    @Test @MainActor func futureDaysAreIgnored() {
        let game = state([entry(goal, day: 11)], now: date(10))
        #expect(game.todayIntakeML == 0)
        #expect(game.forest.isEmpty)
    }

    @Test @MainActor func questsAreStableWithinADayAndDistinct() {
        let morning = HydrationGameEngine.questKinds(for: calendar.startOfDay(for: date(5, 1)), calendar: calendar)
        let evening = HydrationGameEngine.questKinds(for: calendar.startOfDay(for: date(5, 23)), calendar: calendar)
        #expect(morning == evening)
        #expect(Set(morning).count == HydrationGameEngine.questsPerDay)
    }

    @Test @MainActor func spreadOutNeedsAnHourBetweenMeaningfulDrinks() {
        let entries = [
            entry(250, day: 5, hour: 8),
            entry(250, day: 5, hour: 8, minute: 30),   // < 1 h after 08:00
            entry(250, day: 5, hour: 9, minute: 10),
            entry(100, day: 5, hour: 10, minute: 30),
            entry(50, day: 5, hour: 12)                // too small to count
        ]
        let quest = HydrationGameEngine.quest(.spreadOut, entries: entries, goalML: goal,
                                              day: calendar.startOfDay(for: date(5)), calendar: calendar)
        #expect(quest.progress == 3)
        #expect(!quest.isCompleted)
    }

    @Test @MainActor func timeWindowQuestsUseLocalHours() {
        let day = calendar.startOfDay(for: date(5))
        func run(_ kind: QuestKind, _ entries: [HydrationEntry]) -> DailyQuest {
            HydrationGameEngine.quest(kind, entries: entries, goalML: goal, day: day, calendar: calendar)
        }
        #expect(run(.earlyBird, [entry(200, day: 5, hour: 9, minute: 59)]).isCompleted)
        #expect(!run(.earlyBird, [entry(200, day: 5, hour: 10)]).isCompleted)
        #expect(run(.afternoonSip, [entry(200, day: 5, hour: 15)]).isCompleted)
        #expect(!run(.afternoonSip, [entry(200, day: 5, hour: 19)]).isCompleted)

        let half = run(.halfByAfternoon, [entry(600, day: 5, hour: 9),
                                          entry(400, day: 5, hour: 13, minute: 59),
                                          entry(900, day: 5, hour: 14)])
        #expect(half.progress == 1000)
        #expect(half.isCompleted)
    }

    @Test @MainActor func levelCurve() {
        #expect(HydrationGameEngine.levelProgress(forTotalXP: 0) == LevelProgress(level: 1, xpIntoLevel: 0, xpForNextLevel: 100))
        #expect(HydrationGameEngine.levelProgress(forTotalXP: 99) == LevelProgress(level: 1, xpIntoLevel: 99, xpForNextLevel: 100))
        #expect(HydrationGameEngine.levelProgress(forTotalXP: 100) == LevelProgress(level: 2, xpIntoLevel: 0, xpForNextLevel: 125))
        #expect(HydrationGameEngine.levelProgress(forTotalXP: 225) == LevelProgress(level: 3, xpIntoLevel: 0, xpForNextLevel: 150))
    }

    // MARK: Milestones

    private func milestone(_ kind: MilestoneKind, in game: HydrationGameState) -> Milestone {
        game.milestones.first { $0.kind == kind }!
    }

    @Test @MainActor func firstSipUnlocksWithAnyDrink() {
        #expect(!milestone(.firstSip, in: state([], now: date(10))).isUnlocked)
        let game = state([entry(100, day: 10, hour: 8)], now: date(10, 9))
        #expect(milestone(.firstSip, in: game).isUnlocked)
        #expect(game.unlockedMilestoneCount == 1)
    }

    @Test @MainActor func weekStreakStaysUnlockedAfterTheStreakBreaks() {
        // Days 1–7 met, then 8–10 missed: the single freeze covers day 8 only.
        let game = state(goalDays(1...7), now: date(11, 9))
        #expect(game.currentStreak == 0)
        #expect(game.bestStreak == 7)
        #expect(milestone(.weekStreak, in: game).isUnlocked)
    }

    @Test @MainActor func weekStreakShowsBestProgressWhileLocked() {
        let game = state(goalDays(1...4) + goalDays(7...8), now: date(9, 9))
        let week = milestone(.weekStreak, in: game)
        #expect(!week.isUnlocked)
        #expect(week.progress == 4)
    }

    @Test @MainActor func regularMonthNeedsFifteenGoalDaysInOneCalendarMonth() {
        // 14 goal days split across Nov and Dec must not count as one month.
        let nov = (17...30).map { day in
            HydrationEntry(amountML: goal,
                           timestamp: calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 12))!)
        }
        let split = state(nov + goalDays(1...1), now: date(2, 9))
        #expect(!milestone(.regularMonth, in: split).isUnlocked)
        #expect(milestone(.regularMonth, in: split).progress == 14)

        // Every other day, so no long streak, but 15 goal days in December.
        let alternating = stride(from: 1, through: 29, by: 2).map { entry(goal, day: $0) }
        let game = state(alternating, now: date(31, 9))
        #expect(milestone(.regularMonth, in: game).isUnlocked)
    }

    // MARK: Rare trees and level rewards

    @Test @MainActor func rareDropsAreStableAndRoughlyTheConfiguredRate() {
        var drops = 0
        var day = calendar.date(from: DateComponents(year: 2027, month: 1, day: 1))!
        for _ in 0..<1000 {
            let first = HydrationGameEngine.rareDrop(for: day, level: 15, percent: 10, calendar: calendar)
            let again = HydrationGameEngine.rareDrop(for: day, level: 15, percent: 10, calendar: calendar)
            #expect(first == again)
            if let first {
                drops += 1
                #expect(first.isRare)
            }
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        #expect((50...150).contains(drops))
    }

    @Test @MainActor func rarePoolGrowsWithLevel() {
        #expect(TreeSpecies.rarePool(atLevel: 1) == [.maple])
        #expect(TreeSpecies.rarePool(atLevel: 4) == [.maple])
        #expect(TreeSpecies.rarePool(atLevel: 5) == [.maple, .crystal])
        #expect(TreeSpecies.rarePool(atLevel: 15) == TreeSpecies.rareSpecies)
    }

    @Test @MainActor func guaranteedRareDropReplacesTheStreakSpecies() {
        // Level 1 at the start of each of these days, so the pool is maple only.
        let game = state(goalDays(1...2), now: date(2, 20), rareDropPercent: 100)
        #expect(game.forest.map(\.species) == [.maple, .maple])
        #expect(game.speciesCounts[.maple] == 2)
        // Once planted, today's tree shows the real (rare) species.
        #expect(game.todaySpecies == .maple)
    }

    @Test @MainActor func levelRewardsHaveAClearNextStep() {
        #expect(LevelReward.rewards(atLevel: 5) == [.species(.crystal)])
        #expect(LevelReward.rewards(atLevel: 2).isEmpty)
        #expect(LevelReward.next(after: 1) == .scenery(.lakeside))
        #expect(LevelReward.next(after: 15) == nil)
        #expect(LevelReward.all.map(\.level) == LevelReward.all.map(\.level).sorted())
    }

    @Test @MainActor func lockedSceneryFallsBackToMeadow() {
        #expect(ForestScenery.resolve("lakeside", level: 3) == .lakeside)
        #expect(ForestScenery.resolve("lakeside", level: 2) == .meadow)
        #expect(ForestScenery.resolve("not-a-scenery", level: 20) == .meadow)
    }

    // MARK: Events

    @Test @MainActor func meetingTheGoalReportsXPQuestTreeAndLevelUp() {
        // Dec 1 at noon earns 60 XP (level 1). Dec 2's quests are spreadOut,
        // halfByAfternoon and earlyBird, so a goal drink at noon completes one
        // quest and takes the total to 120 XP (level 2).
        let old = state(goalDays(1...1), now: date(2, 20))
        let new = state(goalDays(1...2), now: date(2, 20))
        #expect(old.level == 1)
        #expect(new.level == 2)

        let events = HydrationGameEngine.events(from: old, to: new)
        #expect(events.first == .xpGained(new.totalXP - old.totalXP))
        let quests = events.compactMap { event -> QuestKind? in
            if case .questCompleted(let quest) = event { return quest.kind }
            return nil
        }
        #expect(quests == [.halfByAfternoon])
        #expect(events.contains(.treePlanted(.sapling)))
        #expect(events.last == .levelUp(level: 2, rewards: []))
    }

    @Test @MainActor func removingARecordOrANewDayIsNotCelebrated() {
        let before = state(goalDays(1...1), now: date(2, 20))
        let after = state(goalDays(1...2), now: date(2, 20))
        #expect(HydrationGameEngine.events(from: after, to: before).isEmpty)

        let yesterday = state(goalDays(1...1), now: date(1, 20))
        let today = state(goalDays(1...1), now: date(2, 9))
        #expect(HydrationGameEngine.events(from: yesterday, to: today).isEmpty)
    }
}
