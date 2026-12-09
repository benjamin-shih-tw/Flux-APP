import Foundation

// MARK: - Hydration mini-game
//
// Every piece of game state (forest, streak, freezes, quests, XP) is derived
// from the water records plus the user's *base* goal. Nothing is stored, so:
// - every entry point (quick add, scan, Siri, Watch, Health import) counts;
// - deleting a record rolls its rewards back automatically;
// - changing the base goal re-evaluates history (accepted trade-off for v1).
//
// Rewards for drinking stop at the goal so the game never encourages
// over-drinking or spamming tiny entries.

/// Minimal value copy of a `WaterRecord`, so the rules stay pure and testable
/// without a SwiftData container.
struct HydrationEntry: Equatable {
    let amountML: Int
    let timestamp: Date
}

enum TreeSpecies: String, CaseIterable {
    // Streak species: chosen by the streak length on a goal day.
    case sapling
    case spruce
    case blossom
    case golden
    // Rare species: a random drop on a goal day, unlocked by level.
    case maple
    case crystal
    case moonlit
    case rainbow

    static let streakSpecies: [TreeSpecies] = [.sapling, .spruce, .blossom, .golden]
    static let rareSpecies: [TreeSpecies] = [.maple, .crystal, .moonlit, .rainbow]

    /// Species planted on a goal day, chosen by the streak length on that day.
    static func forStreak(_ streak: Int) -> TreeSpecies {
        switch streak {
        case 100...: return .golden
        case 30...: return .blossom
        case 7...: return .spruce
        default: return .sapling
        }
    }

    /// Rare species that can drop for a player at `level`.
    static func rarePool(atLevel level: Int) -> [TreeSpecies] {
        rareSpecies.filter { ($0.unlockLevel ?? .max) <= level }
    }

    var displayName: String {
        switch self {
        case .sapling: return "小樹"
        case .spruce: return "雲杉"
        case .blossom: return "櫻花"
        case .golden: return "金樹"
        case .maple: return "楓樹"
        case .crystal: return "水晶樹"
        case .moonlit: return "月光樹"
        case .rainbow: return "彩虹樹"
        }
    }

    var isRare: Bool { unlockLevel != nil }

    /// Streak length that unlocks this species (streak species only).
    var unlockStreak: Int? {
        switch self {
        case .sapling: return 1
        case .spruce: return 7
        case .blossom: return 30
        case .golden: return 100
        default: return nil
        }
    }

    /// Level at which this species joins the rare drop pool (rare species only).
    var unlockLevel: Int? {
        switch self {
        case .maple: return 1
        case .crystal: return 5
        case .moonlit: return 10
        case .rainbow: return 15
        default: return nil
        }
    }
}

/// Backdrop of the forest card. Unlocked by level; the player picks one.
enum ForestScenery: String, CaseIterable, Identifiable {
    case meadow
    case lakeside
    case autumn
    case snowfield
    case starry

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .meadow: return "草原"
        case .lakeside: return "湖畔"
        case .autumn: return "秋林"
        case .snowfield: return "雪原"
        case .starry: return "星空"
        }
    }

    var symbolName: String {
        switch self {
        case .meadow: return "sun.max.fill"
        case .lakeside: return "water.waves"
        case .autumn: return "leaf.fill"
        case .snowfield: return "snowflake"
        case .starry: return "moon.stars.fill"
        }
    }

    var unlockLevel: Int {
        switch self {
        case .meadow: return 1
        case .lakeside: return 3
        case .autumn: return 6
        case .snowfield: return 9
        case .starry: return 12
        }
    }

    /// The stored choice if it is still unlocked, otherwise the default.
    /// (Lowering the base goal can lower the level and re-lock a scenery.)
    static func resolve(_ rawValue: String, level: Int) -> ForestScenery {
        guard let scenery = ForestScenery(rawValue: rawValue), scenery.unlockLevel <= level else { return .meadow }
        return scenery
    }
}

