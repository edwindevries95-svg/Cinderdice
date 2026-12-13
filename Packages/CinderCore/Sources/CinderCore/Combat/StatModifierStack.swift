import Foundation

// StatModifierStack (Fase 4 step 3, TECH §5.3, F4-49..F4-52): derives the stats of both sides at combat start.
//
//   value = (base + Σplat) × (1 + Σpct) × Πmul, then the floor and the cap (CapPolicy, the only place for bounds).
//
// Layers in fixed order: base → archetype → meta → relics (★) → gear → blessings → run gains → upgrades (Tekens) →
// pet → extensions → enemy traits → timed modifiers. Within a source: the order of its effect lines. Only unconditional
// `passive` stat effects feed the frozen stats (R-4); conditional and per-pip effects are listed in `skipped` and are
// evaluated during the fight (EffectResolver). Every list is walked in array order; stats in `StatKey` order (R-5).

public struct StatModifierStack: Sendable {
    public let database: ContentDatabase
    public let balance: BalanceConfig
    public let caps: CapPolicy

    public init(database: ContentDatabase, balance: BalanceConfig) {
        self.database = database; self.balance = balance; caps = CapPolicy(balance)
    }

    // MARK: Hero

    /// The hero's stats at combat start from the run (equipment, blessings, gains) and its frozen meta loadout.
    public func hero(_ run: RunState) -> StatBreakdown {
        let h = balance.hero
        let base: [StatKey: Double] = [
            .maxHP: Double(h.maxHP), .atk: Double(h.atk), .def: Double(h.def), .accuracy: Double(h.accuracy),
            .speed: h.speed, .critRate: h.critRate, .critDmg: h.critDmg, .evasion: h.evasion, .lifesteal: h.lifesteal,
            .regen: Double(h.regen), .counter: h.counter, .killRecovery: h.killRecovery,
        ]
        var parts: [(StatKey, StatContribution)] = []
        var critRange: [StatContribution] = []
        var skipped: [String] = []

        // Gear pieces in slot order (also the order of their archetypes).
        let equipped: [(slot: GearSlot, piece: GearInstance)] = GearSlot.allCases.compactMap { slot in
            run.hero.gear[slot.rawValue].map { (slot, $0) }
        }

        // Archetype: ×strong / ×weak of every equipped piece (BALANCING §4.3, F4-50).
        for (_, piece) in equipped {
            archetypeParts(of: piece, into: &parts)
        }

        // Meta: training (not in a Pure Run); Erfstenen are dice and give no stats.
        if !run.ruleset.pureRun {
            for stat in StatKey.allCases {
                guard let level = run.metaSnapshot.training[stat.rawValue], level > 0,
                      let perLevel = balance.meta.trainingPerLevel[stat.rawValue] else { continue }
                let relative = balance.meta.trainingRelative.contains(stat.rawValue)
                parts.append((stat, StatContribution(layer: .meta, source: "training", kind: relative ? .pct : .flat,
                                                     amount: perLevel * Double(level))))
            }
        }

        // Relics in loadout order, scaled by their stars.
        for relic in run.metaSnapshot.relics {
            let mults = balance.rarity.relicStarMult
            let scale = mults.isEmpty ? 1 : mults[min(max(relic.stars, 1), mults.count) - 1]
            collect(relic.defID, layer: .relics, scale: scale, ruleset: run.ruleset, into: &parts, &critRange, &skipped)
        }

        // Gear: rolled lines (flat), then the base's effects, then the named piece's own effects.
        for (_, piece) in equipped {
            gearParts(of: piece, ruleset: run.ruleset, into: &parts, &critRange, &skipped)
        }

        // Blessings in the order they were gained.
        for id in run.hero.blessings {
            collect(id, layer: .blessings, scale: 1, ruleset: run.ruleset, into: &parts, &critRange, &skipped)
        }

        // Run-permanent gains (stat steps, Pelgrim …), flat (F4-48).
        for stat in StatKey.allCases {
            guard let milli = run.hero.statGainsMilli[stat.rawValue], milli != 0 else { continue }
            parts.append((stat, StatContribution(layer: .runGains, source: "runGains", kind: .flat, amount: Milli.toDouble(milli))))
        }

        // Tekens (upgrades) in the order they were gained.
        for id in run.hero.upgrades {
            collect(id, layer: .upgrades, scale: 1, ruleset: run.ruleset, into: &parts, &critRange, &skipped)
        }

        // Pet passives (the pet's level bonus follows with the meta systems, Fase 7).
        if let pet = run.metaSnapshot.pet {
            collect(pet.defID, layer: .pet, scale: 1, ruleset: run.ruleset, into: &parts, &critRange, &skipped)
        }

        // Extensions: none registered yet (the layer keeps its place in the order).
        return finish(base: base, parts: parts, critRange: critRange, skipped: skipped)
    }

