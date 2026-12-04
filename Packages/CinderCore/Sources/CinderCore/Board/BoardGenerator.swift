import Foundation

// BoardGenerator (Fase 5 step 5.1, GAME_DESIGN §4.1, BALANCING §8.3). A pure function of content, balance, the
// run's profile and the RNG stream `board`: it reads nothing else and changes nothing but that stream.
//
// - Square board of `structure.boardSize` tiles. The four corners are fixed (GAME_DESIGN §4.1): de Poort (0),
//   het Bouwveld, de Nachtmarkt, de Gokkerskrocht, one per side length.
// - De Smous: one uniform draw per run over the side tiles (F5-01); it never moves and is never refreshed.
// - Side tiles: a weighted draw from `tileWeights` of the profile (core or expanded), in ascending index order.
// - Refresh at a new floor (F5-13): every side tile that is not the Smous and not kept by the caller is redrawn with
//   chance `structure.sideTileRefreshPct`, independently. Beacons are an overlay and never block a redraw (D30); which
//   indices the caller keeps (e.g. shadows, step 5.8) is the caller's rule, not the generator's.
//
// Step 5.1 places tile IDs that exist in the content as kind `tile`; whether a tile is `ready` is checked when it is
// resolved (TileResolver, step 5.3). Every side tile is still a stub in this step.

/// The tiles of one board and the fixed position of the Smous.
public struct BoardLayout: Codable, Equatable, Sendable {
    /// Tile ID per board index.
    public var tiles: [ContentID]
    /// Index of the Smous (F5-01): drawn once per run, never refreshed.
    public var shopIndex: Int

    public init(tiles: [ContentID], shopIndex: Int) { self.tiles = tiles; self.shopIndex = shopIndex }
}

public enum BoardError: Swift.Error, Equatable, CustomStringConvertible {
    case invalidGeometry(boardSize: Int, corners: Int)
    case unknownTile(ContentID)
    case noSideTiles
    case invalidLayout(String)

    public var description: String {
        switch self {
        case .invalidGeometry(let s, let c): return "boardSize \(s) cannot be split into \(c) equal sides with side tiles"
        case .unknownTile(let id): return "tile \(id) in tileWeights or the corners is not a tile in the loaded content"
        case .noSideTiles: return "tileWeights has no tile with a positive weight for this floor"
        case .invalidLayout(let s): return "invalid board layout: \(s)"
        }
    }
}

public struct BoardGenerator: Sendable {
    /// The fixed corners in board order (GAME_DESIGN §4.1); corner k sits at k × side length.
    public static let cornerTiles: [ContentID] = ["tile.gate", "tile.builder_field", "tile.night_market", "tile.gamblers_crypt"]
    /// De Smous (CATALOG §2, F5-01).
    public static let shopTile: ContentID = "tile.shop"
    /// Only in `expanded`/`lab`, from `tileWeights.eliteCampFromFloor` (BALANCING §8.3).
    static let eliteCamp = "tile.elite_camp"

    public let database: ContentDatabase
    public let balance: BalanceConfig
    public let profile: RulesetProfile
    public let boardSize: Int
    public let sideLength: Int

    public init(database: ContentDatabase, balance: BalanceConfig, ruleset: Ruleset) throws {
        self.database = database; self.balance = balance; profile = ruleset.profile
        boardSize = balance.structure.boardSize
        let corners = Self.cornerTiles.count
        guard boardSize % corners == 0, boardSize / corners > 1 else {
            throw BoardError.invalidGeometry(boardSize: boardSize, corners: corners)
        }
        sideLength = boardSize / corners
        for id in Self.cornerTiles + [Self.shopTile] + weights.keys.sorted().map({ ContentID($0) }) {
            guard database[id]?.kind == .tile else { throw BoardError.unknownTile(id) }
        }
    }

    /// The tile weights of the run's profile (BALANCING §8.3).
    var weights: [String: Double] { profile == .core ? balance.tileWeights.core : balance.tileWeights.expanded }

    /// Corner indices in board order: 0, 6, 12, 18 for 24 tiles.
    public var cornerIndices: [Int] { Self.cornerTiles.indices.map { $0 * sideLength } }

    /// Every index that is not a corner, ascending.
    public var sideIndices: [Int] { (0..<boardSize).filter { $0 % sideLength != 0 } }

    /// The weighted side tiles allowed on `floor`, sorted by ID (deterministic order, R-5).
    func sideTable(floor: Int) throws -> (ids: [ContentID], weights: [Double]) {
        let eliteFrom = balance.tileWeights.eliteCampFromFloor
        let entries = weights.keys.sorted()
            .filter { $0 != Self.eliteCamp || floor >= eliteFrom }
            .compactMap { key -> (ContentID, Double)? in
                let w = weights[key]!
                return w > 0 ? (ContentID(key), w) : nil
            }
        guard !entries.isEmpty else { throw BoardError.noSideTiles }
        return (entries.map(\.0), entries.map(\.1))
    }

    /// A new board for the start of a run: the Smous position first, then every side tile in ascending order.
    public func generate(floor: Int, rng: inout RNGStreams) throws -> BoardLayout {
        let table = try sideTable(floor: floor)
        let sides = sideIndices
        return rng.with(.board) { r in
            let shop = sides[r.nextInt(upperBound: sides.count)]
            var tiles = [ContentID](repeating: Self.shopTile, count: boardSize)
            for (k, index) in cornerIndices.enumerated() { tiles[index] = Self.cornerTiles[k] }
            for index in sides where index != shop { tiles[index] = table.ids[r.weightedIndex(table.weights)] }
            return BoardLayout(tiles: tiles, shopIndex: shop)
        }
    }

    /// The board of a new floor (F5-13): each refreshable side tile is redrawn with chance `sideTileRefreshPct`.
    /// Corners, the Smous and the indices in `keep` stay. Returns the new layout and the redrawn indices.
    public func refresh(_ layout: BoardLayout, floor: Int, keep: Set<Int> = [],
                        rng: inout RNGStreams) throws -> (layout: BoardLayout, redrawn: [Int]) {
        try validate(layout)
        let table = try sideTable(floor: floor)
        let pct = balance.structure.sideTileRefreshPct
        var next = layout
        var redrawn: [Int] = []
        rng.with(.board) { r in
            for index in sideIndices where index != layout.shopIndex && !keep.contains(index) {
                guard r.chance(pct) else { continue }
                next.tiles[index] = table.ids[r.weightedIndex(table.weights)]
                redrawn.append(index)
            }
        }
        return (next, redrawn)
    }

    /// The structural rules every layout keeps: size, fixed corners, the Smous on a side tile and nowhere else.
    public func validate(_ layout: BoardLayout) throws {
        guard layout.tiles.count == boardSize else { throw BoardError.invalidLayout("\(layout.tiles.count) tiles, expected \(boardSize)") }
        for (k, index) in cornerIndices.enumerated() where layout.tiles[index] != Self.cornerTiles[k] {
            throw BoardError.invalidLayout("corner \(index) holds \(layout.tiles[index]), expected \(Self.cornerTiles[k])")
        }
        guard sideIndices.contains(layout.shopIndex), layout.tiles[layout.shopIndex] == Self.shopTile else {
            throw BoardError.invalidLayout("the Smous is not on side tile \(layout.shopIndex)")
        }
        let shops = layout.tiles.indices.filter { layout.tiles[$0] == Self.shopTile }
        guard shops == [layout.shopIndex] else { throw BoardError.invalidLayout("Smous at \(shops), expected only \(layout.shopIndex)") }
    }
}