/// Something a level unlocks, so XP always has a visible next goal.
enum LevelReward: Equatable, Identifiable {
    case species(TreeSpecies)
    case scenery(ForestScenery)

    var id: String {
        switch self {
        case .species(let species): return "species.\(species.rawValue)"
        case .scenery(let scenery): return "scenery.\(scenery.rawValue)"
        }
    }

    var level: Int {
        switch self {
        case .species(let species): return species.unlockLevel ?? 1
        case .scenery(let scenery): return scenery.unlockLevel
        }
    }

    var title: String {
        switch self {
        case .species(let species): return "稀有樹：\(species.displayName)"
        case .scenery(let scenery): return "地景：\(scenery.displayName)"
        }
    }

    /// Every reward, in unlock order.
    static let all: [LevelReward] = (
        TreeSpecies.rareSpecies.map(LevelReward.species) + ForestScenery.allCases.map(LevelReward.scenery)
    ).sorted { $0.level < $1.level }

    static func rewards(atLevel level: Int) -> [LevelReward] {
        all.filter { $0.level == level }
    }

    static func next(after level: Int) -> LevelReward? {
        all.first { $0.level > level }
    }
}

/// Something worth celebrating between two consecutive game states.
enum GameEvent: Equatable {
    case xpGained(Int)
    case questCompleted(DailyQuest)
    case treePlanted(TreeSpecies)
    case levelUp(level: Int, rewards: [LevelReward])
}

struct ForestTree: Identifiable, Equatable {
    let day: Date
    let species: TreeSpecies
    var id: Date { day }
}

enum QuestKind: String, CaseIterable {
    case earlyBird
    case spreadOut
    case halfByAfternoon
    case reachGoal
    case afternoonSip
}

struct DailyQuest: Identifiable, Equatable {
    let kind: QuestKind
    let title: String
    let symbolName: String
    /// Progress in the quest's own unit (count or ml), already capped at `target`.
    let progress: Int
    let target: Int

    var id: String { kind.rawValue }
    var isCompleted: Bool { progress >= target }
    var fraction: Double { Double(progress) / Double(max(target, 1)) }
}

enum MilestoneKind: String, CaseIterable {
    case firstSip
    case weekStreak
    case regularMonth
}

/// A one-time achievement. Judged from the whole history, so once reached it
/// stays unlocked even after the streak breaks or the month ends.
struct Milestone: Identifiable, Equatable {
    let kind: MilestoneKind
    let title: String
    let detail: String
    let symbolName: String
    /// Best progress ever reached, capped at `target`.
    let progress: Int
    let target: Int

    var id: String { kind.rawValue }
    var isUnlocked: Bool { progress >= target }
}

struct LevelProgress: Equatable {
    let level: Int
    let xpIntoLevel: Int
    let xpForNextLevel: Int
}

struct HydrationGameState: Equatable {
    let today: Date
    let goalML: Int
    let todayIntakeML: Int
    /// One tree per goal day, oldest first. Includes today once today is met.
    let forest: [ForestTree]
    let currentStreak: Int
    let freezesAvailable: Int
    /// Missed days that a streak freeze covered, oldest first.
    let frozenDays: [Date]
    let todayQuests: [DailyQuest]
    let totalXP: Int
    let todayXP: Int
    let levelProgress: LevelProgress
    /// Longest streak ever reached (freeze-protected days keep it alive).
    let bestStreak: Int
    let milestones: [Milestone]

