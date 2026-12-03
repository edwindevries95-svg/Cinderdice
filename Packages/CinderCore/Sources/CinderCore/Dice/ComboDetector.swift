// Combination detection (GAME_DESIGN §5.5, D11; CONTENT_CATALOG §6) and pipeline step 6 (★).
//
// Table-driven: every ready `combo.*` (context combat) and `rite.*` (context movement) record whose flags the
// ruleset has is a row; the detector only knows the closed set of pattern kinds (ComboPattern.Kind).
//
// Rules:
// - 0 counts for equal values and straights; no wrap-around; a Tweeling counts as two dice.
// - Slagrites: best = highest damage (RollEvaluator), then highest rank, then lowest ID (F3-5).
// - Wegrites (EXP): one per roll, the highest rank (CATALOG §6.2), then lowest ID. No damage involved.
// - F3-13 Prismasteen: with a prism die in the roll a straight may miss one value (once per straight, also
//   with several prisms); the present dice score, the prism keeps its own value.
// - Step 6: each ★ takes the value 1–6 that gives the best rite the most damage; ties → the lowest values
//   (first ★ first). At most `caps.wildcardsEvaluatedMax` ★ are evaluated, in slot order; the others keep
//   their content value (F3-1).

/// One way a combination matches a roll.
public struct ComboCandidate: Equatable, Sendable, CustomStringConvertible {
    public var id: ContentID
    public var rank: Int
    /// `balance.mult` (Slagrites); 1 for Wegrites.
    public var mult: Double
    /// Indexes into the combination values (`RollResult.comboValues`) of the dice that score.
    public var scoring: [Int]
    /// The straight value a prism filled (F3-13), if any.
    public var filledGap: Int?

    public var description: String { "\(id)(rank \(rank), scoring \(scoring))" }
}

public struct ComboChoice: Equatable, Sendable {
    public var candidate: ComboCandidate
    /// Evaluator damage (Slagrites); nil for Wegrites.
    public var damage: Double?
}

/// A roll after steps 6 and 7 (combination part): ★ values set, rite chosen.
public struct FinalRoll: Equatable, Sendable {
    public var roll: RollResult
    public var rite: ComboChoice?
    /// Which roll slot each combination value belongs to (a Tweeling's slot twice).
    public var valueSlots: [Int]
}

public struct ComboDetector: Sendable {
    public struct Row: Sendable {
        public var id: ContentID
        public var data: ComboData
        public var mult: Double
    }

    public let combat: [Row]
    public let movement: [Row]
    public let wildcardsEvaluatedMax: Int

    public init(database: ContentDatabase, ruleset: Ruleset, balance: BalanceConfig) {
        var combat: [Row] = [], movement: [Row] = []
        for kind in [ContentKind.combo, .rite] {
            for def in database.ready(kind) where def.requires.isSubset(of: ruleset.flags) {
                guard let data = def.comboData else { continue }
                let row = Row(id: def.id, data: data, mult: def.balance["mult"]?.doubleValue ?? 1)
                if data.context == .combat { combat.append(row) } else { movement.append(row) }
            }
        }
        self.combat = combat.sorted { $0.id < $1.id }
        self.movement = movement.sorted { $0.id < $1.id }
        self.wildcardsEvaluatedMax = balance.caps.wildcardsEvaluatedMax
    }

    // MARK: Detection

    /// Every candidate of the table for these values. `straightGaps` is 1 with a prism die (F3-13).
    public func candidates(_ values: [Int], context: ComboContext, straightGaps: Int = 0) -> [ComboCandidate] {
        var out: [ComboCandidate] = []
        for row in context == .combat ? combat : movement where values.count >= row.data.minDice {
            for (scoring, gap) in Self.matches(row.data.pattern, values, straightGaps: straightGaps) {
                let all = row.data.scoring == .all ? Array(values.indices) : scoring
                out.append(ComboCandidate(id: row.id, rank: row.data.rank, mult: row.mult, scoring: all, filledGap: gap))
            }
        }
        return out
    }

