// The closed effect vocabulary (TECH §6). Only these trigger, condition and effect names are valid in content
// (CV-04). Handlers are built per phase; this file only defines what content may use, and which names belong to an
// EXPANSION flag (CV-06).

public enum VocabularyScope: Sendable, Equatable {
    case core
    case expansion(RulesetFlag)
}

/// Where a trigger can fire; used to check die contexts against triggers (CV-10).
public enum TriggerContext: Sendable, Equatable {
    case any, board, combat, dice
}

public struct VocabularyEntry: Sendable {
    public let name: String
    public let scope: VocabularyScope
    public let context: TriggerContext
}

public enum Vocabulary {
    private static func core(_ names: [String], _ ctx: TriggerContext = .any) -> [VocabularyEntry] {
        names.map { VocabularyEntry(name: $0, scope: .core, context: ctx) }
    }
    private static func exp(_ flag: RulesetFlag, _ names: [String], _ ctx: TriggerContext = .any) -> [VocabularyEntry] {
        names.map { VocabularyEntry(name: $0, scope: .expansion(flag), context: ctx) }
    }

    /// TECH §6.1. Parametrised triggers (`onCombo(k)`) carry their argument in `triggerParam`.
    public static let triggers: [String: VocabularyEntry] = index(
        core(["passive", "onRunStart", "onFloorStart", "onShopEnter", "onChoiceOffered"]) +
        core(["onMovementRoll", "onDouble", "onPassTile", "onLandTile", "onLapComplete"], .board) +
        // Issue #54 (F5-136): a completed floor at its Poort (not the last one) and a won fight on the board.
        core(["onFloorComplete"], .board) + core(["onCombatWon"]) +
        core(["onCombatStart", "onBossStart", "onRoundStart", "onCombatRoll", "onEnemyRoll", "onFaceRolled",
              "onNaturalMax", "onCombo", "onStrike", "onHit", "onCrit", "onMiss", "onEcho", "onCounter",
              "onDamageTaken", "onShieldGained", "onShieldBroken", "onSelfDamage", "onKill", "onPotionUsed",
              "onLowHP", "onRoundEnd", "onCombatEnd"], .combat) +
        core(["onDieUpgraded", "onDieAcquired", "onDieMelted"], .dice) +
        exp(.wayRites, ["onRite", "onRiteCharge"], .board) +
        exp(.emberRerolls, ["onReroll"]) +
        exp(.elements, ["onElementApplied", "onStatusTick"], .combat)
    )

    /// TECH §6.2. `and`, `or` and `not` combine other conditions.
    public static let conditions: [String: VocabularyEntry] = index(
        core(["rollIs", "comboAtLeast", "faceIs", "valueIs", "dieIs", "dieTag", "hpBelowPct", "hpAbovePct",
              "floorGte", "stageIs", "tagCount", "chance", "roundGte", "isBoss", "goldGte", "and", "or", "not"]) +
        // Fase 4: F4-21 (roundEvery), F4-40 (strikeEvery).
        core(["roundEvery", "strikeEvery"]) +
        // Fase 6 (F6-2): the own side took no HP or shield damage this round (Waakschild).
        core(["tookNoDamage"]) +
        exp(.wayRites, ["riteIs"]) + exp(.elements, ["elementOn"]) + exp(.emberRerolls, ["emberGte"]) +
        exp(.challenges, ["isElite"])
    )

    /// TECH §6.3.
    public static let effects: [String: VocabularyEntry] = index(
        core(["statAdd", "statMul", "statUp", "heal", "healPct", "addShield", "gainPotionCharge", "selfDamage",
              "gainGold", "gainEngravingToken", "modifyPrice", "bonusDamage", "modifyStrike", "addEcho",
              "critRangeAdd", "comboMultAdd", "dieValueAdd", "setDieValue", "modifyFace", "engrave", "dieCounterAdd",
              "removeEnemyDie", "modifyTileWeights", "placeBeacon", "teleport", "applyStatus", "custom"]) +
        // Fase 4: F4-41 (dealDamage: damage outside a strike), F4-42 (surviveLethal: Laatste Wake).
        core(["dealDamage", "surviveLethal"]) +
        exp(.resonance, ["resonanceBonus"]) + exp(.emberRerolls, ["gainEmber", "gainReroll"]) +
        exp(.elements, ["applyElement"]) + exp(.wayRites, ["riteCharge"]) + exp(.diceControl, ["setPathValue"])
    )

    /// Status effects for `applyStatus` (BALANCING §3.7).
    public static let coreStatuses: Set<String> = ["curse_slow", "scorch", "keen"]
    public static let expansionStatuses: Set<String> = ["burn", "frozen", "chain", "shadow"]

    public static let budgetScopes: Set<String> = ["perStrike", "perRound", "perCombat", "perFloor", "perRun"]
    public static let stackingModes: Set<String> = ["additive", "multiplicative", "highestOnly", "unique"]

    /// Stats that `statAdd` / `statMul` may target (BALANCING §2).
    public static let stats: Set<String> = ["maxHP", "atk", "speed", "critRate", "critDmg", "def", "accuracy",
                                            "evasion", "lifesteal", "regen", "counter", "killRecovery"]

    private static func index(_ entries: [VocabularyEntry]) -> [String: VocabularyEntry] {
        Dictionary(entries.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
    }
}