    var unlockedMilestoneCount: Int { milestones.filter(\.isUnlocked).count }
    var level: Int { levelProgress.level }
    var todayProgress: Double { min(Double(todayIntakeML) / Double(max(goalML, 1)), 1) }
    var hasTreeToday: Bool { forest.last?.day == today }
    /// Today's planted tree, or the streak species it will be if the goal is
    /// met. A rare drop is only revealed once the tree is planted.
    var todaySpecies: TreeSpecies {
        if hasTreeToday, let planted = forest.last?.species { return planted }
        return TreeSpecies.forStreak(currentStreak + 1)
    }
    /// Trees planted per species, for the collection.
    var speciesCounts: [TreeSpecies: Int] {
        forest.reduce(into: [:]) { $0[$1.species, default: 0] += 1 }
    }
    var unlockedSceneries: [ForestScenery] {
        ForestScenery.allCases.filter { $0.unlockLevel <= level }
    }
    var nextReward: LevelReward? { LevelReward.next(after: level) }
}

enum HydrationGameEngine {
    static let maxFreezes = 2
    static let freezeEveryStreakDays = 7
    static let mlPerXP = 50
    static let questXP = 10
    static let goalDayXP = 10
    static let questsPerDay = 3
    static let milestoneStreakDays = 7
    static let milestoneGoalDaysInMonth = 15
    /// Chance that a goal day drops a rare tree instead of the streak species.
    static let rareDropPercent = 10

    static let earlyBirdHour = 10
    static let halfGoalDeadlineHour = 14
    static let afternoonWindowHours = 15..<19
    static let spreadOutTarget = 4
    static let spreadOutMinGap: TimeInterval = 60 * 60
    static let spreadOutMinAmountML = 100

    static func state(
        entries: [HydrationEntry],
        baseGoalML: Int,
        now: Date = Date(),
        calendar: Calendar = .current,
        rareDropPercent: Int = HydrationGameEngine.rareDropPercent
    ) -> HydrationGameState {
        let goal = max(baseGoalML, 1)
        let today = calendar.startOfDay(for: now)

        // Group by local day. Future days are ignored, but a slightly-ahead
        // timestamp from today (e.g. Watch clock skew) still counts.
        var byDay: [Date: [HydrationEntry]] = [:]
        for entry in entries where entry.amountML > 0 {
            let day = calendar.startOfDay(for: entry.timestamp)
            guard day <= today else { continue }
            byDay[day, default: []].append(entry)
        }
        for day in byDay.keys {
            byDay[day]?.sort { $0.timestamp < $1.timestamp }
        }

        var streak = 0
        var freezes = 0
        var forest: [ForestTree] = []
        var frozenDays: [Date] = []
        var totalXP = 0
        var bestStreak = 0
        var goalDaysByMonth: [Date: Int] = [:]

        if var day = byDay.keys.min() {
            while day <= today {
                let dayEntries = byDay[day] ?? []
                let intake = total(dayEntries)
                // The drop pool uses the level reached before this day, so the
                // order of today's drinks cannot change which tree is planted.
                let levelBeforeDay = levelProgress(forTotalXP: totalXP).level
                totalXP += xp(for: dayEntries, goalML: goal, day: day, calendar: calendar)

                if intake >= goal {
                    streak += 1
                    bestStreak = max(bestStreak, streak)
                    let month = calendar.dateInterval(of: .month, for: day)?.start ?? day
                    goalDaysByMonth[month, default: 0] += 1
                    let rare = rareDrop(for: day, level: levelBeforeDay, percent: rareDropPercent, calendar: calendar)
                    forest.append(ForestTree(day: day, species: rare ?? .forStreak(streak)))
                    if streak % freezeEveryStreakDays == 0 {
                        freezes = min(freezes + 1, maxFreezes)
                    }
                } else if day < today {
                    // A finished day that missed the goal: spend a freeze to keep
                    // the streak (without extending it), otherwise reset.
                    if streak > 0 && freezes > 0 {
                        freezes -= 1
                        frozenDays.append(day)
                    } else {
                        streak = 0
                    }
                }
                // Today is still in progress: an unmet today never breaks the streak.

                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = calendar.startOfDay(for: next)
            }
        }

        let todayEntries = byDay[today] ?? []
        return HydrationGameState(
            today: today,
            goalML: goal,
            todayIntakeML: total(todayEntries),
            forest: forest,
            currentStreak: streak,
            freezesAvailable: freezes,
            frozenDays: frozenDays,
            todayQuests: quests(for: today, entries: todayEntries, goalML: goal, calendar: calendar),
            totalXP: totalXP,
            todayXP: xp(for: todayEntries, goalML: goal, day: today, calendar: calendar),
            levelProgress: levelProgress(forTotalXP: totalXP),
            bestStreak: bestStreak,
            milestones: milestones(
                hasAnyEntry: !byDay.isEmpty,
                bestStreak: bestStreak,
                bestGoalDaysInMonth: goalDaysByMonth.values.max() ?? 0
            )
        )
    }

