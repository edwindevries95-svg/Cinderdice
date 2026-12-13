import Foundation

// What happened in a fight, in order (Fase 4 step 7, TECH §5.2). Events are output for the log, the explanation and
// the tests; they are never saved and may change freely between versions (the run state is the truth).

/// One effect that fired, as logged in a `CombatEvent` (a Codable copy of `FiredEffect`).
public struct EffectLog: Codable, Equatable, Sendable {
    public var source: String
    public var path: String
    public var owner: RollSide
    public var effect: String
    public var detail: String
    /// The trigger the effect answered (`onHit`, `onRoundEnd`, `pet.ability` …).
    public var trigger: String

    public init(_ fired: FiredEffect, trigger: String) {
        source = fired.source.description; path = fired.path; owner = fired.owner; effect = fired.effect
        detail = fired.detail; self.trigger = trigger
    }
}

public enum CombatEvent: Codable, Equatable, Sendable {
    case roundStarted(round: Int)
    /// Regen, Kill Recovery and healing effects outside the potion. `wanted` is the amount before the heal cap.
    case heal(side: RollSide, source: String, amount: Int, wanted: Int, hpLeft: Int)
    case statusTick(tick: StatusTick)
    case diceRolled(side: RollSide, values: [Int], rite: ContentID?)
    /// Who strikes first this round (highest Speed; equal → the hero).
    case initiative(first: RollSide, heroSpeedMilli: Int, enemySpeedMilli: Int)
    /// A strike of a die, an Echo, a Counter or damage outside a strike (pet), with its full trace.
    case strike(trace: StrikeTrace)
    case effect(EffectLog)
    /// A trigger that reached the recursion limit: logged, nothing fired (BALANCING §12).
    case suppressed(trigger: String)
    case shieldExpired(side: RollSide, amount: Int)
    /// A boss phase transition at a round start (F4-22, F4-69): one event per phase, in order.
    case bossPhase(from: Int, to: Int, addedDice: [ContentID], addedModifiers: [TimedModifier])
    case roundEnded(round: Int)
    case decision(point: DecisionPoint)
    case decided(kind: DecisionKind, option: String)
    case potion(healed: Int, chargesLeft: Int)
    case combatEnded(outcome: CombatOutcome)
    /// A group fight (F6-8): the front enemy `from` fell and `to` steps forward with `hp` of `maxHP`.
    case enemyAdvanced(from: ContentID, fromMaxHP: Int, to: ContentID, hp: Int, maxHP: Int)
}
