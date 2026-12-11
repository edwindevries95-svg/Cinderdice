import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class GameViewModel {
    let gameManager = GameManager()
    let boardViewModel: BoardViewModel
    let persistenceManager = PersistenceManager()
    
    var isInspectorVisible: Bool = true
    var statusBannerMessage: String?
    
    init() {
        self.boardViewModel = BoardViewModel(gameManager: gameManager)
    }
    
    var interactionMode: InteractionMode {
        get { gameManager.state.interactionMode }
        set { gameManager.state.interactionMode = newValue }
    }
    
    var showParticles: Bool {
        get { gameManager.state.showAtmosphericParticles }
        set {
            gameManager.state.showAtmosphericParticles = newValue
            gameManager.boardManager.scene.setParticlesEnabled(newValue)
        }
    }
    
    var lastDiceRoll: DiceRollResult? {
        gameManager.diceManager.lastRoll
    }
    
    var allTiles: [TileData] {
        gameManager.boardManager.tileManager.tiles
    }
    
    func generateNewBoard() {
        gameManager.clearSelection()
        gameManager.boardManager.regenerateBoard()
        gameManager.pieceManager.spawnInitialDemoPieces(
            in: gameManager.boardManager.scene.piecesContainer,
            tileManager: gameManager.boardManager.tileManager
        )
        gameManager.boardManager.refreshScene()
        flashBanner("Nieuw procedureel Arcane 10×10 speelbord gegenereerd.")
    }
    
    func resetToDefaultLayout() {
        gameManager.clearSelection()
        gameManager.boardManager.resetToCuratedBoard()
        gameManager.pieceManager.spawnInitialDemoPieces(
            in: gameManager.boardManager.scene.piecesContainer,
            tileManager: gameManager.boardManager.tileManager
        )
        gameManager.boardManager.refreshScene()
        flashBanner("Standaard Cinderdice Sanctum bord hersteld.")
    }
    
    func clearSelection() {
        gameManager.clearSelection()
    }
    
    func rollDice(count: Int = 2, type: DieType = .d6) {
        gameManager.diceManager.rollDice(
            count: count,
            type: type,
            in: gameManager.boardManager.scene.diceContainer
        )
    }
    
    func saveCurrentBoard(name: String, context: ModelContext) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try persistenceManager.saveConfiguration(name: trimmed, tiles: allTiles, context: context)
            flashBanner("Bordconfiguratie '\(trimmed)' opgeslagen.")
        } catch {
            flashBanner("Fout bij opslaan: \(error.localizedDescription)")
        }
    }
    
    func loadBoardConfiguration(_ config: SavedBoardConfiguration) {
        do {
            let decoded = try persistenceManager.decodeTiles(from: config)
            gameManager.clearSelection()
            gameManager.boardManager.applySavedConfiguration(decoded)
            flashBanner("Configuratie '\(config.name)' geladen.")
        } catch {
            flashBanner("Kan configuratie niet laden: \(error.localizedDescription)")
        }
    }
    
    private func flashBanner(_ text: String) {
        statusBannerMessage = text
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            if statusBannerMessage == text {
                statusBannerMessage = nil
            }
        }
    }
}