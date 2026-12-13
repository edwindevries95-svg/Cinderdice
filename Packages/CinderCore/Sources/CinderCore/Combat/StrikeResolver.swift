import Foundation

// StrikeResolver (Fase 4 step 5, TECH §5.5, BALANCING §3.2–3.4, F4-58..F4-60). One strike in eleven steps:
//  1 hit chance (natural max → hit)       2 crit (natural max, override, range or chance; CapPolicy)
//  3 base = ATK × value / divisor         4 mult = (rite + Σadd) × Πmul → min(multCap)
//  5 × CritDMG (≤ cap) + flat, × sudden-death factor
//  6 Def: max(floor × x, x − Def)         7–8 round once (half away from zero), min 1 if value ≥ 1; shield absorbs
//  9 HP − damage; lifesteal under the heal cap        10 trigger names   11 counter chance of the defender
// `resolve` is pure (draws given); `strike` draws on the combat stream and writes the result into the run.

public struct StrikeResolver: Sendable {
    public let balance: BalanceConfig
    let caps: CapPolicy

    public init(balance: BalanceConfig) {
        self.balance = balance
        caps = CapPolicy(balance)
    }

    // MARK: Pure resolution

    /// Hit chance: clamp(base + accuracy (points) − evasion; min; max) (BALANCING §3.3).
    public func hitChance(attacker: CombatStats, defender: CombatStats) -> Double {
        let c = balance.combat
        let accuracy = Milli.toDouble(attacker.accuracyMilli) / Units.percentPoints
        let evasion = caps.clamp(CapPolicy.CappedStat.evasion, Milli.toDouble(defender.evasionMilli))
        return min(max(c.baseHitChance + accuracy - evasion, c.hitChanceMin), c.hitChanceMax)
    }

    public func resolve(_ input: StrikeInput, attacker: CombatStats, defender: CombatStats, state: StrikeState,
                        draws: StrikeDraws?) -> StrikeTrace {
        let c = balance.combat
        let atk = Milli.toDouble(attacker.atkMilli)
        var t = StrikeTrace(kind: input.kind, attacker: input.attacker, value: input.value, draws: draws,
                            hitChance: 0, hit: false, hitReason: .roll, critChance: 0, crit: false, critReason: .none,
                            naturalMax: false, base: 0, multRaw: 0, mult: 0, critFactor: 1, flat: 0, damageFactor: input.damageFactor,
                            beforeDef: 0, def: input.ignoreDef ? 0 : Milli.toDouble(defender.defMilli), afterDef: 0, rounded: 0, absorbed: 0,
                            shieldLeft: state.defenderShield, hpDamage: 0, defenderHPLeft: state.defenderHP, lifestealHeal: 0,
                            attackerHPLeft: state.attackerHP, events: [], counterChance: 0, counter: false)
        if input.noStrike && input.kind != .direct {
            t.hitReason = .noStrike
            return t
        }

        // 1–2: hit and crit.
        let natural = input.kind == .normal && input.isNaturalMax
        if input.kind == .direct {
            t.hit = true; t.hitReason = .direct
        } else {
            t.hitChance = hitChance(attacker: attacker, defender: defender)
            t.critChance = caps.clamp(CapPolicy.CappedStat.critRate, Milli.toDouble(attacker.critRateMilli))
            let sure = natural || input.critOverride == .natural
            t.hit = sure || (draws?.hit ?? 1) < t.hitChance
            t.hitReason = natural || input.critOverride == .natural ? .natural : .roll
            let range = attacker.critRange + input.critRangeAdd
            if natural {
                t.crit = true; t.critReason = .natural; t.naturalMax = true
            } else if input.critOverride != nil {
                t.crit = true; t.critReason = .override
            } else if input.kind == .normal, range > 0, let top = input.naturalMax, input.value >= top - range {
                t.crit = true; t.critReason = .range
            } else if (draws?.crit ?? 1) < t.critChance {
                t.crit = true; t.critReason = .roll
            }
            t.events.append("onStrike")
            if t.naturalMax { t.events.append("onNaturalMax") }
            if !t.hit {
                t.crit = false
                t.events.append("onMiss")
            }
        }

        // 3–5: damage before Def.
        if t.hit {
            if input.kind == .direct {
                t.base = atk * input.atkMult
                t.multRaw = 1; t.mult = 1
            } else {
                t.base = atk * Double(input.value) * input.valueMult / c.strikeDivisor
                t.multRaw = (input.riteMult + input.multAdd) * input.multMul
                t.mult = caps.capMult(t.multRaw)
                t.flat = input.value > 0 ? input.flat : 0          // a 0-strike does 0 damage (F4-18)
            }
            t.critFactor = t.crit ? caps.clamp(CapPolicy.CappedStat.critDmg, Milli.toDouble(attacker.critDmgMilli)) : 1
            t.beforeDef = (t.base * t.mult * t.critFactor + t.flat) * input.damageFactor

            // 6: Def with a floor.
            t.afterDef = t.beforeDef > 0 ? max(c.defFloorPct * t.beforeDef, t.beforeDef - t.def) : 0

            // 7–8: one rounding; min 1 for a positive value; the shield takes whole points.
            var rounded = Int(t.afterDef.rounded(.toNearestOrAwayFromZero))
            if input.kind != .direct, input.value >= 1 { rounded = max(rounded, c.minDamageIfValuePositive) }
            t.rounded = rounded
            t.absorbed = min(state.defenderShield, rounded)
            t.shieldLeft = state.defenderShield - t.absorbed

            // 9: HP and lifesteal (on damage to HP, no overkill; heal cap D28, F4-4, F4-23).
            t.hpDamage = min(rounded - t.absorbed, state.defenderHP)
            t.defenderHPLeft = state.defenderHP - t.hpDamage
            if input.kind != .direct {
                var rate = caps.clamp(CapPolicy.CappedStat.lifesteal, Milli.toDouble(attacker.lifestealMilli))
                if t.critReason == .natural { rate *= input.naturalCritLifestealMult }   // Zuigersgreep (F6-2)
                let wanted = Int((Double(t.hpDamage) * rate).rounded(.toNearestOrAwayFromZero))
                let allowed = caps.allowedPassiveHeal(wanted, alreadyHealed: state.attackerHealedThisRound, maxHP: state.attackerMaxHP)
                t.lifestealHeal = max(0, min(allowed, state.attackerMaxHP - state.attackerHP))
                t.attackerHPLeft = state.attackerHP + t.lifestealHeal
            }

            // 10: trigger names in order.
            if input.kind != .direct { t.events.append("onHit") }
            if t.crit { t.events.append("onCrit") }
            if t.absorbed > 0 && t.shieldLeft == 0 { t.events.append("onShieldBroken") }
            if t.hpDamage > 0 { t.events.append("onDamageTaken") }
            if t.killed { t.events.append("onKill") }
        }

        // 11: counter chance of the defender (hit or miss, never on a counter, only while it lives; F4-9).
        if input.kind == .normal || input.kind == .echo {
            t.counterChance = caps.clamp(CapPolicy.CappedStat.counter, Milli.toDouble(defender.counterMilli))
            t.counter = t.defenderHPLeft > 0 && (draws?.counter ?? 1) < t.counterChance
            if t.counter { t.events.append("onCounter") }
        }
        return t
    }

