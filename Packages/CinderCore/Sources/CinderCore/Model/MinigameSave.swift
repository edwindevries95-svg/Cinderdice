import Foundation

// The saved state of a minigame in progress (Fase 5 step 5.7 block 2; DECISION_LOG F5-99 M-2, F5-102, F5-106).
// Only Eenentwintig in the Gokkerskrocht is saved: the Bouwveld and the Fortuinrad are played in the landing step and
// continue through `PendingReward` and `PendingChoice(.blessing)` (M-2). `pendingMinigame` is an optional v3 field,
// absent outside phase `minigame` (phase ⇔ field), so existing saves and fixtures keep their bytes. It decodes strictly
// (F5-55, F5-63, F5-91): an unknown key is a decoding error, so the save is incompatible (P-1).
//
// Nothing of the content is saved besides what the player has done: the bets, the target, the ghost's limit, the
// multipliers and the consolation gold are read from the current content when they are used (the rule of F5-91 V2).

/// One draw of Eenentwintig: the Slagsteen that was drawn and its final value (context `minigame`; F5-102).
public struct TwentyOneDraw: Codable, Equatable, Sendable {
    public var die: DieIID
    public var value: Int

    public init(die: DieIID, value: Int) { self.die = die; self.value = value }

    static let keys: Set<String> = ["die", "value"]

    private struct Stored: Decodable { var die: DieIID; var value: Int }

    public init(from decoder: Decoder) throws {
        let raw = try JSONValue(from: decoder)
        try SavedKeys.check(raw, Self.keys, "pendingMinigame.draws[]", decoder)
        let s = try raw.decode(Stored.self)
        die = s.die; value = s.value
    }
}

/// The game of Eenentwintig in progress on the Gokkerskrocht (F5-99 M-2, F5-102).
public struct PendingMinigame: Codable, Equatable, Sendable {
    /// Where the player is in the game.
    public enum Stage: String, Codable, Sendable {
        /// Before the bet: bet or leave (only leave with an empty Slagrij). No bet, no draws.
        case betting
        /// After the bet: draw or stand. The bet is paid; `draws` holds what was drawn (never bust).
        case drawing
        /// Won with bet 0: choose a common gear or the consolation gold (F5-102, F5-106 E-3).
        case consolation
    }

    /// The board index of the Gokkerskrocht.
    public var tile: Int
    public var stage: Stage
    /// The paid bet; absent before the bet (stage `betting`).
    public var bet: Int?
    /// The player's draws in order; empty before the first draw.
    public var draws: [TwentyOneDraw]

    public init(tile: Int, stage: Stage = .betting, bet: Int? = nil, draws: [TwentyOneDraw] = []) {
        self.tile = tile; self.stage = stage; self.bet = bet; self.draws = draws
    }

    /// The player's total: the sum of the final values (values ≤ 0 count, F5-102).
    public var total: Int { draws.reduce(0) { $0 + $1.value } }

    static let keys: Set<String> = ["tile", "stage", "bet", "draws"]

    private struct Stored: Decodable { var tile: Int; var stage: Stage; var bet: Int?; var draws: [TwentyOneDraw] }

    public init(from decoder: Decoder) throws {
        let raw = try JSONValue(from: decoder)
        try SavedKeys.check(raw, Self.keys, "pendingMinigame", decoder)
        let s = try raw.decode(Stored.self)
        tile = s.tile; stage = s.stage; bet = s.bet; draws = s.draws
    }
}

extension RunState {
    /// The invariants of a pending game (step 5.7 block 2, F5-106): on a generated board, on the Gokkerskrocht; no bet and
    /// no draw before the bet; a bet ≥ 0 after it; the consolation only after a bet of 0; every drawn die is a Slagsteen.
    /// The bet is not checked against the current content's bets, nor the total against the target: a content or balance
    /// change never refuses a saved game (F5-34, F5-63).
    func minigameViolations(_ game: PendingMinigame) -> [String] {
        var v: [String] = []
        if !board.isGenerated { v.append("a pending minigame without a generated board") }
        if !board.tiles.indices.contains(game.tile) {
            v.append("pending minigame on tile \(game.tile) outside the board")
        } else if board.tiles[game.tile] != MinigameRules.gamblersCrypt {
            v.append("pending minigame on tile \(game.tile), which holds \(board.tiles[game.tile]) and not \(MinigameRules.gamblersCrypt)")
        }
        switch game.stage {
        case .betting:
            if game.bet != nil { v.append("a pending minigame with a bet before betting") }
            if !game.draws.isEmpty { v.append("a pending minigame with draws before betting") }
        case .drawing:
            if game.bet == nil { v.append("a pending minigame drawing without a bet") }
        case .consolation:
            if game.bet != 0 { v.append("a pending minigame consolation after a bet of \(game.bet.map(String.init) ?? "none"), not 0") }
        }
        if let bet = game.bet, bet < 0 { v.append("a pending minigame with a negative bet \(bet)") }
        for draw in game.draws where hero.dice.first(where: { $0.iid == draw.die })?.location.area != .row {
            v.append("a pending minigame draw of \(draw.die), which is not a die in the Slagrij")
        }
        return v
    }
}
