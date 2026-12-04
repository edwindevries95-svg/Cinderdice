import Foundation

// Fase 4 step 10 (F4-87): the simulator basis. Plays many fights with the real rules (CombatEngine through
// CombatSession, automatic choices, no saving) and summarises them; nothing here changes a rule or a balance value.
//
// - SIM-02 (fights only): the scenarios of BALANCING §13. Per scenario a *measurement series* (round damage of one
//   side) and, where the scenario is a fight of the hero, a *fight series* (rounds, win rate, HP loss).
//   Round damage (F4-87 a): Σ `rounded` of all normal strikes and Echoes of the measured side in one complete round,
//   before shield and HP clamp, misses 0. Measured against a target with max HP ×1000 (both sides), so no round is
//   cut short by a kill, over rounds 1…`measureRounds` with sudden death off in memory (the Echo accumulator of
//   Speed 1,15 then gives exactly 0,15 Echo per round over 20 rounds, and no round carries a sudden-death factor).
// - SIM-04 (O-3, preliminary, F4-87 c): the INT-05 builds (5 Slagrijen × 6 layers × 7 opponents, both profiles) with
//   other seeds, each played with sudden death off and with start round 10/18, 12/20 (current) and 14/22. Every
//   variant is a copy of the loaded BalanceConfig in memory; `balance.json` is never written.
// Reproducible: the seeds are fixed functions of the scenario/cell and the repetition; the order of play and of every
// sum is fixed, so the same commit, configuration and seeds give byte-identical output.

/// Summary statistics with 95 % intervals.
public enum SimStatistics {
    /// Mean of a quantity (Welford). 95 % interval: normal approximation (central limit theorem),
    /// mean ± 1,96 · s/√n with the sample standard deviation s (n − 1).
    public struct Mean: Equatable, Sendable {
        public private(set) var n = 0
        public private(set) var mean = 0.0
        private var m2 = 0.0
        public init() {}
        public mutating func add(_ x: Double) {
            n += 1
            let d = x - mean
            mean += d / Double(n)
            m2 += d * (x - mean)
        }
        public var sd: Double { n > 1 ? (m2 / Double(n - 1)).squareRoot() : 0 }
        public var halfWidth: Double { n > 1 ? 1.96 * sd / Double(n).squareRoot() : 0 }
    }

    /// A proportion k/n. 95 % interval: Wilson score interval (z = 1,96), also correct near 0 % and 100 %.
    public struct Proportion: Equatable, Sendable {
        public private(set) var k = 0
        public private(set) var n = 0
        public init() {}
        public init(k: Int, n: Int) { self.k = k; self.n = n }
        public mutating func add(_ hit: Bool) { n += 1; if hit { k += 1 } }
        public var p: Double { n > 0 ? Double(k) / Double(n) : 0 }
        public var wilson: (low: Double, high: Double) {
            guard n > 0 else { return (0, 0) }
            let z = 1.96, nn = Double(n), z2 = z * z
            let centre = (p + z2 / (2 * nn)) / (1 + z2 / nn)
            let half = z * (p * (1 - p) / nn + z2 / (4 * nn * nn)).squareRoot() / (1 + z2 / nn)
            return (max(0, centre - half), min(1, centre + half))
        }
    }
}

public enum CombatSimulator {
    public typealias Mean = SimStatistics.Mean
    public typealias Proportion = SimStatistics.Proportion

    // MARK: Playing

    /// Plays a fight to the end (automatic choices, F4-33), without audit or saving.
    public static func play(_ run: RunState, database: ContentDatabase, balance: BalanceConfig) throws -> (events: [CombatEvent], final: RunState) {
        try play(run, rounds: nil, database: database, balance: balance)
    }

