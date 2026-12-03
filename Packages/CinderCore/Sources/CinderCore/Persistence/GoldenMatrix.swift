import Foundation

// INT-05, the combination matrix (Fase 4 step 9.5, PHASE4_PLAN §6.2, F4-79): 5 Slagrijen × 6 build layers × 7 opponents
// × 2 profiles = 420 fights, every one played with the real rules in audit mode (PT-08 after every event).
//
// The golden file `int05_matrix.json` holds the outcome of every cell that does not touch an open design question, and
// lists the cells that do, with the reason (user decision 3, step 9.5): a cell whose fight takes a path of O-6(e)
// (Laatste Wake against effect damage, issue 8) or O-6(g) (`onKill` of dice after a kill without a slot, issue 9) is
// only checked on its invariants, so its outcome never freezes an undecided interpretation. Same protection as
// step 9.5a: made with `cinder-tool make-golden`, a changed content or balance hash is reported, regenerating needs
// `--force` and a reasoned DECISION_LOG entry.

public enum GoldenMatrix {
    public static let fileName = "int05_matrix.json"
    /// Seeds of the cells: `seedBase + cell number` (fixed order, see `cells`).
    public static let seedBase: UInt64 = 0x1205_0000

    public struct Row: Sendable { public let name: String; public let dice: [ContentID]; public let coreDice: [ContentID] }
    public struct Layer: Sendable { public let name: String }
    public struct Opponent: Sendable { public let name: String; public let id: ContentID; public let boss: Bool }

    /// Slagrijen (PHASE4_PLAN §6.2). The Tweelingsteen is expansion content: in `core` it is not loaded, so that row
    /// falls back to the starting die of CORE (F4-79).
    public static let rows: [Row] = [
        Row(name: "bone×3", dice: ["die.bone", "die.bone", "die.bone"], coreDice: ["die.bone", "die.bone", "die.bone"]),
        Row(name: "broken+crown+mirror", dice: ["die.broken", "die.crown", "die.mirror"], coreDice: ["die.broken", "die.crown", "die.mirror"]),
        Row(name: "blessed+gold+blood", dice: ["die.blessed", "die.gold", "die.blood"], coreDice: ["die.blessed", "die.gold", "die.blood"]),
        Row(name: "twin", dice: ["die.twin"], coreDice: ["die.bone"]),
        Row(name: "vuist", dice: [], coreDice: []),
    ]
    public static let layers = ["none", "blessings", "relics", "gear", "pet", "all"].map(Layer.init)
    public static let opponents: [Opponent] = [
        Opponent(name: "ash_wraith", id: "enemy.ash_wraith", boss: false),
        Opponent(name: "chain_knight", id: "enemy.chain_knight", boss: false),
        Opponent(name: "grave_crawler", id: "enemy.grave_crawler", boss: false),
        Opponent(name: "mourning_wolf", id: "enemy.mourning_wolf", boss: false),
        Opponent(name: "pale_toll", id: "boss.pale_toll", boss: true),
        Opponent(name: "mother_of_chains", id: "boss.mother_of_chains", boss: true),
        Opponent(name: "extinguished_star", id: "boss.extinguished_star", boss: true),
    ]
    public static let profiles: [RulesetProfile] = [.core, .expanded]

    public static let blessings: [ContentID] = ["bless.sun", "bless.anvil", "bless.pairs", "bless.ember"]
    public static let relics: [ContentID] = ["relic.splinter_one", "relic.thorn_seal", "relic.last_stand", "relic.mourning_crown"]
    /// One weapon slot: Bijl, Dolk, Hamer (gear bases) and Kroonzwaard, chosen by the row (row index mod 4).
    public static let weapons: [ContentID] = ["gearBase.axe", "gearBase.dagger", "gearBase.hammer", "gear.weapon.toll_crown_sword"]
    /// One pet: Askraai or Grafhond, chosen by the opponent (opponent index mod 2).
    public static let pets: [ContentID] = ["pet.ash_raven", "pet.grave_hound"]
    /// Normal enemies on floor 5, bosses on floor 10 against a hero with the run gains of nine floors (as `midRunHero`).
    public static let normalFloor = 5, bossFloor = 10
    public static let bossRunGains: [String: Int] = ["atk": 8000, "maxHP": 200_000, "def": 4000, "speed": 50]

    public struct Cell: Sendable {
        public let number: Int
        public let name: String
        public let profile: RulesetProfile
        public let start: RunState
    }

