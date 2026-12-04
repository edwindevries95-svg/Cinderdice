import Foundation

// MovementResolver (Fase 5 step 5.1, GAME_DESIGN §3–§4.2, F5-03, F5-07, F5-12). Walks a number of steps over the
// board and reports, in order, what happens on the way. Pure: no RNG, no state. The roll itself is the existing
// `RollPipeline.rollMovement` (context `movement`, stream `movement`).
//
// - Each step moves one tile forward; past the last index the hero wraps to 0 (de Poort).
// - Arriving at de Poort completes the floor ("Poort = verdieping voltooid").
//   - Below the last floor the floor goes up by one and the move continues; arriving there with the last step is a
//     landing on de Poort, otherwise a passage.
//   - On the last floor (`structure.floorsPerStage`) the move stops at de Poort and the remaining steps are dropped,
//     whether the roll ends exactly there or not (F5-03, F5-12). There is no landing and no next floor; what follows
//     (potion charge, heal, boss fight; F5-07) is the run's rule (step 5.9).
// - Every other tile on the way is passed; the tile where the last step ends is landed on. Arriving at de Poort reports
//   `completedFloor` first, then the passage or landing. Zero steps (only possible with 0-faces) move nothing.

public enum MovementEvent: Codable, Equatable, Sendable {
    /// A tile the hero moves over (passing triggers, e.g. de Poort, beacons).
    case passed(index: Int)
    /// De Poort reached: `floor` is completed.
    case completedFloor(Int)
    /// The tile where the move ends (landing triggers, the encounter).
    case landed(index: Int)
    /// The last floor's Poort reached: the move ends here and `droppedSteps` steps are not walked (F5-03, F5-12).
    case stoppedAtFinalGate(droppedSteps: Int)
}

public struct MovementResult: Codable, Equatable, Sendable {
    public var events: [MovementEvent]
    /// Position after the move.
    public var position: Int
    /// Floor after the move (one higher per completed floor, never above the last floor).
    public var floor: Int
    /// True when the move ended at the last floor's Poort (the boss fight follows, F5-03).
    public var reachedFinalGate: Bool
}

public enum MovementError: Swift.Error, Equatable, CustomStringConvertible {
    case invalidStart(position: Int, floor: Int)
    case negativeSteps(Int)

    public var description: String {
        switch self {
        case .invalidStart(let p, let f): return "cannot move from position \(p) on floor \(f)"
        case .negativeSteps(let s): return "cannot move \(s) steps"
        }
    }
}

public struct MovementResolver: Sendable {
    public let boardSize: Int
    public let lastFloor: Int
    /// De Poort is always index 0 (GAME_DESIGN §4.1).
    public static let gateIndex = 0

    public init(balance: BalanceConfig) {
        boardSize = balance.structure.boardSize
        lastFloor = balance.structure.floorsPerStage
    }

    /// Walks `steps` steps from `position` on `floor`.
    public func move(from position: Int, steps: Int, floor: Int) throws -> MovementResult {
        guard (0..<boardSize).contains(position), (1...lastFloor).contains(floor) else {
            throw MovementError.invalidStart(position: position, floor: floor)
        }
        guard steps >= 0 else { throw MovementError.negativeSteps(steps) }
        var events: [MovementEvent] = []
        var at = position
        var currentFloor = floor
        for step in stride(from: 1, through: steps, by: 1) {
            at = (at + 1) % boardSize
            let last = step == steps
            if at == Self.gateIndex {
                events.append(.completedFloor(currentFloor))
                if currentFloor == lastFloor {
                    events.append(.stoppedAtFinalGate(droppedSteps: steps - step))
                    return MovementResult(events: events, position: at, floor: currentFloor, reachedFinalGate: true)
                }
                currentFloor += 1
            }
            events.append(last ? .landed(index: at) : .passed(index: at))
        }
        return MovementResult(events: events, position: at, floor: currentFloor, reachedFinalGate: false)
    }
}
