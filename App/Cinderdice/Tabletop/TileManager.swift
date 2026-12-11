import Foundation
import Observation

@MainActor
@Observable
final class TileManager {
    private(set) var tiles: [TileData] = []
    
    init() {
        generateCuratedAncientBoard()
    }
    
    func tile(at coordinate: GridCoordinate) -> TileData? {
        let index = coordinate.row * AppConfiguration.gridColumns + coordinate.column
        guard tiles.indices.contains(index) else { return nil }
        return tiles[index]
    }
    
    func tile(byID id: UUID) -> TileData? {
        tiles.first { $0.id == id }
    }
    
    func updateTile(_ updated: TileData) {
        guard let idx = tiles.firstIndex(where: { $0.id == updated.id }) else { return }
        tiles[idx] = updated
    }
    
    func setTileType(_ type: TileType, at coordinate: GridCoordinate) {
        guard var current = tile(at: coordinate) else { return }
        current.type = type
        current.variantIndex = Int.random(in: 0..<4)
        current.loreNote = TileData.defaultLore(for: type, variant: current.variantIndex)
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
                if tiles[idx].coordinate == selectedCoord {
                    tiles[idx].status = .selected
                } else {
                    tiles[idx].status = .normal
                }
            }
        }
    }
    
    /// Generates an atmospheric, symmetric-yet-weathered 10x10 Ancient Arcane layout
    func generateCuratedAncientBoard() {
        var result: [TileData] = []
        result.reserveCapacity(AppConfiguration.totalTiles)
        
        for row in 0..<AppConfiguration.gridRows {
            for col in 0..<AppConfiguration.gridColumns {
                let coord = GridCoordinate(column: col, row: row)
                let distFromCenter = hypot(Double(col) - 4.5, Double(row) - 4.5)
                
                let type: TileType
                var status: TileStatus = .normal
                var resonance = 1
                
                // Inner Arcane Sanctum (Rune & Ember core)
                if distFromCenter < 1.8 {
                    type = (row + col) % 2 == 0 ? .rune : .ember
                    status = .specialTile
                    resonance = 5
                }
                // Cardinal Leylines
                else if col == 4 || col == 5 || row == 4 || row == 5 {
                    type = (row + col) % 3 == 0 ? .ember : .rune
                    resonance = 3
                }
                // Corner Ruins & Ancient Pillars
                else if (col == 0 || col == 9) && (row == 0 || row == 9) {
                    type = .ruined
                    status = .obstacle
                    resonance = 1
                }
                // Outer & Mid Ring
                else {
                    let hash = (row * 13 + col * 7) % 10
                    if hash < 4 {
                        type = .ruined
                    } else if hash < 7 {
                        type = .rune
                        resonance = 2
                    } else {
                        type = .ember
                        resonance = 2
                    }
                }
                
                let variant = (row * 3 + col * 5) % 4
                let heightOffset: Float = type == .ruined ? -0.0015 : (type == .ember ? 0.001 : 0.0)
                
                result.append(
                    TileData(
                        coordinate: coord,
                        type: type,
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
    
    func generateProceduralBoard(runeWeight: Double = 0.40, ruinedWeight: Double = 0.35) {
        var result: [TileData] = []
        result.reserveCapacity(AppConfiguration.totalTiles)
        
        for row in 0..<AppConfiguration.gridRows {
            for col in 0..<AppConfiguration.gridColumns {
                let coord = GridCoordinate(column: col, row: row)
                let roll = Double.random(in: 0..<1)
                let type: TileType
                if roll < runeWeight {
                    type = .rune
                } else if roll < runeWeight + ruinedWeight {
                    type = .ruined
                } else {
                    type = .ember
                }
                
                let variant = Int.random(in: 0..<4)
                let resonance = type == .rune ? Int.random(in: 2...5) : (type == .ember ? Int.random(in: 2...4) : 1)
                
                result.append(
                    TileData(
                        coordinate: coord,
                        type: type,
                        status: .normal,
                        variantIndex: variant,
                        heightOffset: Float.random(in: -0.0015...0.0015),
                        arcaneResonance: resonance
                    )
                )
            }
        }
        
        self.tiles = result
    }
    
    func replaceAllTiles(with loadedTiles: [TileData]) {
        guard loadedTiles.count == AppConfiguration.totalTiles else { return }
        self.tiles = loadedTiles
    }
}