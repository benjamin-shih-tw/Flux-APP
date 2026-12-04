import SwiftUI

// MARK: - Daily Quests Card
/// Today's three quests from `HydrationGameEngine`. Quests reward regular
/// drinking, never volume beyond the goal, and any logging method counts.
struct DailyQuestsCard: View {
    let quests: [DailyQuest]

    private var completedCount: Int { quests.filter(\.isCompleted).count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("今日任務")
                    .font(.fluxFont(.subheadline, weight: .semibold))
                Spacer()
                Text("\(completedCount) / \(quests.count)")
                    .font(.fluxFont(.caption, weight: .medium).monospacedDigit())
                    .foregroundStyle(completedCount == quests.count ? Color.green : Color.secondary)
                    .accessibilityLabel("已完成 \(completedCount) 個，共 \(quests.count) 個")
            }

            ForEach(quests) { quest in
                QuestRow(quest: quest)
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fluxCard()
    }
}

private struct QuestRow: View {
    let quest: DailyQuest

    private var tint: Color { quest.isCompleted ? .green : FluxTheme.accent }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: quest.isCompleted ? "checkmark.circle.fill" : quest.symbolName)
                .font(.system(size: 19))
                .foregroundStyle(tint)
                .frame(width: 26)
                .contentTransition(.symbolEffect(.replace))

            VStack(alignment: .leading, spacing: 6) {
                Text(quest.title)
                    .font(.fluxFont(.subheadline))
                    .foregroundStyle(quest.isCompleted ? Color.secondary : Color.primary)
                ProgressView(value: quest.fraction)
                    .tint(tint)
            }

            Text("+\(HydrationGameEngine.questXP) XP")
                .font(.fluxFont(.caption2, weight: .semibold))
                .foregroundStyle(quest.isCompleted ? Color.green : Color.secondary)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: quest.isCompleted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(quest.title)
        .accessibilityValue(quest.isCompleted ? "已完成" : "進度 \(Int(quest.fraction * 100))%")
    }
}
