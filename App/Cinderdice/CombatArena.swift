import SwiftUI
import CinderCore
import CinderSession

/// The arena (P2-5, F5-115; user decisions 2026-12-10), since F5-147 over the 3D arena (`BattleArenaView`, laid out
/// by `CombatStage`): the fighters stand in 3D in the open band under the header (`stageZone(in:)`), the knight of the
/// board on the left, the enemy on the right; below them per side its hit points, statuses, the last roll and its
/// rite, between them "Why?" for the last strike's calculation, then the last lines of the fight and the buttons. The
/// outcome stands over the fighters. Everything moves with the EventPlayer (presentation only, timed by its items;
/// speed, Skip, Instant and Reduce Motion apply): a new round shows a banner, a boss enters with its name; the blows,
/// hits, misses and heals play in 3D (`BattleArenaFrame`), the numbers rise over the fighters (`ArenaPopups`). Hit
/// points follow the strike with a trail of the damage. The fight plays by itself (`CombatScreen.automatic`) and
/// pauses only at a decision and at the end.
/// Holds no rules: everything comes from `CombatScreen` and the played events; every button is one legal action (UX-02).
struct ArenaView: View {
    let model: AppModel
    let session: GameSession
    let screen: CombatScreen
    @State private var showTrace = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let headerHeight: CGFloat = 34