    /// Plays until the fight ends or round `rounds` is complete.
    public static func play(_ run: RunState, rounds: Int?, database: ContentDatabase, balance: BalanceConfig) throws -> (events: [CombatEvent], final: RunState) {
        var s = try CombatSession(run: run, rules: CombatEngine(),
                                  context: CombatContext(database: database, balance: balance, ruleset: run.ruleset))
        var events: [CombatEvent] = []
        while !s.isEnded {
            if let rounds, case .roundStart(let n) = s.cursor, n > rounds { break }
            if s.pendingDecision != nil {
                events += try s.decide(s.automaticChoice(threshold: balance.combat.decisionHPThreshold) ?? "")
            } else {
                events += try s.step()
            }
        }
        return (events, s.run)
    }

    /// A copy of `balance` with sudden death changed (in memory only).
    public static func suddenDeath(_ balance: BalanceConfig, enabled: Bool, start: Int? = nil, bossStart: Int? = nil) throws -> BalanceConfig {
        try balance.with {
            $0.suddenDeath.enabled = enabled
            if let start { $0.suddenDeath.startRound = start }
            if let bossStart { $0.suddenDeath.bossStartRound = bossStart }
        }
    }

    /// SHA-256 of the canonical encoding of a configuration as it is used in memory (for variants of a loaded file).
    public static func configHash(_ balance: BalanceConfig) throws -> String {
        SHA256.hex(try JSONValue.encode(balance).canonicalData())
    }

    // MARK: SIM-02 scenarios

    public enum HeroBuild: Sendable, Equatable {
        /// A new hero of the profile (stats from the stack, HP 120 without meta).
        case fresh
        /// The synthetic floor-10 build of BALANCING §13 (F4-87 b): ATK 18, crit 10 %, Speed 1,15, Def 6, max HP 170;
        /// the other stats from the stack.
        case floor10

        public func apply(_ s: inout CombatStats) {
            guard self == .floor10 else { return }
            s.atkMilli = 18_000; s.critRateMilli = 100; s.speedMilli = 1_150; s.defMilli = 6_000; s.maxHP = 170
        }
    }

    public struct Scenario: Sendable {
        public let id: String
        public let title: String
        /// The row of BALANCING §13 it measures.
        public let source: String
        public let enemy: ContentID
        public let encounter: CombatState.Encounter
        public let floor: Int
        public let dice: [ContentID]
        public let hero: HeroBuild
        /// The side whose round damage is measured.
        public let measured: RollSide
        /// Whether the measured side forms rites (the hero and bosses; normal enemies do not).
        public let rites: Bool
        /// Whether a fight series is played (the hero's fights; the enemy side shares the fights of its scenario).
        public let fights: Bool
    }

    public static let profile: RulesetProfile = .expanded
    public static let stage: ContentID = "stage.gravefields"
    public static let measureRounds = 20
    public static let measureHPFactor = 1000

    public static let scenarios: [Scenario] = {
        let bone3: [ContentID] = ["die.bone", "die.bone", "die.bone"]
        let bone5: [ContentID] = Array(repeating: "die.bone", count: 5)
        let bone4: [ContentID] = Array(repeating: "die.bone", count: 4)
        return [
            Scenario(id: "S1", title: "Held f1 vs Grafkruiper", source: "§13 rij 1", enemy: "enemy.grave_crawler", encounter: .normal,
                     floor: 1, dice: bone3, hero: .fresh, measured: .hero, rites: true, fights: true),
            Scenario(id: "S2", title: "Held f1 vs Ketenknecht", source: "§13 rij 2", enemy: "enemy.chain_knight", encounter: .normal,
                     floor: 1, dice: bone3, hero: .fresh, measured: .hero, rites: true, fights: true),
            Scenario(id: "S3", title: "Held f1 vs Asgeest", source: "§13 rij 3", enemy: "enemy.ash_wraith", encounter: .normal,
                     floor: 1, dice: bone3, hero: .fresh, measured: .hero, rites: true, fights: true),
            Scenario(id: "S5", title: "Vijand f1 (Grafkruiper) vs held", source: "§13 rij 5", enemy: "enemy.grave_crawler", encounter: .normal,
                     floor: 1, dice: bone3, hero: .fresh, measured: .enemy, rites: false, fights: false),
            Scenario(id: "S6", title: "Held f10 vs baas 1 (Bleke Tollenaar), 5 stenen", source: "§13 rij 6", enemy: "boss.pale_toll", encounter: .boss,
                     floor: 10, dice: bone5, hero: .floor10, measured: .hero, rites: true, fights: true),
            Scenario(id: "S7", title: "Held f10 vs baas 1, 4 stenen (zonder slotgroei)", source: "§13 rij 7", enemy: "boss.pale_toll", encounter: .boss,
                     floor: 10, dice: bone4, hero: .floor10, measured: .hero, rites: true, fights: true),
            Scenario(id: "S8", title: "Baas 1 vs held f10 (Def 6)", source: "§13 rij 8", enemy: "boss.pale_toll", encounter: .boss,
                     floor: 10, dice: bone5, hero: .floor10, measured: .enemy, rites: true, fights: false),
        ]
    }()

