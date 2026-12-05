import SwiftUI

// MARK: - Forest Progress View
/// The persistent forest: one tree per day the base goal was met, plus today's
/// sapling growing with today's progress. All values come from
/// `HydrationGameEngine`; logs trigger a cloud + raindrop animation.
struct ForestProgressView: View {
    let game: HydrationGameState
    let waterTrigger: Int     // Increment externally to trigger raindrop animation

    @State private var drops: [RaindropModel] = []

    private static let visibleTreeCount = 14

    /// Earlier days only; today's tree is shown as the large sapling.
    private var recentTrees: [ForestTree] {
        Array(game.forest.filter { $0.day < game.today }.suffix(Self.visibleTreeCount))
    }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 12) {
                header

                HStack(alignment: .bottom, spacing: 14) {
                    VStack(spacing: 4) {
                        TreeView(growth: game.todayProgress, species: game.todaySpecies, size: 44)
                            .frame(width: 64, height: 56, alignment: .bottom)
                        Text(game.hasTreeToday ? "今天種下了" : "今天的樹")
                            .font(.fluxFont(.caption2))
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(game.hasTreeToday
                        ? "今天已種下\(game.todaySpecies.displayName)"
                        : "今天的樹已長到 \(Int(game.todayProgress * 100))%")

                    forestGrid
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                statsRow
                xpBar
            }
            .padding(15)

            ForEach(drops) { drop in
                RaindropView(drop: drop)
            }
        }
        .fluxCard()
        .onChange(of: waterTrigger) { _, _ in triggerRain() }
    }

    private var header: some View {
        HStack {
            Text("我的森林")
                .font(.fluxFont(.subheadline, weight: .semibold))
            Spacer()
            Text("Lv \(game.level)")
                .font(.fluxFont(.caption, weight: .semibold))
                .foregroundStyle(FluxTheme.accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(FluxTheme.accent.opacity(0.16), in: Capsule())
                .accessibilityLabel("等級 \(game.level)")
        }
    }

    @ViewBuilder
    private var forestGrid: some View {
        if recentTrees.isEmpty {
            Text("每天達成 \(game.goalML) ml，就會在這裡種下一棵樹。")
                .font(.fluxFont(.caption))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(20), spacing: 4), count: 7),
                      alignment: .leading, spacing: 4) {
                ForEach(recentTrees) { tree in
                    Image(systemName: "tree.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(tree.species.color)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("最近 \(recentTrees.count) 棵樹")
        }
    }

    private var statsRow: some View {
        HStack(spacing: 14) {
            Label("\(game.forest.count) 棵", systemImage: "tree.fill")
            Label("連續 \(game.currentStreak) 天", systemImage: "flame.fill")
            Label("保護 \(game.freezesAvailable)", systemImage: "snowflake")
                .accessibilityLabel("連勝保護 \(game.freezesAvailable) 個")
        }
        .font(.fluxFont(.caption, weight: .medium))
        .foregroundStyle(.secondary)
    }

    private var xpBar: some View {
        VStack(spacing: 4) {
            ProgressView(value: Double(game.levelProgress.xpIntoLevel),
                         total: Double(game.levelProgress.xpForNextLevel))
                .tint(FluxTheme.accent)
            HStack {
                Text("今日 +\(game.todayXP) XP")
                Spacer()
                Text("\(game.levelProgress.xpIntoLevel) / \(game.levelProgress.xpForNextLevel) XP")
                    .monospacedDigit()
            }
            .font(.fluxFont(.caption2))
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func triggerRain() {
        let newDrops = (0..<6).map { _ in
            RaindropModel(x: CGFloat.random(in: -80...80))
        }
        withAnimation(.easeIn(duration: 0.2)) {
            drops = newDrops
        }
        // Clear drops after animation
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation(.easeOut(duration: 0.3)) {
                drops = []
            }
        }
    }
}

extension TreeSpecies {
    var color: Color {
        switch self {
        case .sapling: return Color(red: 0.34, green: 0.83, blue: 0.61)
        case .spruce: return Color(red: 0.20, green: 0.62, blue: 0.55)
        case .blossom: return Color(red: 0.98, green: 0.60, blue: 0.75)
        case .golden: return Color(red: 1.00, green: 0.80, blue: 0.30)
        }
    }
}

// MARK: - Tree View
/// A single growing tree. Grey until it sprouts, then grows through three
/// stages and takes its species colour once fully grown.
struct TreeView: View {
    let growth: Double // 0.0 to 1.0
    var species: TreeSpecies = .sapling
    var size: CGFloat = 36

    private var stage: Int {
        switch growth {
        case ..<0.000_1: return 0
        case ..<0.4: return 1
        case ..<1.0: return 2
        default: return 3
        }
    }

    private var treeColor: Color {
        switch stage {
        case 0: return Color.white.opacity(0.24)
        case 1: return Color(red: 0.41, green: 0.68, blue: 0.58)
        case 2: return Color(red: 0.32, green: 0.72, blue: 0.57)
        default: return species.color
        }
    }

    private var scale: CGFloat {
        switch stage {
        case 0: return 0.6
        case 1: return 0.72
        case 2: return 0.86
        default: return 1.0
        }
    }

    var body: some View {
        Image(systemName: "tree.fill")
            .font(.system(size: size))
            .foregroundColor(treeColor)
            .scaleEffect(scale, anchor: .bottom)
            .shadow(color: treeColor.opacity(0.4), radius: stage == 3 ? 6 : 0)
            .animation(.spring(response: 0.6, dampingFraction: 0.65), value: stage)
            .animation(.spring(response: 0.6, dampingFraction: 0.65), value: scale)
    }
}

// MARK: - Raindrop
struct RaindropModel: Identifiable {
    let id = UUID()
    let x: CGFloat
}

struct RaindropView: View {
    let drop: RaindropModel
    @State private var offsetY: CGFloat = -60
    @State private var opacity: Double = 0.9

    var body: some View {
        Capsule()
            .fill(Color(red: 0.3, green: 0.6, blue: 1.0).opacity(opacity))
            .frame(width: 3, height: 10)
            .offset(x: drop.x, y: offsetY)
            .onAppear {
                withAnimation(.easeIn(duration: 0.8).delay(Double.random(in: 0...0.3))) {
                    offsetY = 60
                    opacity = 0
                }
            }
    }
}
