import CinderCore

// The combat screen (P2-5, F5-115): what the arena shows of a fight, read from the engine's state and from what the
// EventPlayer has played. The engine has already played a whole step (a round, a decision or the end) when its
// events start to play; the arena follows the events, so the hit points drop strike by strike instead of jumping to
// the end of the step. Pure reading: nothing here changes the run, draws or decides (UT-CBT-01..06).

/// Where one engine step began: the first sequence number of its events and the hit points before it. `GameSession`
/// keeps the marks of its last steps; presentation only, never saved.
public struct StepMark: Equatable, Sendable {
    public let firstSequence: Int
    public let heroHP: Int
    /// Nil when there was no fight before the step (it started the fight).
    public let enemyHP: Int?
    /// The fight's round before the step (0 without a fight).
    public let round: Int

    public init(firstSequence: Int, heroHP: Int, enemyHP: Int?, round: Int) {
        self.firstSequence = firstSequence; self.heroHP = heroHP; self.enemyHP = enemyHP; self.round = round
    }
}

/// One side of the arena.
public struct CombatSideView: Equatable, Sendable {
    public let hp: Int
    public let maxHP: Int
    /// The final values of the side's last roll, in roll order; empty before the first roll.
    public let dice: [Int]
    /// The kind of each of those dice (F5-119), from the side's saved roll; nil when they cannot be matched (a fist, a roll
    /// with another number of dice). The dice of a side do not change during a fight.
    public let diceIDs: [ContentID]?
    /// The rite of that roll, if any.
    public let rite: ContentID?
    /// The side's statuses and its shield as the engine holds them (F5-119); while a step replays, the shield follows the
    /// strikes played so far (`StrikeTrace.shieldLeft` of the side that was struck).
    public let statuses: [CombatStatusView]
    public let shield: Int
}

/// A status on a side of the fight: its id ("scorch", "curse_slow" …), its stacks and the rounds it still lasts.
public struct CombatStatusView: Equatable, Sendable {
    public let status: String
    public let stacks: Int
    public let roundsLeft: Int

    public init(status: String, stacks: Int, roundsLeft: Int) {
        self.status = status; self.stacks = stacks; self.roundsLeft = roundsLeft
    }

    static func of(_ side: CombatSide) -> [CombatStatusView] {
        side.statuses.map { CombatStatusView(status: $0.status, stacks: $0.stacks, roundsLeft: $0.roundsLeft) }
    }
}

/// A roll that is playing now, for the dice that tumble in the arena.
public struct CombatRolling: Equatable, Sendable {
    public let side: RollSide
    public let values: [Int]
    /// The kind of each die, as `CombatSideView.diceIDs`.
    public let diceIDs: [ContentID]?
    public let rite: ContentID?
    /// 0 when the roll starts, 1 when it ends.
    public let progress: Double
}

/// The last strike the arena shows, with its sequence number (one animation per strike) and how far it has played.
public struct CombatStrikeView: Equatable, Sendable {
    public let sequence: Int
    public let trace: StrikeTrace
    /// 0…1 while it plays, 1 once it has played.
    public let progress: Double
}

public struct CombatScreen: Equatable, Sendable {
    /// The front enemy as far as the fight has played (F6-8: in a group fight the next one only shows once it stepped
    /// forward).
    public let enemy: ContentID
    /// F6-8: the enemies of a group fight that stand behind the front, in order, as far as played; empty one on one.
    public let waiting: [ContentID]
    public let encounter: CombatState.Encounter
    /// The round the arena shows (the last round that started, as far as played).
    public let round: Int
    public let hero: CombatSideView
    public let foe: CombatSideView
    public let rolling: CombatRolling?
    public let lastStrike: CombatStrikeView?
    /// The boss's phase as far as the fight has played (1 for normal enemies, F5-119): a phase change that has not played
    /// yet is not shown before it.
    public let phase: Int
    /// True while events of the fight still wait or play.
    public let isPlaying: Bool
    /// The pending decision, once everything before it has played.
    public let decision: DecisionPoint?
    /// The outcome, once the end has played.
    public let outcome: CombatOutcome?
    /// The fight's legal actions to offer as buttons (decision options, finish); empty while playing. `combatStep` is
    /// never a button: the fight plays on by itself (`automatic`).
    public let actions: [GameAction]
    /// The action the app performs by itself: `combatStep` when everything has played, no decision waits and the fight
    /// has not ended (GAME_DESIGN §6: the fight plays automatically and pauses only at decision points).
    public let automatic: GameAction?

