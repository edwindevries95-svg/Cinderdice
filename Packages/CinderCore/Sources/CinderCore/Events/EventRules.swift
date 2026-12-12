import Foundation

// EventRules (Fase 5 step 5.6-2; DECISION_LOG F5-78..F5-83, F5-89): per CORE event the legal choices and their effect
// on the run, pure and internal. Since step 5.6-5 the RunManager asks for the legal choices in phase `event` and turns
// an `EventOutcome` into the next phase (F5-95); since step 5.6-6 Diefstal B starts the Thief fight and the RunManager
// pays back `stolenGold` + `winBonus` when it is won (F5-85, F5-96 D-3).
//
// - The numbers come from an `EventSpec` (F5-89 P1): since step 5.6-4 parsed from the event record (`contentSpec`,
//   CATALOG §11; CV-20 keeps record and handler in line). Every number is read from the spec, none is written here.
// - HP (F5-79 E5): a percentage of max HP (the StatModifierStack, as the Poort heal), rounded once half away from
//   zero; an event never brings the hero below 1 HP; a heal stops at max HP.
// - Gold (F5-79 E6): a gold cost makes an option illegal when the hero has less; "25 %" is of the current gold,
//   rounded half away from zero. Event gold is outside the trigger budget and counts in `stats.goldEarned`; gold spent
//   or lost counts nowhere (F5-64).
// - Legality (F5-79 E7): an option that can have no effect is not legal. An event without a legal option now is not
//   allowed and is not drawn, in both pools (`allowed`; F5-89 P4, issue #43, F5-90), so it leaves the cycle state
//   alone. Examples: Kaars in het Raam without an available blessing, Zingende Put with full potion charges and full
//   Graveertekens, De Scheve Teerling without a die in the Slagrij that the curse can lower and with less than 40 gold.
// - Random effects draw only from the stream `events` (F5-78 E3); a choice without a random effect draws nothing.
// - Dice changes go through the Crucible (F5-89 P3). Since step 5.6-5 its narrow event source lets `rearrange` and
//   `curse` work in phase `event`, and the free engraving of De Oude Smid uses the source `event`, which works only in
//   phase `event` (F5-80 E10, F5-95 B-1).
// - `apply` works on a copy of the run and writes it back only when everything succeeded: a failed choice changes
//   neither the run nor its streams.

/// The numbers and options of one event (F5-78 E1, F5-89 P1). From 5.6-4 parsed from the event record.
struct EventSpec: Equatable, Sendable {
    struct Option: Equatable, Sendable {
        /// The option key of the catalog ("a", "b").
        let key: String
        /// Gold the option costs; 0 for none (F5-79 E6).
        let goldCost: Int
    }

    let id: ContentID
    let pool: EventPool
    let options: [Option]
    /// Named numbers of the event (the `balance` of its record, F5-78 E1).
    let numbers: [String: Double]
}

/// What the RunManager does after a choice (F5-89 P2).
enum EventOutcome: Equatable, Sendable {
    /// The event is over.
    case done
    /// Vergeten Graf A: a gear piece to equip or discard (phase `reward`, F5-80 E9).
    case offerGear(GearInstance)
    /// Vergeten Graf B: a stone to take or skip (phase `reward`, F5-80 E9).
    case offerDie(ContentID)
    /// Kaars in het Raam: blessings to choose from (phase `choice`, F5-80 E8).
    case offerBlessings([ContentID])
    /// Oude Smid B after the rearrangement: the free engraving of the same die (the second node, F5-80 E10).
    case smithEngrave(die: DieIID)
    /// Ketenvloek A: the curse to apply (F5-81, applied from 5.6-3).
    case curse(modifier: ContentID, floors: Int)
    /// Diefstal B: the gold already taken; the fight follows (F5-82, F5-85, from 5.6-6).
    case thiefFight(stolenGold: Int)
    /// Schaduw Groeit: the shadow is already on `tile` (step 5.8, F5-126); the RunManager reports it.
    case shadowPlaced(tile: Int)
}