    /// §13 rows that cannot be measured with the engine as it is, with the reason (reported, not dropped).
    public static let notMeasured: [(source: String, title: String, reason: String)] = [
        ("§13 rij 4", "Bijdrage van rites op f1 (met / zonder rites)",
         "de engine kent geen schakelaar om rites uit te zetten; zo'n schakelaar zou productiecode toevoegen. De rij met rites is S1; het analytische verschil blijft status B"),
        ("§13 rij 9", "v0.3: baas ×6 (doorgestreept)", "historische rij, vervangen door D21 (×8); geen meting"),
    ]

    public static func seed(scenario index: Int, fight: Int) -> UInt64 { 0x5102_0000_0000 &+ UInt64(index) << 24 &+ UInt64(fight) }

    /// The start of a scenario fight; `measurement` multiplies the max HP of both sides by `measureHPFactor`.
    public static func start(_ sc: Scenario, seed: UInt64, measurement: Bool, database db: ContentDatabase, balance: BalanceConfig) throws -> RunState {
        var run = try RunFactory.newRun(runID: CombatScenario.runID, seed: RunSeed(seed), ruleset: Ruleset(profile: profile), stage: stage,
                                        meta: .empty, database: db, balance: balance)
        run.floor = sc.floor
        run.hero.combatSlots = max(run.hero.combatSlots, sc.dice.count)
        var reserve = 0
        for i in run.hero.dice.indices where run.hero.dice[i].location.area == .row {
            run.hero.dice[i].location = .reserve(reserve); reserve += 1
        }
        for (n, d) in sc.dice.enumerated() {
            run.hero.dice.append(DieInstance(iid: DieIID(run.nextDieIID), defID: d, origin: .run, location: .row(n)))
            run.nextDieIID += 1
        }
        var stats = StatModifierStack(database: db, balance: balance).hero(run).combatStats
        sc.hero.apply(&stats)
        if measurement { stats.maxHP *= measureHPFactor }
        run.hero.hp = stats.maxHP
        try EnemyFactory(database: db, balance: balance).start(&run, enemy: sc.enemy, encounter: sc.encounter, heroStats: stats)
        if measurement {
            run.combat!.enemySide.stats.maxHP *= measureHPFactor
            run.combat!.enemy.hp = run.combat!.enemySide.stats.maxHP
        }
        return run
    }

    /// What the engine uses for the measured side (read from the fight, for the analytic comparison).
    public struct Parameters: Equatable, Sendable {
        public var atk = 0.0, dice = 0, def = 0.0, hit = 0.0, crit = 0.0, critDmg = 0.0, speed = 0.0
        public var rites = false
    }