    // MARK: Events

    /// What changed for the player between two states of the same day. Only
    /// gains are reported: deleting a record or a new day yields nothing.
    static func events(from old: HydrationGameState, to new: HydrationGameState) -> [GameEvent] {
        guard old.today == new.today, new.totalXP > old.totalXP else { return [] }
        var events: [GameEvent] = [.xpGained(new.totalXP - old.totalXP)]

        let doneBefore = Set(old.todayQuests.filter(\.isCompleted).map(\.kind))
        for quest in new.todayQuests where quest.isCompleted && !doneBefore.contains(quest.kind) {
            events.append(.questCompleted(quest))
        }
        if !old.hasTreeToday && new.hasTreeToday {
            events.append(.treePlanted(new.todaySpecies))
        }
        if new.level > old.level {
            let rewards = (old.level + 1...new.level).flatMap { LevelReward.rewards(atLevel: $0) }
            events.append(.levelUp(level: new.level, rewards: rewards))
        }
        return events
    }

    // MARK: Rare trees

    /// The rare species dropped on `day`, if any. Seeded by the date (not
    /// `Hasher`, which is randomized per launch) so history never changes.
    static func rareDrop(for day: Date, level: Int, percent: Int, calendar: Calendar) -> TreeSpecies? {
        let pool = TreeSpecies.rarePool(atLevel: level)
        guard percent > 0, !pool.isEmpty else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        let dateSeed = UInt64((parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0))
        // SplitMix64 rather than the quest LCG: consecutive dates give
        // consecutive seeds, and the LCG's high bits would repeat a pattern.
        let roll = splitMix64(dateSeed ^ 0x7EE5EED)
        guard Int(roll % 100) < percent else { return nil }
        return pool[Int(splitMix64(roll) % UInt64(pool.count))]
    }

