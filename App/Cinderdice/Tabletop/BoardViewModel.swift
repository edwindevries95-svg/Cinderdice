import Foundation
import Observation
import RealityKit

@MainActor
@Observable
final class BoardViewModel {
    private let gameManager: GameManager
    
    init(gameManager: GameManager) {
        self.gameManager = gameManager
    }
    
    var boardScene: BoardScene {
        gameManager.boardManager.scene
    }
    
    var selectedTile: TileData? {
        guard let coord = gameManager.selectionManager.selectedCoordinate else { return nil }
        return gameManager.boardManager.tileManager.tile(at: coord)
    }
    
    var hoveredTile: TileData? {
        guard let coord = gameManager.selectionManager.hoveredCoordinate else { return nil }
        return gameManager.boardManager.tileManager.tile(at: coord)
    }
    
    var selectedPiece: PieceModel? {
        guard let coord = gameManager.selectionManager.selectedCoordinate else { return nil }
        return gameManager.pieceManager.piece(at: coord)
    }
    
    func onEntityTapped(_ entity: Entity) {
        if let coord = gameManager.boardManager.interactionManager.extractCoordinate(from: entity) {
            gameManager.handleTileClick(at: coord)
        }
    }
    
    func onEntityHovered(_ entity: Entity?) {
        let coord = gameManager.boardManager.interactionManager.extractCoordinate(from: entity)
        gameManager.handleTileHover(at: coord)
    }
    
    func changeTileType(_ type: TileType, for coordinate: GridCoordinate) {
        gameManager.boardManager.updateTileType(type, at: coordinate)
    }
    
    func changeTileStatus(_ status: TileStatus, for coordinate: GridCoordinate) {
        gameManager.boardManager.updateTileStatus(status, at: coordinate)
    }
}