    // MARK: On the run

    /// The draws of one strike on the combat stream (F4-16): hit, crit, then the counter chance; none for a
    /// non-striking die or `direct`, no counter draw for a Counter.
    public func draws(for input: StrikeInput, _ rng: inout RNGStreams) -> StrikeDraws? {
        guard !input.noStrike, input.kind != .direct else { return nil }
        return rng.with(.combat) { r in
            let hit = r.nextDouble(), crit = r.nextDouble()
            return StrikeDraws(hit: hit, crit: crit, counter: input.kind == .counter ? nil : r.nextDouble())
        }
    }

    /// Resolves a strike in a running fight with the given effective stats and writes HP, shield, lifesteal and
    /// the counters into the run (F4-60).
    public func strike(_ input: StrikeInput, attacker: CombatStats, defender: CombatStats, _ run: inout RunState) -> StrikeTrace {
        guard var combat = run.combat else {
            return resolve(input, attacker: attacker, defender: defender,
                           state: StrikeState(defenderHP: 0, attackerHP: 0, attackerMaxHP: 0), draws: nil)
        }
        let heroAttacks = input.attacker == .hero
        let state = StrikeState(defenderHP: heroAttacks ? combat.enemy.hp : run.hero.hp,
                                defenderShield: (heroAttacks ? combat.enemySide : combat.hero).shield,
                                attackerHP: heroAttacks ? run.hero.hp : combat.enemy.hp,
                                attackerMaxHP: attacker.maxHP,
                                attackerHealedThisRound: (heroAttacks ? combat.hero : combat.enemySide).healedThisRound)
        let t = resolve(input, attacker: attacker, defender: defender, state: state, draws: draws(for: input, &run.rng))
        if heroAttacks {
            combat.enemy.hp = t.defenderHPLeft
            run.hero.hp = t.attackerHPLeft
        } else {
            run.hero.hp = t.defenderHPLeft
            combat.enemy.hp = t.attackerHPLeft
        }
        func update(_ side: inout CombatSide, attacking: Bool) {
            if attacking {
                side.healedThisRound += t.lifestealHeal
                // Echo and a 0-strike count, a Counter, `direct` and a non-striking die not (F4-40).
                if t.hitReason != .noStrike && (t.kind == .normal || t.kind == .echo) { side.counters.strikes += 1 }
            } else {
                side.shield = t.shieldLeft
                side.counters.damageTakenThisRound += t.hpDamage + t.absorbed
            }
        }
        update(&combat.hero, attacking: heroAttacks)
        update(&combat.enemySide, attacking: !heroAttacks)
        run.combat = combat
        return t
    }

    // MARK: Values of Echo and Counter

    /// Echo: the highest definitive value of the striking dice (D29).
    public static func echoValue(_ striking: [Int]) -> Int? { striking.max() }

    /// Counter: the lowest definitive value of the striking dice of this round, the highest with
    /// Kliefschild/Spiegelzegel; the Fist when no die strikes (F4-9).
    public func counterValue(_ striking: [Int], highest: Bool = false) -> Int {
        (highest ? striking.max() : striking.min()) ?? balance.combat.fistValue
    }
}
