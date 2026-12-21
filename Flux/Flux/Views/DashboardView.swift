import SwiftUI
import SwiftData
import UIKit

struct DashboardView: View {
    @Environment(DynamicGoalEngine.self) private var goalEngine
    @Environment(HealthKitManager.self) private var healthManager
    @Environment(WeatherKitManager.self) private var weatherManager
    @Environment(\.modelContext) private var modelContext
    @Environment(WatchConnectivityManager.self) private var watchManager

    @Query private var settingsList: [UserSettings]
    @Query(sort: \WaterRecord.timestamp, order: .reverse) private var waterRecords: [WaterRecord]
    @Query(filter: #Predicate<BottleProfile> { $0.isDefault == true }) private var defaultBottles: [BottleProfile]
    @Query private var allBottles: [BottleProfile]

    @State private var waterTrigger: Int = 0
    @State private var showBottleSetup = false
    @State private var showCustomWaterEntry = false
    @State private var showReminderInfo = false
    @State private var showsHistory = false
    @State private var startingBottle: BottleProfile?
    @State private var undoTarget: HydrationRecordDraft?
    @State private var showsUndo = false
    @State private var showsRecordError = false
    // Mini-game feedback: the last seen state, so each new record can be diffed.
    @State private var lastGame: HydrationGameState?
    @State private var pendingEvents: [GameEvent] = []
    @State private var banner: GameBannerItem?
    @State private var xpFloat: XPFloat?
    @State private var celebrationTick = 0
    @State private var showsCollection = false
    @AppStorage("flux_forest_scenery") private var sceneryRaw = ForestScenery.meadow.rawValue
    @AppStorage("flux_onboarding_completed") private var onboardingCompleted = false

    private var currentSettings: UserSettings {
        if let first = settingsList.first { return first }
        let new = UserSettings()
        modelContext.insert(new)
        return new
    }

    private var todayIntake: Int {
        let startOfDay = Calendar.current.startOfDay(for: Date())
        return waterRecords
            .filter { $0.timestamp >= startOfDay }
            .reduce(0) { $0 + $1.amountML }
    }

    private var dynamicDailyGoal: Int {
        let base = Double(currentSettings.baseGoalML)
        goalEngine.baseGoalML = base
        return goalEngine.calculateTodayGoal(
            activeEnergyKCal: healthManager.todayActiveEnergyBurned,
            apparentTempCelsius: weatherManager.currentApparentTemperature
        )
    }

    private var todayProgress: Double {
        min(Double(todayIntake) / Double(max(dynamicDailyGoal, 1)), 1)
    }

    /// Game rules use the base goal, not the dynamic goal: past days' dynamic
    /// goals are not stored, so they cannot be re-judged consistently.
    private var gameState: HydrationGameState {
        HydrationGameEngine.state(
            entries: waterRecords.map { HydrationEntry(amountML: $0.amountML, timestamp: $0.timestamp) },
            baseGoalML: currentSettings.baseGoalML
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        (Text("Flux") + Text(".").foregroundColor(FluxTheme.accent))
                            .font(.fluxFont(size: 31, relativeTo: .largeTitle, weight: .bold))
                        Spacer()
                        Button { showReminderInfo = true } label: {
                            Image(systemName: "bell")
                                .font(.system(size: 18, weight: .medium))
                                .frame(width: 38, height: 38)
                                .fluxCard(cornerRadius: 19)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("喝水提醒")
                    }
                    .padding(.bottom, 2)
                    hydrationCard
                    bottleCard
                    let game = gameState
                    ForestProgressView(game: game,
                                       waterTrigger: waterTrigger,
                                       xpFloat: xpFloat,
                                       scenery: ForestScenery.resolve(sceneryRaw, level: game.level),
                                       onOpenCollection: { showsCollection = true })
                    quickAddSection
                    DailyQuestsCard(quests: game.todayQuests)
                }
                .padding(.horizontal)
                .padding(.top, 12)
                .padding(.bottom, FluxTheme.tabBarClearance)
            }
            .background(FluxTheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .top) {
                if let banner {
                    GameEventBanner(event: banner.event)
                        .id(banner.id)
                        .padding(.top, 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .onTapGesture { showNextBanner() }
                }
            }
            .sensoryFeedback(.success, trigger: celebrationTick)
            .onAppear { lastGame = gameState }
            // A new base goal re-judges history; don't celebrate that as a gain.
            .onChange(of: currentSettings.baseGoalML) { _, _ in lastGame = gameState }
            .task {
                if onboardingCompleted { weatherManager.requestLocationAndWeather() }
            }
            .onChange(of: onboardingCompleted) { _, completed in
                if completed { weatherManager.requestLocationAndWeather() }
            }
            // Rain on every new record, whatever logged it (quick add, scan, Siri, Watch, Health).
            .onChange(of: waterRecords.count) { oldCount, newCount in
                if newCount > oldCount { waterTrigger += 1 }
                let game = gameState
                if let lastGame { celebrate(HydrationGameEngine.events(from: lastGame, to: game)) }
                lastGame = game
            }
            .fullScreenCover(isPresented: $showBottleSetup) {
                BottleProfileScannerView()
            }
            .sheet(isPresented: $showCustomWaterEntry) {
                WaterRecordForm(title: "記錄飲水") { amount, date in try storeDrink(amount, at: date) }
            }
            .sheet(isPresented: $showsHistory) { HydrationHistorySheet() }
            .sheet(isPresented: $showsCollection) {
                ForestCollectionSheet(game: gameState, sceneryRaw: $sceneryRaw)
            }
            .sheet(item: $startingBottle) { bottle in
                BottleStartingLevelForm(bottle: bottle, baseline: settingsList.first?.scanBaseline(for: bottle.measurementID)) { amount in
                    try HydrationRecordStore.save(in: modelContext) {
                        if let amount {
                            try currentSettings.setScanBaseline(
                                .init(remainingML: amount, capacityML: bottle.totalVolumeMl, capturedAt: Date()),
                                for: bottle.measurementID
                            )
                        } else {
                            try currentSettings.clearScanBaseline(for: bottle.measurementID)
                        }
                    }
                }
            }
            .alert("喝水提醒", isPresented: $showReminderInfo) {
                Button("知道了", role: .cancel) { }
            } message: {
                Text("可在設定中調整提醒時間與語氣。")
            }
            .confirmationDialog("撤銷上一筆飲水？", isPresented: $showsUndo, titleVisibility: .visible) {
                Button("撤銷這一筆", role: .destructive) { undoSelectedDrink() }
                Button("取消", role: .cancel) { undoTarget = nil }
            } message: {
                if let undoTarget {
                    Text("\(undoTarget.amountML) mL · \(undoTarget.timestamp.formatted(date: .abbreviated, time: .shortened))。只移除這筆飲水，不更動瓶內水量。")
                }
            }
            .alert("未能儲存變更", isPresented: $showsRecordError) { Button("知道了") {} }
        }
    }

