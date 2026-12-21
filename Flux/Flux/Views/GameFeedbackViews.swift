import SwiftUI
import UIKit

// MARK: - Game feedback
/// Small celebrations for the hydration mini-game: an "+N XP" pop on the
/// forest card and a top banner for quests, new trees and level-ups. The
/// events come from `HydrationGameEngine.events(from:to:)`.

/// One "+N XP" pop, identified so a new gain restarts the animation.
struct XPFloat: Identifiable, Equatable {
    let id = UUID()
    let amount: Int
}

struct XPFloatView: View {
    let amount: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offsetY: CGFloat = 0
    @State private var opacity: Double = 1

    var body: some View {
        Text("+\(amount) XP")
            .font(.fluxFont(.caption, weight: .bold))
            .foregroundStyle(FluxTheme.accent)
            .offset(y: offsetY)
            .opacity(opacity)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.easeOut(duration: 1.3)) {
                    if !reduceMotion { offsetY = -30 }
                    opacity = 0
                }
            }
    }
}

/// A queued banner; the id lets a tap skip ahead without a stale timer
/// hiding the next one early.
struct GameBannerItem: Identifiable, Equatable {
    let id = UUID()
    let event: GameEvent
}

struct GameEventBanner: View {
    let event: GameEvent

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbolName)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 34)
                .symbolEffect(.bounce, value: title)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.fluxFont(.subheadline, weight: .semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.fluxFont(.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(tint.opacity(0.5), lineWidth: 1)
        }
        .padding(.horizontal)
        .accessibilityElement(children: .combine)
    }

    /// Spoken by VoiceOver when the banner appears.
    var announcement: String {
        [title, subtitle].compactMap { $0 }.joined(separator: "，")
    }

    private var symbolName: String {
        switch event {
        case .xpGained: return "plus.circle.fill"
        case .questCompleted: return "checkmark.seal.fill"
        case .treePlanted(let species): return species.isRare ? "sparkles" : "tree.fill"
        case .levelUp: return "arrow.up.circle.fill"
        }
    }

    private var tint: Color {
        switch event {
        case .questCompleted: return .green
        case .treePlanted(let species): return species.color
        case .xpGained, .levelUp: return FluxTheme.accent
        }
    }

    private var title: String {
        switch event {
        case .xpGained(let amount): return "+\(amount) XP"
        case .questCompleted: return "任務完成"
        case .treePlanted(let species):
            return species.isRare ? "稀有！種下一棵\(species.displayName)" : "種下一棵\(species.displayName)"
        case .levelUp(let level, _): return "升到 Lv \(level)！"
        }
    }

    private var subtitle: String? {
        switch event {
        case .xpGained: return nil
        case .questCompleted(let quest): return "\(quest.title)　+\(HydrationGameEngine.questXP) XP"
        case .treePlanted(let species): return species.isRare ? "已收進森林圖鑑" : "今天的目標達成了"
        case .levelUp(_, let rewards):
            return rewards.isEmpty ? nil : "解鎖 " + rewards.map(\.title).joined(separator: "、")
        }
    }
}

/// A plain capsule progress bar for the game cards. Unlike `ProgressView`,
/// it also renders in `ImageRenderer`.
struct GameProgressBar: View {
    let value: Double // 0.0 to 1.0
    var tint: Color = FluxTheme.accent

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(tint)
                    .frame(width: proxy.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 5)
        .animation(.easeOut(duration: 0.35), value: value)
        .accessibilityHidden(true)
    }
}
