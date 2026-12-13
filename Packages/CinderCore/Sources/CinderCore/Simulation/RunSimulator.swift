import Foundation

// Fase 5 step 5.11 (F5-125): whole runs played by the bot `random` with the real RunManager, checked after every action.
// Nothing here changes a rule, a stream or a balance value; the simulator only drives `legalActions()` and `apply`.
//
// - The bot picks uniformly from `legalActions()` with an RNG of its own (`RandomBot`), seeded from the run seed through
//   SplitMix64 with a fixed salt: it never draws from the run's streams, so the run's randomness is the same whatever
//   the bot decides to do with it.
// - Per action (PLAN §6, PT-04, PT-05, SV, UT-RUN-02):
//   - the bot's action is legal by construction; when `apply` throws for it, that is a violation;
//   - optionally one action that is not legal (a fixed probe list, chosen by the step number, no RNG) must throw
//     `illegalAction` on a copy and leave that copy unchanged;
//   - the caps of PT-05 hold: gold ≥ 0, slots ≤ `caps.combatSlotsMax`, Graveertekens ≤ `caps.engravingTokensMax`, beacons
//     ≤ `caps.beaconsMax`, shadows ≤ `caps.shadowsTotalMax`, potion charges ≤ capacity ≤ `caps.potionCapacityMax`, the
//     gold from triggers this floor ≤ `economy.goldFromTriggersPerFloor`, `goldEarned` never goes down, and (F5-136,
//     EX-03) the stat steps of one source this floor ≤ `budgets.statGainPerFloor`;
//   - optionally the run is saved and loaded after every action through the full load pipeline
//     (`SaveManager.decode`: envelope, checksum, migrations, ID remapping, invariants and content checks) in memory,
//     and play goes on with the loaded run: the loaded state must equal the saved one;
//   - a run that has not ended after `maxActions` actions violates PT-04.
// - Since F5-137 (issue #18) the bot is `random` or `greedy` (`Options.bot`, `GreedyBot`); `random` stays the default,
//   so every earlier result is unchanged.
// - Since F5-136 a run can start with a profile loadout (`Options.meta`: talismans, pet) instead of `.empty`.
// - HP above max HP outside a fight violates PT-05 since F5-130 (the RunManager caps HP in the step that lowers max HP);
//   it is also still counted per run (`hpAboveMaxSteps`, the CSV column stays).
// Reproducible: the seeds are fixed (`seeds(base:count:)`), the bot is a fixed function of the seed and the result of a
// run is a pure function of its seed, the content and the balance; `finalSHA256` is the hash of the canonical end state.

/// The bot `random` (PLAN 5.11): uniform over the legal actions, with its own RNG.
public struct RandomBot: Sendable {
    /// Keeps the bot's stream apart from the run's streams, which are derived from the same seed.
    public static let salt: UInt64 = 0xB07_0000_5EED_0511

    public private(set) var rng: SeededRNG

    public init(seed: UInt64) {
        var mix = SplitMix64(seed: seed ^ Self.salt)
        rng = SeededRNG(seed: mix.next())
    }

    public mutating func pick(_ legal: [GameAction]) -> GameAction? {
        legal.isEmpty ? nil : legal[rng.nextInt(upperBound: legal.count)]
    }
}

/// The bots of the simulator (issue #18, F5-137).
public enum BotKind: String, CaseIterable, Sendable {
    /// Uniform over the legal actions (F5-125).
    case random
    /// Simple strategic choices (`GreedyBot`).
    case greedy
}

/// One bot of either kind, made from the run seed.
public enum RunBot: Sendable {
    case random(RandomBot)
    case greedy(GreedyBot)

    public init(_ kind: BotKind, seed: UInt64) {
        switch kind {
        case .random: self = .random(RandomBot(seed: seed))
        case .greedy: self = .greedy(GreedyBot(seed: seed))
        }
    }

    public mutating func pick(_ legal: [GameAction], _ m: RunManager) -> GameAction? {
        switch self {
        case .random(var bot):
            defer { self = .random(bot) }
            return bot.pick(legal)
        case .greedy(var bot):
            defer { self = .greedy(bot) }
            return bot.pick(legal, m)
        }
    }
}

