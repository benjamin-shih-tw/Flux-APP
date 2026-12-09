import SwiftUI

// MARK: - Forest Collection
/// Every tree species and forest scenery: what has been collected, what is
/// still locked and how to unlock it. Opened from the forest card.
struct ForestCollectionSheet: View {
    let game: HydrationGameState
    @Binding var sceneryRaw: String

    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    private var activeScenery: ForestScenery {
        ForestScenery.resolve(sceneryRaw, level: game.level)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                content
                    .padding()
            }
            .background(FluxTheme.background.ignoresSafeArea())
            .navigationTitle("森林圖鑑")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    /// The sheet's sections without navigation chrome (also used for
    /// rendering presentation images).
    var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            section("連勝樹種", footer: "連續達標越久，種下的樹越特別。") {
                speciesGrid(TreeSpecies.streakSpecies)
            }
            section("稀有樹種",
                    footer: "每個達標日有 \(HydrationGameEngine.rareDropPercent)% 機率長出稀有樹，升級會加入更多種類。") {
                speciesGrid(TreeSpecies.rareSpecies)
            }
            section("地景", footer: "升級解鎖新地景，選一個當森林的背景。") {
                sceneryList
            }
        }
    }

    private func section<Content: View>(
        _ title: String,
        footer: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.fluxFont(.subheadline, weight: .semibold))
            content()
            Text(footer)
                .font(.fluxFont(.caption))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fluxCard()
    }

    // MARK: Species

    private func speciesGrid(_ species: [TreeSpecies]) -> some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(species, id: \.self) { speciesCell($0) }
        }
    }

    private func speciesCell(_ species: TreeSpecies) -> some View {
        let count = game.speciesCounts[species] ?? 0
        let found = count > 0
        return VStack(spacing: 5) {
            Image(systemName: found ? "tree.fill" : "questionmark")
                .font(.system(size: found ? 26 : 19, weight: .semibold))
                .foregroundStyle(found ? species.style : AnyShapeStyle(FluxTheme.muted.opacity(0.5)))
                .frame(width: 52, height: 52)
                .background(Color.white.opacity(found ? 0.08 : 0.04),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(found ? species.displayName : "???")
                .font(.fluxFont(.caption, weight: .semibold))
                .foregroundStyle(found ? Color.primary : FluxTheme.muted)
            Text(found ? "× \(count)" : hint(for: species))
                .font(.fluxFont(.caption2).monospacedDigit())
                .foregroundStyle(FluxTheme.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(found
            ? "\(species.displayName)，種了 \(count) 棵"
            : "未收集。\(hint(for: species))")
    }

    private func hint(for species: TreeSpecies) -> String {
        if let streak = species.unlockStreak {
            return streak == 1 ? "達標 1 天" : "連續 \(streak) 天"
        }
        if let level = species.unlockLevel, level > game.level {
            return "Lv \(level) 解鎖"
        }
        return "達標日隨機出現"
    }

    // MARK: Scenery

    private var sceneryList: some View {
        VStack(spacing: 6) {
            ForEach(ForestScenery.allCases) { scenery in
                sceneryRow(scenery)
            }
        }
    }

    private func sceneryRow(_ scenery: ForestScenery) -> some View {
        let unlocked = scenery.unlockLevel <= game.level
        let selected = scenery == activeScenery
        return Button {
            sceneryRaw = scenery.rawValue
        } label: {
            HStack(spacing: 12) {
                Image(systemName: scenery.symbolName)
                    .foregroundStyle(unlocked ? scenery.tint : FluxTheme.muted.opacity(0.5))
                    .frame(width: 28)
                Text(scenery.displayName)
                    .font(.fluxFont(.subheadline))
                    .foregroundStyle(unlocked ? Color.primary : FluxTheme.muted)
                Spacer()
                if !unlocked {
                    Text("Lv \(scenery.unlockLevel) 解鎖")
                        .font(.fluxFont(.caption))
                        .foregroundStyle(FluxTheme.muted)
                } else if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(FluxTheme.accent)
                }
            }
            .padding(.vertical, 9)
            .padding(.horizontal, 10)
            .background(selected ? FluxTheme.accent.opacity(0.12) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!unlocked)
        .accessibilityLabel(unlocked ? scenery.displayName : "\(scenery.displayName)，Lv \(scenery.unlockLevel) 解鎖")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