/// A choice in an event: the payload of `GameAction.resolveEvent` (step 5.6-5, F5-95).
public enum EventChoice: Codable, Hashable, Sendable {
    /// A plain option, by its index in `EventSpec.options`.
    case option(Int)
    /// Oude Smid A: the gear in this slot, one rarity up (F5-80 E10).
    case upgradeGear(slot: String)
    /// Oude Smid B, first node: swap two faces of one die of the Slagrij (F5-80 E10).
    case reshape(die: DieIID, faceA: Int, faceB: Int)
    /// Oude Smid B, second node: the free engraving.
    case engrave(die: DieIID, face: Int)
    /// Oude Smid B, second node: only when no face of the die can be engraved (F5-80 E10).
    case skipEngraving(die: DieIID)
}

struct EventRules {
    let database: ContentDatabase
    let balance: BalanceConfig

    enum Error: Swift.Error, Equatable {
        case noHandler(ContentID)
        case optionsMismatch(ContentID)
        case missingNumber(ContentID, String)
        case illegalChoice(EventChoice)
        case unknownStage(ContentID)
        case unknownGearBase(ContentID)
    }

    /// The only stream of the event effects (F5-78 E3).
    static let stream: RNGStream = .events

    /// The option keys of every event with a handler, in catalog order (CV-20 checks the records against this,
    /// F5-78 E1). `event.shadow_grows` was a stub until 5.8 (F5-83 E14) and has a handler since then (F5-126).
    static let handlers: [ContentID: [String]] = [
        "event.lost_pilgrim": ["a", "b"],
        "event.candle_window": ["a"],
        "event.forgotten_grave": ["a", "b"],
        "event.singing_well": ["a", "b"],
        "event.old_smith": ["a", "b"],
        "event.raven_gift": ["a"],
        "event.toll_gate": ["a", "b"],
        "event.chain_curse": ["a", "b"],
        "event.ash_rain": ["a"],
        "event.thief": ["a", "b"],
        "event.withered_blessing": ["a", "b"],
        "event.crooked_dice": ["a", "b"],
        "event.shadow_grows": ["a"],
    ]

    /// The `balance` numbers each handler reads (CV-20 checks the records against this, F5-92). Counts are in
    /// `wholeNumbers`; every other number is a fraction.
    static let numbers: [ContentID: [String]] = [
        "event.lost_pilgrim": ["healPct", "gold"],
        "event.candle_window": ["blessings"],
        "event.forgotten_grave": ["dieChance", "hpLossPct"],
        "event.singing_well": ["potionCharges", "tokens"],
        "event.old_smith": [],
        "event.raven_gift": ["gold"],
        "event.toll_gate": ["hpLossPct"],
        "event.chain_curse": ["floors"],
        "event.ash_rain": ["hpLossPct"],
        "event.thief": ["goldLossPct", "winBonus"],
        "event.withered_blessing": ["hpLossPct"],
        "event.crooked_dice": [],
        "event.shadow_grows": ["fromFloor", "hpLossPct"],
    ]
    static let wholeNumbers: Set<String> = ["gold", "blessings", "potionCharges", "tokens", "floors", "winBonus", "fromFloor"]

    /// The spec of a ready event record as the content gives it (F5-89 P1, step 5.6-4): pool and options from its
    /// `event` payload, the numbers from its `balance`. A stub, a record of another kind or one without a valid payload
    /// has no spec, so a saved event of it cannot be executed and makes the save incompatible (F5-91, V2).
    static func contentSpec(_ id: ContentID, in database: ContentDatabase) -> EventSpec? {
        guard let def = database[id], def.kind == .event, def.isReady, let data = def.eventData else { return nil }
        return EventSpec(id: id, pool: data.pool,
                         options: data.options.map { EventSpec.Option(key: $0.key, goldCost: $0.goldCost) },
                         numbers: def.balance.compactMapValues(\.doubleValue))
    }

    /// The Ketenvloek and its modifier (F5-81).
    static let chainCurse: ContentID = "event.chain_curse"
    /// Diefstal (F5-82, F5-85).
    static let thief: ContentID = "event.thief"

    /// The bonus a won Thief fight pays on top of the stolen gold: `winBonus` of the record's balance (step 5.6-6,
    /// F5-96 D-3), read when the fight is finished. Throws when the record has no spec or no bonus.
    func thiefWinBonus() throws -> Int {
        guard let spec = Self.contentSpec(Self.thief, in: database) else { throw Error.noHandler(Self.thief) }
        return try whole(spec, "winBonus")
    }
    static let chainCurseModifier: ContentID = "modifier.curse_slow"

    var crucible: Crucible { Crucible(database: database, balance: balance) }

    // MARK: Allowed and legal

