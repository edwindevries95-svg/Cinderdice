import Foundation

@MainActor
final class MovementManager {
    /// Calculates valid reachable coordinates using Breadth-First Search respecting terrain movement costs & obstacles
    func reachableTiles(
        from origin: GridCoordinate,
        movementPoints: Int,
        tileManager: TileManager
    ) -> Set<GridCoordinate> {
        var visitedCosts: [GridCoordinate: Int] = [origin: 0]
        var queue: [(GridCoordinate, Int)] = [(origin, 0)]
        var reachable: Set<GridCoordinate> = []
        
        let directions = [(1, 0), (-1, 0), (0, 1), (0, -1)]
        
        while !queue.isEmpty {
            let (current, spent) = queue.removeFirst()
            
            for (dx, dy) in directions {
                let nextCol = current.column + dx
                let nextRow = current.row + dy
                guard (0..<AppConfiguration.gridColumns).contains(nextCol),
                      (0..<AppConfiguration.gridRows).contains(nextRow) else { continue }
                
                let nextCoord = GridCoordinate(column: nextCol, row: nextRow)
                guard let tile = tileManager.tile(at: nextCoord) else { continue }
                
                // Obstacles, restricted tiles & occupied tiles block movement
                if tile.status == .obstacle || tile.status == .restrictedArea || tile.occupyingPieceID != nil {
                    continue
                }
                
                let totalCost = spent + tile.type.movementCost
                if totalCost <= movementPoints {
                    if let prevCost = visitedCosts[nextCoord], prevCost <= totalCost {
                        continue
                    }
                    visitedCosts[nextCoord] = totalCost
                    reachable.insert(nextCoord)
                    queue.append((nextCoord, totalCost))
                }
            }
        }
        
        return reachable
    }
}