import Foundation
import Observation

@MainActor
@Observable
final class TileManager {
    private(set) var tiles: [TileData] = []
    /// Tiles per side: 10 for the sandbox, the engine's square for the run's board (F5-123).
    let size: Int
    
    init(size: Int = AppConfiguration.gridColumns) {
        self.size = size
        generateCuratedAncientBoard()
    }
    
    func tile(at coordinate: GridCoordinate) -> TileData? {
        guard (0..<size).contains(coordinate.column), (0..<size).contains(coordinate.row) else { return nil }
        let index = coordinate.row * size + coordinate.column
        guard tiles.indices.contains(index) else { return nil }
        return tiles[index]
    }
    
    func updateTile(_ updated: TileData) {
        guard let idx = tiles.firstIndex(where: { $0.id == updated.id }) else { return }
        tiles[idx] = updated
    }
    
    func setTileType(_ type: TileType, at coordinate: GridCoordinate) {
        guard var current = tile(at: coordinate) else { return }
        current.type = type
        current.variantIndex = Int.random(in: 0..<4)
        current.loreNote = TileData.defaultLore(for: type, zone: current.zone, variant: current.variantIndex)
        updateTile(current)
    }
    
    func setTileStatus(_ status: TileStatus, at coordinate: GridCoordinate) {
        guard var current = tile(at: coordinate) else { return }
        current.status = status
        updateTile(current)
    }
    
    func clearTransientStatuses(preserving selectedCoord: GridCoordinate?) {
        for idx in tiles.indices {
            let status = tiles[idx].status
            if status == .selected || status == .availableMovement {
                tiles[idx].status = (tiles[idx].coordinate == selectedCoord) ? .selected : .normal
            }
        }
    }
    
    /// Builds the 10x10 Diamond-Loop & Sunken Boss Sanctum layout matching the reference architecture
    func generateCuratedAncientBoard() {
        var result: [TileData] = []
        result.reserveCapacity(size * size)
        
        for row in 0..<size {
            for col in 0..<size {
                let coord = GridCoordinate(column: col, row: row)
                
                let zone: BoardZone
                let type: TileType
                var status: TileStatus = .normal
                var heightOffset: Float = 0.0
                var resonance = 1
                
                if coord.onCorner(size: size) {
                    // 4 Corner Landmarks (Gate, Chest, Ballista/Altar, Trap)
                    zone = .cornerLandmark
                    type = .rune
                    status = .specialTile
                    heightOffset = 0.014
                    resonance = 4
                } else if coord.onOuterTrack(size: size) {
                    // Main elevated 36-tile perimeter track
                    zone = .outerTrack
                    heightOffset = 0.008
                    let step = (row * 11 + col * 7) % 6
                    if step == 0 || step == 3 {
                        type = .rune
                        resonance = 3
                    } else if step == 1 || step == 4 {
                        type = .ruined
                        resonance = 1
                    } else {
                        type = .ember
                        resonance = 2
                    }
                } else if coord.inSanctum(size: size) {
                    // Sunken Central Arena Floor (6x6 pit)
                    zone = .innerSanctum
                    heightOffset = -0.026
                    let isCenterCore = ((size - 1) / 2...size / 2).contains(col) && ((size - 1) / 2...size / 2).contains(row)
                    type = isCenterCore ? .ember : .ruined
                    if isCenterCore {
                        status = .specialTile
                        resonance = 5
                    }
                } else {
                    // Retaining Wall Ring (row/col 1 or 8) separating outer track from sunken pit
                    zone = .sanctumWall
                    type = .ruined
                    status = .obstacle
                    heightOffset = 0.018
                    resonance = 2
                }
                
                let variant = (row * 3 + col * 5) % 4
                result.append(
                    TileData(
                        coordinate: coord,
                        type: type,
                        zone: zone,
                        status: status,
                        variantIndex: variant,
                        heightOffset: heightOffset,
                        arcaneResonance: resonance
                    )
                )
            }
        }
        
        self.tiles = result
    }
    
    func generateProceduralBoard() {
        generateCuratedAncientBoard()
        for idx in tiles.indices where tiles[idx].zone == .outerTrack {
            let randomType = TileType.allCases.randomElement() ?? .rune
            tiles[idx].type = randomType
            tiles[idx].variantIndex = Int.random(in: 0..<4)
            tiles[idx].loreNote = TileData.defaultLore(for: randomType, zone: .outerTrack, variant: tiles[idx].variantIndex)
        }
    }
    
    func replaceAllTiles(with loadedTiles: [TileData]) {
        guard loadedTiles.count == size * size else { return }
        self.tiles = loadedTiles
    }
}