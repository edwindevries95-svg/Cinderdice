import Foundation

// StatusSystem (Fase 4 step 6, BALANCING §3.7, F4-14, F4-26, F4-29, F4-30, F4-63). The CORE statuses in a fight:
// - Schroei (`scorch`): at round start stacks × `statuses.scorch.damage` × trait factor of the floor, rounded once;
//   ignores Def, a held shield absorbs, no sudden death; can kill.
// - Ketenvloek (`curse_slow`): Speed + `statuses.curseSlow.speed` (negative) while it lasts; does not stack, also not
//   with the Ketenvloek of the event, which the EnemyFactory writes as a modifier from `modifier.curse_slow` at combat
//   start (step 5.6-6, F5-96 D-4): the Speed loss is at most `statuses.curseSlow.speed`.
// Durations count down at round end after `onRoundEnd`, together with the timed modifiers; both statuses end with
// the fight. Statuses are applied by the EffectResolver (`applyStatus`).

/// One status tick, for the log and the explanation.
public struct StatusTick: Codable, Equatable, Sendable {
    public var side: RollSide
    public var status: String
    public var stacks: Int
    public var damage: Int
    public var absorbed: Int
    public var hpLeft: Int
}

public struct StatusSystem: Sendable {
    public let balance: BalanceConfig
    public let table: ScalingTable
    /// The content ID of Ketenvloek, the source of its speed modifier.
    public static let curseSlowSource: ContentID = "modifier.curse_slow"
    /// Fase 6 (F6-2): the hero's run status for the next fight (`statuses.keen.critRate`, Tweelingdolk).
    public static let keen = "keen"
    public static let keenSource: ContentID = "gear.weapon.twin_dagger"

    public init(balance: BalanceConfig) {
        self.balance = balance
        table = ScalingTable(balance)
    }

    /// Schroei damage of `stacks` on `floor`, rounded once (F4-14).
    public func scorchDamage(stacks: Int, floor: Int) throws -> Int {
        let raw = Double(stacks * balance.statuses.scorch.damage) * (try table.traitFactor(floor: floor))
        return Int(raw.rounded(.toNearestOrAwayFromZero))
    }

    /// Round start: Schroei ticks, hero first, then the enemy.
    public func roundStart(_ run: inout RunState) throws -> [StatusTick] {
        guard var combat = run.combat else { return [] }
        var ticks: [StatusTick] = []
        for side in [RollSide.hero, .enemy] {
            var s = side == .hero ? combat.hero : combat.enemySide
            guard let scorch = s.statuses.first(where: { $0.status == "scorch" }), scorch.stacks > 0 else { continue }
            let damage = try scorchDamage(stacks: scorch.stacks, floor: run.floor)
            let absorbed = min(s.heldShield, damage)
            s.heldShield -= absorbed
            let hp = side == .hero ? run.hero.hp : combat.enemy.hp
            let left = max(0, hp - (damage - absorbed))
            if side == .hero { run.hero.hp = left; combat.hero = s } else { combat.enemy.hp = left; combat.enemySide = s }
            ticks.append(StatusTick(side: side, status: "scorch", stacks: scorch.stacks, damage: damage, absorbed: absorbed, hpLeft: left))
        }
        run.combat = combat
        return ticks
    }

    /// The stat modifiers of a side's statuses, for `StatModifierStack.effective` (Ketenvloek: Speed).
    public func modifiers(of side: RollSide, _ run: RunState) -> [TimedModifier] {
        guard let combat = run.combat else { return [] }
        let s = side == .hero ? combat.hero : combat.enemySide
        guard s.statuses.contains(where: { $0.status == "curse_slow" && $0.roundsLeft > 0 }) else { return [] }
        // F5-96 D-4: the event's Ketenvloek is already on this side; the status adds nothing.
        if s.modifiers.contains(where: { $0.source.id == Self.curseSlowSource }) { return [] }
        return [TimedModifier(source: EffectSource(Self.curseSlowSource), stat: StatKey.speed.rawValue, mode: .flat,
                              amountMilli: Milli.from(balance.statuses.curseSlow.speed), roundsLeft: nil)]
    }

    /// Round end, after `onRoundEnd` (F4-30): statuses and timed modifiers count down; at 0 they are gone.
    /// Modifiers without a duration last the whole fight.
    public func roundEnd(_ run: inout RunState) {
        guard var combat = run.combat else { return }
        func countDown(_ s: inout CombatSide) {
            for i in s.statuses.indices { s.statuses[i].roundsLeft -= 1 }
            s.statuses.removeAll { $0.roundsLeft <= 0 }
            for i in s.modifiers.indices { s.modifiers[i].roundsLeft = s.modifiers[i].roundsLeft.map { $0 - 1 } }
            s.modifiers.removeAll { ($0.roundsLeft ?? 1) <= 0 }
        }
        countDown(&combat.hero)
        countDown(&combat.enemySide)
        run.combat = combat
    }

    /// End of the fight: Schroei and Ketenvloek expire (F4-29).
    public func combatEnd(_ run: inout RunState) {
        guard var combat = run.combat else { return }
        let ending: Set<String> = Vocabulary.coreStatuses
        combat.hero.statuses.removeAll { ending.contains($0.status) }
        combat.enemySide.statuses.removeAll { ending.contains($0.status) }
        run.combat = combat
    }
}