    private var hydrationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("今日飲水")
                .font(.fluxFont(size: 13, relativeTo: .subheadline, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.78))

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(todayIntake.formatted())
                    .font(.fluxFont(size: 38, relativeTo: .largeTitle, weight: .bold).monospacedDigit())
                    .contentTransition(.numericText())
                Text("/ \(dynamicDailyGoal.formatted()) ml")
                    .font(.fluxFont(size: 18, relativeTo: .title3, weight: .medium))
                    .foregroundStyle(FluxTheme.muted)
                Spacer(minLength: 0)
            }

            GeometryReader { geometry in
                Capsule()
                    .fill(Color(red: 0.24, green: 0.26, blue: 0.29))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(LinearGradient(colors: [Color(red: 0.61, green: 0.89, blue: 1), FluxTheme.accent], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(0, geometry.size.width * todayProgress))
                            .shadow(color: FluxTheme.accent.opacity(0.5), radius: 8)
                    }
            }
            .frame(height: 14)

            HStack {
                Text("已完成 \(Int(todayProgress * 100))%")
                Spacer()
                Text(todayIntake >= dynamicDailyGoal
                     ? "今日已達標"
                     : "還差 \(dynamicDailyGoal - todayIntake) ml")
            }
            .font(.fluxFont(size: 12.5, relativeTo: .caption, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.84))

            if healthManager.todayActiveEnergyBurned > 100 ||
                (weatherManager.currentApparentTemperature ?? 0) > 28 {
                HStack(spacing: 12) {
                    if healthManager.todayActiveEnergyBurned > 100 {
                        Label("運動加量", systemImage: "figure.run")
                    }
                    if (weatherManager.currentApparentTemperature ?? 0) > 28 {
                        Label("高溫加量", systemImage: "sun.max")
                    }
                }
                .font(.fluxFont(.caption2, weight: .medium))
                .foregroundStyle(FluxTheme.accent)
            }
        }
        .padding(17)
        .fluxCard()
    }

    private var bottleCard: some View {
        let bottle = defaultBottles.first ?? allBottles.first
        let hasModel = bottle.map { $0.profilePoints.count >= 2 } ?? false
        let baseline = bottle.flatMap { settingsList.first?.scanBaseline(for: $0.measurementID) }
        let valid = baseline.flatMap {
            $0.remainingML.isFinite && $0.capacityML.isFinite && $0.capacityML > 0
            && (0...$0.capacityML).contains($0.remainingML) ? $0 : nil
        }

        return HStack(spacing: 14) {
            DashboardBottle3DView(
                fillFraction: valid.map { Float($0.remainingML / $0.capacityML) } ?? (hasModel ? 0 : 0.42),
                customProfile: hasModel ? bottle?.profilePoints : nil,
                multiAngleProfiles: hasModel ? bottle?.multiAngleProfiles : nil
            )
            .frame(width: 130, height: 158)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 10) {
                Text(hasModel ? (bottle?.name ?? "我的水瓶") : "我的水瓶")
                    .font(.fluxFont(.headline))
                    .lineLimit(1)
                Text(hasModel ? "\(Int(bottle?.totalVolumeMl ?? 0).formatted()) ml" : "建立水瓶後即可掃描")
                    .font(.fluxFont(.caption))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)

                if let valid, hasModel {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(valid.isApproximate == true ? "約 " : "")\(valid.remainingML.formatted(.number.precision(.fractionLength(0)))) mL")
                            .font(.fluxFont(size: 25, relativeTo: .title2, weight: .bold).monospacedDigit())
                            .foregroundStyle(FluxTheme.accent)
                        Text("上次瓶內剩餘")
                            .font(.fluxFont(.caption2))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(FluxTheme.elevated, in: RoundedRectangle(cornerRadius: 13))
                } else if hasModel {
                    Label("可以開始掃描", systemImage: "checkmark.circle")
                        .font(.fluxFont(.caption, weight: .medium))
                        .foregroundStyle(FluxTheme.accent)
                } else {
                    Button {
                        showBottleSetup = true
                    } label: {
                        Label("新增水瓶", systemImage: "plus")
                            .font(.fluxFont(.caption, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                }
                if let bottle, hasModel {
                    Button("設定起始水量") { startingBottle = bottle }
                        .font(.fluxFont(.caption, weight: .medium))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: 198)
        .fluxCard()
    }

    private var quickAddSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("快速記錄")
                    .font(.fluxFont(.subheadline, weight: .semibold))
                Spacer()
                Button { showCustomWaterEntry = true } label: {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 18))
                }
                .accessibilityLabel("自訂水量")
            }

            HStack(spacing: 8) {
                QuickAddButton(amount: 100, action: { addWater(100) })
                QuickAddButton(amount: 250, action: { addWater(250) })
                QuickAddButton(amount: 500, action: { addWater(500) })
            }
            HStack {
                Button("飲水紀錄", systemImage: "list.bullet") { showsHistory = true }
                Spacer()
                Button("撤銷上一筆", systemImage: "arrow.uturn.backward") {
                    if let last = waterRecords.first {
                        undoTarget = HydrationRecordDraft(last)
                        showsUndo = true
                    }
                }
                .disabled(waterRecords.isEmpty)
            }
            .font(.fluxFont(.caption, weight: .medium))
        }
    }

    // MARK: Mini-game feedback

    private func celebrate(_ events: [GameEvent]) {
        for event in events {
            if case .xpGained(let amount) = event {
                xpFloat = XPFloat(amount: amount)
            } else {
                pendingEvents.append(event)
            }
        }
        if banner == nil { showNextBanner() }
    }

    /// Shows queued banners one at a time; a tap skips to the next one.
    private func showNextBanner() {
        guard !pendingEvents.isEmpty else {
            withAnimation(.easeOut(duration: 0.25)) { banner = nil }
            return
        }
        let item = GameBannerItem(event: pendingEvents.removeFirst())
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { banner = item }
        celebrationTick += 1
        UIAccessibility.post(notification: .announcement,
                             argument: GameEventBanner(event: item.event).announcement)
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            // A tap may already have moved on; only the current banner advances.
            if banner?.id == item.id { showNextBanner() }
        }
    }

    private func addWater(_ amount: Int) {
        do { try storeDrink(amount, at: Date()) }
        catch { showsRecordError = true }
    }

    private func storeDrink(_ amount: Int, at date: Date) throws {
        try HydrationRecordStore.recordManualDrink(amount: amount, at: date, in: modelContext)
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()
    }
    private func undoSelectedDrink() {
        guard let undoTarget else { return }
        let id = undoTarget.id
        self.undoTarget = nil
        do {
            try HydrationRecordStore.delete(id: id, in: modelContext)
            watchManager.rememberLocalDeletion(id)
            Task { await healthManager.deleteWaterRecord(id: id) }
        } catch {
            showsRecordError = true
        }
    }
}

struct QuickAddButton: View {
    let amount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("+\(amount) ml")
                .font(.fluxFont(.subheadline, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .fluxCard(cornerRadius: 15)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("記錄 \(amount) 毫升")
    }
}