    /// The events of `specs` in `pool` that have at least one legal choice now (F5-89 P4), in ID order. Whether an
    /// event is ready in the run's profile is the caller's part (F5-04 reading 2).
    func allowed(_ specs: [EventSpec], pool: EventPool, in run: RunState) throws -> [ContentID] {
        try specs.filter { $0.pool == pool }.filter { !(try legalChoices($0, in: run)).isEmpty }.map(\.id).sorted()
    }

    /// The legal choices of `spec` in `run`, in a fixed order: options in catalog order; for Oude Smid the gear slots
    /// in key order and the dice of the Slagrij in IID order with their face pairs ascending.
    func legalChoices(_ spec: EventSpec, in run: RunState) throws -> [EventChoice] {
        try check(spec)
        var out: [EventChoice] = []
        for (index, option) in spec.options.enumerated() where option.goldCost <= run.hero.gold {
            switch (spec.id, option.key) {
            case ("event.lost_pilgrim", "a"):
                if run.hero.hp < maxHP(run) { out.append(.option(index)) }
            case ("event.candle_window", "a"):
                var probe = run
                let count = try whole(spec, "blessings")
                if !TileRules.blessingOptions(&probe, database: database, balance: balance, count: count,
                                              stream: Self.stream).isEmpty { out.append(.option(index)) }
            case ("event.singing_well", "a"):
                if run.hero.potionCharges < run.hero.potionCapacity { out.append(.option(index)) }
            case ("event.singing_well", "b"):
                if run.hero.engravingTokens < balance.caps.engravingTokensMax { out.append(.option(index)) }
            case ("event.old_smith", "a"):
                for slot in run.hero.gear.keys.sorted() where run.hero.gear[slot]!.rarity < Self.smithMaxRarity {
                    out.append(.upgradeGear(slot: slot))
                }
            case ("event.old_smith", "b"):
                for die in rowDice(run) {
                    for a in 0..<ResolvedDie.faceCount {
                        for b in (a + 1)..<ResolvedDie.faceCount { out.append(.reshape(die: die.iid, faceA: a, faceB: b)) }
                    }
                }
            case ("event.withered_blessing", "a"):
                if !run.hero.blessings.isEmpty { out.append(.option(index)) }
            case ("event.crooked_dice", "a"):
                if !(try curseTargets(run)).isEmpty { out.append(.option(index)) }
            default:
                out.append(.option(index))
            }
        }
        return out
    }

    /// The legal choices of the second node of Oude Smid B: the faces of `die` that can still be engraved, or only
    /// skipping when none can (F5-80 E10).
    func engraveChoices(die iid: DieIID, in run: RunState) throws -> [EventChoice] {
        let (_, die) = try crucible.resolve(run, iid)
        let faces = (0..<ResolvedDie.faceCount).filter { face in
            die.data.isEngravable && die.totalEngravings < balance.caps.engravingsPerDie
                && die.rawValue(face) < balance.caps.faceValueMax
        }
        return faces.isEmpty ? [.skipEngraving(die: iid)] : faces.map { .engrave(die: iid, face: $0) }
    }

    // MARK: Apply

    /// Applies a legal choice of the first node. Transactional: on an error neither the run nor its streams change.
    func apply(_ choice: EventChoice, of spec: EventSpec, to run: inout RunState) throws -> EventOutcome {
        guard try legalChoices(spec, in: run).contains(choice) else { throw Error.illegalChoice(choice) }
        var work = run
        let outcome = try resolve(choice, spec, &work)
        run = work
        return outcome
    }

    /// Applies a legal choice of the second node of Oude Smid B (engrave or skip). Transactional like `apply`.
    func applyEngraving(_ choice: EventChoice, to run: inout RunState) throws -> EventOutcome {
        switch choice {
        case .engrave(let iid, _), .skipEngraving(let iid):
            guard try engraveChoices(die: iid, in: run).contains(choice) else { throw Error.illegalChoice(choice) }
        default:
            throw Error.illegalChoice(choice)
        }
        var work = run
        if case .engrave(let iid, let face) = choice { try crucible.engrave(iid, face: face, source: .event, in: &work) }
        run = work
        return .done
    }