    /// What one gear piece adds to the hero's stats (F5-148, user 2026-12-13: the attributes belong with the gear): its
    /// archetype's factors, its rolled lines, its base's and its own unconditional passive stat effects. These are the
    /// very contributions `hero(_:)` counts for the piece, in the same order; the hero's stats come from the pieces worn
    /// now, so a piece that is replaced takes its contributions with it.
    public func gearContributions(of piece: GearInstance, ruleset: Ruleset) -> [(stat: StatKey, contribution: StatContribution)] {
        var parts: [(StatKey, StatContribution)] = []
        var critRange: [StatContribution] = []
        var skipped: [String] = []
        archetypeParts(of: piece, into: &parts)
        gearParts(of: piece, ruleset: ruleset, into: &parts, &critRange, &skipped)
        return parts.map { stat, contribution in (stat: stat, contribution: contribution) }
    }

    /// The archetype factors of one piece: ×strong and ×weak (BALANCING §4.3, F4-50).
    func archetypeParts(of piece: GearInstance, into parts: inout [(StatKey, StatContribution)]) {
        guard let archetype = gearBase(of: piece.defID)?.gearBaseData?.archetype else { return }
        for (statName, isStrong) in [(archetype.strong, true), (archetype.weak, false)] {
            guard let name = statName, let stat = StatKey(rawValue: name) else { continue }
            parts.append((stat, StatContribution(layer: .archetype, source: piece.defID.rawValue, kind: .mul,
                                                 amount: archetypeFactor(stat, strong: isStrong))))
        }
    }

    /// The gear layer of one piece: rolled lines (flat), then the base's effects, then the named piece's own effects.
    func gearParts(of piece: GearInstance, ruleset: Ruleset, into parts: inout [(StatKey, StatContribution)],
                   _ critRange: inout [StatContribution], _ skipped: inout [String]) {
        for line in piece.lines {
            guard let stat = StatKey(rawValue: line.stat) else { skipped.append("\(piece.defID) line: unknown stat \(line.stat)"); continue }
            parts.append((stat, StatContribution(layer: .gear, source: "\(piece.defID) line", kind: .flat,
                                                 amount: Milli.toDouble(line.amountMilli))))
        }
        if let base = gearBase(of: piece.defID), base.id != piece.defID {
            collect(base.id, layer: .gear, scale: 1, ruleset: ruleset, into: &parts, &critRange, &skipped)
        }
        collect(piece.defID, layer: .gear, scale: 1, ruleset: ruleset, into: &parts, &critRange, &skipped)
    }

    // MARK: Enemy

    /// An enemy's stats at combat start: its (already scaled) base values, enemy crit from BalanceConfig, then the
    /// passive stat effects of its traits.
    public func enemy(base stats: EnemyStats, traits: [ContentID], ruleset: Ruleset) -> StatBreakdown {
        enemy(scaled: ScaledEnemyStats(stats, balance: balance), traits: traits, ruleset: ruleset)
    }