    /// The open band where the 3D fighters stand, in the arena's coordinates for an arena of `size`.
    static func stageZone(in size: CGSize) -> CGRect {
        let w = size.width, h = size.height
        let top = h * 0.035 + headerHeight + h * 0.018
        return CGRect(x: w * 0.035, y: top, width: w * 0.93, height: h * 0.42)
    }

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let zone = Self.stageZone(in: proxy.size)
            let moment = reduceMotion ? nil : ArenaMoment(session: session)
            let diceHeight = min(w * 0.25, h * 0.38) * 0.32
            let weight = EnemyWeight.of(screen.enemy)
            let tint = BossTint.color(screen.enemy, phase: screen.phase)
            let defeated = screen.outcome == .defeat && !screen.isPlaying && screen.encounter != .duel
            ZStack(alignment: .top) {
                // Shade under the panels so their text reads over the lit floor.
                LinearGradient(colors: [.clear, .black.opacity(0.55), .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                    .frame(height: h - zone.maxY + h * 0.04)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .allowsHitTesting(false)
                VStack(spacing: h * 0.018) {
                    header
                        .frame(height: Self.headerHeight)
                    outcomeTitle
                        .frame(height: zone.height)
                        .frame(maxWidth: .infinity)
                        .animation(.spring(duration: 0.4), value: screen.outcome)
                    HStack(alignment: .top, spacing: 0) {
                        fighter(.hero, width: w * 0.37, diceHeight: diceHeight, moment: moment)
                        centre(moment: moment)
                            .frame(width: w * 0.16)
                        fighter(.enemy, width: w * 0.37, diceHeight: diceHeight, moment: moment)
                    }
                    Spacer(minLength: 0)
                    logLines
                    footer
                }
                .padding(.horizontal, w * 0.035)
                .padding(.vertical, h * 0.035)
                .saturation(defeated ? 0.25 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 1.2), value: defeated)
                Group {
                    if let moment, case .roundStarted(let round) = moment.event {
                        RoundBanner(text: model.text(UILine(.combatRound, ["round": "\(round)"])), progress: moment.progress)
                    }
                    if let moment, case .bossPhase(_, let to, _, _) = moment.event {
                        RoundBanner(text: model.text(UILine(.combatPhase, ["phase": "\(to)"])), progress: moment.progress,
                                    colors: [tint ?? Theme.goldHighlight, Theme.goldDeep])
                    }
                    if weight == .boss, let entrance = bossEntrance {
                        BossEntrance(name: session.contentName(screen.enemy), detail: session.contentDescription(screen.enemy),
                                     tint: tint ?? Theme.goldHighlight, progress: reduceMotion ? 0.5 : entrance)
                    }
                }
                .frame(width: zone.width, height: zone.height)
                .offset(y: zone.minY)
                .allowsHitTesting(false)
            }
        }
        .environment(\.colorScheme, .dark)
        .task(id: AutoKey(automatic: screen.automatic != nil, enqueued: session.player.enqueuedCount)) {
            // The fight plays on by itself: one step when everything has played and no decision waits.
            guard screen.automatic != nil else { return }
            if model.speed != .instant { try? await Task.sleep(for: .milliseconds(220)) }
            guard !Task.isCancelled, let action = session.combatScreen?.automatic else { return }
            session.perform(action)
        }
    }

    /// How far a boss's entrance has played (0…1) while the EventPlayer plays its `combatStarted`; nil otherwise.
    private var bossEntrance: Double? {
        let player = session.player
        guard let current = player.current, case .run(.combatStarted) = current.event else { return nil }
        let total = player.duration(of: current.event)
        guard total > .zero else { return 1 }
        return min(max(1 - max(.zero, player.currentEnd - player.now) / total, 0), 1)
    }

    private struct AutoKey: Hashable {
        let automatic: Bool
        let enqueued: Int
    }

    // MARK: Parts

    private var header: some View {
        let boss = EnemyWeight.of(screen.enemy) == .boss
        let tint = BossTint.color(screen.enemy, phase: screen.phase)
        return HStack(spacing: 10) {
            if boss {
                GlyphView(glyph: .crown, color: tint ?? Theme.goldHighlight, weight: 1.9)
                    .frame(width: 24, height: 24)
            }
            EngravedTitle(text: session.contentName(screen.enemy), size: boss ? 26 : 22,
                          color: boss ? (tint ?? Theme.goldHighlight) : Theme.goldHighlight)
                .shadow(color: (tint ?? Theme.emberHot).opacity(0.45), radius: 10)
            if screen.encounter == .duel {
                Text(model.text(.combatDuel))
                    .font(.system(size: 12, weight: .semibold, design: .serif).smallCaps())
                    .foregroundStyle(Theme.obsidian)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.gold))
            }
            if boss {
                Text(model.text(UILine(.combatPhase, ["phase": "\(screen.phase)"])))
                    .font(.system(size: 12, weight: .semibold, design: .serif).smallCaps())
                    .foregroundStyle(Theme.obsidian)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(tint ?? Theme.gold))
            }
            Spacer()
            if screen.round > 0 {
                EngravedTitle(text: model.text(UILine(.combatRound, ["round": "\(screen.round)"])), size: 15, color: Theme.ash)
            }
        }
        .padding(.horizontal, 14)
        .background(Capsule().fill(Color.black.opacity(0.45)))
    }

    /// Victory, defeat or flight, over the fighters once the fight has played.
    @ViewBuilder
    private var outcomeTitle: some View {
        if let outcome = screen.outcome, !screen.isPlaying {
            let duel = screen.encounter == .duel
            let color = outcome == .victory ? Theme.goldHighlight : outcome == .defeat && !duel ? Theme.crimson : Theme.ashDim
            VStack(spacing: 4) {
                GoldRule().frame(width: 220).opacity(outcome == .victory ? 1 : 0.4)
                EngravedTitle(text: model.text(outcome == .victory ? .combatVictory : outcome == .defeat ? (duel ? .combatDuelLost : .combatDefeat)
                                                : .combatFled), size: 36, color: color)
                    .shadow(color: .black, radius: 4)
                    .shadow(color: color.opacity(0.7), radius: 14)
                GoldRule().frame(width: 220).opacity(outcome == .victory ? 1 : 0.4)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.black.opacity(0.4)))
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 8)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
        } else {
            Color.clear
        }
    }

    /// One side under its 3D figure: hit points, statuses, dice and rite.
    private func fighter(_ side: RollSide, width: CGFloat, diceHeight: CGFloat, moment: ArenaMoment?) -> some View {
        let view = side == .hero ? screen.hero : screen.foe
        return VStack(spacing: 6) {
            HPBar(hp: moment?.shownHP(of: side, screen: view.hp) ?? view.hp, maxHP: view.maxHP, hero: side == .hero,
                  shield: view.shield)
                .frame(width: min(width * 0.85, 300), height: 24)
            StatusRow(model: model, statuses: view.statuses, shield: view.shield)
                .frame(height: 22)
            dice(side, view)
                .frame(width: min(width * 0.95, 320), height: diceHeight)
            Text(view.rite.map { model.text(UILine(.combatRite, ["rite": session.contentName($0)])) } ?? " ")
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .foregroundStyle(Theme.ember)
                .shadow(color: Theme.emberHot.opacity(0.5), radius: 6)
                .lineLimit(1)
        }
        .frame(width: width)
    }

    /// The dice of a side: tumbling while its roll plays, resting on the values afterwards.
    private func dice(_ side: RollSide, _ view: CombatSideView) -> some View {
        Group {
            if let rolling = screen.rolling, rolling.side == side {
                RollingDiceView(values: rolling.values, kinds: rolling.diceIDs, progress: rolling.progress)
            } else if !view.dice.isEmpty {
                RollingDiceView(values: view.dice, kinds: view.diceIDs, progress: 1)
            } else {
                Color.clear
            }
        }
    }

    /// The middle: a flame that flares with each strike, and "Why?" for the last strike.
    private func centre(moment: ArenaMoment?) -> some View {
        let flare = moment?.impact ?? 0
        return VStack(spacing: 14) {
            Image(systemName: "flame.fill")
                .font(.system(size: 34))
                .foregroundStyle(LinearGradient(colors: [Theme.emberHot, Theme.emberDeep], startPoint: .top, endPoint: .bottom))
                .shadow(color: Theme.emberHot, radius: 10 + 14 * flare)
                .scaleEffect(1 + 0.25 * flare)
            if let strike = screen.lastStrike {
                Button(model.text(.combatWhy)) { showTrace = true }
                    .buttonStyle(EmberButtonStyle())
                    .controlSize(.small)
                    .popover(isPresented: $showTrace, arrowEdge: .bottom) {
                        StrikeTraceView(model: model, trace: strike.trace)
                            // A popover has its own window with the system's (light, translucent) material; the
                            // calculation gets solid obsidian and the dark scheme so its text always reads.
                            .environment(\.colorScheme, .dark)
                            .presentationBackground(Theme.obsidian)
                    }
            }
        }
    }

    /// The last lines of the fight: what just happened, and the line before it faded.
    private var logLines: some View {
        let lines = recentLines
        return VStack(spacing: 3) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Text(line)
                    .font(.system(size: index == lines.count - 1 ? 14 : 12, weight: index == lines.count - 1 ? .semibold : .regular,
                                  design: .serif))
                    .foregroundStyle(Theme.ash.opacity(index == lines.count - 1 ? 1 : 0.55))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 36)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.black.opacity(0.35)))
    }

    /// The texts of the last two combat items of this fight that are played or playing (not the silent ones).
    private var recentLines: [String] {
        let player = session.player
        var items = player.log
        if let current = player.current { items.append(current) }
        let start = items.lastIndex { if case .run(.combatStarted) = $0.event { return true } else { return false } }
        let fight = start.map { Array(items[$0...]) } ?? items
        let lines = fight.compactMap { item -> String? in
            guard case .combat(let event) = item.event else { return nil }
            switch event {
            case .suppressed, .effect, .roundEnded: return nil
            default: return session.text(SessionLines.line(for: event))
            }
        }
        return Array(lines.suffix(2))
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 8) {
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
                    let button = Button(label(for: action)) { perform(action) }
                        .buttonStyle(EmberButtonStyle(prominent: index == 0))
                    if index == 0 {
                        button.keyboardShortcut(.space, modifiers: [])
                    } else {
                        button
                    }
                }
            }
            .frame(minHeight: 34)
        }
    }

    /// Whether finishing this fight ends the run (the hero fell, or the final boss fell): read from the engine's own
    /// rule for the phase after a fight, so the app decides nothing.
    private var endsRun: Bool {
        guard let outcome = screen.outcome,
              let next = try? RunState.phase(after: outcome, encounter: screen.encounter) else { return false }
        return next == .defeat || next == .victory
    }

    /// Finishing the fight reads as where it leads (F5-122, user 2026-12-10): back to the board while the run goes on,
    /// back to the camp when it has ended.
    private func label(for action: GameAction) -> String {
        guard action == .finishCombat else { return session.text(session.line(for: action)) }
        return model.text(endsRun ? .runBackToCamp : .combatToBoard)
    }

    private func perform(_ action: GameAction) {
        let leaves = action == .finishCombat && endsRun
        session.perform(action)
        if leaves && session.problem == nil { model.screen = .camp }
    }
}