    func resolve(_ choice: EventChoice, _ spec: EventSpec, _ run: inout RunState) throws -> EventOutcome {
        switch choice {
        case .upgradeGear(let slot):
            try upgradeGear(slot, &run)
            return .done
        case .reshape(let iid, let a, let b):
            try crucible.rearrange(iid, a, b, in: &run)
            return .smithEngrave(die: iid)
        case .engrave, .skipEngraving:
            throw Error.illegalChoice(choice)
        case .option(let index):
            let option = spec.options[index]
            run.hero.gold -= option.goldCost
            switch (spec.id, option.key) {
            case ("event.lost_pilgrim", "a"):
                heal(try number(spec, "healPct"), &run)
            case ("event.lost_pilgrim", "b"), ("event.raven_gift", "a"):
                earn(try whole(spec, "gold"), &run)
            case ("event.candle_window", "a"):
                return .offerBlessings(TileRules.blessingOptions(&run, database: database, balance: balance,
                                                                 count: try whole(spec, "blessings"), stream: Self.stream))
            case ("event.forgotten_grave", "a"):
                let gear = try GearFactory(database: database, balance: balance)
                    .make(floor: run.floor, stage: try stageOrder(run), &run, minimumRarity: Self.graveGearRarity,
                          stream: Self.stream)
                return .offerGear(gear)
            case ("event.forgotten_grave", "b"):
                let chance = try number(spec, "dieChance")
                if run.rng.with(Self.stream, { $0.chance(chance) }) {
                    let dice = DieDropFactory(database: database, balance: balance)
                    let found = try dice.options(floor: run.floor, pool: dice.pool(run.ruleset), &run, count: 1,
                                                 rarity: Self.graveDieRarity, stream: Self.stream)
                    return found.first.map(EventOutcome.offerDie) ?? .done
                }
                lose(try number(spec, "hpLossPct"), &run)
            case ("event.singing_well", "a"):
                run.hero.potionCharges = min(run.hero.potionCapacity, run.hero.potionCharges + (try whole(spec, "potionCharges")))
            case ("event.singing_well", "b"):
                try crucible.gainEngravingTokens(try whole(spec, "tokens"), in: &run)
            case ("event.chain_curse", "a"):
                return .curse(modifier: Self.chainCurseModifier, floors: try whole(spec, "floors"))
            case ("event.thief", "a"):
                run.hero.gold -= stolen(try number(spec, "goldLossPct"), run)
            case ("event.thief", "b"):
                let gold = stolen(try number(spec, "goldLossPct"), run)
                run.hero.gold -= gold
                return .thiefFight(stolenGold: gold)
            case ("event.withered_blessing", "a"):
                let index = run.rng.with(Self.stream) { $0.nextInt(upperBound: run.hero.blessings.count) }
                run.hero.blessings.remove(at: index)
            case ("event.crooked_dice", "a"):
                let targets = try curseTargets(run)
                let die = targets[run.rng.with(Self.stream) { $0.nextInt(upperBound: targets.count) }]
                try crucible.curse(die, face: try highestFace(die, run), in: &run)
            case ("event.shadow_grows", "a"):
                if let tile = growShadow(fromFloor: try whole(spec, "fromFloor"), &run) { return .shadowPlaced(tile: tile) }
                lose(try number(spec, "hpLossPct"), &run)
            case ("event.toll_gate", "b"), ("event.ash_rain", "a"), ("event.withered_blessing", "b"):
                lose(try number(spec, "hpLossPct"), &run)
            default:
                // Paying the cost was the whole option (Tolpoort A, Ketenvloek B, De Scheve Teerling B).
                break
            }
            return .done
        }
    }

    // MARK: Effects

    /// Oude Smid A: one rarity up to at most rare; the lines are drawn again for the new rarity (F5-40, F5-80 E10).
    static let smithMaxRarity: Rarity = .rare
    /// Vergeten Graf A: gear of at least uncommon (F5-80 E9).
    static let graveGearRarity: Rarity = .uncommon
    /// Vergeten Graf B: a rare stone, searched down and up as F5-50 (F5-80 E9).
    static let graveDieRarity: Rarity = .rare

    func upgradeGear(_ slot: String, _ run: inout RunState) throws {
        let gear = run.hero.gear[slot]!
        let order = RewardRules.rarityOrder
        let rarity = order[order.firstIndex(of: gear.rarity)! + 1]
        guard let base = database[gear.defID] else { throw Error.unknownGearBase(gear.defID) }
        let lines = try GearFactory(database: database, balance: balance)
            .lines(primary: base.gearBaseData?.primary, rarity: rarity, floor: run.floor, stage: try stageOrder(run), &run,
                   stream: Self.stream)
        run.hero.gear[slot] = GearInstance(defID: gear.defID, rarity: rarity, affixes: gear.affixes, lines: lines)
    }