    public struct RoundDamage: Sendable {
        public let scenario: Scenario
        public var parameters = Parameters()
        /// Σ rounded per complete round (normal strikes + Echo).
        public var round = Mean()
        /// The normal strikes alone, and the Echo alone.
        public var normal = Mean()
        public var echoPerRound = Mean()
        public var echoes = 0
        public var rounds = 0
        public var fights = 0
        public var hitParamsVary = false
    }

    /// The measurement series of one scenario: `n` fights, rounds 1…`measureRounds` each.
    public static func roundDamage(_ index: Int, n: Int, database db: ContentDatabase, balance: BalanceConfig) throws -> RoundDamage {
        let sc = scenarios[index]
        let measuring = try suddenDeath(balance, enabled: false)
        var out = RoundDamage(scenario: sc)
        for f in 0..<n {
            let run = try start(sc, seed: seed(scenario: index, fight: f), measurement: true, database: db, balance: measuring)
            if f == 0 {
                let side = sc.measured == .hero ? run.combat!.hero : run.combat!.enemySide
                out.parameters.atk = Milli.toDouble(side.stats.atkMilli)
                out.parameters.critDmg = Milli.toDouble(side.stats.critDmgMilli)
                out.parameters.speed = Milli.toDouble(side.stats.speedMilli)
                out.parameters.dice = sc.measured == .hero ? sc.dice.count : run.combat!.enemy.dice.count
                out.parameters.rites = sc.rites
            }
            let (events, _) = try play(run, rounds: measureRounds, database: db, balance: measuring)
            out.fights += 1
            var total = 0, normal = 0, echo = 0, inRound = false
            for e in events {
                switch e {
                case .roundStarted: inRound = true; total = 0; normal = 0; echo = 0
                case .strike(let t) where inRound && t.attacker == sc.measured:
                    if t.kind == .normal {
                        normal += t.rounded
                        if f == 0 && out.parameters.hit == 0 {
                            out.parameters.hit = t.hitChance; out.parameters.crit = t.critChance; out.parameters.def = t.def
                        } else if out.parameters.hit != t.hitChance || out.parameters.crit != t.critChance || out.parameters.def != t.def {
                            out.hitParamsVary = true
                        }
                    }
                    if t.kind == .echo { echo += t.rounded; out.echoes += 1 }
                    if t.kind == .normal || t.kind == .echo { total += t.rounded }
                case .roundEnded:
                    out.round.add(Double(total)); out.normal.add(Double(normal)); out.echoPerRound.add(Double(echo))
                    out.rounds += 1; inRound = false
                default: break
                }
            }
        }
        return out
    }

    public struct FightSeries: Sendable {
        public let scenario: Scenario
        public var wins = Proportion()
        public var rounds = Mean()
        /// Rounds of the won fights.
        public var roundsWon = Mean()
        /// (HP at the start − HP at the end) / max HP; a defeat counts its whole start HP.
        public var hpLoss = Mean()
        public var hpLossWon = Mean()
        public var potions = Mean()
        public var longFights = Proportion()
        public var suddenDeath = Proportion()
        public var roundsHistogram: [Int: Int] = [:]
    }

    /// The fight series of one scenario: `n` complete fights with the loaded configuration.
    public static func fights(_ index: Int, n: Int, database db: ContentDatabase, balance: BalanceConfig) throws -> FightSeries {
        let sc = scenarios[index]
        var out = FightSeries(scenario: sc)
        let boss = sc.encounter == .boss
        let sdStart = boss ? balance.suddenDeath.bossStartRound : balance.suddenDeath.startRound
        for f in 0..<n {
            let run = try start(sc, seed: seed(scenario: index, fight: f) &+ 0x8000_0000, measurement: false, database: db, balance: balance)
            let (_, final) = try play(run, database: db, balance: balance)
            guard case .ended(let outcome) = final.combat!.cursor else { continue }
            let rounds = final.combat!.round, maxHP = run.combat!.hero.stats.maxHP
            let won = outcome == .victory
            let loss = Double(run.hero.hp - final.hero.hp) / Double(maxHP)
            out.wins.add(won)
            out.rounds.add(Double(rounds)); out.hpLoss.add(loss)
            if won { out.roundsWon.add(Double(rounds)); out.hpLossWon.add(loss) }
            out.potions.add(Double(run.hero.potionCharges - final.hero.potionCharges))
            out.longFights.add(rounds > (boss ? balance.suddenDeath.bossStartRound : balance.suddenDeath.startRound))
            out.suddenDeath.add(balance.suddenDeath.enabled && rounds >= sdStart)
            out.roundsHistogram[rounds, default: 0] += 1
        }
        return out
    }

