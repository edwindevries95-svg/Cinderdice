import Foundation

// MinigameRules (Fase 5 step 5.7; DECISION_LOG F5-99..F5-103, CONTENT_CATALOG §2): the numbers of the three minigame
// tiles and, from step 3 on, their rules, pure and internal. The RunManager calls them inside a committed step.
//
// - The numbers come from the `balance` of the tile record (F5-99 M-1, as F5-78 E1 for events); CV-21 keeps record and
//   rules in line. Every number is read from the record, none is written here.
// - Every draw of a minigame comes from the stream `minigame` (F5-99 M-3), also the rewards and blessing options; the
//   other streams stay bit-identical.
// - Bouwveld (step 3, F5-99 M-4, F5-100 M-5): a separate roll of the 2 Padstenen with their path faces (the dice of
//   the movement roll without the Voortekensteen), steps 1–3 of the RollPipeline only: no patterns, rites or movement
//   modifiers. ⌊sum/2⌋ beacons, at least `beaconsMin` and at most `beaconsMax`, go on the next tiles without a beacon,
//   from position + 1 clockwise (every tile, also de Poort, the corners and the Smous; the Bouwveld itself is the last
//   tile looked at), never more than `caps.beaconsMax` on the board. No free tile or no room: nothing is placed, the
//   landing stays legal. `board.beacons` stays sorted.
// - Beacon gold (step 4, F5-100 M-6, C-1): passing a tile with a beacon gives `economy.beaconGoldPerPass` ×
//   `stageFactor[Stage]` of the run's Stage, rounded half up (Stage 1–4: 5, 10, 17, 23), in whole numbers without
//   libm. Landing on a beacon is no passage. Outside the trigger budget; counts in `stats.goldEarned`.
// - Fortuinrad (step 5, F5-101): one Lotsteen. 1 / 5 = `goldLow` / `goldHigh` gold (fixed, outside the trigger budget,
//   in `stats.goldEarned`); 2 = `potionCharges` charges up to the capacity, nothing at full capacity; 3 = gear of
//   exactly common; 4 = `blessings` blessing options (none available: nothing); 6 = one draw of 2: 0 = one die of
//   exactly uncommon (searched as F5-50), 1 = gear of exactly uncommon.
// - Eenentwintig (block 2, F5-102, F5-106): the bet (0/20/40, at most the gold) is paid at the start; leaving is legal
//   before the bet, and the only action with an empty Slagrij. Each draw picks a Slagsteen uniformly from the row (with
//   replacement, E-2) and rolls it alone in context `minigame`; its final value counts (≤ 0 too). Over `target` = bust.
//   The player may stand at any time, also before the first draw and at exactly 21, and draw while not bust (E-4). The
//   ghost draws Lotstenen after the stand until it has ≥ `ghostStand`; a ghost over the target is a win. Win = the bet
//   × `winMult` paid out (the bet included), exactly 21 = × `exactMult` (only on a win), tie = the bet back. Only the
//   profit counts in `stats.goldEarned` (E-1), outside the trigger budget; a lost bet counts nowhere. A win with bet 0
//   lets the player choose `consolationGold` gold or a gear of exactly common, made only after that choice (E-3).
enum MinigameRules {
    static let builderField: ContentID = "tile.builder_field"
    static let fortuneWheel: ContentID = "tile.fortune_wheel"
    static let gamblersCrypt: ContentID = "tile.gamblers_crypt"
    /// The Lotsteen of the Fortuinrad and of the ghost in the Gokkerskrocht (GAME_DESIGN §4.3).
    static let fateDie: ContentID = "die.system.fate"

    /// The only stream of the minigames (F5-99 M-3).
    static let stream: RNGStream = .minigame

    /// The `balance` numbers the rules of each minigame tile read (CV-21). Every number is a whole number ≥ 0; the
    /// names in `lists` are a non-empty list of them.
    static let numbers: [ContentID: [String]] = [
        builderField: ["beaconsMin", "beaconsMax"],
        fortuneWheel: ["goldLow", "goldHigh", "potionCharges", "blessings"],
        gamblersCrypt: ["bets", "target", "ghostStand", "winMult", "exactMult", "consolationGold"],
    ]
    static let lists: Set<String> = ["bets"]