// MARK: - The moment that plays

/// The combat item the EventPlayer plays now and how far (0…1); the 3D arena's poses and effects (`BattleArenaFrame`)
/// and the numbers over the fighters follow from it.
struct ArenaMoment {
    let event: CombatEvent
    let progress: Double

    /// When a strike lands, as part of the strike.
    static let impactAt = 0.45

    init?(session: GameSession) {
        let player = session.player
        guard let current = player.current, case .combat(let event) = current.event else { return nil }
        let total = player.duration(of: current.event)
        guard total > .zero else { return nil }
        let remaining = max(.zero, player.currentEnd - player.now)
        self.event = event
        progress = min(max(1 - remaining / total, 0), 1)
    }

    var strike: StrikeTrace? { if case .strike(let trace) = event { return trace } else { return nil } }

    /// 0 before the impact of a strike, then 1 falling to 0.
    var impact: Double {
        guard strike != nil, progress >= Self.impactAt else { return 0 }
        return 1 - (progress - Self.impactAt) / (1 - Self.impactAt)
    }

    /// The hit points to show for a side: the new value once the strike, heal, tick or potion has landed, so the bar
    /// moves at the impact rather than when the item ends.
    func shownHP(of side: RollSide, screen hp: Int) -> Int {
        switch event {
        case .strike(let trace) where progress >= Self.impactAt:
            if trace.attacker == side { return trace.attackerHPLeft }
            if trace.attacker != .system { return trace.defenderHPLeft }
            return hp
        case .heal(let healed, _, _, _, let hpLeft) where healed == side && progress >= 0.3: return hpLeft
        case .statusTick(let tick) where tick.side == side && progress >= 0.3: return tick.hpLeft
        case .potion(let healed, _) where side == .hero && progress >= 0.3: return hp + healed
        default: return hp
        }
    }

