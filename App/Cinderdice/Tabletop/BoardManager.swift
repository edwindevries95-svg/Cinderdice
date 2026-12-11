import Foundation
import Observation

@MainActor
@Observable
final class BoardManager {
    let scene = BoardScene()
    let tileManager = TileManager()
    let interactionManager = TileInteractionManager()
    
    init() {
        refreshScene()
    }
    
    func refreshScene() {
        scene.syncTiles(tileManager.tiles)
    }
    
    func regenerateBoard() {
        tileManager.generateProceduralBoard()
        refreshScene()
    }
    
    func resetToCuratedBoard() {
        tileManager.generateCuratedAncientBoard()
        refreshScene()
    }
    
    func updateTileType(_ type: TileType, at coordinate: GridCoordinate) {
        tileManager.setTileType(type, at: coordinate)
        refreshScene()
    }
    
    func updateTileStatus(_ status: TileStatus, at coordinate: GridCoordinate) {
        tileManager.setTileStatus(status, at: coordinate)
        refreshScene()
    }
    
    func applySavedConfiguration(_ tiles: [TileData]) {
        tileManager.replaceAllTiles(with: tiles)
        refreshScene()
    }
}