public enum RunSimulator {
    public struct Options: Equatable, Sendable {
        public var ruleset: Ruleset
        public var stage: ContentID
        /// PT-04: a run that has not ended after this many actions is a violation.
        public var maxActions: Int
        /// Save and load after every action (in memory, the full load pipeline) and go on with the loaded run.
        public var roundTrip: Bool
        /// Try one action that is not legal after every action (on a copy).
        public var probeIllegal: Bool
        /// Issue #54 (F5-136): the profile's loadout the run starts with (talismans, pet …); `.empty` by default.
        public var meta: MetaLoadout
        /// Issue #18 (F5-137): the bot that plays; `random` by default.
        public var bot: BotKind
        /// Fase 6 (F6-3): gear records worn from the start, legendary, in the slot of their base (measuring one item).
        public var startGear: [ContentID] = []

        public init(ruleset: Ruleset = .core, stage: ContentID = "stage.gravefields", maxActions: Int = 20_000,
                    roundTrip: Bool = true, probeIllegal: Bool = true, meta: MetaLoadout = .empty, bot: BotKind = .random) {
            self.ruleset = ruleset; self.stage = stage; self.maxActions = maxActions
            self.roundTrip = roundTrip; self.probeIllegal = probeIllegal; self.meta = meta; self.bot = bot
        }
    }

    public enum EquipError: Swift.Error, Equatable { case notGear(ContentID) }

    /// Puts gear record `id` (a base or a unique) in the hero's slot of its base, legendary (F6-3, measuring one item).
    static func equip(_ id: ContentID, _ run: inout RunState, database: ContentDatabase) throws {
        guard let def = database[id] else { throw EquipError.notGear(id) }
        let baseID = def.gearData?.base ?? id
        guard let slot = database[baseID]?.gearBaseData?.slot else { throw EquipError.notGear(id) }
        run.hero.gear[slot.rawValue] = GearInstance(defID: id, rarity: .legendary)
    }

    public struct Violation: Equatable, Sendable, CustomStringConvertible {
        public var seed: UInt64
        public var step: Int
        public var action: GameAction?
        public var message: String
        public var description: String {
            "seed \(RunSeed(seed).code) step \(step)\(action.map { " \($0)" } ?? ""): \(message)"
        }
    }

    public struct RunResult: Equatable, Sendable {
        public var seed: UInt64
        /// nil when the run did not end (a violation says why).
        public var outcome: RunOutcome?
        public var floor: Int
        public var floorsCleared: Int
        public var combatsWon: Int
        public var goldEarned: Int
        public var highestStrike: Int
        public var actions: Int
        public var reachedBoss: Bool
        public var score: Int
        public var embers: Int
        public var shards: Int
        /// SHA-256 of the canonical JSON of the end state.
        public var finalSHA256: String
        /// Actions after which HP was above max HP outside a fight (each one is also a PT-05 violation, F5-130).
        public var hpAboveMaxSteps: Int
        public var violations: [Violation]
    }

    /// The fixed seeds of a series: SplitMix64 from `base`.
    public static func seeds(base: UInt64, count: Int) -> [UInt64] {
        var mix = SplitMix64(seed: base)
        return (0..<max(0, count)).map { _ in mix.next() }
    }

