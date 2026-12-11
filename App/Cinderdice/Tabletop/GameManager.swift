import Foundation
import Observation

@MainActor
@Observable
final class GameManager {
    var state = GameState()
    
    let boardManager = BoardManager()
    let selectionManager = SelectionManager()
    let pieceManager = PieceManager()
    let diceManager = DiceManager()
    let movementManager = MovementManager()
    
    init() {
        pieceManager.spawnInitialDemoPieces(
            in: boardManager.scene.piecesContainer,
            tileManager: boardManager.tileManager
        )
        boardManager.refreshScene()
    }
    
    func handleTileClick(at coordinate: GridCoordinate) {
        // 1. If clicking an available movement tile while a piece is selected -> move piece!
        if state.interactionMode == .inspect,
           let selectedCoord = selectionManager.selectedCoordinate,
           selectionManager.availableMoveCoordinates.contains(coordinate),
           let movingPiece = pieceManager.piece(at: selectedCoord) {
            
            pieceManager.movePiece(
                id: movingPiece.id,
                to: coordinate,
                tileManager: boardManager.tileManager
            )
            selectionManager.clearSelection()
            boardManager.tileManager.clearTransientStatuses(preserving: nil)
            boardManager.refreshScene()
            return
        }
        
        // 2. Standard Tile Selection / Deselection
        selectionManager.select(coordinate)
        boardManager.tileManager.clearTransientStatuses(preserving: selectionManager.selectedCoordinate)
        
        // 3. If newly selected tile contains a piece, highlight reachable movement tiles
        if let activeCoord = selectionManager.selectedCoordinate {
            if let piece = pieceManager.piece(at: activeCoord) {
                let moves = movementManager.reachableTiles(
                    from: activeCoord,
                    movementPoints: piece.archetype.baseMovementRange,
                    tileManager: boardManager.tileManager
                )
                selectionManager.setAvailableMoves(moves)
                for moveCoord in moves {
                    boardManager.tileManager.setTileStatus(.availableMovement, at: moveCoord)
                }
            } else {
                selectionManager.setAvailableMoves([])
            }
            
            if let currentTile = boardManager.tileManager.tile(at: activeCoord),
               currentTile.status == .normal {
                boardManager.tileManager.setTileStatus(.selected, at: activeCoord)
            }
        }
        
        boardManager.refreshScene()
    }
    
    func handleTileHover(at coordinate: GridCoordinate?) {
        guard selectionManager.hoveredCoordinate != coordinate else { return }
        selectionManager.setHover(coordinate)
        boardManager.scene.setHoveredCoordinate(coordinate)
    }
    
    func clearSelection() {
        selectionManager.clearSelection()
        boardManager.tileManager.clearTransientStatuses(preserving: nil)
        boardManager.refreshScene()
    }
}