    /// The cells of one profile, in a fixed order (row, layer, opponent); numbers continue over the profiles.
    /// `seed` replaces the seed of a cell (by cell number) for other uses of the same recipe (the simulator's SIM-04,
    /// F4-87); the golden matrix always uses the default `seedBase + number`.
    public static func cells(profile: RulesetProfile, database db: ContentDatabase, balance: BalanceConfig,
                             seed: ((Int) -> UInt64)? = nil) throws -> [Cell] {
        let offset = (profiles.firstIndex(of: profile) ?? 0) * rows.count * layers.count * opponents.count
        let factory = EnemyFactory(database: db, balance: balance)
        var out: [Cell] = []
        for (r, row) in rows.enumerated() {
            for layer in layers {
                for (o, opponent) in opponents.enumerated() {
                    let number = offset + out.count
                    let full = layer.name == "all"
                    var meta = MetaLoadout.empty
                    if full || layer.name == "relics" { meta.relics = relics.map { RelicLoadoutEntry(defID: $0, stars: 1) } }
                    if full || layer.name == "pet" { meta.pet = .init(defID: pets[o % pets.count], level: 1) }
                    var run = try RunFactory.newRun(runID: SaveFixtures.runID, seed: RunSeed(seed?(number) ?? seedBase &+ UInt64(number)),
                                                    ruleset: profile == .core ? .core : .expanded, stage: "stage.gravefields",
                                                    meta: meta, database: db, balance: balance)
                    run.floor = opponent.boss ? bossFloor : normalFloor
                    if opponent.boss { run.hero.statGainsMilli = bossRunGains }
                    if full || layer.name == "blessings" { run.hero.blessings = blessings }
                    if full || layer.name == "gear" {
                        run.hero.gear["weapon"] = GearInstance(defID: weapons[r % weapons.count], rarity: .common)
                    }
                    let dice = profile == .core ? row.coreDice : row.dice
                    let slots = run.hero.dice.indices.filter { run.hero.dice[$0].location.area == .row }
                        .sorted { run.hero.dice[$0].location.index < run.hero.dice[$1].location.index }
                    for (n, i) in slots.enumerated() {
                        if n < dice.count { run.hero.dice[i].defID = dice[n] } else { run.hero.dice[i].location = .reserve(n) }
                    }
                    run.hero.hp = StatModifierStack(database: db, balance: balance).hero(run).combatStats.maxHP
                    try factory.start(&run, enemy: opponent.id, encounter: opponent.boss ? .boss : .normal)
                    out.append(Cell(number: number, name: "\(profile.rawValue) \(row.name) \(layer.name) \(opponent.name)",
                                    profile: profile, start: run))
                }
            }
        }
        return out
    }

    /// Plays a cell to the end with automatic choices, in audit mode, without saving.
    public static func play(_ run: RunState, database: ContentDatabase, balance: BalanceConfig) throws -> (events: [CombatEvent], final: RunState) {
        var s = try CombatSession(run: run, rules: CombatEngine(audit: true),
                                  context: CombatContext(database: database, balance: balance, ruleset: run.ruleset))
        var events: [CombatEvent] = []
        while !s.isEnded {
            if s.pendingDecision != nil {
                events += try s.decide(s.automaticChoice(threshold: balance.combat.decisionHPThreshold) ?? "")
            } else {
                events += try s.step()
            }
        }
        return (events, s.run)
    }

    // MARK: Open design questions

    /// Why a played cell may not get a golden outcome, or nil. Conservative: any trace of the path counts.
    /// - O-6(g): the enemy was killed by an Echo, a counter or direct/pet damage of the hero while a die of the hero
    ///   has an `onKill` effect (which dice pay is the open question).
    /// - O-6(e): the hero lost while Laatste Wake was still unused, and the killing damage was not a strike, Echo or
    ///   counter of the enemy (effect, direct or status damage: whether Laatste Wake saves there is the open question).
    public static func openQuestions(start: RunState, events: [CombatEvent], final: RunState, database: ContentDatabase) -> [String] {
        guard case .ended(let outcome) = final.combat?.cursor else { return ["not ended"] }
        var out: [String] = []
        if outcome == .victory {
            let onKillDice = start.hero.dice.filter { $0.location.area == .row }
                .filter { database[$0.defID]?.effects.contains { $0.trigger == "onKill" } ?? false }.map(\.defID.rawValue)
            let killer = events.reversed().lazy.compactMap { e -> StrikeTrace? in
                if case .strike(let t) = e, t.attacker == .hero, t.killed { return t }
                return nil
            }.first
            if !onKillDice.isEmpty, let k = killer, k.kind != .normal {
                out.append("O-6(g): kill by \(k.kind.rawValue) with onKill dice \(onKillDice.sorted())")
            }
        }
        if outcome == .defeat, start.metaSnapshot.relics.contains(where: { $0.defID == "relic.last_stand" }),
           final.counters.resources.lastWakeUsed == start.counters.resources.lastWakeUsed {
            var lethal = "unknown damage"
            for e in events.reversed() {
                if case .strike(let t) = e, t.attacker == .enemy, t.hpDamage > 0 { lethal = t.kind == .direct ? "direct damage" : ""; break }
                if case .statusTick(let tick) = e, tick.side == .hero, tick.damage > 0 { lethal = "status \(tick.status)"; break }
            }
            if !lethal.isEmpty { out.append("O-6(e): hero lost to \(lethal) with Laatste Wake unused") }
        }
        return out
    }