    /// A run ID that is a fixed function of the seed (so the end state, and its hash, are too).
    public static func runID(for seed: UInt64) -> UUID {
        var mix = SplitMix64(seed: seed ^ 0x52_554E_4944)   // "RUNID"
        let a = mix.next(), b = mix.next()
        var bytes = (0..<8).map { UInt8(truncatingIfNeeded: a >> (8 * $0)) } + (0..<8).map { UInt8(truncatingIfNeeded: b >> (8 * $0)) }
        bytes[6] = (bytes[6] & 0x0F) | 0x40   // version 4
        bytes[8] = (bytes[8] & 0x3F) | 0x80   // RFC 4122 variant
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    /// Actions that the probe tries when they are not legal (the payload values are arbitrary but fixed).
    static let probes: [GameAction] = [
        .beginRun, .rollMovement, .confirmMovement, .choose(index: 0), .choose(index: 99), .skipChoice,
        .engrave(die: DieIID(1), face: 0), .melt(die: DieIID(1)), .combatStep, .combatDecide(option: "drink"),
        .finishCombat, .equipGear, .discardGear, .takeDie(index: 0), .skipDie, .buyDie(index: 0), .buyGear(index: 0),
        .buyPotion, .rerollShop, .leaveShop, .resolveEvent(.option(0)), .twentyOne(.draw), .twentyOne(.stand),
        .twentyOne(.leave)]

    static func probe(step: Int, legal: [GameAction]) -> GameAction? {
        for offset in 0..<probes.count {
            let candidate = probes[(step + offset) % probes.count]
            if !legal.contains(candidate) { return candidate }
        }
        return nil
    }

    /// Plays one whole run with the bot of `options.bot` and checks every action (see the header).
    public static func play(seed: UInt64, database: ContentDatabase, balance: BalanceConfig,
                            options: Options = Options()) -> RunResult {
        var violations: [Violation] = []
        var step = 0
        func fail(_ action: GameAction?, _ message: String) {
            violations.append(Violation(seed: seed, step: step, action: action, message: message))
        }
        var result = RunResult(seed: seed, outcome: nil, floor: 0, floorsCleared: 0, combatsWon: 0, goldEarned: 0,
                               highestStrike: 0, actions: 0, reachedBoss: false, score: 0, embers: 0, shards: 0,
                               finalSHA256: "", hpAboveMaxSteps: 0, violations: [])
        var m: RunManager
        do {
            var run = try RunFactory.newRun(runID: runID(for: seed), seed: RunSeed(seed), ruleset: options.ruleset,
                                            stage: options.stage, meta: options.meta, database: database, balance: balance)
            for id in options.startGear { try Self.equip(id, &run, database: database) }
            m = try RunManager(run: run, database: database, balance: balance)
        } catch {
            fail(nil, "the new run cannot be made: \(error)")
            result.violations = violations
            return result
        }
        let codec = SaveManager(directory: FileManager.default.temporaryDirectory, appVersion: "simulate-runs",
                                clock: { Date(timeIntervalSince1970: 0) })
        let stack = StatModifierStack(database: database, balance: balance)
        var bot = RunBot(options.bot, seed: seed)

        while !m.run.isEnded {
            guard step < options.maxActions else { fail(nil, "PT-04: the run has not ended after \(step) actions"); break }
            let legal = m.legalActions()
            guard let action = bot.pick(legal, m) else { fail(nil, "no legal action in phase \(m.run.phase.rawValue)"); break }

            if options.probeIllegal, let probe = probe(step: step, legal: legal) {
                var copy = m
                let before = copy.run
                do {
                    _ = try copy.apply(probe)
                    fail(probe, "an action outside legalActions() was applied")
                } catch RunManager.Error.illegalAction {
                    if copy.run != before { fail(probe, "a refused action changed the run") }
                } catch {
                    fail(probe, "an action outside legalActions() threw \(error) instead of illegalAction")
                }
            }

            let before = m.run
            let events: [RunEvent]
            do {
                events = try m.apply(action)
            } catch {
                fail(action, "a legal action failed: \(error)")
                break
            }
            step += 1
            for event in events {
                switch event {
                case .finalGatePassed: result.reachedBoss = true
                case .runEnded(let ending):
                    result.outcome = ending.outcome
                    result.score = ending.score
                default: break
                }
            }
            for problem in capViolations(m.run, before: before, balance: balance) { fail(action, "PT-05: \(problem)") }
            if m.run.combat == nil, m.run.hero.hp > stack.hero(m.run).combatStats.maxHP {
                result.hpAboveMaxSteps += 1
                fail(action, "PT-05: HP \(m.run.hero.hp) above max HP outside a fight (F5-130)")
            }

            if options.roundTrip {
                do {
                    let envelope = SaveEnvelope(kind: RunState.saveKind, schemaVersion: RunState.currentSchemaVersion,
                                                appVersion: "simulate-runs", contentHash: m.run.envelopeContentHash,
                                                savedAt: SaveManager.timestamp(Date(timeIntervalSince1970: 0)),
                                                payload: try JSONValue.encode(m.run))
                    let (loaded, _, _) = try codec.decode(RunState.self, data: envelope.data, database: database, balance: balance)
                    if loaded != m.run { fail(action, "the loaded run differs from the saved run") }
                    m = try RunManager(run: loaded, database: database, balance: balance)
                } catch {
                    fail(action, "save and load failed: \(error)")
                    break
                }
            }
        }
        if m.run.isEnded, result.outcome == nil { fail(nil, "the run ended without runEnded") }

        let run = m.run
        result.floor = run.floor
        result.floorsCleared = run.stats.floorsCleared
        result.combatsWon = run.stats.combatsWon
        result.goldEarned = run.stats.goldEarned
        result.highestStrike = run.stats.highestStrike
        result.actions = step
        result.embers = run.counters.pendingEmbers
        result.shards = run.counters.pendingShards
        result.finalSHA256 = (try? SHA256.hex(JSONValue.encode(run).canonicalString())) ?? ""
        result.violations = violations
        return result
    }

    /// PT-05 and the gold budget after one action.
    static func capViolations(_ run: RunState, before: RunState, balance: BalanceConfig) -> [String] {
        let caps = balance.caps
        var v: [String] = []
        if run.hero.gold < 0 { v.append("gold \(run.hero.gold) < 0") }
        if run.hero.combatSlots > caps.combatSlotsMax { v.append("slots \(run.hero.combatSlots) > \(caps.combatSlotsMax)") }
        if run.hero.engravingTokens > caps.engravingTokensMax {
            v.append("Graveertekens \(run.hero.engravingTokens) > \(caps.engravingTokensMax)")
        }
        if run.board.beacons.count > caps.beaconsMax { v.append("beacons \(run.board.beacons.count) > \(caps.beaconsMax)") }
        if run.board.shadows.count > caps.shadowsTotalMax { v.append("shadows \(run.board.shadows.count) > \(caps.shadowsTotalMax)") }
        if run.hero.potionCharges > run.hero.potionCapacity || run.hero.potionCapacity > caps.potionCapacityMax {
            v.append("potions \(run.hero.potionCharges)/\(run.hero.potionCapacity), cap \(caps.potionCapacityMax)")
        }
        let triggerGold = run.counters.resources.goldFromTriggersThisFloor
        if triggerGold > balance.economy.goldFromTriggersPerFloor {
            v.append("gold from triggers \(triggerGold) > \(balance.economy.goldFromTriggersPerFloor) this floor")
        }
        if run.stats.goldEarned < before.stats.goldEarned { v.append("goldEarned went down") }
        // EX-03 (F5-136): stat steps of one source per floor.
        for (source, steps) in run.counters.resources.statStepsThisFloor.sorted(by: { $0.key < $1.key })
        where steps > balance.budgets.statGainPerFloor {
            v.append("stat steps of \(source) \(steps) > \(balance.budgets.statGainPerFloor) this floor")
        }
        return v
    }

    /// Plays every seed (on all cores; the result order is the seed order, so the output does not depend on timing).
    public static func playAll(seeds: [UInt64], database: ContentDatabase, balance: BalanceConfig,
                               options: Options = Options()) -> [RunResult] {
        let box = ResultBox(count: seeds.count)
        DispatchQueue.concurrentPerform(iterations: seeds.count) { i in
            box.set(i, play(seed: seeds[i], database: database, balance: balance, options: options))
        }
        return box.results
    }

    private final class ResultBox: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [RunResult?]
        init(count: Int) { storage = Array(repeating: nil, count: count) }
        func set(_ i: Int, _ r: RunResult) { lock.lock(); storage[i] = r; lock.unlock() }
        var results: [RunResult] { lock.lock(); defer { lock.unlock() }; return storage.compactMap { $0 } }
    }
}

/// The fixed seed bases of step 5.11 (F5-125): the CI sample and the release run use different series.
public enum RunSimulationSeeds {
    public static let ciSample: UInt64 = 0x0511_C15A_0000_0200
    public static let release: UInt64 = 0x0511_0000_0001_0000
}
