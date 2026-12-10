import SwiftUI
import CinderCore
import CinderSession

/// The arena (P2-5, F5-115; user decisions 2026-12-10): while a fight lasts it lies over the board. The knight stands on
/// the left, the enemy (drawn in code) on the right, each with hit points, the last roll and its rite; the dice roll in
/// the arena. A strike lunges the attacker forward and shows its damage, a crit or a miss; "Why?" opens the strike's
/// calculation. The fight plays by itself (`CombatScreen.automatic`) and pauses only at a decision and at the end.
/// Holds no rules: everything comes from `CombatScreen`, every button is one legal action (UX-02).
struct ArenaView: View {
    let model: AppModel
    let session: GameSession
    let screen: CombatScreen
    @State private var showTrace = false

    var body: some View {
        VStack(spacing: 10) {
            header
            HStack(alignment: .center, spacing: 0) {
                fighter(.hero)
                Spacer(minLength: 8)
                centre
                    .frame(width: 150)
                Spacer(minLength: 8)
                fighter(.enemy)
            }
            .frame(maxHeight: .infinity)
            footer
        }
        .padding(18)
        .background(ArenaBackground())
        .environment(\.colorScheme, .dark)
        .task(id: AutoKey(automatic: screen.automatic != nil, enqueued: session.player.enqueuedCount)) {
            // The fight plays on by itself: one step when everything has played and no decision waits.
            guard screen.automatic != nil else { return }
            if model.speed != .instant { try? await Task.sleep(for: .milliseconds(220)) }
            guard !Task.isCancelled, let action = session.combatScreen?.automatic else { return }
            session.perform(action)
        }
    }

    private struct AutoKey: Hashable {
        let automatic: Bool
        let enqueued: Int
    }

    // MARK: Parts

    private var header: some View {
        HStack {
            Text(session.contentName(screen.enemy))
                .font(.system(size: 20, weight: .bold, design: .serif))
                .foregroundStyle(LinearGradient(colors: [Theme.ember, Theme.emberHot], startPoint: .top, endPoint: .bottom))
            Spacer()
            if screen.round > 0 {
                Text(model.text(UILine(.combatRound, ["round": "\(screen.round)"])))
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(Theme.ash)
            }
        }
    }

    /// One side: portrait (with the lunge of its strike and the flash of a hit), hit points, dice and rite.
    private func fighter(_ side: RollSide) -> some View {
        let view = side == .hero ? screen.hero : screen.foe
        let strike = screen.lastStrike.flatMap { $0.progress < 1 ? $0 : nil }
        let attacking = strike?.trace.attacker == side
        let defending = strike != nil && !attacking && strike?.trace.attacker != .system
        let p = strike?.progress ?? 0
        let lunge = attacking ? CGFloat(sin(p * .pi)) * 34 * (side == .hero ? 1 : -1) : 0
        let flash = defending && (strike?.trace.hit ?? false) && p > 0.45 ? (1 - p) * 1.6 : 0
        return VStack(spacing: 8) {
            ZStack {
                if side == .hero {
                    Image("KnightToken")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 120, height: 120)
                        .clipShape(Circle())
                        .overlay { Circle().strokeBorder(Theme.bronze, lineWidth: 4) }
                        .shadow(color: Theme.emberHot.opacity(0.6), radius: 14)
                } else {
                    EnemyFigure(enemy: screen.enemy)
                        .frame(width: 140, height: 140)
                }
                Circle()
                    .fill(Color.red.opacity(min(max(flash, 0), 0.7)))
                    .frame(width: 130, height: 130)
                    .blendMode(.plusLighter)
                    .allowsHitTesting(false)
            }
            .offset(x: lunge)
            .overlay(alignment: .top) {
                if defending, let strike { damageLabel(strike) }
            }
            HPBar(hp: view.hp, maxHP: view.maxHP, hero: side == .hero)
                .frame(width: 170)
            dice(side, view)
                .frame(width: 190, height: 44)
            Text(view.rite.map { model.text(UILine(.combatRite, ["rite": session.contentName($0)])) } ?? " ")
                .font(.system(size: 12, weight: .semibold, design: .serif))
                .foregroundStyle(Theme.ember)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    /// The dice of a side: tumbling while its roll plays, resting on the values afterwards.
    private func dice(_ side: RollSide, _ view: CombatSideView) -> some View {
        Group {
            if let rolling = screen.rolling, rolling.side == side {
                RollingDiceView(values: rolling.values, progress: rolling.progress)
            } else if !view.dice.isEmpty {
                RollingDiceView(values: view.dice, progress: 1)
            } else {
                Color.clear
            }
        }
    }

    /// The damage of the strike that plays, rising from the defender; "Miss" or the crit as a word.
    private func damageLabel(_ strike: CombatStrikeView) -> some View {
        let p = strike.progress
        let text: String
        if !strike.trace.hit {
            text = model.text(.combatMiss)
        } else {
            text = "−\(strike.trace.hpDamage + strike.trace.absorbed)"
        }
        return VStack(spacing: 0) {
            if strike.trace.hit && strike.trace.crit {
                Text(model.text(.combatCrit))
                    .font(.system(size: 13, weight: .heavy, design: .serif))
                    .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.4))
            }
            Text(text)
                .font(.system(size: strike.trace.crit ? 30 : 24, weight: .heavy, design: .serif))
                .foregroundStyle(strike.trace.hit ? Color(red: 1, green: 0.45, blue: 0.35) : Theme.ash)
        }
        .shadow(color: .black, radius: 2, y: 1)
        .offset(y: -20 - 46 * CGFloat(p))
        .opacity(p < 0.75 ? 1 : max(0, (1 - p) * 4))
        .allowsHitTesting(false)
    }

    /// The middle: "versus", and the last strike with its explanation on request.
    private var centre: some View {
        VStack(spacing: 10) {
            Image(systemName: "flame.fill")
                .font(.system(size: 26))
                .foregroundStyle(LinearGradient(colors: [Theme.emberHot, Theme.emberDeep], startPoint: .top, endPoint: .bottom))
                .shadow(color: Theme.emberHot, radius: 10)
            if let strike = screen.lastStrike {
                Button(model.text(.combatWhy)) { showTrace = true }
                    .buttonStyle(EmberButtonStyle())
                    .controlSize(.small)
                    .popover(isPresented: $showTrace, arrowEdge: .bottom) {
                        StrikeTraceView(model: model, trace: strike.trace)
                    }
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 8) {
            if let outcome = screen.outcome, !screen.isPlaying {
                Text(model.text(outcome == .victory ? .combatVictory : outcome == .defeat ? .combatDefeat : .combatFled))
                    .font(.system(size: 26, weight: .bold, design: .serif))
                    .foregroundStyle(outcome == .victory ? Theme.ember : Theme.warning)
                    .shadow(color: Theme.emberHot.opacity(0.6), radius: 10)
            }
            if let problem = session.problem {
                Text(model.message(problem))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.warning)
            }
            if session.needsSave {
                Button(model.text(.runRetrySave)) { session.retrySave() }
                    .buttonStyle(EmberButtonStyle(prominent: true))
            }
            HStack(spacing: 10) {
                ForEach(Array(screen.actions.enumerated()), id: \.offset) { index, action in
                    let button = Button(session.text(session.line(for: action))) { session.perform(action) }
                        .buttonStyle(EmberButtonStyle(prominent: index == 0))
                    if index == 0 {
                        button.keyboardShortcut(.space, modifiers: [])
                    } else {
                        button
                    }
                }
            }
            .frame(minHeight: 30)
        }
    }
}