    /// Schaduw Groeit (CATALOG §11, D30, step 5.8 F5-126): from floor `fromFloor` (3) on, one shadow on a Bloedpad
    /// without a shadow, drawn uniformly (ascending index order) from stream `events` (F5-78 E3); unlike the Poort
    /// shadow (S-2) it may be the 5th, up to `caps.shadowsTotalMax`. Returns nil when it cannot be placed (too early, the
    /// total cap reached, no free Bloedpad): then nothing is drawn and the option costs HP instead.
    func growShadow(fromFloor: Int, _ run: inout RunState) -> Int? {
        guard run.floor >= fromFloor, run.board.shadows.count < balance.caps.shadowsTotalMax else { return nil }
        let free = ShadowDuelRules.freeBloodPaths(run)
        guard !free.isEmpty else { return nil }
        let tile = free[run.rng.with(Self.stream) { $0.nextInt(upperBound: free.count) }]
        run.board.shadows = (run.board.shadows + [tile]).sorted()
        return tile
    }

    func maxHP(_ run: RunState) -> Int {
        StatModifierStack(database: database, balance: balance).hero(run).combatStats.maxHP
    }

    /// round(max HP × p), half away from zero (as the Poort heal).
    func percentOfMaxHP(_ p: Double, _ run: RunState) -> Int {
        Int((Double(maxHP(run)) * p).rounded(.toNearestOrAwayFromZero))
    }

    func heal(_ p: Double, _ run: inout RunState) {
        run.hero.hp += min(max(maxHP(run) - run.hero.hp, 0), percentOfMaxHP(p, run))
    }

    /// HP loss of an event: never below 1 HP (F5-79 E5).
    func lose(_ p: Double, _ run: inout RunState) {
        run.hero.hp = max(1, run.hero.hp - percentOfMaxHP(p, run))
    }

    /// Event gold: outside the trigger budget, counted as earned (F5-79 E6).
    func earn(_ gold: Int, _ run: inout RunState) {
        run.hero.gold += gold
        run.stats.goldEarned += gold
    }

    /// round(gold × p), half away from zero (F5-79 E6).
    func stolen(_ p: Double, _ run: RunState) -> Int {
        Int((Double(run.hero.gold) * p).rounded(.toNearestOrAwayFromZero))
    }

    /// The dice of the Slagrij in IID order.
    func rowDice(_ run: RunState) -> [DieInstance] {
        run.hero.dice.filter { $0.location.area == .row }.sorted { $0.iid < $1.iid }
    }

    /// De Scheve Teerling A (issue #43, F5-90): the dice of the Slagrij, in IID order, whose highest face the curse
    /// really lowers by 1 (`Crucible.curse` returns true). Checked on a copy, so the Crucible's own rule decides.
    func curseTargets(_ run: RunState) throws -> [DieIID] {
        var probe = run
        probe.phase = .awaitingRoll
        return try rowDice(run).map(\.iid).filter { iid in
            var copy = probe
            let face = try highestFace(iid, probe)
            return try crucible.curse(iid, face: face, in: &copy)
        }
    }

    /// The face with the highest effective value; the lowest index on a tie (F5-80 E11).
    func highestFace(_ iid: DieIID, _ run: RunState) throws -> Int {
        let (_, die) = try crucible.resolve(run, iid)
        var best = 0
        for face in 1..<ResolvedDie.faceCount where die.rawValue(face) > die.rawValue(best) { best = face }
        return best
    }

    func stageOrder(_ run: RunState) throws -> Int {
        guard let order = database[run.stageID]?.stageData?.order else { throw Error.unknownStage(run.stageID) }
        return order
    }

    // MARK: Spec

    func check(_ spec: EventSpec) throws {
        guard let keys = Self.handlers[spec.id] else { throw Error.noHandler(spec.id) }
        guard spec.options.map(\.key) == keys else { throw Error.optionsMismatch(spec.id) }
    }

    func number(_ spec: EventSpec, _ name: String) throws -> Double {
        guard let value = spec.numbers[name] else { throw Error.missingNumber(spec.id, name) }
        return value
    }

    func whole(_ spec: EventSpec, _ name: String) throws -> Int { Int(try number(spec, name)) }
}