    /// An enemy with scaled base values (EnemyFactory, step 6). Regen from traits grows with the floor:
    /// × `traitFactor` (BALANCING §7.1).
    public func enemy(scaled stats: ScaledEnemyStats, traits: [ContentID], ruleset: Ruleset, traitFactor: Double = 1) -> StatBreakdown {
        let base: [StatKey: Double] = [
            .maxHP: Double(stats.hp), .atk: stats.atk, .def: Double(stats.def), .accuracy: 0,
            .speed: stats.speed, .critRate: stats.critRate, .critDmg: stats.critDmg,
            .evasion: stats.evasion, .lifesteal: 0, .regen: 0, .counter: 0, .killRecovery: 0,
        ]
        var parts: [(StatKey, StatContribution)] = []
        var critRange: [StatContribution] = []
        var skipped: [String] = []
        for id in traits {
            collect(id, layer: .enemyTraits, scale: 1, ruleset: ruleset, into: &parts, &critRange, &skipped)
        }
        for i in parts.indices where parts[i].0 == .regen && parts[i].1.kind == .flat {
            parts[i].1.amount *= traitFactor
        }
        return finish(base: base, parts: parts, critRange: critRange, skipped: skipped)
    }

    // MARK: During the fight

    /// The stats in effect during a fight: the frozen stats with the timed modifiers on top (F4-52),
    /// `(frozen + Σplat) × (1 + Σpct) × Πmul`, then floors and caps again. Modifiers in list order.
    public func effective(_ frozen: CombatStats, modifiers: [TimedModifier]) -> CombatStats {
        if modifiers.isEmpty { return frozen }
        var parts: [(StatKey, StatContribution)] = []
        for m in modifiers {
            guard let stat = StatKey(rawValue: m.stat) else { continue }
            let amount = Milli.toDouble(m.amountMilli)
            let kind: StatContribution.Kind = m.mode == .flat ? .flat : (m.mode == .pct ? .pct : .mul)
            parts.append((stat, StatContribution(layer: .modifiers, source: m.source.description, kind: kind, amount: amount)))
        }
        let base: [StatKey: Double] = [
            .maxHP: Double(frozen.maxHP), .atk: Milli.toDouble(frozen.atkMilli), .def: Milli.toDouble(frozen.defMilli),
            .accuracy: Milli.toDouble(frozen.accuracyMilli), .speed: Milli.toDouble(frozen.speedMilli),
            .critRate: Milli.toDouble(frozen.critRateMilli), .critDmg: Milli.toDouble(frozen.critDmgMilli),
            .evasion: Milli.toDouble(frozen.evasionMilli), .lifesteal: Milli.toDouble(frozen.lifestealMilli),
            .regen: Milli.toDouble(frozen.regenMilli), .counter: Milli.toDouble(frozen.counterMilli),
            .killRecovery: Milli.toDouble(frozen.killRecoveryMilli),
        ]
        let crit = StatContribution(layer: .base, source: "frozen", kind: .flat, amount: Double(frozen.critRange))
        return finish(base: base, parts: parts, critRange: [crit], skipped: []).combatStats
    }

    // MARK: Helpers

    /// BALANCING §4.3: strong ×1.2 / weak ×0.8; for max HP and Evasion ×1.1 / ×0.9.
    func archetypeFactor(_ stat: StatKey, strong: Bool) -> Double {
        let g = balance.gear
        let hpOrEvasion = stat == .maxHP || stat == .evasion
        return strong ? (hpOrEvasion ? g.archetypeHPEvaStrong : g.archetypeStrong) : (hpOrEvasion ? g.archetypeHPEvaWeak : g.archetypeWeak)
    }

    /// The base record of a gear piece: the piece itself when it is a base, else `gear.base`.
    func gearBase(of id: ContentID) -> ContentDefinition? {
        guard let def = database[id] else { return nil }
        if def.gearBaseData != nil { return def }
        return def.gearData.flatMap { database[$0.base] }
    }