    /// The matches of one pattern: the indices of the matched dice (and a filled straight gap).
    static func matches(_ p: ComboPattern, _ values: [Int], straightGaps: Int) -> [([Int], Int?)] {
        var byValue: [Int: [Int]] = [:]
        for (i, v) in values.enumerated() { byValue[v, default: []].append(i) }
        let distinct = byValue.keys.sorted()
        let n = p.n ?? 0
        switch p.kind {
        case .none:
            return [([], nil)]
        case .ofAKind:
            return distinct.compactMap { v in byValue[v]!.count >= n ? (Array(byValue[v]!.prefix(n)), nil) : nil }
        case .twoPair:
            let pairs = distinct.filter { byValue[$0]!.count >= 2 }
            var out: [([Int], Int?)] = []
            for (i, a) in pairs.enumerated() { for b in pairs[(i + 1)...] { out.append((Array(byValue[a]!.prefix(2) + byValue[b]!.prefix(2)), nil)) } }
            return out
        case .fullHouse:
            var out: [([Int], Int?)] = []
            for a in distinct where byValue[a]!.count >= 3 {
                for b in distinct where b != a && byValue[b]!.count >= 2 { out.append((Array(byValue[a]!.prefix(3) + byValue[b]!.prefix(2)), nil)) }
            }
            return out
        case .straight:
            guard n >= 2 else { return [] }
            var out: [([Int], Int?)] = []
            for lo in 0...(10 - n) {
                let run = lo..<(lo + n)
                let missing = run.filter { byValue[$0] == nil }
                if missing.isEmpty {
                    out.append((run.map { byValue[$0]![0] }, nil))
                } else if missing.count <= straightGaps, missing.count == 1 {
                    out.append((run.compactMap { byValue[$0]?[0] }, missing[0]))
                }
            }
            return out
        case .allEven:
            return values.count >= n && values.allSatisfy({ $0 % 2 == 0 }) ? [(Array(values.indices), nil)] : []
        case .allOdd:
            return values.count >= n && values.allSatisfy({ $0 % 2 != 0 }) ? [(Array(values.indices), nil)] : []
        case .sumEq, .sumGte, .sumLte:
            let s = values.reduce(0, +)
            let ok = p.kind == .sumEq ? s == n : p.kind == .sumGte ? s >= n : s <= n
            return ok ? [(Array(values.indices), nil)] : []
        case .contains:
            var pool = byValue
            var picked: [Int] = []
            for v in p.values ?? [] {
                guard var idx = pool[v], !idx.isEmpty else { return [] }
                picked.append(idx.removeFirst()); pool[v] = idx
            }
            return [(picked, nil)]
        }
    }

    // MARK: Choice

    /// The best Slagrite (damage, rank, lowest ID). Nil only if the table has no row that matches.
    public func bestSlagrite(_ values: [Int], straightGaps: Int = 0, evaluator: RollEvaluator) -> ComboChoice? {
        var best: ComboChoice?
        for c in candidates(values, context: .combat, straightGaps: straightGaps) {
            let d = (evaluator.damage(values: values, candidate: c) * 1e9).rounded() / 1e9
            guard let b = best, let bd = b.damage else { best = ComboChoice(candidate: c, damage: d); continue }
            if d > bd || (d == bd && (c.rank > b.candidate.rank || (c.rank == b.candidate.rank && c.id < b.candidate.id))) {
                best = ComboChoice(candidate: c, damage: d)
            }
        }
        return best
    }

    /// The Wegrite of a movement roll: highest rank, then lowest ID (CATALOG §6.2).
    public func bestWegrite(_ values: [Int]) -> ComboChoice? {
        candidates(values, context: .movement)
            .min { ($1.rank, $0.id) < ($0.rank, $1.id) }
            .map { ComboChoice(candidate: $0, damage: nil) }
    }

    // MARK: Pipeline steps 6–7 (combination part)

    /// Sets the ★ values (combat) and chooses the rite.
    public func finish(_ roll: RollResult, evaluator: RollEvaluator = SumEvaluator()) -> FinalRoll {
        var roll = roll
        let valueSlots = roll.dice.flatMap { Array(repeating: $0.slot, count: $0.countsAs) }
        guard roll.context != .minigame, roll.fist == nil else { return FinalRoll(roll: roll, rite: nil, valueSlots: valueSlots) }
        if roll.context == .movement {
            return FinalRoll(roll: roll, rite: bestWegrite(roll.comboValues), valueSlots: valueSlots)
        }
        let gaps = roll.dice.contains { $0.rule == .prism } ? 1 : 0
        let wilds = Array(roll.dice.indices.filter { roll.dice[$0].isWild }.prefix(wildcardsEvaluatedMax))
        if !wilds.isEmpty {
            var bestValues: [Int] = []
            var bestDamage: Double?
            for combo in Self.assignments(count: wilds.count) {           // lexicographic: lowest values first
                var trial = roll
                for (k, i) in wilds.enumerated() { trial.dice[i].final = combo[k] }
                guard let choice = bestSlagrite(trial.comboValues, straightGaps: gaps, evaluator: evaluator), let d = choice.damage else { continue }
                if bestDamage == nil || d > bestDamage! {             // equal damage: keep the lower values
                    bestDamage = d; bestValues = combo
                }
            }
            for (k, i) in wilds.enumerated() where roll.dice[i].final != bestValues[k] {
                roll.dice[i].trace.append(RollTraceEntry(step: 6, source: "wildcard", from: roll.dice[i].final, to: bestValues[k]))
                roll.dice[i].final = bestValues[k]
            }
        }
        return FinalRoll(roll: roll, rite: bestSlagrite(roll.comboValues, straightGaps: gaps, evaluator: evaluator), valueSlots: valueSlots)
    }

    /// All value tuples 1–6 for `count` ★, in lexicographic order.
    static func assignments(count: Int) -> [[Int]] {
        (0..<count).reduce([[]]) { acc, _ in acc.flatMap { prefix in (1...6).map { prefix + [$0] } } }
    }
}
