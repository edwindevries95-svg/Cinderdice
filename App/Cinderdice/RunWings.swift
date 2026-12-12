import SwiftUI
import CinderCore
import CinderSession

/// The two wings beside the table (F5-122, after the user's concept image): on the left the hero (portrait, hit points,
/// gold, potions, and the shards and embers earned this run), on the right the goals of the run (the floors up to the
/// final boss, the tiles left to De Poort, the shadows on the board and the duel streak). Obsidian panels with a gold
/// rim and a violet glow. They only read `RunScreen` and the run; they hold no rules and have no buttons.
enum RunWings {
    static let width: CGFloat = 224
    /// The narrowest table area (without the side panel) that still gets the wings; narrower the board keeps the room.
    static let minTableWidth: CGFloat = 1000
    /// The narrowest table area that still gets the hero wing, with the stats and the gear (always on screen).
    static let minTableWidthHero: CGFloat = 760
}

// MARK: - The hero

struct HeroWing: View {
    let model: AppModel
    let session: GameSession
    let hud: RunHUD
    let run: RunState?
    /// The hero's equipment and stats, shown under the hero at all times (F5-122, user 2026-12-10: "always on screen").
    let equipment: EquipmentView?
    /// The total of the last movement roll, shown in the die in the corner (F5-123, the user's concept); nil before the
    /// first roll.
    var lastRoll: Int? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Full first; with the equipment a smaller portrait; scrolling only when even that does not fit.
        ViewThatFits(in: .vertical) {
            content(portraitSize: 96)
            content(portraitSize: 56)
            ScrollView { content(portraitSize: 56) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .frame(width: RunWings.width)
        .background(WingBackground())
    }

    private func content(portraitSize: CGFloat) -> some View {
        VStack(spacing: 12) {
            ZStack(alignment: .topLeading) {
                portrait(portraitSize)
                    .frame(maxWidth: .infinity)
                lastRollDie
            }
            EngravedTitle(text: model.text(.wingHero), size: 15)
            hitPoints
            GoldRule()
            VStack(alignment: .leading, spacing: 10) {
                row(.coin, model.text(.hudGold), "\(hud.gold)", help: model.text(.hudGoldHelp), value: hud.gold)
                row(.flask, model.text(.hudPotions), "\(hud.potions) / \(hud.potionCapacity)",
                    help: model.text(.hudPotionsHelp), value: hud.potions, warn: hud.potions == 0)
                row(.rune, model.text(.wingShards), "\(run?.counters.pendingShards ?? 0)", help: model.text(.wingShardsHelp),
                    value: run?.counters.pendingShards ?? 0, tint: Theme.violet)
                row(.flame, model.text(.wingEmbers), "\(run?.counters.pendingEmbers ?? 0)", help: model.text(.wingEmbersHelp),
                    value: run?.counters.pendingEmbers ?? 0, tint: Theme.emberHot)
            }
            if let equipment {
                GoldRule()
                EngravedTitle(text: model.text(.equipmentTitle), size: 13)
                EquipmentBar(model: model, session: session, equipment: equipment, compact: true)
            }
            Spacer(minLength: 0)
        }
    }

    /// The last roll in a carved stone die (F5-123, after the user's concept).
    private var lastRollDie: some View {
        Text(lastRoll.map { "\($0)" } ?? "–")
            .font(.system(size: 22, weight: .heavy, design: .serif).monospacedDigit())
            .foregroundStyle(Theme.ash)
            .frame(width: 44, height: 44)
            .background(RoundedRectangle(cornerRadius: 8).fill(LinearGradient(colors: [Theme.anthracite, Theme.obsidian],
                                                                                startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.7), radius: 4, y: 2)
            .contentTransition(.numericText(value: Double(lastRoll ?? 0)))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: lastRoll)
            .accessibilityHidden(true)
    }

    /// The knight's medallion in a gold ring with a violet glow behind it.
    private func portrait(_ size: CGFloat) -> some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Theme.violet.opacity(0.55), .clear], center: .center, startRadius: size * 0.1,
                                         endRadius: size * 0.73))
                .frame(width: size * 1.46, height: size * 1.46)
            Image("KnightToken")
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
            Circle().strokeBorder(Theme.goldGradient, lineWidth: 3)
                .frame(width: size + 8, height: size + 8)
            Circle().strokeBorder(Theme.brass.opacity(0.6), lineWidth: 1)
                .frame(width: size + 18, height: size + 18)
        }
        .frame(height: size * 1.25)
        .accessibilityHidden(true)
    }

    private var hitPoints: some View {
        let fraction = hud.maxHP > 0 ? min(max(Double(hud.hp) / Double(hud.maxHP), 0), 1) : 0
        let low = fraction <= 0.3
        let label = model.text(.hudHP)
        let value = "\(hud.hp) / \(hud.maxHP)"
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                GlyphView(glyph: .heart, color: low ? Theme.emberHot : Theme.crimson, weight: 1.9)
                    .frame(width: 18, height: 18)
                Text(value)
                    .font(.system(size: 20, weight: .semibold, design: .serif).monospacedDigit())
                    .foregroundStyle(Theme.ash)
                    .contentTransition(.numericText(value: Double(hud.hp)))
            }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.65))
                    .overlay { Capsule().strokeBorder(Theme.goldDeep.opacity(0.7), lineWidth: 0.8) }
                GeometryReader { proxy in
                    Capsule()
                        .fill(LinearGradient(colors: low ? [Theme.emberHot, Theme.crimson] : [Theme.crimson, Theme.crimson.opacity(0.7)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: max(0, proxy.size.width * fraction))
                        .shadow(color: Theme.crimson.opacity(0.6), radius: 4)
                }
                .padding(2)
            }
            .frame(height: 12)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.45), value: hud.hp)
        .help(label + "\n" + model.text(.hudHPHelp))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(label): \(value)"))
    }

    private func row(_ glyph: Glyph, _ label: String, _ text: String, help: String, value: Int, warn: Bool = false,
                     tint: Color = Theme.gold) -> some View {
        HStack(spacing: 8) {
            GlyphView(glyph: glyph, color: warn ? Theme.ashDim : tint)
                .frame(width: 18, height: 18)
            Text(label)
                .font(.system(size: 13, design: .serif))
                .foregroundStyle(Theme.ashDim)
            Spacer(minLength: 4)
            Text(text)
                .font(.system(size: 15, weight: .semibold, design: .serif).monospacedDigit())
                .foregroundStyle(warn ? Theme.ashDim : Theme.ash)
                .contentTransition(.numericText(value: Double(value)))
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: value)
        .help(label + "\n" + help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(label): \(text)"))
        .accessibilityHint(Text(help))
    }
}

