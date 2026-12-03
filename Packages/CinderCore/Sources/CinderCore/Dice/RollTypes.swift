// Input and output types of the RollPipeline (GAME_DESIGN §5.3, TECH §5.4).

/// Where a roll happens; picks the RNG stream and which faces a die rolls.
public enum RollContext: String, Codable, Sendable {
    case combat, movement, minigame

    public var stream: RNGStream {
        switch self {
        case .combat: return .combat
        case .movement: return .movement
        case .minigame: return .minigame
        }
    }

    /// Movement rolls the path faces (Bloedsteen 1–6); combat and minigames roll `die.faces`.
    public var faceContext: DieContexts { self == .movement ? .path : .combat }
}

/// Who rolls (for steps 4–5 and the UI).
public enum RollSide: String, Codable, Sendable { case hero, enemy, system }

/// One die that takes part in a roll: a hero instance, or a definition without an instance (enemy dice,
/// Lotstenen, the virtual default Padstenen).
public struct RollDie: Equatable, Sendable {
    public var defID: ContentID
    public var instance: DieInstance?
    /// False for the Voortekensteen: it counts for patterns and rites, not for the steps (GAME_DESIGN X4).
    public var countsForMovement: Bool

    public init(defID: ContentID, instance: DieInstance? = nil, countsForMovement: Bool = true) {
        self.defID = defID; self.instance = instance; self.countsForMovement = countsForMovement
    }

    public static func hero(_ instance: DieInstance, countsForMovement: Bool = true) -> RollDie {
        RollDie(defID: instance.defID, instance: instance, countsForMovement: countsForMovement)
    }
    public static func definition(_ id: ContentID) -> RollDie { RollDie(defID: id) }

    public var iid: DieIID? { instance?.iid }
}

/// What the pipeline needs from the game state besides the dice.
public struct RollEnvironment: Equatable, Sendable {
    /// Combat round (1-based) for the Zandloper; ignored outside combat.
    public var round: Int
    public init(round: Int = 1) { self.round = round }
}

/// One change to a die's value, with its source: the explanation behind every number (TECH P9).
public struct RollTraceEntry: Codable, Equatable, Sendable, CustomStringConvertible {
    public var step: Int
    public var source: String
    public var from: Int
    public var to: Int

    public var description: String { "step \(step) \(source): \(from) → \(to)" }
}

/// The result for one die (TECH §5.4: rolledFace, base, derived, final, isNaturalMax, special, trace).
public struct DieRoll: Codable, Equatable, Sendable {
    /// Position in the roll (row order for the Slagrij).
    public var slot: Int
    public var iid: DieIID?
    public var defID: ContentID
    /// Face index 0–5 from step 1.
    public var rolledFace: Int
    /// Step 2: face value + engravings + counters, clamped to the face caps.
    public var base: Int
    /// Step 3: after Spiegel and Zandloper (= base for other dice).
    public var derived: Int
    /// Value after the steps run so far. Fase 3 step 5 has no modifiers yet: `final == derived`.
    public var final: Int
    /// Special face as rolled (`face.*`), nil for a plain face.
    public var special: ContentID?
    public var isWild: Bool
    /// The die's natural maximum (after engravings), nil where D29 says there is none (Spiegel, ★).
    public var naturalMax: Int?
    /// The rolled base equals the natural maximum: a natural crit (D20).
    public var isNaturalMax: Bool
    /// How many dice this die counts as for combinations (Tweeling: 2).
    public var countsAs: Int
    public var countsForMovement: Bool
    public var rule: DieRule?
    public var trace: [RollTraceEntry]
}

public struct RollResult: Codable, Equatable, Sendable {
    public var context: RollContext
    public var side: RollSide
    public var dice: [DieRoll]
    /// Set when the hero has no Slagstenen: he strikes with the Vuist, a fixed value without a roll.
    public var fist: Int?

    /// Sum of the final values of the dice that move the hero (movement context).
    public var movementTotal: Int { dice.filter(\.countsForMovement).reduce(0) { $0 + $1.final } }

    /// Final values for combination detection, a Tweeling counted twice (D11, CATALOG §5.3).
    public var comboValues: [Int] { dice.flatMap { Array(repeating: $0.final, count: $0.countsAs) } }
}

public enum RollError: Error, Equatable, CustomStringConvertible {
    case unknownDie(ContentID)
    case wrongContext(ContentID, RollContext)
    case notRerollable(ContentID)
    case invalidSlot(Int)
    case malformedDie(String)
    /// A condition that needs state the pipeline does not have (HP, floor, boss …): evaluated in Fase 4.
    case unsupportedCondition(String)
    case badModifier(String)

    public var description: String {
        switch self {
        case .unknownDie(let id): return "\(id) is not a die in the content"
        case .wrongContext(let id, let c): return "\(id) cannot roll in the \(c.rawValue) context"
        case .notRerollable(let id): return "\(id) cannot be rerolled"
        case .invalidSlot(let s): return "no die in slot \(s)"
        case .malformedDie(let why): return why
        case .unsupportedCondition(let c): return "condition '\(c)' cannot be evaluated on a single die"
        case .badModifier(let why): return why
        }
    }
}
