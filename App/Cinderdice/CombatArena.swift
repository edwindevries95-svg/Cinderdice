import SwiftUI
import CinderCore
import CinderSession

/// The arena (P2-5, F5-115; user decisions 2026-12-10): while a fight lasts it lies over the board. The knight stands on
/// the left, the enemy (drawn in code) on the right, each with hit points, the last roll and its rite; the dice roll in
/// the arena. Everything moves with the EventPlayer (presentation only, timed by its items; speed, Skip, Instant and
/// Reduce Motion apply): a strike winds up, dashes at the defender and returns; a hit draws a slash with sparks and
/// knocks the defender back, a miss is dodged, a crit shakes the arena; heals rise in green, a status ticks in violet,
/// a potion glows; a new round shows a banner; a defeated enemy crumbles to embers. Hit points follow the strike with a
/// trail of the damage. "Why?" opens the last strike's calculation; under the fighters the last lines of the fight.
/// The fight plays by itself (`CombatScreen.automatic`) and pauses only at a decision and at the end.
/// Holds no rules: everything comes from `CombatScreen` and the played events; every button is one legal action (UX-02).
struct ArenaView: View {
    let model: AppModel
    let session: GameSession
    let screen: CombatScreen
    @State private var showTrace = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let moment = reduceMotion ? nil : ArenaMoment(session: session)
            let portrait = min(w * 0.25, h * 0.38)
            ZStack {
                ArenaBackground()
                ArenaEmbers(reduceMotion: reduceMotion)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .allowsHitTesting(false)
                VStack(spacing: h * 0.018) {
                    header
                    HStack(alignment: .center, spacing: 0) {
                        fighter(.hero, portrait: portrait, width: w * 0.37, dash: w * 0.2, moment: moment)
                        centre(moment: moment)
                            .frame(width: w * 0.16)
                        fighter(.enemy, portrait: portrait, width: w * 0.37, dash: w * 0.2, moment: moment)
                    }
                    .frame(maxHeight: .infinity)
                    logLines
                    footer
                }
                .padding(.horizontal, w * 0.035)
                .padding(.vertical, h * 0.035)
                .offset(moment?.arenaShake ?? .zero)
                if let moment, case .roundStarted(let round) = moment.event {
                    RoundBanner(text: model.text(UILine(.combatRound, ["round": "\(round)"])), progress: moment.progress)
                        .allowsHitTesting(false)
                }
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

    private struct AutoKey: Hashable {
        let automatic: Bool
        let enqueued: Int
    }

    // MARK: Parts

    private var header: some View {
        HStack {
            Text(session.contentName(screen.enemy))
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(LinearGradient(colors: [Theme.ember, Theme.emberHot], startPoint: .top, endPoint: .bottom))
                .shadow(color: Theme.emberHot.opacity(0.4), radius: 8)
            Spacer()
            if screen.round > 0 {
                Text(model.text(UILine(.combatRound, ["round": "\(screen.round)"])))
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .foregroundStyle(Theme.ash)
            }
        }
    }

    /// One side: its figure (moving with the moment), the effects on it, hit points, dice and rite.
    private func fighter(_ side: RollSide, portrait: CGFloat, width: CGFloat, dash: CGFloat, moment: ArenaMoment?) -> some View {
        let view = side == .hero ? screen.hero : screen.foe
        let motion = moment?.motion(of: side, dash: dash) ?? .still
        let fallen = screen.outcome != nil && !screen.isPlaying
            && ((side == .enemy && screen.outcome == .victory) || (side == .hero && screen.outcome == .defeat))
        let dying = moment.map { m -> Double in
            guard case .combatEnded(let outcome) = m.event else { return 0 }
            let loser: RollSide? = outcome == .victory ? .enemy : outcome == .defeat ? .hero : nil
            return loser == side ? m.progress : 0
        } ?? 0
        let gone = fallen ? 1 : dying
        return VStack(spacing: portrait * 0.08) {
            ZStack {
                Group {
                    if side == .hero {
                        KnightPortrait(size: portrait, reduceMotion: reduceMotion)
                    } else {
                        EnemyFigure(enemy: screen.enemy)
                            .frame(width: portrait * 1.2, height: portrait * 1.2)
                    }
                }
                .colorMultiply(Color(red: 1, green: 1 - motion.flash * 0.6, blue: 1 - motion.flash * 0.6))
                .brightness(motion.flash * 0.25)
                .saturation(1 - gone * 0.9)
                .opacity(1 - gone * 0.75)
                .scaleEffect(motion.scale * (1 - gone * 0.12))
                .offset(x: motion.offset.width, y: motion.offset.height + gone * portrait * 0.12)
                .zIndex(motion.attacking ? 2 : 1)
                if let moment {
                    ArenaEffects(moment: moment, side: side, size: portrait * 1.3)
                        .frame(width: portrait * 1.3, height: portrait * 1.3)
                        .allowsHitTesting(false)
                    if let pop = moment.popup(on: side, model: model) {
                        DamagePopup(pop: pop, progress: moment.popupProgress)
                            .offset(y: -portrait * 0.55)
                            .allowsHitTesting(false)
                    }
                }
                if gone > 0 && side == .enemy {
                    CrumbleEmbers(progress: fallen ? 1 : dying)
                        .frame(width: portrait * 1.3, height: portrait * 1.3)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: portrait * 1.2)
            HPBar(hp: moment?.shownHP(of: side, screen: view.hp) ?? view.hp, maxHP: view.maxHP, hero: side == .hero)
                .frame(width: min(width * 0.85, 300), height: 24)
            dice(side, view)
                .frame(width: min(width * 0.95, 320), height: portrait * 0.32)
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
            if let outcome = screen.outcome, !screen.isPlaying {
                Text(model.text(outcome == .victory ? .combatVictory : outcome == .defeat ? .combatDefeat : .combatFled))
                    .font(.system(size: 30, weight: .bold, design: .serif))
                    .foregroundStyle(outcome == .victory ? Theme.ember : Theme.warning)
                    .shadow(color: Theme.emberHot.opacity(0.7), radius: 12)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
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
            .frame(minHeight: 34)
        }
        .animation(.spring(duration: 0.4), value: screen.outcome)
    }
}

// MARK: - The moment that plays

/// The combat item the EventPlayer plays now and how far (0…1); the poses and effects of the arena follow from it.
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

    struct Motion {
        var offset: CGSize = .zero
        var scale: CGFloat = 1
        var flash: Double = 0
        var attacking = false
        static let still = Motion()
    }

    private var strike: StrikeTrace? { if case .strike(let trace) = event { return trace } else { return nil } }

    /// 0 before the impact of a strike, then 1 falling to 0.
    var impact: Double {
        guard strike != nil, progress >= Self.impactAt else { return 0 }
        return 1 - (progress - Self.impactAt) / (1 - Self.impactAt)
    }

    /// How a side moves now: the attacker winds up, dashes and returns; the defender is knocked back and shakes on a
    /// hit, or dodges a miss.
    func motion(of side: RollSide, dash: CGFloat) -> Motion {
        var m = Motion()
        let toward: CGFloat = side == .hero ? 1 : -1
        if let trace = strike, trace.attacker != .system {
            let t = progress
            if trace.attacker == side {
                m.attacking = true
                let x: CGFloat
                if t < 0.18 {
                    x = -14 * CGFloat(Self.ease(t / 0.18))
                } else if t < Self.impactAt {
                    let k = Self.easeIn((t - 0.18) / (Self.impactAt - 0.18))
                    x = -14 + (dash + 14) * CGFloat(k)
                } else if t < 0.6 {
                    x = dash
                } else {
                    x = dash * CGFloat(1 - Self.ease((t - 0.6) / 0.4))
                }
                m.offset = CGSize(width: x * toward, height: t > 0.18 && t < Self.impactAt ? -6 : 0)
                m.scale = 1 + 0.08 * CGFloat(sin(.pi * min(t / Self.impactAt, 1)))
            } else if t >= Self.impactAt {
                let k = (t - Self.impactAt) / (1 - Self.impactAt), fade = CGFloat(1 - k)
                if trace.hit {
                    let shake = CGFloat(sin(k * 46)) * 9 * fade
                    // Knocked back, away from the attacker, shaking as it recovers.
                    m.offset = CGSize(width: -toward * 18 * fade + shake, height: 0)
                    m.flash = (trace.crit ? 1 : 0.8) * Double(fade)
                    m.scale = 1 - 0.05 * fade
                } else {
                    let arc = CGFloat(sin(.pi * k))
                    m.offset = CGSize(width: (side == .hero ? -1 : 1) * 22 * arc, height: -16 * arc)
                }
            }
        }
        if case .statusTick(let tick) = event, tick.side == side {
            m.offset.width = CGFloat(sin(progress * 40)) * 4 * CGFloat(1 - progress)
            m.flash = 0.4 * (1 - progress)
        }
        return m
    }

    /// The arena shakes after a crit lands.
    var arenaShake: CGSize {
        guard let trace = strike, trace.hit, trace.crit, progress >= Self.impactAt else { return .zero }
        let k = impact
        return CGSize(width: CGFloat(sin(progress * 90)) * 7 * CGFloat(k), height: CGFloat(cos(progress * 70)) * 4 * CGFloat(k))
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

// MARK: - Effects

/// The effects drawn over a side: the slash and sparks of a hit, the whoosh of a miss, rising sparkles of a heal or a
/// potion, the violet pulse of a status.
private struct ArenaEffects: View {
    let moment: ArenaMoment
    let side: RollSide
    let size: CGFloat

    var body: some View {
        Canvas { context, canvas in
            let c = CGPoint(x: canvas.width / 2, y: canvas.height * 0.45)
            let r = canvas.width * 0.42
            switch moment.event {
            case .strike(let trace) where trace.attacker != side && trace.attacker != .system:
                let t = moment.progress
                // The slash: an arc that sweeps over the defender around the impact.
                let sweep = min(max((t - (ArenaMoment.impactAt - 0.08)) / 0.22, 0), 1)
                let fade = 1 - min(max((t - ArenaMoment.impactAt - 0.12) / 0.3, 0), 1)
                if sweep > 0 && fade > 0 {
                    let fromLeft = side == .enemy
                    let start = Angle.degrees(fromLeft ? 200 : -20), end = Angle.degrees(fromLeft ? 340 : -160)
                    let now = Angle.degrees(start.degrees + (end.degrees - start.degrees) * sweep)
                    var arc = Path()
                    arc.addArc(center: c, radius: r * 0.8, startAngle: start, endAngle: now, clockwise: !fromLeft)
                    let colour = trace.hit ? (trace.crit ? Color(red: 1, green: 0.85, blue: 0.35) : Color.white) : Color.white.opacity(0.4)
                    var glow = context
                    glow.addFilter(.blur(radius: 6))
                    glow.stroke(arc, with: .color(colour.opacity(0.8 * fade)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    context.stroke(arc, with: .color(colour.opacity(fade)), style: StrokeStyle(lineWidth: trace.crit ? 4 : 2.5, lineCap: .round))
                }
                // Sparks burst from the point of impact on a hit.
                if trace.hit && t >= ArenaMoment.impactAt {
                    let k = (t - ArenaMoment.impactAt) / (1 - ArenaMoment.impactAt)
                    let count = trace.crit ? 22 : 14
                    for i in 0..<count {
                        let angle = Double(i) / Double(count) * 2 * .pi + Double(i % 3) * 0.4
                        let speed = (0.6 + Double((i * 37) % 10) / 20) * Double(r)
                        let d = CGFloat(Self.ease(k) * speed)
                        let p = CGPoint(x: c.x + CGFloat(cos(angle)) * d, y: c.y + CGFloat(sin(angle)) * d + CGFloat(k * k) * r * 0.4)
                        let s = CGFloat(3.2 * (1 - k)) * (trace.crit ? 1.4 : 1)
                        let colour = i % 2 == 0 ? Color(red: 1, green: 0.75, blue: 0.3) : Color(red: 1, green: 0.45, blue: 0.15)
                        context.fill(Path(ellipseIn: CGRect(x: p.x - s, y: p.y - s, width: 2 * s, height: 2 * s)),
                                     with: .color(colour.opacity(1 - k)))
                    }
                    // A flash ring.
                    let ring = CGFloat(Self.ease(k)) * r
                    context.stroke(Path(ellipseIn: CGRect(x: c.x - ring, y: c.y - ring, width: 2 * ring, height: 2 * ring)),
                                   with: .color(Color.white.opacity(0.5 * (1 - k))), lineWidth: 3)
                }
            case .heal(let healed, _, _, _, _) where healed == side:
                sparkles(in: &context, c: c, r: r, colour: Color(red: 0.45, green: 0.95, blue: 0.5))
            case .potion where side == .hero:
                sparkles(in: &context, c: c, r: r, colour: Color(red: 1, green: 0.45, blue: 0.55))
            case .statusTick(let tick) where tick.side == side:
                let k = moment.progress
                let ring = CGFloat(0.4 + 0.6 * k) * r
                context.stroke(Path(ellipseIn: CGRect(x: c.x - ring, y: c.y - ring, width: 2 * ring, height: 2 * ring)),
                               with: .color(Color(red: 0.7, green: 0.35, blue: 0.95).opacity(0.8 * (1 - k))), lineWidth: 5)
            default:
                break
            }
        }
    }

    private func sparkles(in context: inout GraphicsContext, c: CGPoint, r: CGFloat, colour: Color) {
        let k = moment.progress
        for i in 0..<16 {
            let x = c.x + CGFloat(((i * 53) % 100) - 50) / 50 * r * 0.8
            let y = c.y + r * 0.7 - CGFloat(k) * r * (1.2 + CGFloat(i % 4) * 0.15)
            let s = CGFloat(2.5 + Double(i % 3)) * CGFloat(1 - k * 0.5)
            var star = Path()
            star.move(to: CGPoint(x: x, y: y - s * 2)); star.addLine(to: CGPoint(x: x, y: y + s * 2))
            star.move(to: CGPoint(x: x - s * 2, y: y)); star.addLine(to: CGPoint(x: x + s * 2, y: y))
            context.stroke(star, with: .color(colour.opacity(sin(.pi * k))), lineWidth: 1.5)
        }
        context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                     with: .radialGradient(Gradient(colors: [colour.opacity(0.35 * sin(.pi * k)), .clear]), center: c,
                                           startRadius: 0, endRadius: r))
    }

    static func ease(_ t: Double) -> Double { ArenaMoment.ease(t) }
}

/// A number that pops up and rises: damage in red, a crit larger in gold, a miss in ash, a heal in green, a status in violet.
private struct DamagePopup: View {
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

    var body: some View {
        let fade = sin(.pi * progress)
        Text(text.uppercased())
            .font(.system(size: 40, weight: .heavy, design: .serif))
            .tracking(6)
            .foregroundStyle(LinearGradient(colors: [Theme.ember, Theme.emberHot], startPoint: .top, endPoint: .bottom))
            .shadow(color: Theme.emberHot.opacity(0.8), radius: 16)
            .padding(.horizontal, 40)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.black.opacity(0.55 * fade)))
            .scaleEffect(0.85 + 0.15 * fade)
            .offset(x: CGFloat(progress - 0.5) * 60)
            .opacity(fade)
    }
}

/// The knight's medallion, breathing slowly.
private struct KnightPortrait: View {
    let size: CGFloat
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let breath = 1 + 0.015 * CGFloat(sin(t * 2 * .pi / 3.4))
            Image("KnightToken")
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay { Circle().strokeBorder(LinearGradient(colors: [Color(red: 0.85, green: 0.64, blue: 0.25), Theme.bronze],
                                                                startPoint: .top, endPoint: .bottom), lineWidth: 5) }
                .shadow(color: Theme.emberHot.opacity(0.55 + 0.15 * Double(sin(t * 1.7))), radius: 18)
                .scaleEffect(breath)
        }
    }
}

/// Embers rising from a defeated enemy as it crumbles.
private struct CrumbleEmbers: View {
    let progress: Double