    /// Reads the arena of `run`'s fight. `played` are the items the player has finished, `current` the one playing and
    /// `pending` the ones that wait; `marks` where the recent steps began. Nil when there is no fight.
    public init?(run: RunState, legal: [GameAction], marks: [StepMark], played: [EventPlayer.Item],
                 current: EventPlayer.Item?, currentProgress: Double, pending: [EventPlayer.Item]) {
        guard let combat = run.combat else { return nil }
        encounter = combat.encounter
        let heroMax = combat.hero.stats.maxHP
        var foeMax = combat.enemySide.stats.maxHP
        // F6-8: a group's front that fell in a step not yet played is still shown, with the ones behind it.
        var shownEnemy = combat.enemy.id
        var shownWaiting = combat.group?.waiting.map(\.enemy.id) ?? []
        let advances: [(from: ContentID, fromMax: Int, to: ContentID)] = ((current.map { [$0] } ?? []) + pending).compactMap {
            if case .combat(.enemyAdvanced(let from, let fromMax, let to, _, _)) = $0.event { return (from, fromMax, to) }
            return nil
        }
        if let first = advances.first {
            shownEnemy = first.from
            foeMax = first.fromMax
            shownWaiting = advances.map(\.to) + shownWaiting
        }

        // The engine's own values: what the arena shows once everything has played.
        var heroHP = run.hero.hp, foeHP = combat.enemy.hp
        var shownRound = combat.round
        var heroDice = Self.values(combat.lastRolls.hero), foeDice = Self.values(combat.lastRolls.enemy)
        var heroRite = combat.lastRolls.hero?.rite?.id, foeRite = combat.lastRolls.enemy?.rite?.id
        var strike: CombatStrikeView?
        var heroShield = combat.hero.shield, foeShield = combat.enemySide.shield
        var ended: CombatOutcome?
        if case .ended(let outcome) = combat.cursor { ended = outcome }

        let waiting = (current.map { [$0] } ?? []) + pending
        var shownPhase = combat.enemy.phase
        for item in waiting {
            if case .combat(.bossPhase(let from, _, _, _)) = item.event { shownPhase = min(shownPhase, from) }
        }
        phase = shownPhase
        let playing = waiting.contains { Self.isCombat($0.event) }
        if playing, let first = waiting.map(\.sequence).min(),
           let mark = marks.last(where: { $0.firstSequence <= first }) {
            // Replay the step from where it began: its start values, then every item that has finished.
            heroHP = mark.heroHP
            foeHP = mark.enemyHP ?? foeMax
            shownRound = mark.round
            ended = nil
            // The last strike of this fight before the step stays shown until the step plays its own.
            strike = Self.lastStrike(in: played.filter { $0.sequence < mark.firstSequence })
            var rolledHero = false, rolledFoe = false
            for item in played where item.sequence >= mark.firstSequence {
                if case .run(.combatStarted) = item.event { strike = nil; continue }
                // A move that passes De Poort heals the hero before the fight it lands on (the heal is capped, TileRules).
                if case .run(.gatePassed(_, _, let healed)) = item.event { heroHP += healed; continue }
                // The last Poort heals the hero before the boss fight in the same step (step 5.9, F5-07).
                if case .run(.finalGatePassed(_, let healed)) = item.event { heroHP += healed; continue }
                guard case .combat(let event) = item.event else { continue }
                switch event {
                case .roundStarted(let round): shownRound = round
                case .diceRolled(let side, let values, let rite):
                    if side == .hero { heroDice = values; heroRite = rite; rolledHero = true }
                    if side == .enemy { foeDice = values; foeRite = rite; rolledFoe = true }
                case .strike(let trace):
                    switch trace.attacker {
                    case .hero: heroHP = trace.attackerHPLeft; foeHP = trace.defenderHPLeft; foeShield = trace.shieldLeft
                    case .enemy: foeHP = trace.attackerHPLeft; heroHP = trace.defenderHPLeft; heroShield = trace.shieldLeft
                    case .system: break
                    }
                    strike = CombatStrikeView(sequence: item.sequence, trace: trace, progress: 1)
                case .heal(let side, _, _, _, let hpLeft):
                    if side == .hero { heroHP = hpLeft } else if side == .enemy { foeHP = hpLeft }
                case .statusTick(let tick):
                    if tick.side == .hero { heroHP = tick.hpLeft } else if tick.side == .enemy { foeHP = tick.hpLeft }
                // The engine already caps the heal at max HP: `healed` is what was really healed (F4-70).
                case .potion(let healed, _): heroHP += healed
                case .combatEnded(let outcome): ended = outcome
                case .enemyAdvanced(_, _, _, let hp, _): foeHP = hp
                default: break
                }
            }
            // The dice of a roll that has not played yet are not shown before it.
            if !rolledHero, waiting.contains(where: { Self.rolls(.hero, $0.event) }) { heroDice = []; heroRite = nil }
            if !rolledFoe, waiting.contains(where: { Self.rolls(.enemy, $0.event) }) { foeDice = []; foeRite = nil }
        } else if !playing {
            // Everything has played: the last strike of this fight (after its start), if the log still holds it.
            strike = Self.lastStrike(in: played)
        }

        var rolling: CombatRolling?
        if let current, case .combat(let event) = current.event {
            if case .diceRolled(let side, let values, let rite) = event {
                rolling = CombatRolling(side: side, values: values,
                                        diceIDs: Self.ids(side == .hero ? combat.lastRolls.hero : combat.lastRolls.enemy, count: values.count),
                                        rite: rite, progress: currentProgress)
            }
            if case .strike(let trace) = event {
                strike = CombatStrikeView(sequence: current.sequence, trace: trace, progress: currentProgress)
            }
        }

        enemy = shownEnemy
        self.waiting = shownWaiting
        round = shownRound
        hero = CombatSideView(hp: heroHP, maxHP: heroMax, dice: heroDice,
                              diceIDs: Self.ids(combat.lastRolls.hero, count: heroDice.count), rite: heroRite,
                              statuses: CombatStatusView.of(combat.hero), shield: heroShield)
        foe = CombatSideView(hp: foeHP, maxHP: foeMax, dice: foeDice,
                             diceIDs: Self.ids(combat.lastRolls.enemy, count: foeDice.count), rite: foeRite,
                             statuses: CombatStatusView.of(combat.enemySide), shield: foeShield)
        self.rolling = rolling
        lastStrike = strike
        isPlaying = playing
        outcome = ended
        decision = playing ? nil : combat.pendingDecision
        let fight = legal.filter {
            switch $0 {
            case .combatDecide, .finishCombat: return true
            default: return false
            }
        }
        actions = playing ? [] : fight
        // `combatStep` is legal only while no decision waits and the fight has not ended (RunManager.legalActions).
        automatic = !playing && legal.contains(.combatStep) ? .combatStep : nil
    }

