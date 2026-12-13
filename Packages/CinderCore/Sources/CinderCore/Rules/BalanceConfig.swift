import Foundation

/// All balance numbers (BALANCING v1.0), loaded from `Content/Balance/balance.json` plus a profile overlay
/// (`balance.<profile>.json`). Code reads numbers only from here (TECH §8, P6). Keys starting with `_` are comments.
///
/// Loading is strict: an unknown key or a missing key is an error, so a typo in the JSON can never silently fall
/// back to a default (UT-CFG-01).
public struct BalanceConfig: Codable, Equatable, Sendable {
    public struct Hero: Codable, Equatable, Sendable {
        public var maxHP: Int, atk: Int, speed: Double, critRate: Double, critDmg: Double, def: Int, accuracy: Int
        public var evasion: Double, lifesteal: Double, regen: Int, counter: Double, killRecovery: Double
        public var potionCharges: Int, potionCapacity: Int, emberStart: Int, emberMax: Int, engravingTokens: Int
    }
    public struct Caps: Codable, Equatable, Sendable {
        public var critRate: Double, critDmg: Double, evasion: Double, lifesteal: Double, counter: Double
        public var killRecovery: Double, speedMin: Double, speedMax: Double, healPerRoundPct: Double, multCap: Double
        public var potionCapacityMin: Int, potionCapacityMax: Int, emberMax: Int, engravingTokensMax: Int
        public var combatSlotsMax: Int, beaconsMax: Int, shadowsOnBoardMax: Int, shadowsTotalMax: Int
        public var wayRiteChargesMax: Int, wayRiteChargesMaxWithRelic: Int, soulMax: Int, wildcardsEvaluatedMax: Int
        public var echoPerRound: Int, engravingsPerDie: Int, faceValueMin: Int, faceValueMax: Int, enemyDiceMin: Int
        public var relicShieldCarryPct: Double
        /// Lower bounds of stats without a cap pair (BALANCING §2, column Min).
        public var statFloors: [String: Double]
    }
    public struct Structure: Codable, Equatable, Sendable {
        public var boardSize: Int, floorsPerStage: Int, shopEveryNFloors: Int, combatSlotsStart: Int
        public var combatSlotGrowthFloors: [Int], reserveSlots: Int, pathSlots: Int, blessingChoiceCount: Int
        public var sideTileRefreshPct: Double, shadowsFromFloor: Int
        /// Starting Slagrij when no Erfstenen are equipped (GAME_DESIGN §5.6).
        public var startingDice: [String]
        /// Path dice when the run has no Padstenen (core, no X1; F3-4): virtual dice for the movement roll.
        public var defaultPathDice: [String]
    }
    public enum Rounding: String, Codable, Sendable { case halfAwayFromZero }
    public struct Combat: Codable, Equatable, Sendable {
        public var strikeDivisor: Double, baseHitChance: Double, hitChanceMin: Double, hitChanceMax: Double
        public var defFloorPct: Double, minDamageIfValuePositive: Int, rounding: Rounding, decisionHPThreshold: Double
        public var potionHealPct: Double, gateHealPct: Double, shieldFaceMultiplier: Double
        public var echoMultiplierEchoDie: Double, fistValue: Int
    }
    /// O-3: open balance question, decided with SIM-04. Fully configurable until then.
    public struct SuddenDeath: Codable, Equatable, Sendable {
        /// F4-11: the factor grows linearly, 1 + stepPct × (round − startRound + 1).
        public enum Mode: String, Codable, Sendable { case linear }
        public var enabled: Bool, mode: Mode, startRound: Int, bossStartRound: Int, stepPct: Double
    }
    /// Crit of normal enemies (D20, F4-25); bosses use `scaling.boss.critRate`.
    public struct Enemy: Codable, Equatable, Sendable {
        public var critRate: Double, critDmg: Double
    }
    public struct Statuses: Codable, Equatable, Sendable {
        public struct Scorch: Codable, Equatable, Sendable { public var damage: Int, rounds: Int, maxStacks: Int }
        public struct CurseSlow: Codable, Equatable, Sendable { public var speed: Double }
        public struct Burn: Codable, Equatable, Sendable { public var base: Int, atkPct: Double, rounds: Int, maxStacks: Int }
        public struct Chain: Codable, Equatable, Sendable { public var maxCarryPctOfTargetHP: Double }
        public struct Shadow: Codable, Equatable, Sendable { public var def: Int, rounds: Int, maxStacks: Int }
        /// Fase 6 (F6-2): the hero's `keen` status gives this Crit Rate for one whole fight.
        public struct Keen: Codable, Equatable, Sendable { public var critRate: Double }
        public var scorch: Scorch, curseSlow: CurseSlow, burn: Burn, chain: Chain, shadow: Shadow, keen: Keen
    }
    public struct StatStep: Codable, Equatable, Sendable {
        public var perFloorPerSource: Int
        public var amounts: [String: Double]
    }
    public struct Gear: Codable, Equatable, Sendable {
        public var base: [String: Double]
        public var archetypeStrong: Double, archetypeWeak: Double, archetypeHPEvaStrong: Double, archetypeHPEvaWeak: Double
        public var growthPerFloor: Double, stageFactorExponent: Double
    }
    public struct RarityTable: Codable, Equatable, Sendable {
        public var statMult: [String: Double], bonusLines: [String: Int], priceMult: [String: Double]
        public var relicStarMult: [Double]
    }
    public struct Scaling: Codable, Equatable, Sendable {
        public struct Boss: Codable, Equatable, Sendable {
            public var hpMultiplier: Double, atkMultiplier: Double, critRate: Double, shadowHPBonus: Double
            public var shadowATKBonus: Double, phase2AtHPPct: Double, phase3AtHPPct: Double, phase3ATKBonus: Double
            public var phase3FromAscension: Int
        }
        /// Schaduwwacht (CATALOG §3.1, F4-61): built from the Stage pool average.
        public struct Shadow: Codable, Equatable, Sendable {
            public var statMult: Double, defAdd: Int, evasion: Double, speed: Double, die: String, dice: Int
        }
        /// De Dief (CATALOG §3.1, F5-82, F5-92 T1): built from the Stage pool average like the Schaduwwacht, but with an
        /// absolute Def and its own traits (`trait.flee`); `enemy.thief` stays a stub and is in no Stage pool. The
        /// `EnemyFactory` uses this from step 5.6-6.
        public struct Thief: Codable, Equatable, Sendable {
            public var statMult: Double, def: Int, evasion: Double, speed: Double, die: String, dice: Int, traits: [String]
        }
        /// Kampioen (CATALOG §3.1, F4-61): a Stage enemy, stronger, with one die more.
        public struct Champion: Codable, Equatable, Sendable { public var statMult: Double, extraDice: Int }
        /// The fixed base of a Stage for the Schaduwwacht, the Dief and the boss (F5-134, issue #19): HP, ATK and Def
        /// that used to be the average of the Stage pool, so tuning one enemy no longer moves the special encounters.
        public struct StageBase: Codable, Equatable, Sendable { public var hp: Double, atk: Double, def: Double }
        public var stageFactor: [Double], enemyHPPerFloor: Double, enemyATKPerFloor: Double
        public var enemyATKStageExponent: Double, enemyDefFloorStep: Int, enemyDefPerStage: Int, traitPerFloor: Double
        /// Group fights (F6-8; user 2026-12-13: "soms meer dan 1 vijand ... maar ook betere rewards"): from `fromFloor` a
        /// normal fight on a Bloedpad is a group with chance `chance`; from `threeFromFloor` a group is three with chance
        /// `threeChance`, else two. The enemies behind the front strike the hero every round with `flankAtkMult` × ATK.
        /// Reward: gold × `goldMult[size − 2]`, gear chance `gearChance` (at least `minGearRarity`), die chance `dieChance`.
        public struct Group: Codable, Equatable, Sendable {
            public var fromFloor: Int, chance: Double, threeFromFloor: Int, threeChance: Double, flankAtkMult: Double
            public var goldMult: [Double], gearChance: Double, dieChance: Double, minGearRarity: String
        }
        public var eliteStatMult: Double, shadow: Shadow, thief: Thief, champion: Champion, boss: Boss, group: Group
        /// Per Stage ID (F5-134); every ready stage needs one (CV-22).
        public var stageBase: [String: StageBase]
    }
    public struct Drops: Codable, Equatable, Sendable {
        public struct RarityRow: Codable, Equatable, Sendable {
            public var fromFloor: Int, common: Double, uncommon: Double, rare: Double, legendary: Double
        }
        public var normalGoldBase: Int, normalGoldPerFloor: Int, shadowGoldMult: Double, eliteGoldMult: Double
        public var bossGoldPerStage: Int, normalGearChance: Double, normalDieChance: Double
        public var shadowGearChance: Double, shadowDieChance: Double, rarityByFloor: [RarityRow]
    }
    public struct Economy: Codable, Equatable, Sendable {
        public var diePrice: [String: Int], gearPrice: [Int], potionChargePrice: Int, engravingBase: Int
        public var engravingGrowth: Double, shopRerollBase: Int, shopRerollStep: Int, inflationPerPurchase: Double
        public var nightMarketMult: Double, meltGold: Int, beaconGoldPerPass: Int, goldFromTriggersPerFloor: Int
        public var gateLandGold: Int
    }
    public struct TileWeights: Codable, Equatable, Sendable {
        public var core: [String: Double], expanded: [String: Double], eliteCampFromFloor: Int
    }
    public struct Settlement: Codable, Equatable, Sendable {
        public var embersPerFloor: Int, duelEmbers: Int, eliteEmbers: Int, cursedShrineShards: Int
        public var bossEmbersPerStage: Int, bossShardsPerStage: Int, shadowShards: Int, firstWinEmbers: Int
        public var firstWinShards: Int, ascensionBonusPerLevel: Double
    }
    public struct Meta: Codable, Equatable, Sendable {
        public var trainingBase: Int, trainingGrowth: Double, trainingLevels: Int, trainingPerLevel: [String: Double]
        /// Trained stats whose per-level value is relative (+2 % ATK); the others are flat (+0,5 Def) (F4-50).
        public var trainingRelative: [String]
        public var forgeTypeChange: Int, heirloomEngraveBase: Int, heirloomEngraveGrowth: Double, heirloomEngravesMax: Int
        public var heirloomSlots: Int, petLevelBase: Int, petLevelGrowth: Double, petLevelMax: Int
        public var appraiserShards: Int, appraiserChoices: Int, relicSlots: Int
    }
    public struct Budgets: Codable, Equatable, Sendable {
        public var statGainPerFloor: Int, emberGainPerFloor: Int, recursionDepth: Int, lastWakePerRun: Int
        public var goldenDiePerCombat: Int
    }
    public struct Resonance: Codable, Equatable, Sendable {
        public var thresholds: [Int]
        public var combo: [String: Double], crit: [String: Double], sustain: [String: Double]
        public var risk: [String: Double], dice: [String: Double], element: [String: Double]
    }

