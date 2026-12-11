import Foundation
import RealityKit

/// Component attached to each 3D tile entity so RealityKit raycasts map directly to a GridCoordinate
nonisolated struct TileMetadataComponent: Component {
    let coordinate: GridCoordinate
    let tileID: UUID
}

@MainActor
final class TileInteractionManager {
    /// Tiles per side of the board it places on (F5-123).
    let size: Int

    init(size: Int = AppConfiguration.gridColumns) {
        self.size = size
    }

    func worldPosition(for coordinate: GridCoordinate, heightOffset: Float = 0) -> SIMD3<Float> {
        let halfSpan = AppConfiguration.boardSpan(size: size) / 2.0
        let halfTile = AppConfiguration.tileSize / 2.0
        
        let x = -halfSpan + halfTile + Float(coordinate.column) * AppConfiguration.boardStep
        let z = -halfSpan + halfTile + Float(coordinate.row) * AppConfiguration.boardStep
        let y = (AppConfiguration.tileHeight / 2.0) + heightOffset
        
        return SIMD3<Float>(x, y, z)
    }

    /// The same for a point between cells (the run board's pawn on its way, F5-123): `column` and `row` may be fractional.
    func worldPosition(column: Double, row: Double, heightOffset: Float = 0) -> SIMD3<Float> {
        let halfSpan = AppConfiguration.boardSpan(size: size) / 2.0
        let halfTile = AppConfiguration.tileSize / 2.0
        let x = -halfSpan + halfTile + Float(column) * AppConfiguration.boardStep
        let z = -halfSpan + halfTile + Float(row) * AppConfiguration.boardStep
        return SIMD3<Float>(x, (AppConfiguration.tileHeight / 2.0) + heightOffset, z)
    }
    
    func extractCoordinate(from entity: Entity?) -> GridCoordinate? {
        var current = entity
        while let candidate = current {
            if let meta = candidate.components[TileMetadataComponent.self] {
                return meta.coordinate
            }
            current = candidate.parent
        }
        return nil
    }
}