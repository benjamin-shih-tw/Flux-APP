import SwiftUI

// MARK: - Forest Progress View
/// The persistent forest: one tree per day the base goal was met, plus today's
/// sapling growing with today's progress. All values come from
/// `HydrationGameEngine`; logs trigger a raindrop animation and an XP pop.
struct ForestProgressView: View {
    let game: HydrationGameState
    let waterTrigger: Int     // Increment externally to trigger raindrop animation
    var xpFloat: XPFloat? = nil
    var scenery: ForestScenery = .meadow
    var onOpenCollection: () -> Void = {}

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
                        Text(game.hasTreeToday
                             ? "種下了\(game.todaySpecies.displayName)"
                             : "今天的樹 \(Int(game.todayProgress * 100))%")
                            .monospacedDigit()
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
        .background {
            scenery.backdrop
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .allowsHitTesting(false)
        }
        .fluxCard()
        .onChange(of: waterTrigger) { _, _ in triggerRain() }
    }

    private var header: some View {
        HStack {
            Text("我的森林")
                .font(.fluxFont(.subheadline, weight: .semibold))
            Spacer()
            Button(action: onOpenCollection) {
                Label("圖鑑", systemImage: "book.closed.fill")
                    .font(.fluxFont(.caption, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("森林圖鑑")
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
                        .foregroundStyle(tree.species.style)
                        .overlay(alignment: .topTrailing) {
                            if tree.species.isRare {
                                Image(systemName: "sparkle")
                                    .font(.system(size: 7, weight: .bold))
                                    .foregroundStyle(.yellow)
                                    .offset(x: 3, y: -2)
                            }
                        }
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
            GameProgressBar(value: Double(game.levelProgress.xpIntoLevel)
                                / Double(max(game.levelProgress.xpForNextLevel, 1)))
            HStack {
                Text("今日 +\(game.todayXP) XP")
                Spacer()
                Text("\(game.levelProgress.xpIntoLevel) / \(game.levelProgress.xpForNextLevel) XP")
                    .monospacedDigit()
            }
            .font(.fluxFont(.caption2))
            .foregroundStyle(.secondary)

            if let next = game.nextReward {
                Text("Lv \(next.level) 解鎖 \(next.title)")
                    .font(.fluxFont(.caption2))
                    .foregroundStyle(FluxTheme.accent.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let xpFloat {
                XPFloatView(amount: xpFloat.amount)
                    .id(xpFloat.id)
                    .offset(y: -6)
            }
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
        case .maple: return Color(red: 0.96, green: 0.45, blue: 0.24)
        case .crystal: return Color(red: 0.55, green: 0.90, blue: 1.00)
        case .moonlit: return Color(red: 0.74, green: 0.67, blue: 1.00)
        case .rainbow: return Color(red: 1.00, green: 0.55, blue: 0.70)
        }
    }

    /// Fill for a fully grown tree; the rainbow tree gets a gradient.
    var style: AnyShapeStyle {
        guard self == .rainbow else { return AnyShapeStyle(color) }
        return AnyShapeStyle(LinearGradient(colors: [.red, .orange, .yellow, .green, .cyan, .purple],
                                            startPoint: .top, endPoint: .bottom))
    }
}

extension ForestScenery {
    var tint: Color {
        switch self {
        case .meadow: return Color(red: 0.45, green: 0.85, blue: 0.50)
        case .lakeside: return Color(red: 0.35, green: 0.70, blue: 1.00)
        case .autumn: return Color(red: 0.95, green: 0.55, blue: 0.25)
        case .snowfield: return Color(red: 0.85, green: 0.92, blue: 1.00)
        case .starry: return Color(red: 0.55, green: 0.45, blue: 0.95)
        }
    }

    /// A faint tint and a large symbol behind the forest card's content.
    var backdrop: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [tint.opacity(0), tint.opacity(0.2)],
                           startPoint: .top, endPoint: .bottom)
            Image(systemName: symbolName)
                .font(.system(size: 60))
                .foregroundStyle(tint.opacity(0.1))
                .padding(.top, 40)
                .padding(.trailing, 16)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Tree View
/// A single growing tree. Grey until it sprouts, grows a little with every
/// quarter of the goal, and takes its species fill once planted.
struct TreeView: View {
    let growth: Double // 0.0 to 1.0
    var species: TreeSpecies = .sapling
    var size: CGFloat = 36

    /// 0 = nothing yet, 1–4 = each quarter of the goal, 5 = planted.
    private var stage: Int {
        if growth >= 1 { return 5 }
        if growth <= 0.000_1 { return 0 }
        return min(Int(growth * 4), 3) + 1
    }

    private static let growingColors: [Color] = [
        Color.white.opacity(0.24),
        Color(red: 0.45, green: 0.62, blue: 0.55),
        Color(red: 0.41, green: 0.67, blue: 0.57),
        Color(red: 0.36, green: 0.71, blue: 0.58),
        Color(red: 0.32, green: 0.75, blue: 0.58),
    ]

    private static let scales: [CGFloat] = [0.55, 0.64, 0.73, 0.82, 0.9, 1.0]

    private var fill: AnyShapeStyle {
        stage == 5 ? species.style : AnyShapeStyle(Self.growingColors[stage])
    }

    private var glow: Color {
        stage == 5 ? species.color : Self.growingColors[stage]
    }

    var body: some View {
        Image(systemName: "tree.fill")
            .font(.system(size: size))
            .foregroundStyle(fill)
            .scaleEffect(Self.scales[stage], anchor: .bottom)
            .shadow(color: glow.opacity(0.45), radius: stage == 5 ? 7 : 0)
            .symbolEffect(.bounce, value: stage)
            .animation(.spring(response: 0.6, dampingFraction: 0.6), value: stage)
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