    public private(set) var hero: Hero
    public private(set) var caps: Caps
    public private(set) var structure: Structure
    public private(set) var combat: Combat
    public private(set) var suddenDeath: SuddenDeath
    public private(set) var enemy: Enemy
    public private(set) var statuses: Statuses
    public private(set) var statStep: StatStep
    public private(set) var gear: Gear
    public private(set) var rarity: RarityTable
    public private(set) var scaling: Scaling
    public private(set) var drops: Drops
    public private(set) var economy: Economy
    public private(set) var tileWeights: TileWeights
    public private(set) var settlement: Settlement
    public private(set) var meta: Meta
    public private(set) var budgets: Budgets
    public private(set) var resonance: Resonance

    // The sections are read-only outside this type (issue 23): a configuration only comes from `decode` (a file) or
    // `with` (a variant), so its fields, `source` (read by `@`-references in content) and `hash` always agree.

    /// SHA-256 of the merged JSON (comments excluded); goes into every simulation report (TECH §8).
    public private(set) var hash: String = ""
    /// The merged JSON the config was decoded from, for reports (`value(at:)`).
    public private(set) var source: JSONValue = .null

    private enum CodingKeys: String, CodingKey {
        case hero, caps, structure, combat, suddenDeath, enemy, statuses, statStep, gear, rarity, scaling, drops, economy
        case tileWeights, settlement, meta, budgets, resonance
    }
}