    // MARK: SIM-04

    public struct Variant: Sendable {
        public let name: String
        public let enabled: Bool
        public let start: Int
        public let bossStart: Int
    }

    /// Off, then the start rounds 10/18, 12/20 (current, O-3 provisional decision) and 14/22.
    public static func variants(_ balance: BalanceConfig) -> [Variant] {
        let s = balance.suddenDeath.startRound, b = balance.suddenDeath.bossStartRound
        return [Variant(name: "uit", enabled: false, start: s, bossStart: b),
                Variant(name: "\(s - 2)/\(b - 2)", enabled: true, start: s - 2, bossStart: b - 2),
                Variant(name: "\(s)/\(b) (huidig)", enabled: true, start: s, bossStart: b),
                Variant(name: "\(s + 2)/\(b + 2)", enabled: true, start: s + 2, bossStart: b + 2)]
    }

    public static func balance(_ base: BalanceConfig, _ v: Variant) throws -> BalanceConfig {
        try suddenDeath(base, enabled: v.enabled, start: v.start, bossStart: v.bossStart)
    }

    /// One fight of SIM-04.
    public struct Fight: Sendable, Equatable {
        public var won: Bool
        public var rounds: Int
        public var hpLoss: Double
    }

    /// Per cell and variant.
    public struct CellResult: Sendable {
        public let profile: RulesetProfile
        public let number: Int
        public let row: String, layer: String, opponent: String
        public let boss: Bool
        /// Per variant (in `variants` order), per repetition.
        public var fights: [[Fight]]
    }

    public static func sim04Seed(rep: Int, cell: Int) -> UInt64 { 0x5104_0000_0000 &+ UInt64(rep) << 16 &+ UInt64(cell) }

    /// Plays every INT-05 cell of `profile` `reps` times with every variant (same seeds for all variants).
    public static func sim04(profile: RulesetProfile, reps: Int, database db: ContentDatabase, balance: BalanceConfig) throws -> [CellResult] {
        let vs = variants(balance)
        let configs = try vs.map { try Self.balance(balance, $0) }
        var out: [CellResult] = []
        for rep in 0..<reps {
            let cells = try GoldenMatrix.cells(profile: profile, database: db, balance: balance, seed: { sim04Seed(rep: rep, cell: $0) })
            for (c, cell) in cells.enumerated() {
                if rep == 0 {
                    let parts = cell.name.split(separator: " ").map(String.init)
                    out.append(CellResult(profile: profile, number: cell.number, row: parts[1], layer: parts[2], opponent: parts[3],
                                          boss: GoldenMatrix.opponents.first { $0.name == parts[3] }!.boss,
                                          fights: Array(repeating: [], count: vs.count)))
                }
                for (v, config) in configs.enumerated() {
                    let (_, final) = try play(cell.start, database: db, balance: config)
                    guard case .ended(let outcome) = final.combat!.cursor else { continue }
                    let maxHP = cell.start.combat!.hero.stats.maxHP
                    out[c].fights[v].append(Fight(won: outcome == .victory, rounds: final.combat!.round,
                                                  hpLoss: Double(cell.start.hero.hp - final.hero.hp) / Double(maxHP)))
                }
            }
        }
        return out
    }
}
