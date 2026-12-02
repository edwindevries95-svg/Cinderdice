// The RollPipeline (GAME_DESIGN §5.3, TECH §5.4). Fase 3 step 5 implements:
//   1 roll       one uniform face per die from the context's RNG stream, in slot order
//   2 base       face value + engravings + counters (ResolvedDie), clamped to caps.faceValueMin...Max
//   3 derived    Spiegel (F3-3), Tweeling (counts as 2), Zandloper (round − balance.roundPivot); clamped
//   natural max  measured on the base (before steps 4–5); none for Spiegel and ★ (D29)
// Steps 4–5 (modifiers), 6 (★ choice) and 7 (combos, triggers) follow in Fase 3 steps 6–7; until then
// `final == derived` and a ★ keeps its content value (F3-1).
//
// Determinism: the only randomness is step 1, drawn from `rng` in slot order. A reroll draws again for one
// die only and re-evaluates steps 2+ from the stored faces, so the result never depends on call history.

public struct RollPipeline: Sendable {
    public let database: ContentDatabase
    public let balance: BalanceConfig

    public init(database: ContentDatabase, balance: BalanceConfig) { self.database = database; self.balance = balance }

    // MARK: Rolling

    /// Rolls the dice (steps 1–3).
    public func roll(_ dice: [RollDie], context: RollContext, side: RollSide, environment: RollEnvironment = .init(),
                     rng: inout RNGStreams) throws -> RollResult {
        let resolved = try dice.map { try resolve($0, context: context) }
        let faces = rng.with(context.stream) { r in resolved.map { _ in r.nextInt(upperBound: ResolvedDie.faceCount) } }
        return evaluate(dice, resolved, faces: faces, context: context, side: side, environment: environment)
    }

    /// Rerolls one die (X2 Asgloed, lab rerolls): one new draw for that die, then steps 2+ for the whole roll
    /// (a Spiegel follows the new value). `rerollable: false` blocks it (GAME_DESIGN §5.4).
    public func reroll(_ result: RollResult, slot: Int, dice: [RollDie], environment: RollEnvironment = .init(),
                       rng: inout RNGStreams) throws -> RollResult {
        guard result.dice.indices.contains(slot), dice.count == result.dice.count else { throw RollError.invalidSlot(slot) }
        let resolved = try dice.map { try resolve($0, context: result.context) }
        guard resolved[slot].data.rerollable else { throw RollError.notRerollable(dice[slot].defID) }
        var faces = result.dice.map(\.rolledFace)
        faces[slot] = rng.with(result.context.stream) { $0.nextInt(upperBound: ResolvedDie.faceCount) }
        var next = evaluate(dice, resolved, faces: faces, context: result.context, side: result.side, environment: environment)
        next.dice[slot].trace.insert(RollTraceEntry(step: 1, source: "reroll", from: result.dice[slot].rolledFace, to: faces[slot]), at: 0)
        return next
    }

    // MARK: Convenience for the run

    /// The hero's combat roll: the Slagstenen in row order, or the Vuist without a roll.
    public func rollHeroCombat(_ run: inout RunState, environment: RollEnvironment) throws -> RollResult {
        let loadout = DiceLoadout(database: database, balance: balance)
        let dice = loadout.combatDice(run).map { RollDie.hero($0) }
        if dice.isEmpty { return RollResult(context: .combat, side: .hero, dice: [], fist: loadout.fistValue) }
        return try roll(dice, context: .combat, side: .hero, environment: environment, rng: &run.rng)
    }

    /// The dice of the movement roll: Padstenen (or the default dice, F3-4/F3-10), then the Voortekensteen.
    public func movementDice(_ run: RunState) -> [RollDie] {
        let loadout = DiceLoadout(database: database, balance: balance)
        var dice: [RollDie] = loadout.movementDice(run).map { m in
            switch m {
            case .instance(let iid): return .hero(run.hero.dice.first { $0.iid == iid }!)
            case .virtual(let id): return .definition(id)
            }
        }
        if let omen = loadout.omenDie(run) { dice.append(.hero(omen, countsForMovement: false)) }
        return dice
    }

    public func rollMovement(_ run: inout RunState) throws -> RollResult {
        try roll(movementDice(run), context: .movement, side: .hero, rng: &run.rng)
    }