    // MARK: Helpers

    static func values(_ saved: SavedRoll?) -> [Int] {
        guard let saved else { return [] }
        return saved.roll.dice.isEmpty ? [saved.roll.fist ?? 0] : saved.roll.dice.map(\.final)
    }

    /// The kinds of the dice of a saved roll, when it has `count` of them (not a fist, not an empty roll).
    static func ids(_ saved: SavedRoll?, count: Int) -> [ContentID]? {
        guard let dice = saved?.roll.dice, !dice.isEmpty, dice.count == count else { return nil }
        return dice.map(\.defID)
    }

    /// The last strike of the fight that `items` end in (after its last start), as played.
    static func lastStrike(in items: [EventPlayer.Item]) -> CombatStrikeView? {
        let start = items.lastIndex { if case .run(.combatStarted) = $0.event { return true } else { return false } }
        let fight = start.map { items[$0...] } ?? items[...]
        guard let last = fight.last(where: { strikeTrace($0.event) != nil }), let trace = strikeTrace(last.event) else { return nil }
        return CombatStrikeView(sequence: last.sequence, trace: trace, progress: 1)
    }

    static func isCombat(_ event: PlayedEvent) -> Bool {
        switch event {
        case .combat: return true
        case .run(.combatStarted), .run(.combatFinished): return true
        default: return false
        }
    }

    static func rolls(_ side: RollSide, _ event: PlayedEvent) -> Bool {
        if case .combat(.diceRolled(let rolled, _, _)) = event { return rolled == side }
        return false
    }

    static func strikeTrace(_ event: PlayedEvent) -> StrikeTrace? {
        if case .combat(.strike(let trace)) = event { return trace }
        return nil
    }
}

extension GameSession {
    /// The arena of the current fight; nil without a fight.
    public var combatScreen: CombatScreen? {
        guard let run else { return nil }
        let total = player.current.map { player.duration(of: $0.event) } ?? .zero
        let remaining = max(.zero, player.currentEnd - player.now)
        let progress = total > .zero ? min(max(1 - remaining / total, 0), 1) : 1
        return CombatScreen(run: run, legal: legalActions, marks: stepMarks, played: player.log, current: player.current,
                            currentProgress: progress, pending: player.queue)
    }
}
