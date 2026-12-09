import Foundation

// GearFactory (Fase 5 step 5.4-2; BALANCING §6, F5-39..F5-41, F5-47): the details of a gear drop as a concrete
// GearInstance (R-1, R-2). Every draw comes from one stream, `rewards` by default (`shop` for the shop, step 5.5-2,
// F5-62), in the order of F5-39(c): rarity → slot → base
// (or unique item) → bonus lines. Candidates are always in a fixed order (slots in `GearSlot` order, bases in ID order,
// stats in `StatKey` order), and a list of one candidate still draws (F5-47). No libm (F4-62). Not wired into the run
// yet: the RewardGenerator (5.4-4) calls `make` only after a gear drop (F5-38).

struct GearFactory {
    let database: ContentDatabase
    let balance: BalanceConfig

    enum Error: Swift.Error, Equatable {
        case invalidFloor(Int)
        case noBase(GearSlot)
        case unknownGearStat(String)
        case missingRarity(Rarity)
    }

    /// The gear details of a drop on `floor` of the Stage with order `stage` (F5-39), every draw from `stream` (F5-62).
    /// A drawn rarity below `minimumRarity` is raised to it without an extra draw, before the slot and the lines (the
    /// Night Market: common becomes uncommon, F5-59). Nil, the default, gives the combat reward unchanged (F5-69).
    /// A given `rarity` is used as it is, without a rarity draw (the exact rarity of the minigames, F5-101 C-2); slot,
    /// base and lines are drawn as usual. Nil, the default, draws the rarity as before, so every other call stays
    /// bit-identical.
    func make(floor: Int, stage: Int, _ run: inout RunState, minimumRarity: Rarity? = nil, rarity fixed: Rarity? = nil,
              stream: RNGStream = .rewards) throws -> GearInstance {
        // 1. Rarity. Legendary needs a ready and unlocked unique item; without one it becomes rare (F5-41).
        var rarity: Rarity
        if let fixed {
            rarity = fixed
        } else {
            rarity = try RewardRules.drawRarity(floor: floor, &run, balance: balance, stream: stream)
            if rarity == .legendary && availableUniques(run).isEmpty { rarity = .rare }
        }
        if let minimumRarity, rarity < minimumRarity { rarity = minimumRarity }

        // 2. Slot: uniform over the four slots (each 25 %, F5-39b).
        let slots = GearSlot.allCases
        let slot = slots[run.rng.with(stream) { $0.nextInt(upperBound: slots.count) }]

        // 3. Base: uniform over the ready bases of the slot that the ruleset allows, in ID order (F5-39b, F5-47).
        let bases = database.ready(.gearBase).filter { def in
            def.gearBaseData?.slot == slot && def.requires.isSubset(of: run.ruleset.flags)
        }
        guard !bases.isEmpty else { throw Error.noBase(slot) }   // CV-19 (F5-48) rules this out for valid content
        let base = bases[run.rng.with(stream) { $0.nextInt(upperBound: bases.count) }]

        // 4. Lines: the primary line, then the bonus lines (F5-40).
        let lines = try self.lines(primary: base.gearBaseData?.primary, rarity: rarity, floor: floor, stage: stage, &run,
                                   stream: stream)
        return GearInstance(defID: base.id, rarity: rarity, affixes: [], lines: lines)
    }

    /// The unique items a legendary drop could become. The run knows no unlocks until the unlock system of Fase 7, so
    /// the condition `ach.first_boss` (CATALOG §14) is never met and there are none (F5-41; to be reviewed in Fase 7).
    func availableUniques(_ run: RunState) -> [ContentID] { [] }

    /// The primary line (none for a base without a primary stat, F5-40 i) followed by `rarity.bonusLines` bonus lines:
    /// drawn uniformly without replacement from the nine stats of `gear.base` in `StatKey` order, never the primary
    /// stat and never twice (F5-40 ii), from `stream` (F5-62). Every line uses `amountMilli`.
    func lines(primary: String?, rarity: Rarity, floor: Int, stage: Int, _ run: inout RunState,
               stream: RNGStream = .rewards) throws -> [GearLine] {
        guard let count = balance.rarity.bonusLines[rarity.rawValue] else { throw Error.missingRarity(rarity) }
        var lines: [GearLine] = []
        if let primary {
            lines.append(GearLine(stat: primary, amountMilli: try amountMilli(primary, rarity: rarity, floor: floor, stage: stage)))
        }
        var pool = StatKey.allCases.map(\.rawValue).filter { balance.gear.base[$0] != nil && $0 != primary }
        let drawn = min(count, pool.count)
        run.rng.with(stream) { rng in
            for i in 0..<drawn { pool.swapAt(i, i + rng.nextInt(upperBound: pool.count - i)) }
        }
        for stat in pool.prefix(drawn) {
            lines.append(GearLine(stat: stat, amountMilli: try amountMilli(stat, rarity: rarity, floor: floor, stage: stage)))
        }
        return lines
    }

    /// One line in thousandths (BALANCING §6, F5-40 iii):
    /// roundHalfAwayFromZero(gear.base[stat] × statMult × (1 + growthPerFloor × (f − 1)) × stageFactor^exponent × 1000).
    /// The archetype factor is not part of the line; only the StatModifierStack applies it (F5-40 iv, F4-50).
    func amountMilli(_ stat: String, rarity: Rarity, floor: Int, stage: Int) throws -> Int {
        guard floor >= 1 else { throw Error.invalidFloor(floor) }
        guard let base = balance.gear.base[stat] else { throw Error.unknownGearStat(stat) }
        guard let mult = balance.rarity.statMult[rarity.rawValue] else { throw Error.missingRarity(rarity) }
        let growth = 1 + balance.gear.growthPerFloor * Double(floor - 1)
        let stageFactor = Numerics.rationalPower(try ScalingTable(balance).stageFactor(stage), balance.gear.stageFactorExponent)
        return Milli.from(base * mult * growth * stageFactor)
    }
}