    struct Popup {
        enum Style { case damage, crit, miss, heal, status }
        let text: String
        let style: Style
    }

    /// The number that rises from a side now.
    func popup(on side: RollSide, model: AppModel) -> Popup? {
        switch event {
        case .strike(let trace) where progress >= Self.impactAt && trace.attacker != side:
            if trace.attacker == .system { return nil }
            if !trace.hit { return Popup(text: model.text(.combatMiss), style: .miss) }
            let damage = trace.hpDamage + trace.absorbed
            return Popup(text: "−\(damage)", style: trace.crit ? .crit : .damage)
        case .heal(let healed, _, let amount, _, _) where healed == side && amount > 0:
            return Popup(text: "+\(amount)", style: .heal)
        case .statusTick(let tick) where tick.side == side && tick.damage > 0:
            return Popup(text: "−\(tick.damage)", style: .status)
        case .potion(let healed, _) where side == .hero && healed > 0:
            return Popup(text: "+\(healed)", style: .heal)
        default:
            return nil
        }
    }

    /// The progress of the popup: from the impact of a strike, otherwise from the start.
    var popupProgress: Double {
        guard strike != nil else { return progress }
        return min(max((progress - Self.impactAt) / (1 - Self.impactAt), 0), 1)
    }

    static func ease(_ t: Double) -> Double { let c = min(max(t, 0), 1); return 1 - pow(1 - c, 3) }
    static func easeIn(_ t: Double) -> Double { let c = min(max(t, 0), 1); return c * c * c }
}

// MARK: - Numbers, banners, bars

/// A number that pops up and rises: damage in red, a crit larger in gold, a miss in ash, a heal in green, a status in violet.
struct DamagePopup: View {
    let pop: ArenaMoment.Popup
    let progress: Double

    var body: some View {
        let pt = progress
        // Pops with an overshoot, then rises and fades.
        let scale = pt < 0.15 ? 0.4 + 0.9 * pt / 0.15 : 1.3 - 0.3 * min((pt - 0.15) / 0.2, 1)
        Text(pop.text)
            .font(.system(size: pop.style == .crit ? 40 : 30, weight: .heavy, design: .serif))
            .foregroundStyle(colour)
            .shadow(color: .black, radius: 2, y: 1)
            .shadow(color: colour.opacity(0.7), radius: 10)
            .scaleEffect(scale)
            .offset(y: -50 * pt)
            .opacity(pt < 0.7 ? 1 : max(0, (1 - pt) / 0.3))
    }

    private var colour: Color {
        switch pop.style {
        case .damage: return Color(red: 1, green: 0.42, blue: 0.32)
        case .crit: return Color(red: 1, green: 0.82, blue: 0.3)
        case .miss: return Theme.ash
        case .heal: return Color(red: 0.45, green: 0.95, blue: 0.5)
        case .status: return Color(red: 0.75, green: 0.45, blue: 1)
        }
    }
}