    static func splitMix64(_ x: UInt64) -> UInt64 {
        var z = x &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    // MARK: Milestones

    static func milestones(hasAnyEntry: Bool, bestStreak: Int, bestGoalDaysInMonth: Int) -> [Milestone] {
        [
            Milestone(kind: .firstSip, title: "第一杯水", detail: "記錄第一筆喝水",
                      symbolName: "drop.fill", progress: hasAnyEntry ? 1 : 0, target: 1),
            Milestone(kind: .weekStreak, title: "連續一週",
                      detail: "連續 \(milestoneStreakDays) 天達標",
                      symbolName: "calendar",
                      progress: min(bestStreak, milestoneStreakDays), target: milestoneStreakDays),
            Milestone(kind: .regularMonth, title: "規律一個月",
                      detail: "同一個月內達標 \(milestoneGoalDaysInMonth) 天",
                      symbolName: "leaf.fill",
                      progress: min(bestGoalDaysInMonth, milestoneGoalDaysInMonth),
                      target: milestoneGoalDaysInMonth),
        ]
    }

    // MARK: XP and levels

    /// XP earned on one day. `entries` must all belong to `day`.
    static func xp(for entries: [HydrationEntry], goalML: Int, day: Date, calendar: Calendar) -> Int {
        let intake = total(entries)
        var xp = min(intake, goalML) / mlPerXP
        if intake >= goalML { xp += goalDayXP }
        let completed = quests(for: day, entries: entries, goalML: goalML, calendar: calendar)
            .filter(\.isCompleted).count
        return xp + completed * questXP
    }

    /// XP needed to go from `level` to `level + 1`.
    static func xpRequired(toAdvanceFrom level: Int) -> Int {
        100 + (max(level, 1) - 1) * 25
    }

    static func levelProgress(forTotalXP xp: Int) -> LevelProgress {
        var level = 1
        var remaining = max(xp, 0)
        while remaining >= xpRequired(toAdvanceFrom: level) {
            remaining -= xpRequired(toAdvanceFrom: level)
            level += 1
        }
        return LevelProgress(level: level, xpIntoLevel: remaining, xpForNextLevel: xpRequired(toAdvanceFrom: level))
    }

    // MARK: Quests

    /// Three distinct quest kinds per day. Uses a fixed LCG seeded by the date
    /// (not `Hasher`, which is randomized per launch) so the set is stable.
    static func questKinds(for day: Date, calendar: Calendar) -> [QuestKind] {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        var seed = UInt64((parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0))
        var pool = QuestKind.allCases
        var picked: [QuestKind] = []
        while picked.count < questsPerDay && !pool.isEmpty {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let index = Int((seed >> 33) % UInt64(pool.count))
            picked.append(pool.remove(at: index))
        }
        return picked
    }

    static func quests(for day: Date, entries: [HydrationEntry], goalML: Int, calendar: Calendar) -> [DailyQuest] {
        let sorted = entries.sorted { $0.timestamp < $1.timestamp }
        return questKinds(for: day, calendar: calendar).map {
            quest($0, entries: sorted, goalML: goalML, day: day, calendar: calendar)
        }
    }

    /// `entries` must belong to `day` and be sorted by time.
    static func quest(
        _ kind: QuestKind,
        entries: [HydrationEntry],
        goalML: Int,
        day: Date,
        calendar: Calendar
    ) -> DailyQuest {
        func time(_ hour: Int) -> Date {
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
        }

        switch kind {
        case .earlyBird:
            let done = entries.contains { $0.timestamp < time(earlyBirdHour) }
            return DailyQuest(kind: kind, title: "早上 \(earlyBirdHour) 點前喝第一杯",
                              symbolName: "sunrise.fill", progress: done ? 1 : 0, target: 1)

        case .spreadOut:
            // Count drinks of a meaningful size that are at least an hour apart.
            var count = 0
            var lastCounted: Date?
            for entry in entries where entry.amountML >= spreadOutMinAmountML {
                if let last = lastCounted, entry.timestamp.timeIntervalSince(last) < spreadOutMinGap {
                    continue
                }
                count += 1
                lastCounted = entry.timestamp
            }
            return DailyQuest(kind: kind, title: "分 \(spreadOutTarget) 次喝，每次間隔 1 小時以上",
                              symbolName: "clock.fill",
                              progress: min(count, spreadOutTarget), target: spreadOutTarget)

        case .halfByAfternoon:
            let target = (goalML + 1) / 2
            let deadline = time(halfGoalDeadlineHour)
            let before = total(entries.filter { $0.timestamp < deadline })
            return DailyQuest(kind: kind, title: "下午 2 點前喝到 \(target) ml",
                              symbolName: "sun.max.fill", progress: min(before, target), target: target)

        case .reachGoal:
            return DailyQuest(kind: kind, title: "今天喝到 \(goalML) ml",
                              symbolName: "drop.fill", progress: min(total(entries), goalML), target: goalML)

        case .afternoonSip:
            let done = entries.contains {
                afternoonWindowHours.contains(calendar.component(.hour, from: $0.timestamp))
            }
            return DailyQuest(kind: kind, title: "下午 3–7 點之間喝一杯",
                              symbolName: "cup.and.saucer.fill", progress: done ? 1 : 0, target: 1)
        }
    }

    private static func total(_ entries: [HydrationEntry]) -> Int {
        entries.reduce(0) { $0 + $1.amountML }
    }
}