public enum BalanceConfigError: Error, Equatable, CustomStringConvertible {
    case missingFile(String)
    case invalidJSON(String, String)
    case unknownKeys([String])
    case missingKeys([String])
    case decoding(String)
    case invalidValue(String)

    public var description: String {
        switch self {
        case .missingFile(let f): return "balance file missing: \(f)"
        case .invalidJSON(let f, let e): return "invalid JSON in \(f): \(e)"
        case .unknownKeys(let k): return "unknown balance keys: \(k.joined(separator: ", "))"
        case .missingKeys(let k): return "missing balance keys: \(k.joined(separator: ", "))"
        case .decoding(let e): return "balance decoding failed: \(e)"
        case .invalidValue(let e): return "invalid balance value: \(e)"
        }
    }
}

extension BalanceConfig {
    public static var bundledURL: URL {
        get throws {
            guard let url = Bundle.module.url(forResource: "Balance", withExtension: nil) else {
                throw BalanceConfigError.missingFile("Bundle.module/Balance")
            }
            return url
        }
    }

    /// Overlay chain per profile: core = base; expanded = base + expanded; lab = base + expanded + lab.
    static func overlays(for profile: RulesetProfile) -> [String] {
        switch profile {
        case .core: []
        case .expanded: ["expanded"]
        case .lab: ["expanded", "lab"]
        }
    }