/// "Round n" sweeping through the middle of the arena at a round start.
private struct RoundBanner: View {
    let text: String
    let progress: Double
    var colors: [Color] = [Theme.goldHighlight, Theme.gold]

    var body: some View {
        let fade = sin(.pi * progress)
        Text(text.uppercased())
            .font(.system(size: 40, weight: .heavy, design: .serif))
            .tracking(6)
            .foregroundStyle(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .shadow(color: (colors.first ?? Theme.gold).opacity(0.7), radius: 16)
            .padding(.horizontal, 40)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.black.opacity(0.55 * fade)))
            .scaleEffect(0.85 + 0.15 * fade)
            .offset(x: CGFloat(progress - 0.5) * 60)
            .opacity(fade)
    }
}

/// A bar of hit points with the numbers on it; the damage stays visible as a light trail that follows a moment later.
private struct HPBar: View {
    let hp: Int
    let maxHP: Int
    let hero: Bool
    /// The shield in front of the hit points, as a silver-blue layer over the bar's end (P2-5 §1).
    var shield: Int = 0
    @State private var trail: CGFloat = 1

    var body: some View {
        let fraction = maxHP > 0 ? CGFloat(max(0, min(hp, maxHP))) / CGFloat(maxHP) : 0
        let shape = Capsule()
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                shape.fill(Color.black.opacity(0.65))
                shape.fill(Color(red: 1, green: 0.92, blue: 0.75).opacity(0.75))
                    .frame(width: proxy.size.width * max(trail, fraction))
                shape
                    .fill(LinearGradient(colors: hero ? [Theme.goldHighlight, Theme.gold, Theme.goldDeep]
                                                      : [Color(red: 0.86, green: 0.3, blue: 0.26), Theme.crimson,
                                                         Color(red: 0.45, green: 0.08, blue: 0.08)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: proxy.size.width * fraction)
                    .animation(.easeOut(duration: 0.35), value: fraction)
                if shield > 0, maxHP > 0 {
                    // The shield: a silver-blue layer laid over the end of the bar, as wide as its share of max HP.
                    let width = proxy.size.width * min(CGFloat(shield) / CGFloat(maxHP), 1)
                    shape.fill(Theme.shieldBlue.opacity(0.55))
                        .overlay { shape.strokeBorder(Theme.shieldBlue, lineWidth: 1) }
                        .frame(width: max(width, 8))
                        .offset(x: max(0, proxy.size.width * fraction - max(width, 8)))
                        .animation(.easeOut(duration: 0.35), value: shield)
                }
                Text(verbatim: "\(hp) / \(maxHP)")
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(hero ? Theme.obsidian : .white)
                    .shadow(color: hero ? Theme.goldHighlight.opacity(0.6) : .black, radius: 1)
                    .frame(maxWidth: .infinity)
            }
        }
        .overlay { shape.strokeBorder(Theme.goldDeep, lineWidth: 1.2) }
        .onAppear { trail = fraction }
        .onChange(of: fraction) { _, new in
            // The trail waits a moment, then shrinks to the new value; a heal moves it at once.
            if new >= trail { trail = new; return }
            withAnimation(.easeIn(duration: 0.5).delay(0.3)) { trail = new }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: shield > 0 ? "\(hp) / \(maxHP), +\(shield)" : "\(hp) / \(maxHP)"))
    }
}