    var body: some View {
        Canvas { context, size in
            guard progress > 0 && progress < 1 else { return }
            for i in 0..<40 {
                let x = size.width * (0.2 + CGFloat((i * 61) % 60) / 100)
                let y = size.height * (0.85 - CGFloat(progress) * (0.5 + CGFloat(i % 5) * 0.1)) - CGFloat((i * 17) % 30)
                let s = CGFloat(1.5 + Double(i % 3)) * CGFloat(1 - progress * 0.6)
                context.fill(Path(ellipseIn: CGRect(x: x - s, y: y - s, width: 2 * s, height: 2 * s)),
                             with: .color(Color(red: 1, green: 0.55 + Double(i % 4) * 0.08, blue: 0.2).opacity(sin(.pi * progress))))
            }
        }
    }
}

/// Embers drifting up through the whole arena, always.
private struct ArenaEmbers: View {
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                for i in 0..<28 {
                    let speed = 0.025 + Double(i % 7) * 0.006
                    let phase = (t * speed + Double(i) * 0.137).truncatingRemainder(dividingBy: 1)
                    let x = size.width * CGFloat((Double(i) * 0.618).truncatingRemainder(dividingBy: 1))
                        + CGFloat(sin(t * 0.7 + Double(i))) * 14
                    let y = size.height * CGFloat(1 - phase)
                    let s = CGFloat(1 + i % 3)
                    context.fill(Path(ellipseIn: CGRect(x: x - s, y: y - s, width: 2 * s, height: 2 * s)),
                                 with: .color(Theme.emberHot.opacity(0.5 * sin(.pi * phase))))
                }
            }
        }
    }
}