    public static func load(profile: RulesetProfile, from directory: URL? = nil) throws -> BalanceConfig {
        let dir = try directory ?? bundledURL
        var merged = try read(dir.appendingPathComponent("balance.json"))
        for name in overlays(for: profile) {
            let url = dir.appendingPathComponent("balance.\(name).json")
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            merged = merge(merged, try read(url))
        }
        return try decode(merged)
    }

    /// Strictly decodes a merged balance JSON.
    public static func decode(_ json: JSONValue) throws -> BalanceConfig {
        let clean = stripComments(json)
        var config: BalanceConfig
        do { config = try clean.decode(BalanceConfig.self) } catch {
            throw BalanceConfigError.decoding(RecordParser.describe(error))
        }
        // Strictness: the keys of the file must equal the keys of the typed config.
        let roundTrip = try JSONValue.encode(config)
        let fileKeys = keyPaths(clean), typedKeys = keyPaths(roundTrip)
        let unknown = fileKeys.subtracting(typedKeys).sorted()
        if !unknown.isEmpty { throw BalanceConfigError.unknownKeys(unknown) }
        let missing = typedKeys.subtracting(fileKeys).sorted()
        if !missing.isEmpty { throw BalanceConfigError.missingKeys(missing) }
        try config.checkInvariants()
        config.source = clean
        config.hash = SHA256.hex(clean.canonicalString())
        return config
    }

    /// The tunable sections of a configuration, writable, for variants (`with`, issue 23).
    public struct Sections: Equatable, Sendable {
        public var hero: Hero
        public var caps: Caps
        public var structure: Structure
        public var combat: Combat
        public var suddenDeath: SuddenDeath
        public var enemy: Enemy
        public var statuses: Statuses
        public var statStep: StatStep
        public var gear: Gear
        public var rarity: RarityTable
        public var scaling: Scaling
        public var drops: Drops
        public var economy: Economy
        public var tileWeights: TileWeights
        public var settlement: Settlement
        public var meta: Meta
        public var budgets: Budgets
        public var resonance: Resonance
    }