/// The calculation of one strike, from its `StrikeTrace` (TECH §6): hit, crit, value, multiplier, Defense, shield, damage.
private struct StrikeTraceView: View {
    let model: AppModel
    let trace: StrikeTrace

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.text(.traceTitle))
                .font(.system(size: 16, weight: .bold, design: .serif))
                .foregroundStyle(Theme.goldHighlight)
            GoldRule()
                .padding(.bottom, 2)
            line(.traceHit, ["chance": pct(trace.hitChance), "result": model.text(trace.hit ? .traceHitYes : .traceHitNo)])
            if trace.hit {
                line(.traceCrit, ["chance": pct(trace.critChance), "result": model.text(trace.crit ? .traceCritYes : .traceCritNo)])
                line(.traceValue, ["value": "\(trace.value)", "base": num(trace.base)])
                line(.traceMult, ["mult": num(trace.mult)])
                if trace.crit { line(.traceCritFactor, ["factor": num(trace.critFactor)]) }
                if trace.flat != 0 { line(.traceFlat, ["flat": num(trace.flat)]) }
                line(.traceDefense, ["before": num(trace.beforeDef), "def": num(trace.def), "after": num(trace.afterDef)])
                if trace.absorbed > 0 { line(.traceShield, ["absorbed": "\(trace.absorbed)"]) }
                line(.traceDamage, ["damage": "\(trace.hpDamage)", "hp": "\(trace.defenderHPLeft)"], result: true)
            }
        }
        .padding(18)
        .frame(width: 320, alignment: .leading)
        .background {
            ZStack {
                LinearGradient(colors: [Theme.anthracite, Theme.obsidian], startPoint: .top, endPoint: .bottom)
                StoneGrain(opacity: 0.04)
            }
        }
    }

    private func line(_ key: UIKey, _ args: [String: String], result: Bool = false) -> some View {
        Text(model.text(UILine(key, args)))
            .font(.system(size: 13, weight: result ? .semibold : .regular).monospacedDigit())
            .foregroundStyle(result ? Theme.goldHighlight : Color(red: 0xE6 / 255, green: 0xDC / 255, blue: 0xCC / 255))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func pct(_ value: Double) -> String { (value * 100).formatted(.number.precision(.fractionLength(0...1))) }
    private func num(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...2))) }
}

/// The statuses of a side under its hit points: per status its glyph, its stacks and the rounds it still lasts as
/// dots; the shield as a silver-blue badge with its amount (P2-5 §4). Names in the tooltip.
private struct StatusRow: View {
    let model: AppModel
    let statuses: [CombatStatusView]
    let shield: Int

    var body: some View {
        HStack(spacing: 8) {
            if shield > 0 {
                HStack(spacing: 3) {
                    GlyphView(glyph: .shield, color: Theme.shieldBlue, weight: 1.9)
                        .frame(width: 15, height: 15)
                    Text(verbatim: "\(shield)")
                        .font(.system(size: 12, weight: .bold).monospacedDigit())
                        .foregroundStyle(Theme.shieldBlue)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.black.opacity(0.55)).overlay(Capsule().strokeBorder(Theme.shieldBlue.opacity(0.6))))
            }
            ForEach(Array(statuses.enumerated()), id: \.offset) { _, status in
                let style = StatusStyle(status.status)
                HStack(spacing: 3) {
                    GlyphView(glyph: style.glyph, color: style.color, weight: 1.9)
                        .frame(width: 15, height: 15)
                    if status.stacks > 1 {
                        Text(verbatim: "\(status.stacks)")
                            .font(.system(size: 12, weight: .bold).monospacedDigit())
                            .foregroundStyle(style.color)
                    }
                    HStack(spacing: 2) {
                        ForEach(0..<min(max(status.roundsLeft, 0), 6), id: \.self) { _ in
                            Circle().fill(style.color.opacity(0.8)).frame(width: 3.5, height: 3.5)
                        }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.black.opacity(0.55)).overlay(Capsule().strokeBorder(style.color.opacity(0.6))))
                .help(style.name(model))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(style.name(model)) ×\(status.stacks)"))
            }
        }
    }
}

/// A boss's entrance (P2-5 §2.3): the arena darkens, a gold ring lights up and the name rises in large small caps with
/// the boss's description under it; it fades after its scene (`progress` 0…1; 0.5 shows it fully).
private struct BossEntrance: View {
    let name: String
    let detail: String?
    let tint: Color
    let progress: Double

    var body: some View {
        let fade = min(1, min(progress / 0.2, (1 - progress) / 0.25))
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.7 * fade))
            Circle()
                .strokeBorder(LinearGradient(colors: [Theme.goldHighlight, tint, Theme.goldDeep], startPoint: .top, endPoint: .bottom),
                              lineWidth: 3)
                .frame(width: 240, height: 240)
                .shadow(color: tint.opacity(0.8), radius: 20)
                .scaleEffect(0.7 + 0.3 * fade)
            VStack(spacing: 8) {
                EngravedTitle(text: name, size: 40, color: tint)
                    .shadow(color: tint.opacity(0.8), radius: 18)
                if let detail {
                    Text(detail)
                        .font(.system(size: 14, design: .serif))
                        .italic()
                        .foregroundStyle(Theme.ash)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                        .lineLimit(3)
                }
            }
            .offset(y: CGFloat(1 - fade) * 24)
        }
        .opacity(fade)
    }
}