/// A bar of hit points with the numbers on it.
private struct HPBar: View {
    let hp: Int
    let maxHP: Int
    let hero: Bool

    var body: some View {
        let fraction = maxHP > 0 ? CGFloat(max(0, min(hp, maxHP))) / CGFloat(maxHP) : 0
        let shape = Capsule()
        ZStack(alignment: .leading) {
            shape.fill(Color.black.opacity(0.6))
            GeometryReader { proxy in
                shape
                    .fill(LinearGradient(colors: hero ? [Color(red: 0.85, green: 0.25, blue: 0.2), Color(red: 0.55, green: 0.08, blue: 0.08)]
                                                      : [Color(red: 0.75, green: 0.35, blue: 0.9), Color(red: 0.4, green: 0.12, blue: 0.55)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: proxy.size.width * fraction)
                    .animation(.easeOut(duration: 0.25), value: fraction)
            }
            Text(verbatim: "\(hp) / \(maxHP)")
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
                .shadow(color: .black, radius: 1)
                .frame(maxWidth: .infinity)
        }
        .frame(height: 18)
        .overlay { shape.strokeBorder(Theme.bronze, lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(hp) / \(maxHP)"))
    }
}

/// The calculation of one strike, from its `StrikeTrace` (TECH §6): hit, crit, value, multiplier, Defense, shield, damage.
private struct StrikeTraceView: View {
    let model: AppModel
    let trace: StrikeTrace

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.text(.traceTitle))
                .font(.system(size: 15, weight: .bold, design: .serif))
                .foregroundStyle(Theme.ember)
            line(.traceHit, ["chance": pct(trace.hitChance), "result": model.text(trace.hit ? .traceHitYes : .traceHitNo)])
            if trace.hit {
                line(.traceCrit, ["chance": pct(trace.critChance), "result": model.text(trace.crit ? .traceCritYes : .traceCritNo)])
                line(.traceValue, ["value": "\(trace.value)", "base": num(trace.base)])
                line(.traceMult, ["mult": num(trace.mult)])
                if trace.crit { line(.traceCritFactor, ["factor": num(trace.critFactor)]) }
                if trace.flat != 0 { line(.traceFlat, ["flat": num(trace.flat)]) }
                line(.traceDefense, ["before": num(trace.beforeDef), "def": num(trace.def), "after": num(trace.afterDef)])
                if trace.absorbed > 0 { line(.traceShield, ["absorbed": "\(trace.absorbed)"]) }
                line(.traceDamage, ["damage": "\(trace.hpDamage)", "hp": "\(trace.defenderHPLeft)"])
            }
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
    }

    private func line(_ key: UIKey, _ args: [String: String]) -> some View {
        Text(model.text(UILine(key, args)))
            .font(.system(size: 12))
            .foregroundStyle(Theme.ash)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func pct(_ value: Double) -> String { (value * 100).formatted(.number.precision(.fractionLength(0...1))) }
    private func num(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...2))) }
}

/// The stone floor of the arena in a bronze frame, lit by ember light from below.
private struct ArenaBackground: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        shape
            .fill(RadialGradient(colors: [Color(red: 0.24, green: 0.12, blue: 0.07), Color(red: 0.08, green: 0.05, blue: 0.04)],
                                 center: UnitPoint(x: 0.5, y: 0.75), startRadius: 0, endRadius: 520))
            .overlay {
                shape.fill(RadialGradient(colors: [Theme.emberHot.opacity(0.18), .clear], center: UnitPoint(x: 0.5, y: 1),
                                          startRadius: 0, endRadius: 300))
            }
            .overlay { shape.strokeBorder(Theme.bronze, lineWidth: 2) }
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.bronze.opacity(0.4), lineWidth: 1).padding(6) }
            .shadow(color: .black.opacity(0.9), radius: 24, y: 12)
    }
}