    /// An enemy's dice (definitions from `enemy.dice`), stream `combat`.
    public func rollEnemy(_ dice: [ContentID], environment: RollEnvironment, rng: inout RNGStreams) throws -> RollResult {
        try roll(dice.map(RollDie.definition), context: .combat, side: .enemy, environment: environment, rng: &rng)
    }

    // MARK: Steps

    func resolve(_ die: RollDie, context: RollContext) throws -> ResolvedDie {
        let instance = die.instance ?? DieInstance(iid: DieIID(0), defID: die.defID, origin: .run, location: .reserve(0))
        let resolved: ResolvedDie
        do { resolved = try ResolvedDie(instance, database: database) } catch let e as DieModelError {
            if case .unknownDefinition = e { throw RollError.unknownDie(die.defID) }
            throw RollError.malformedDie(e.description)
        }
        let contexts = resolved.data.contexts
        switch context {
        case .combat where !contexts.allowsCombat, .movement where !contexts.allowsPath:
            throw RollError.wrongContext(die.defID, context)
        default: return resolved
        }
    }

    func isWild(_ special: ContentID?) -> Bool {
        special.flatMap { database[$0]?.faceData?.role } == .wild
    }

    func clamp(_ v: Int) -> Int { min(balance.caps.faceValueMax, max(balance.caps.faceValueMin, v)) }

    func evaluate(_ dice: [RollDie], _ resolved: [ResolvedDie], faces: [Int], context: RollContext, side: RollSide,
                  environment: RollEnvironment) -> RollResult {
        let caps = balance.caps
        // Steps 1–2.
        var rolls: [DieRoll] = zip(resolved.indices, resolved).map { slot, die in
            let face = die.face(faces[slot], context: context.faceContext, caps: caps)
            var trace = [RollTraceEntry(step: 1, source: "face \(face.index)", from: face.index, to: face.base)]
            var v = face.base
            if face.engraving != 0 { trace.append(.init(step: 2, source: "engraving", from: v, to: v + face.engraving)); v += face.engraving }
            if face.counterBonus != 0 { trace.append(.init(step: 2, source: "counters", from: v, to: v + face.counterBonus)); v += face.counterBonus }
            if v != face.value { trace.append(.init(step: 2, source: "clamp", from: v, to: face.value)) }
            let wild = isWild(face.special)
            let rule = die.data.rule
            let natural = (rule == .mirror || wild) ? nil : die.naturalMax(context: context.faceContext, caps: caps)
            return DieRoll(slot: slot, iid: dice[slot].iid, defID: dice[slot].defID, rolledFace: face.index, base: face.value,
                           derived: face.value, final: face.value, special: face.special, isWild: wild, naturalMax: natural,
                           isNaturalMax: natural == face.value, countsAs: rule == .twin && context == .combat ? 2 : 1,
                           countsForMovement: dice[slot].countsForMovement, rule: rule, trace: trace)
        }
        // Step 3 (combat only: these rules need the combat context, CV-15).
        if context == .combat {
            // F3-3: the Spiegel copies the highest base of the other dice, without Spiegels, Tweelingen and ★.
            let sources = rolls.filter { $0.rule != .mirror && $0.rule != .twin && !$0.isWild }
            for i in rolls.indices {
                switch rolls[i].rule {
                case .mirror:
                    if let best = sources.max(by: { ($0.base, -$0.slot) < ($1.base, -$1.slot) }) {
                        rolls[i].trace.append(.init(step: 3, source: "mirror of slot \(best.slot)", from: rolls[i].derived, to: best.base))
                        rolls[i].derived = best.base
                    }
                case .hourglass:
                    let pivot = Int(resolved[i].definition.balance["roundPivot"]?.doubleValue ?? 0)
                    let shifted = clamp(rolls[i].base + environment.round - pivot)
                    if shifted != rolls[i].base {
                        rolls[i].trace.append(.init(step: 3, source: "hourglass round \(environment.round)", from: rolls[i].base, to: shifted))
                    }
                    rolls[i].derived = shifted
                case .twin, .prism, .none:
                    break
                }
                rolls[i].final = rolls[i].derived
            }
        }
        return RollResult(context: context, side: side, dice: rolls, fist: nil)
    }
}
