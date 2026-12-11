import Foundation

nonisolated enum InteractionMode: String, CaseIterable, Identifiable {
    case inspect = "Inspectie & Spel"
    case tileEditor = "Tegel Editor"
    
    var id: String { rawValue }
}

nonisolated struct GameState {
    var turnNumber: Int = 1
    var activeFaction: PlayerFaction = .ashenOrder
    var interactionMode: InteractionMode = .inspect
    var showCoordinatesOverlay: Bool = true
    var showAtmosphericParticles: Bool = true
}