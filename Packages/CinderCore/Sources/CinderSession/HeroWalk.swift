import CinderCore

// The hero's walk on the board (P2-4, F5-114): while the EventPlayer plays the movement events of `confirmMovement`,
// the hero's token goes tile by tile instead of jumping to where the engine already put it. Pure reading of the
// player: it changes nothing and draws nothing (UT-SCR-08).

/// One step of the hero's token: from tile `from` to tile `to`, `progress` of the way (0…1). While the token waits for
/// its first step, `from == to`.
public struct HeroStep: Equatable, Sendable {
    public let from: Int
    public let to: Int
    public let progress: Double
}

extension EventPlayer {
    /// Where the hero's token is while a walk plays; nil when no walk plays (then it stands on the run's position).
    /// Every tile entered is one movement event (`passed` or `landed`), one step forward on a board of `boardSize`
    /// tiles; the tile a step starts from is the one before it.
    public func heroStep(boardSize: Int) -> HeroStep? {
        guard boardSize > 0 else { return nil }
        func before(_ index: Int) -> Int { (index - 1 + boardSize) % boardSize }
        if let current, let index = Self.entered(current.event) {
            let total = duration(of: current.event)
            let remaining = max(.zero, currentEnd - now)
            let progress = total > .zero ? min(max(1 - remaining / total, 0), 1) : 1
            return HeroStep(from: before(index), to: index, progress: progress)
        }
        // Between two steps (de Poort's moments) or before the first: the token waits on the tile of the next step.
        guard let next = queue.lazy.compactMap({ Self.entered($0.event) }).first else { return nil }
        return HeroStep(from: before(next), to: before(next), progress: 1)
    }

    /// The tile a played item enters, if it is a step of the walk.
    static func entered(_ event: PlayedEvent) -> Int? {
        guard case .run(.movement(let move)) = event else { return nil }
        switch move {
        case .passed(let index), .landed(let index): return index
        case .completedFloor, .stoppedAtFinalGate: return nil
        }
    }
}
