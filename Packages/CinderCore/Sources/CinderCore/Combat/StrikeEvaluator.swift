import Foundation

// StrikeEvaluator (Fase 4 step 5, F4-15/B-11, F4-59): chooses the Slagrite and the ★ values in a fight by the expected
// raw damage before Def, crit and hit: Σ ATK × value / divisor × min(multCap, (rite + Σadd) × Πdie), where a
// non-scoring die has rite mult 1 and no rite bonus. Deterministic, no RNG. Replaces `SumEvaluator` in combat.

public struct StrikeEvaluator: RollEvaluator, Equatable {
    /// A `modifyStrike` factor of one die: always (`values` nil) or for the listed values (`valueIs`).
    public struct DieFactor: Equatable, Sendable {
        public var values: [Int]?
        public var mult: Double
        public init(values: [Int]? = nil, mult: Double) { self.values = values; self.mult = mult }
    }

    /// A bonus to the rite mult of the scoring dice: `comboMultAdd` on `onCombo(rite)` (rite set), or a crown face
    /// with `comboAtLeast` (minRank set).
    public struct RiteBonus: Equatable, Sendable {
        public var rite: ContentID?
        public var minRank: Int?
        public var amount: Double
        public init(rite: ContentID? = nil, minRank: Int? = nil, amount: Double) {
            self.rite = rite; self.minRank = minRank; self.amount = amount
        }
    }

    public var atk: Double
    public var divisor: Double
    public var multCap: Double
    /// Per combination value (a Tweeling twice): the factors of its die.
    public var dieFactors: [[DieFactor]]
    public var riteBonuses: [RiteBonus]

    public init(atk: Double, divisor: Double, multCap: Double, dieFactors: [[DieFactor]] = [], riteBonuses: [RiteBonus] = []) {
        self.atk = atk; self.divisor = divisor; self.multCap = multCap; self.dieFactors = dieFactors; self.riteBonuses = riteBonuses
    }

    public func damage(values: [Int], candidate: ComboCandidate) -> Double {
        let bonus = riteBonuses.filter { b in
            (b.rite == nil || b.rite == candidate.id) && (b.minRank.map { candidate.rank >= $0 } ?? true)
        }.reduce(0) { $0 + $1.amount }
        var total = 0.0
        for (i, v) in values.enumerated() {
            let scoring = candidate.scoring.contains(i)
            let factors = i < dieFactors.count ? dieFactors[i] : []
            let die = factors.filter { $0.values?.contains(v) ?? true }.reduce(1) { $0 * $1.mult }
            let mult = min(max((scoring ? candidate.mult + bonus : 1) * die, 0), multCap)
            total += atk * Double(v) / divisor * mult
        }
        return total
    }

    /// The evaluator for a roll of `side` in a running fight: the dice's own `modifyStrike` lines (unconditional
    /// or `valueIs`; `noStrike` = 0), `comboMultAdd` on `onCombo` of the side's listeners (stars included) and
    /// crown faces in the roll. Other conditions are not foreseen (F4-59).
    public static func forRoll(_ roll: RollResult, side: RollSide, atk: Double, run: RunState, resolver: EffectResolver) -> StrikeEvaluator {
        let database = resolver.database, balance = resolver.balance
        func amount(_ args: JSONValue?, _ key: String, _ def: ContentDefinition) -> Double? {
            guard let args, let v = try? resolver.number(args, key, def) else { return nil }
            return v
        }
        func usable(_ spec: EffectSpec) -> Bool { spec.requires.isSubset(of: run.ruleset.flags) }

        var perSlot: [Int: [DieFactor]] = [:]
        var bonuses: [RiteBonus] = []
        for die in roll.dice {
            var factors: [DieFactor] = []
            for line in strikeLines(of: die, run: run, resolver: resolver) {
                if line.noStrike { factors.append(DieFactor(values: line.values, mult: 0)) }
                if let m = line.mult { factors.append(DieFactor(values: line.values, mult: m)) }
            }
            perSlot[die.slot] = factors
            // Crown faces: a bonus to the rite of the scoring dice when the rite is high enough (F4-10).
            if let special = die.special, let face = database[special], face.isReady {
                for entry in face.allEffects where entry.spec.trigger == "onFaceRolled" && usable(entry.spec) {
                    guard let args = entry.spec.effect["comboMultAdd"], let a = amount(args, "amount", face) else { continue }
                    var minRank: Int?
                    if let c = entry.spec.condition {
                        guard let id = c["comboAtLeast"]?.stringValue, let rank = database[ContentID(id)]?.comboData?.rank else { continue }
                        minRank = rank
                    }
                    bonuses.append(RiteBonus(minRank: minRank, amount: a))
                }
            }
        }
        for l in resolver.listeners(run) where l.owner == side && l.spec.trigger == "onCombo" && l.spec.condition == nil && usable(l.spec) {
            guard let def = database[l.source.id], let args = l.spec.effect["comboMultAdd"],
                  let a = amount(args, "amount", def), let rite = l.spec.triggerParam?.stringValue else { continue }
            bonuses.append(RiteBonus(rite: ContentID(rite), amount: a * l.scale))
        }
        let factors = roll.dice.flatMap { d in Array(repeating: perSlot[d.slot] ?? [], count: d.countsAs) }
        return StrikeEvaluator(atk: atk, divisor: balance.combat.strikeDivisor, multCap: balance.caps.multCap,
                               dieFactors: factors, riteBonuses: bonuses)
    }

    /// The die's own unconditional or `valueIs` `onStrike` → `modifyStrike` lines (F4-59): for which values they hold
    /// (nil = always), whether they stop the strike (`noStrike`) and their `mult`. Shared by the evaluator and the
    /// CombatEngine (which dice strike this round, F4-9/F4-64), so both read the content the same way.
    static func strikeLines(of die: DieRoll, run: RunState, resolver: EffectResolver) -> [(values: [Int]?, noStrike: Bool, mult: Double?)] {
        guard let def = resolver.database[die.defID], def.isReady else { return [] }
        var out: [(values: [Int]?, noStrike: Bool, mult: Double?)] = []
        for entry in def.allEffects where entry.spec.trigger == "onStrike" && entry.spec.requires.isSubset(of: run.ruleset.flags) {
            guard let args = entry.spec.effect["modifyStrike"] else { continue }
            let values: [Int]?
            switch entry.spec.condition {
            case nil: values = nil
            case let c?:
                guard let v = c["valueIs"] else { continue }
                values = v.arrayValue?.compactMap(\.intValue) ?? v.intValue.map { [$0] }
            }
            let mult = try? resolver.number(args, "mult", def)
            out.append((values, args["noStrike"]?.boolValue == true, mult))
        }
        return out
    }

    /// Whether a die of the roll strikes (Doornsteen does not; F4-40, F4-9).
    public static func strikes(_ die: DieRoll, run: RunState, resolver: EffectResolver) -> Bool {
        !strikeLines(of: die, run: run, resolver: resolver).contains { $0.noStrike && ($0.values?.contains(die.final) ?? true) }
    }
}