    public var sections: Sections { Sections(hero: hero, caps: caps, structure: structure, combat: combat, suddenDeath: suddenDeath, enemy: enemy, statuses: statuses, statStep: statStep, gear: gear, rarity: rarity, scaling: scaling, drops: drops, economy: economy, tileWeights: tileWeights, settlement: settlement, meta: meta, budgets: budgets, resonance: resonance) }

    /// A variant in memory (simulations, tests): `try balance.with { $0.suddenDeath.enabled = false }`. The edit is
    /// typed (field names are checked by the compiler, no string paths). Every changed section replaces its part of
    /// the source JSON, and the result goes through `decode` again: strict keys, `checkInvariants()`, a new `source`
    /// for the `@`-references of the content and a new `hash`. Unchanged sections keep their JSON, so an empty edit
    /// gives the same configuration and hash. Content is not validated again (that needs the database).
    public func with(_ edit: (inout Sections) throws -> Void) throws -> BalanceConfig {
        let before = sections
        var edited = before
        try edit(&edited)
        guard case .object(var json) = source else { throw BalanceConfigError.invalidValue("no source to derive a variant from") }
        func put<T: Encodable & Equatable>(_ key: String, _ old: T, _ new: T) throws {
            if old != new { json[key] = try JSONValue.encode(new) }
        }
        try put("hero", before.hero, edited.hero)
        try put("caps", before.caps, edited.caps)
        try put("structure", before.structure, edited.structure)
        try put("combat", before.combat, edited.combat)
        try put("suddenDeath", before.suddenDeath, edited.suddenDeath)
        try put("enemy", before.enemy, edited.enemy)
        try put("statuses", before.statuses, edited.statuses)
        try put("statStep", before.statStep, edited.statStep)
        try put("gear", before.gear, edited.gear)
        try put("rarity", before.rarity, edited.rarity)
        try put("scaling", before.scaling, edited.scaling)
        try put("drops", before.drops, edited.drops)
        try put("economy", before.economy, edited.economy)
        try put("tileWeights", before.tileWeights, edited.tileWeights)
        try put("settlement", before.settlement, edited.settlement)
        try put("meta", before.meta, edited.meta)
        try put("budgets", before.budgets, edited.budgets)
        try put("resonance", before.resonance, edited.resonance)
        return try BalanceConfig.decode(.object(json))
    }

    /// Value at a dotted key, e.g. `caps.critRate` (BALANCING keys in reports).
    public func value(at path: String) -> JSONValue? {
        var current: JSONValue? = source
        for part in path.split(separator: ".") { current = current?[String(part)] }
        return current
    }