    enum Error: Swift.Error, Equatable {
        /// The tile is no ready minigame record with this number (CV-21 rules this out for valid content).
        case missingNumber(ContentID, String)
        case unknownStage(ContentID)
        /// The Lotsteen rolled a value the Fortuinrad has no outcome for (not possible with the d6 of the content).
        case noFortuneOutcome(Int)
        /// The ruleset has no hero die a drop could offer (not possible with valid content).
        case noDie
    }

    /// The whole number `name` of the ready minigame tile `tile` (CV-21).
    static func number(_ name: String, of tile: ContentID, in database: ContentDatabase) throws -> Int {
        guard let def = database[tile], def.isReady, let value = def.balance[name]?.intValue else {
            throw Error.missingNumber(tile, name)
        }
        return value
    }

    /// The list `name` of the ready minigame tile `tile` (CV-21).
    static func list(_ name: String, of tile: ContentID, in database: ContentDatabase) throws -> [Int] {
        guard let def = database[tile], def.isReady, let values = def.balance[name]?.arrayValue?.compactMap(\.intValue),
              !values.isEmpty else {
            throw Error.missingNumber(tile, name)
        }
        return values
    }
}

// MARK: Bouwveld

extension MinigameRules {
    /// The Bouwveld on `index`: the roll (final values) and the tiles that got a beacon, in placing order.
    static func buildBeacons(on index: Int, _ run: inout RunState, database: ContentDatabase,
                             balance: BalanceConfig) throws -> (roll: [Int], placed: [Int]) {
        let pipeline = RollPipeline(database: database, balance: balance)
        let dice = pipeline.movementDice(run).filter(\.countsForMovement)
        let resolved = try dice.map { try pipeline.resolve($0, context: .movement) }
        let faces = run.rng.with(stream) { r in resolved.map { _ in r.nextInt(upperBound: ResolvedDie.faceCount) } }
        let roll = pipeline.evaluate(dice, resolved, faces: faces, context: .movement, side: .hero, environment: .init())
        let wanted = beaconCount(sum: roll.movementTotal, min: try number("beaconsMin", of: builderField, in: database),
                                 max: try number("beaconsMax", of: builderField, in: database))
            + ItemRules(database: database, balance: balance).extraBeacons(run)   // Bouwmeestersoog (F6-2), board cap below
        let placed = beaconTiles(from: index, count: wanted, beacons: run.board.beacons, boardSize: run.board.tiles.count,
                                 cap: balance.caps.beaconsMax)
        run.board.beacons = (run.board.beacons + placed).sorted()
        return (roll.dice.map(\.final), placed)
    }

    /// ⌊sum/2⌋, at least `min` and at most `max` (CATALOG §2).
    static func beaconCount(sum: Int, min low: Int, max high: Int) -> Int {
        let half = sum >= 0 ? sum / 2 : (sum - 1) / 2
        return Swift.max(low, Swift.min(high, half))
    }

    /// The tiles for `count` new beacons from `index` + 1 clockwise, skipping tiles with a beacon, while the board holds
    /// fewer than `cap` (F5-100 M-5).
    static func beaconTiles(from index: Int, count: Int, beacons: [Int], boardSize: Int, cap: Int) -> [Int] {
        let room = Swift.max(0, Swift.min(count, cap - beacons.count))
        var placed: [Int] = []
        guard boardSize > 0 else { return placed }
        for offset in 1...boardSize where placed.count < room {
            let tile = (index + offset) % boardSize
            if !beacons.contains(tile) && !placed.contains(tile) { placed.append(tile) }
        }
        return placed
    }
}

// MARK: Beacon gold

extension MinigameRules {
    /// The gold of passing one beacon in the run's Stage (F5-100 M-6, C-1).
    static func beaconGold(_ run: RunState, database: ContentDatabase, balance: BalanceConfig) throws -> Int {
        let factor = Milli.from(try ScalingTable(balance).stageFactor(try stageOrder(run, database: database)))
        return (balance.economy.beaconGoldPerPass * factor + Milli.scale / 2) / Milli.scale
    }