// MARK: - The goals of the run

struct GoalsWing: View {
    let model: AppModel
    let screen: RunScreen
    let run: RunState?
    let balance: BalanceConfig

    private var hud: RunHUD { screen.hud }

    var body: some View {
        VStack(spacing: 14) {
            EngravedTitle(text: model.text(.wingGoals), size: 15)
            floors
            GoldRule()
            VStack(alignment: .leading, spacing: 12) {
                if let steps = stepsToGate {
                    goal(.gate, model.text(UILine(.wingToGate, ["steps": "\(steps)"])), tint: Theme.gold)
                }
                shadows
                goal(.swords, model.text(.wingStreak) + ": \(run?.duelStreak ?? 0)",
                     tint: (run?.duelStreak ?? 0) > 0 ? Theme.emberHot : Theme.ashDim, help: model.text(.wingStreakHelp))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .frame(width: RunWings.width)
        .background(WingBackground())
    }

    /// Tiles from the hero to De Poort on this floor; nil before the board is drawn.
    private var stepsToGate: Int? {
        guard !screen.tiles.isEmpty, let hero = screen.tiles.first(where: \.isHero) else { return nil }
        return screen.tiles.count - hero.index
    }

    /// The floors as a ladder of stones from the first (bottom) to the final boss (top, a crown); passed floors in gold,
    /// the current one glowing.
    private var floors: some View {
        let total = max(hud.floors, 1)
        return VStack(spacing: 4) {
            HStack(spacing: 6) {
                GlyphView(glyph: .crown, color: hud.floor >= total ? Theme.emberHot : Theme.goldHighlight, weight: 1.6)
                    .frame(width: 18, height: 18)
                Text(model.text(UILine(.wingBoss, ["floor": "\(total)"])))
                    .font(.system(size: 12, design: .serif))
                    .foregroundStyle(Theme.ashDim)
            }
            .padding(.bottom, 4)
            VStack(spacing: 3) {
                ForEach((1...total).reversed(), id: \.self) { floor in
                    let current = floor == hud.floor
                    let passed = floor < hud.floor
                    RoundedRectangle(cornerRadius: 2)
                        .fill(current ? Theme.goldHighlight : passed ? Theme.gold.opacity(0.75) : Color.black.opacity(0.5))
                        .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(Theme.goldDeep.opacity(0.8), lineWidth: 0.8) }
                        .frame(width: current ? 64 : 48, height: max(4, min(10, 150 / CGFloat(total))))
                        .shadow(color: current ? Theme.violet.opacity(0.9) : .clear, radius: 6)
                }
            }
            EngravedTitle(text: model.text(UILine(.hudFloor, ["floor": "\(hud.floor)", "floors": "\(hud.floors)"])), size: 13)
                .padding(.top, 4)
        }
        .help(model.text(.hudFloorHelp))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(model.text(UILine(.hudFloor, ["floor": "\(hud.floor)", "floors": "\(hud.floors)"]))))
    }

    @ViewBuilder
    private var shadows: some View {
        let from = balance.structure.shadowsFromFloor
        let count = run?.board.shadows.count ?? 0
        if hud.floor >= from || count > 0 {
            goal(.eclipse, model.text(.wingShadows) + ": "
                    + model.text(UILine(.wingShadowsCount, ["count": "\(count)", "max": "\(balance.caps.shadowsOnBoardMax)"])),
                 tint: count > 0 ? Theme.violet : Theme.ashDim)
        } else {
            goal(.eclipse, model.text(.wingShadows) + ": " + model.text(UILine(.wingShadowsFrom, ["floor": "\(from)"])),
                 tint: Theme.ashDim)
        }
    }

    private func goal(_ glyph: Glyph, _ text: String, tint: Color, help: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 8) {
            GlyphView(glyph: glyph, color: tint)
                .frame(width: 18, height: 18)
            Text(text)
                .font(.system(size: 13, design: .serif))
                .foregroundStyle(Theme.ash)
                .fixedSize(horizontal: false, vertical: true)
        }
        .help(help ?? "")
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The panel behind a wing

/// An obsidian wing: the panel of Cinderdice with a violet glow from below, as of the light under the dome.
private struct WingBackground: View {
    var body: some View {
        ObsidianPanel(cornerRadius: 14)
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(RadialGradient(colors: [Theme.violet.opacity(0.16), .clear], center: .bottom, startRadius: 0,
                                         endRadius: 260))
                    .allowsHitTesting(false)
            }
            .padding(.vertical, 6)
    }
}