    /// The unconditional passive stat effects of one record (F4-49).
    func collect(_ id: ContentID, layer: StatLayer, scale: Double, ruleset: Ruleset,
                 into parts: inout [(StatKey, StatContribution)], _ critRange: inout [StatContribution], _ skipped: inout [String]) {
        guard let def = database[id] else { skipped.append("\(id): unknown content"); return }
        guard def.isReady else { skipped.append("\(id): stub"); return }
        if !def.requires.isSubset(of: ruleset.flags) { skipped.append("\(id): needs \(def.requires.map(\.rawValue).sorted())"); return }
        for (index, spec) in def.effects.enumerated() {
            guard let name = spec.effectName, ["statAdd", "statMul", "critRangeAdd"].contains(name) else { continue }
            let label = "\(id) effects[\(index)]"
            guard spec.trigger == "passive" else { skipped.append("\(label): trigger \(spec.trigger) (during the fight)"); continue }
            guard spec.condition == nil else { skipped.append("\(label): conditional (during the fight)"); continue }
            guard spec.requires.isSubset(of: ruleset.flags) else { skipped.append("\(label): needs \(spec.requires.map(\.rawValue).sorted())"); continue }
            let args = spec.effect[name] ?? .null
            guard let amount = number(args["amount"], def) else { skipped.append("\(label): no amount"); continue }
            switch name {
            case "critRangeAdd":
                critRange.append(StatContribution(layer: layer, source: id.rawValue, kind: .flat,
                                                  amount: (amount * scale).rounded(.toNearestOrAwayFromZero)))
            default:
                guard let stat = args["stat"]?.stringValue.flatMap(StatKey.init(rawValue:)) else { skipped.append("\(label): unknown stat"); continue }
                if args["perPip"]?.boolValue == true { skipped.append("\(label): per pip (during the fight)"); continue }
                let contribution: StatContribution
                if name == "statAdd" {
                    contribution = StatContribution(layer: layer, source: id.rawValue, kind: .flat, amount: amount * scale)
                } else if spec.stacking == "multiplicative" {
                    contribution = StatContribution(layer: layer, source: id.rawValue, kind: .mul, amount: 1 + amount * scale)
                } else {
                    contribution = StatContribution(layer: layer, source: id.rawValue, kind: .pct, amount: amount * scale)
                }
                parts.append((stat, contribution))
            }
        }
    }

    func number(_ raw: JSONValue?, _ def: ContentDefinition) -> Double? {
        guard let raw, let ref = try? raw.decode(NumberRef.self) else { return nil }
        return ref.resolve(record: def.balance, balance: balance)
    }

    /// Builds the lines in `StatKey` order and applies CapPolicy.
    func finish(base: [StatKey: Double], parts: [(StatKey, StatContribution)], critRange: [StatContribution],
                skipped: [String]) -> StatBreakdown {
        let lines = StatKey.allCases.map { stat -> StatLine in
            var line = StatLine(stat: stat, base: base[stat] ?? 0, contributions: parts.filter { $0.0 == stat }.map(\.1))
            (line.value, line.bound) = caps.clamp(stat, line.raw)
            return line
        }
        return StatBreakdown(lines: lines, critRange: critRange, skipped: skipped)
    }
}

/// Base values of an enemy after scaling (EnemyFactory): ATK may be fractional; crit from BalanceConfig.
public struct ScaledEnemyStats: Equatable, Sendable {
    public var hp: Int
    public var atk: Double
    public var def: Int
    public var evasion: Double
    public var speed: Double
    public var critRate: Double
    public var critDmg: Double

    public init(hp: Int, atk: Double, def: Int, evasion: Double, speed: Double, critRate: Double, critDmg: Double) {
        self.hp = hp; self.atk = atk; self.def = def; self.evasion = evasion; self.speed = speed
        self.critRate = critRate; self.critDmg = critDmg
    }

    /// Unscaled content values with the crit of a normal enemy (F4-25).
    public init(_ s: EnemyStats, balance: BalanceConfig) {
        self.init(hp: s.hp, atk: Double(s.atk), def: s.def, evasion: s.evasion, speed: s.speed,
                  critRate: balance.enemy.critRate, critDmg: balance.enemy.critDmg)
    }
}