    static func stageOrder(_ run: RunState, database: ContentDatabase) throws -> Int {
        guard let order = database[run.stageID]?.stageData?.order else { throw Error.unknownStage(run.stageID) }
        return order
    }
}

// MARK: Fortuinrad

/// What a turn of the Fortuinrad gave (the payload of `RunEvent.fortuneWheel`, F5-101).
public enum FortuneOutcome: Codable, Equatable, Sendable {
    case gold(Int)
    /// Potion charges gained; 0 when the capacity was full (the outcome lapses).
    case potionCharges(Int)
    /// A gear piece of the given rarity, offered in phase `reward`.
    case gear(Rarity)
    /// One uncommon die, offered in phase `reward`.
    case die
    /// Blessing options, offered in phase `choice`; 0 when none is available (the outcome lapses).
    case blessings(Int)
}

/// The effect of a Fortuinrad turn the RunManager turns into the next phase.
enum FortuneResult: Equatable, Sendable {
    case gold(Int)
    case potionCharges(Int)
    case offerGear(GearInstance)
    case offerDie(ContentID)
    case offerBlessings([ContentID])

    var outcome: FortuneOutcome {
        switch self {
        case .gold(let g): return .gold(g)
        case .potionCharges(let n): return .potionCharges(n)
        case .offerGear(let gear): return .gear(gear.rarity)
        case .offerDie: return .die
        case .offerBlessings(let options): return .blessings(options.count)
        }
    }
}

extension MinigameRules {
    /// One turn of the Fortuinrad: the Lotsteen and its outcome (F5-101). Gold and potion charges are applied here; an
    /// offer is returned for the RunManager.
    static func spinFortuneWheel(_ run: inout RunState, database: ContentDatabase,
                                 balance: BalanceConfig) throws -> (face: Int, result: FortuneResult) {
        let tile = fortuneWheel
        let roll = try RollPipeline(database: database, balance: balance)
            .roll([.definition(fateDie)], context: .minigame, side: .system, rng: &run.rng)
        let face = roll.dice[0].final
        let result: FortuneResult
        switch face {
        case 1, 5:
            let gold = try number(face == 1 ? "goldLow" : "goldHigh", of: tile, in: database)
            run.hero.gold += gold
            run.stats.goldEarned += gold
            result = .gold(gold)
        case 2:
            let gained = Swift.max(0, Swift.min(try number("potionCharges", of: tile, in: database),
                                                run.hero.potionCapacity - run.hero.potionCharges))
            run.hero.potionCharges += gained
            result = .potionCharges(gained)
        case 3:
            result = .offerGear(try gear(.common, &run, database: database, balance: balance))
        case 4:
            result = .offerBlessings(TileRules.blessingOptions(&run, database: database, balance: balance,
                                                               count: try number("blessings", of: tile, in: database),
                                                               stream: stream))
        case 6:
            if run.rng.with(stream, { $0.nextInt(upperBound: 2) }) == 0 {
                let dice = DieDropFactory(database: database, balance: balance)
                let found = try dice.options(floor: run.floor, pool: dice.pool(run.ruleset), &run, count: 1,
                                             rarity: .uncommon, stream: stream)
                guard let die = found.first else { throw Error.noDie }
                result = .offerDie(die)
            } else {
                result = .offerGear(try gear(.uncommon, &run, database: database, balance: balance))
            }
        default:
            throw Error.noFortuneOutcome(face)
        }
        return (face, result)
    }

    /// A gear piece of exactly `rarity` from stream `minigame` (F5-101 C-2).
    static func gear(_ rarity: Rarity, _ run: inout RunState, database: ContentDatabase,
                     balance: BalanceConfig) throws -> GearInstance {
        try GearFactory(database: database, balance: balance)
            .make(floor: run.floor, stage: try stageOrder(run, database: database), &run, rarity: rarity, stream: stream)
    }
}

// MARK: CV-21

