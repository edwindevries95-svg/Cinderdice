import Foundation
import Observation

@MainActor
@Observable
final class SelectionManager {
    private(set) var selectedCoordinate: GridCoordinate?
    private(set) var hoveredCoordinate: GridCoordinate?
    private(set) var availableMoveCoordinates: Set<GridCoordinate> = []
    
    func select(_ coordinate: GridCoordinate?) {
        if selectedCoordinate == coordinate {
            // Toggle deselection on second click
            selectedCoordinate = nil
            availableMoveCoordinates.removeAll()
        } else {
            selectedCoordinate = coordinate
        }
    }
    
    func setHover(_ coordinate: GridCoordinate?) {
        hoveredCoordinate = coordinate
    }
    
    func setAvailableMoves(_ coordinates: Set<GridCoordinate>) {
        availableMoveCoordinates = coordinates
    }
    
    func clearSelection() {
        selectedCoordinate = nil
        availableMoveCoordinates.removeAll()
    }
}