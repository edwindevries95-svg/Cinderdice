import Foundation
import Observation
import RealityKit
import AppKit

@MainActor
@Observable
final class PieceManager {
    private(set) var pieces: [PieceModel] = []
    private var pieceEntities: [UUID: ModelEntity] = [:]
    private let interactionManager = TileInteractionManager()
    
    func spawnInitialDemoPieces(in container: Entity, tileManager: TileManager) {
        clearPieces(from: container, tileManager: tileManager)
        
        let starters: [PieceModel] = [
            PieceModel(
                name: "Vaelen, Cinder Warden",
                archetype: .cinderWarden,
                faction: .ashenOrder,
                coordinate: GridCoordinate(column: 0, row: 1) // A2 op de buitenste loopbaan
            ),
            PieceModel(
                name: "Lyra, Rune Weaver",
                archetype: .runeWeaver,
                faction: .violetCoven,
                coordinate: GridCoordinate(column: 9, row: 8) // J9 op de buitenste loopbaan
            )
        ]
        
        for piece in starters {
            addPiece(piece, to: container, tileManager: tileManager)
        }
    }
    
    func addPiece(_ piece: PieceModel, to container: Entity, tileManager: TileManager) {
        pieces.append(piece)
        if var tile = tileManager.tile(at: piece.coordinate) {
            tile.occupyingPieceID = piece.id
            tileManager.updateTile(tile)
        }
        
        let entity = buildPieceEntity(for: piece)
        container.addChild(entity)
        pieceEntities[piece.id] = entity
    }
    
    func movePiece(id: UUID, to target: GridCoordinate, tileManager: TileManager) {
        guard let index = pieces.firstIndex(where: { $0.id == id }) else { return }
        let oldCoord = pieces[index].coordinate
        
        if var oldTile = tileManager.tile(at: oldCoord) {
            oldTile.occupyingPieceID = nil
            tileManager.updateTile(oldTile)
        }
        
        pieces[index].coordinate = target
        
        if var newTile = tileManager.tile(at: target) {
            newTile.occupyingPieceID = id
            tileManager.updateTile(newTile)
        }
        
        if let entity = pieceEntities[id] {
            let worldPos = interactionManager.worldPosition(for: target)
            var transform = entity.transform
            transform.translation = SIMD3<Float>(worldPos.x, AppConfiguration.tileHeight + 0.045, worldPos.z)
            entity.move(to: transform, relativeTo: entity.parent, duration: 0.32, timingFunction: .easeInOut)
        }
    }
    
    func piece(at coordinate: GridCoordinate) -> PieceModel? {
        pieces.first { $0.coordinate == coordinate }
    }
    
    func clearPieces(from container: Entity, tileManager: TileManager) {
        for piece in pieces {
            if var tile = tileManager.tile(at: piece.coordinate) {
                tile.occupyingPieceID = nil
                tileManager.updateTile(tile)
            }
        }
        pieces.removeAll()
        pieceEntities.values.forEach { $0.removeFromParent() }
        pieceEntities.removeAll()
    }
    
    private func buildPieceEntity(for piece: PieceModel) -> ModelEntity {
        let mesh = MeshResource.generateCylinder(height: 0.085, radius: 0.036)
        var mat = PhysicallyBasedMaterial()
        
        switch piece.faction {
        case .ashenOrder:
            mat.baseColor = .init(tint: NSColor(red: 0.72, green: 0.45, blue: 0.22, alpha: 1.0))
            mat.emissiveColor = .init(color: NSColor(red: 0.95, green: 0.40, blue: 0.12, alpha: 1.0))
        case .violetCoven:
            mat.baseColor = .init(tint: NSColor(red: 0.42, green: 0.26, blue: 0.76, alpha: 1.0))
            mat.emissiveColor = .init(color: NSColor(red: 0.56, green: 0.24, blue: 0.95, alpha: 1.0))
        }
        mat.metallic = .init(floatLiteral: 0.78)
        mat.roughness = .init(floatLiteral: 0.30)
        mat.emissiveIntensity = 0.85
        
        let entity = ModelEntity(mesh: mesh, materials: [mat])
        let worldPos = interactionManager.worldPosition(for: piece.coordinate)
        entity.position = SIMD3<Float>(worldPos.x, AppConfiguration.tileHeight + 0.045, worldPos.z)
        return entity
    }
}