    // MARK: The golden file

    public struct Outcome: Codable, Equatable, Sendable {
        public var cell: Int
        public var name: String
        public var seed: String
        public var outcome: String
        public var rounds: Int
        public var heroHP: Int
        public var enemyHP: Int
        public var events: Int
        public var eventsSHA256: String
        /// SHA-256 of the canonical JSON of the run at the end of the fight.
        public var finalSHA256: String
    }

    public struct Excluded: Codable, Equatable, Sendable {
        public var cell: Int
        public var name: String
        public var reasons: [String]
    }

    public struct Hashes: Codable, Equatable, Sendable {
        public var profile: String
        public var contentHash: String
        public var balanceHash: String
    }

    public struct File: Codable, Equatable, Sendable {
        public var kind: String
        public var cells: Int
        public var hashes: [Hashes]
        public var golden: [Outcome]
        public var excluded: [Excluded]
    }

    public static func outcome(_ cell: Cell, events: [CombatEvent], final: RunState) throws -> Outcome {
        let c = final.combat!
        guard case .ended(let o) = c.cursor else { throw GoldenRecords.RecordError.notEnded }
        return Outcome(cell: cell.number, name: cell.name, seed: cell.start.seed.code, outcome: o.rawValue, rounds: c.round,
                       heroHP: final.hero.hp, enemyHP: c.enemy.hp, events: events.count,
                       eventsSHA256: GoldenRecords.sha(JSONValue.array(try events.map { try JSONValue.encode($0) }).canonicalData()),
                       finalSHA256: GoldenRecords.sha(try JSONValue.encode(final).canonicalData()))
    }

    /// Plays all 420 cells (each profile with its own content and balance) and makes the record.
    public static func make() throws -> File {
        var hashes: [Hashes] = [], golden: [Outcome] = [], excluded: [Excluded] = []
        var count = 0
        for profile in profiles {
            let db = try PackLoader.load(profile: profile).database
            let balance = try BalanceConfig.load(profile: profile)
            hashes.append(Hashes(profile: profile.rawValue, contentHash: db.contentHash, balanceHash: balance.hash))
            for cell in try cells(profile: profile, database: db, balance: balance) {
                count += 1
                let (events, final) = try play(cell.start, database: db, balance: balance)
                let reasons = openQuestions(start: cell.start, events: events, final: final, database: db)
                if reasons.isEmpty {
                    golden.append(try outcome(cell, events: events, final: final))
                } else {
                    excluded.append(Excluded(cell: cell.number, name: cell.name, reasons: reasons))
                }
            }
        }
        return File(kind: "int05_matrix", cells: count, hashes: hashes, golden: golden, excluded: excluded)
    }

    /// The differences between a committed matrix and a fresh one; a changed hash first and on its own (R-6).
    public static func compare(committed: File, fresh: File) -> [String] {
        if committed.hashes != fresh.hashes {
            let pairs = zip(committed.hashes, fresh.hashes).map { "\($0.profile): content \($0.contentHash.prefix(12)) → \($1.contentHash.prefix(12)), balance \($0.balanceHash.prefix(12)) → \($1.balanceHash.prefix(12))" }
            return ["int05_matrix: content or balance changed since the golden file was made (\(pairs.joined(separator: "; "))); regenerate deliberately with `cinder-tool make-golden --force` and register the reason in DECISION_LOG"]
        }
        var out: [String] = []
        if committed.cells != fresh.cells { out.append("int05_matrix: \(committed.cells) cells ≠ \(fresh.cells)") }
        if committed.excluded != fresh.excluded {
            let a = Set(committed.excluded.map(\.cell)), b = Set(fresh.excluded.map(\.cell))
            out.append("int05_matrix: excluded cells changed (only committed \(a.subtracting(b).sorted()), only fresh \(b.subtracting(a).sorted()))")
        }
        let fresh = Dictionary(uniqueKeysWithValues: fresh.golden.map { ($0.cell, $0) })
        for o in committed.golden {
            guard let f = fresh[o.cell] else { out.append("\(o.name): no fresh outcome"); continue }
            if f != o { out.append("\(o.name): \(o.outcome)/\(o.rounds) rounds/\(o.eventsSHA256.prefix(12)) ≠ \(f.outcome)/\(f.rounds) rounds/\(f.eventsSHA256.prefix(12))") }
        }
        return out
    }

    public static func data(_ file: File) throws -> Data { try JSONValue.encode(file).canonicalData() }
    public static func parse(_ data: Data) throws -> File { try JSONValue.parse(data).decode(File.self) }
}