    func checkInvariants() throws {
        func require(_ ok: Bool, _ message: String) throws { if !ok { throw BalanceConfigError.invalidValue(message) } }
        try require(scaling.stageFactor.count == 4, "scaling.stageFactor needs 4 stages")
        try require(caps.multCap >= 1, "caps.multCap must be ≥ 1")
        try require(structure.combatSlotsStart + structure.combatSlotGrowthFloors.count <= caps.combatSlotsMax,
                    "slot growth exceeds caps.combatSlotsMax")
        try require(combat.hitChanceMin <= combat.hitChanceMax, "hit chance bounds")
        for p in [caps.critRate, caps.evasion, caps.lifesteal, caps.counter, caps.killRecovery, caps.healPerRoundPct, combat.defFloorPct] {
            try require((0...1).contains(p), "percentages must be within 0–1")
        }
        for row in drops.rarityByFloor {
            let sum = row.common + row.uncommon + row.rare + row.legendary
            try require(abs(sum - 1) < 1e-9, "drops.rarityByFloor from floor \(row.fromFloor) sums to \(sum)")
        }
        try require(caps.critDmg >= hero.critDmg && caps.critRate >= hero.critRate, "hero base above a cap")
        try require((0...caps.critRate).contains(enemy.critRate) && (0...caps.critRate).contains(scaling.boss.critRate),
                    "enemy crit rate outside 0…caps.critRate")
        try require((1...caps.critDmg).contains(enemy.critDmg), "enemy.critDmg outside 1…caps.critDmg")
        try require(suddenDeath.startRound >= 1 && suddenDeath.bossStartRound >= 1 && suddenDeath.stepPct >= 0,
                    "suddenDeath rounds ≥ 1 and stepPct ≥ 0")
        for (stage, base) in scaling.stageBase.sorted(by: { $0.key < $1.key }) {
            try require(base.hp > 0 && base.atk > 0 && base.def >= 0, "scaling.stageBase.\(stage): hp and atk > 0, def ≥ 0")
        }
        let thief = scaling.thief
        try require(thief.statMult > 0 && thief.def >= 0 && (0...1).contains(thief.evasion) && thief.speed > 0 && thief.dice >= 1,
                    "scaling.thief: statMult and speed > 0, def ≥ 0, evasion within 0–1, dice ≥ 1")
        let group = scaling.group
        try require(group.fromFloor >= 1 && group.threeFromFloor >= group.fromFloor && group.flankAtkMult >= 0
                    && [group.chance, group.threeChance, group.gearChance, group.dieChance].allSatisfy { (0...1).contains($0) }
                    && group.goldMult.count == 2 && group.goldMult.allSatisfy { $0 >= 1 }
                    && Rarity(rawValue: group.minGearRarity) != nil,
                    "scaling.group: floors ≥ 1 (three from the same floor or later), chances within 0–1, flankAtkMult ≥ 0, goldMult for 2 and 3 enemies ≥ 1, minGearRarity a rarity")
    }

    static func read(_ url: URL) throws -> JSONValue {
        guard let data = FileManager.default.contents(atPath: url.path) else { throw BalanceConfigError.missingFile(url.lastPathComponent) }
        do { return try JSONValue.parse(data) } catch { throw BalanceConfigError.invalidJSON(url.lastPathComponent, "\(error)") }
    }

    /// Deep merge: objects merge key by key, everything else is replaced by the overlay.
    public static func merge(_ base: JSONValue, _ overlay: JSONValue) -> JSONValue {
        guard case .object(var b) = base, case .object(let o) = overlay else { return overlay }
        for (k, v) in o { b[k] = b[k].map { merge($0, v) } ?? v }
        return .object(b)
    }

    static func stripComments(_ v: JSONValue) -> JSONValue {
        switch v {
        case .object(let o):
            return .object(o.filter { !$0.key.hasPrefix("_") }.mapValues(stripComments))
        case .array(let a):
            return .array(a.map(stripComments))
        default:
            return v
        }
    }

    /// Object key paths; dictionaries keyed by data (stat names, tile IDs) count as leaves of their parent.
    static func keyPaths(_ v: JSONValue, prefix: String = "") -> Set<String> {
        guard case .object(let o) = v else { return [] }
        var out = Set<String>()
        for (k, child) in o {
            let path = prefix.isEmpty ? k : "\(prefix).\(k)"
            out.insert(path)
            if !dataKeyedDictionaries.contains(path) { out.formUnion(keyPaths(child, prefix: path)) }
        }
        return out
    }

    /// Dictionaries whose keys are data rather than schema.
    static let dataKeyedDictionaries: Set<String> = [
        "statStep.amounts", "gear.base", "caps.statFloors", "rarity.statMult", "rarity.bonusLines", "rarity.priceMult", "economy.diePrice",
        "tileWeights.core", "tileWeights.expanded", "meta.trainingPerLevel", "resonance.combo", "resonance.crit",
        "resonance.sustain", "resonance.risk", "resonance.dice", "resonance.element",
    ]
}