/// A bar of hit points with the numbers on it; the damage stays visible as a light trail that follows a moment later.
private struct HPBar: View {
    let hp: Int
    let maxHP: Int
    let hero: Bool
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
                    .fill(LinearGradient(colors: hero ? [Color(red: 0.9, green: 0.28, blue: 0.22), Color(red: 0.55, green: 0.08, blue: 0.08)]
                                                      : [Color(red: 0.78, green: 0.38, blue: 0.95), Color(red: 0.4, green: 0.12, blue: 0.55)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: proxy.size.width * fraction)
                    .animation(.easeOut(duration: 0.18), value: fraction)
                Text(verbatim: "\(hp) / \(maxHP)")
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 1)
                    .frame(maxWidth: .infinity)
            }
        }
        .overlay { shape.strokeBorder(Theme.bronze, lineWidth: 1.2) }
        .onAppear { trail = fraction }
        .onChange(of: fraction) { _, new in
            // The trail waits a moment, then shrinks to the new value; a heal moves it at once.
            if new >= trail { trail = new; return }
            withAnimation(.easeIn(duration: 0.5).delay(0.3)) { trail = new }
        }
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

/// The stone floor of the arena in a bronze frame, lit by ember light from below, with a vignette.
private struct ArenaBackground: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        shape
            .fill(RadialGradient(colors: [Color(red: 0.3, green: 0.15, blue: 0.08), Color(red: 0.08, green: 0.05, blue: 0.04)],
                                 center: UnitPoint(x: 0.5, y: 0.7), startRadius: 0, endRadius: 560))
            .overlay {
                // The floor: a lit ellipse the fighters stand on.
                Ellipse()
                    .fill(RadialGradient(colors: [Theme.emberHot.opacity(0.22), .clear], center: .center, startRadius: 0,
                                         endRadius: 320))
                    .scaleEffect(x: 1.4, y: 0.35)
                    .offset(y: 40)
            }
            .overlay { shape.fill(RadialGradient(colors: [.clear, .black.opacity(0.55)], center: .center, startRadius: 220, endRadius: 620)) }
            .overlay { shape.strokeBorder(Theme.bronze, lineWidth: 2) }
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.bronze.opacity(0.4), lineWidth: 1).padding(6) }
            .clipShape(shape)
            .shadow(color: .black.opacity(0.9), radius: 24, y: 12)
    }
}