extension ContentValidator {
    /// CV-21 (F5-99 M-1): a ready minigame tile has every number its rules read in its `balance`, as a whole number
    /// ≥ 0 (a list: non-empty, every element so). A stub is not checked.
    func validateMinigameTile(_ def: ContentDefinition) -> [ContentDiagnostic] {
        guard def.kind == .tile, def.isReady, let names = MinigameRules.numbers[def.id] else { return [] }
        var out: [ContentDiagnostic] = []
        func err(_ m: String) { out.append(ContentDiagnostic(.error, "CV-21", id: def.id, file: def.file, m)) }
        func whole(_ v: JSONValue) -> Bool { v.intValue.map { $0 >= 0 } ?? false }
        for name in names {
            guard let value = def.balance[name] else { err("the minigame reads balance.\(name), which is missing"); continue }
            if MinigameRules.lists.contains(name) {
                guard let items = value.arrayValue, !items.isEmpty, items.allSatisfy(whole) else {
                    err("balance.\(name) must be a non-empty list of whole numbers ≥ 0"); continue
                }
            } else if !whole(value) {
                err("balance.\(name) must be a whole number ≥ 0")
            }
        }
        return out
    }
}

// MARK: Eenentwintig

/// How a game of Eenentwintig ended (the payload of `RunEvent.twentyOneSettled`, F5-102, F5-106).
public enum TwentyOneOutcome: String, Codable, Equatable, Sendable {
    /// The player went over the target: the bet is lost.
    case bust
    /// The ghost ended higher without going bust: the bet is lost.
    case lost
    /// Equal totals: only the bet comes back.
    case tie
    /// The player beat the ghost (or the ghost went bust): the bet × `winMult`.
    case won
    /// Won with exactly the target: the bet × `exactMult`.
    case wonExact
}

extension MinigameRules {
    /// The bets the hero can place now (F5-102): the record's bets he can pay, in content order. None with an empty
    /// Slagrij (only leaving is legal then).
    static func twentyOneBets(_ run: RunState, database: ContentDatabase, balance: BalanceConfig) throws -> [Int] {
        guard !DiceLoadout(database: database, balance: balance).combatDice(run).isEmpty else { return [] }
        return try list("bets", of: gamblersCrypt, in: database).filter { $0 >= 0 && $0 <= run.hero.gold }
    }

    /// One draw of the player (F5-102, F5-106 E-2): a Slagsteen chosen uniformly from the whole row (with replacement),
    /// then rolled alone in context `minigame`, both from stream `minigame`. Its final value counts, also ≤ 0.
    static func drawTwentyOne(_ run: inout RunState, database: ContentDatabase, balance: BalanceConfig) throws -> TwentyOneDraw {
        let row = DiceLoadout(database: database, balance: balance).combatDice(run)
        guard !row.isEmpty else { throw Error.noDie }
        let die = row[run.rng.with(stream) { $0.nextInt(upperBound: row.count) }]
        let roll = try RollPipeline(database: database, balance: balance)
            .roll([.hero(die)], context: .minigame, side: .hero, rng: &run.rng)
        return TwentyOneDraw(die: die.iid, value: roll.dice[0].final)
    }

    /// The ghost draws Lotstenen after the player stands, until it has at least `ghostStand` (F5-102); stream
    /// `minigame`. The values in drawing order.
    static func ghostDraws(_ run: inout RunState, database: ContentDatabase, balance: BalanceConfig) throws -> [Int] {
        let limit = try number("ghostStand", of: gamblersCrypt, in: database)
        let pipeline = RollPipeline(database: database, balance: balance)
        var values: [Int] = []
        while values.reduce(0, +) < limit {
            values.append(try pipeline.roll([.definition(fateDie)], context: .minigame, side: .system, rng: &run.rng).dice[0].final)
        }
        return values
    }

    /// The outcome of a stand and its total payout, the bet included (F5-102): a ghost over the target is a win; ×3
    /// only for a win with exactly the target; a tie returns the bet.
    static func settleTwentyOne(player: Int, ghost: Int, bet: Int,
                                database: ContentDatabase) throws -> (outcome: TwentyOneOutcome, payout: Int) {
        let target = try number("target", of: gamblersCrypt, in: database)
        if ghost > target || player > ghost {
            let exact = player == target
            let mult = try number(exact ? "exactMult" : "winMult", of: gamblersCrypt, in: database)
            return (exact ? .wonExact : .won, bet * mult)
        }
        if player == ghost { return (.tie, bet) }
        return (.lost, 0)
    }
}
