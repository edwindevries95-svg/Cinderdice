import Foundation
import Observation
import RealityKit
import AppKit

@MainActor
@Observable
final class DiceManager {
    private(set) var lastRoll: DiceRollResult?
    private(set) var rollHistory: [DiceRollResult] = []
    private(set) var isRolling: Bool = false
    
    private var dieEntities: [ModelEntity] = []
    
    func rollDice(count: Int = 2, type: DieType = .d6, in container: Entity) {
        guard !isRolling else { return }
        let values = (0..<count).map { _ in Int.random(in: 1...type.sides) }
        drop(values: values, type: type, in: container)
    }

    /// Drops dice showing `values` that were rolled elsewhere: the run board shows the engine's roll this way and never
    /// rolls itself (F5-123; the engine's RNG streams stay the only source of a run's dice).
    func show(values: [Int], in container: Entity, span: Float = AppConfiguration.totalBoardSpan) {
        drop(values: values, type: .d6, in: container, span: span)
    }

    private func drop(values: [Int], type: DieType, in container: Entity, span: Float = AppConfiguration.totalBoardSpan) {
        isRolling = true
        let count = values.count

        // Remove previous dice meshes
        dieEntities.forEach { $0.removeFromParent() }
        dieEntities.removeAll()

        let boardEdgeX = (span / 2.0) + 0.08

        for i in 0..<count {
            let dieEntity = createArcaneDieEntity()
            let zOffset = Float(i) * 0.075 - Float(count - 1) * 0.0375
            dieEntity.position = SIMD3<Float>(boardEdgeX, 0.24, zOffset)
            container.addChild(dieEntity)
            dieEntities.append(dieEntity)
            
            // Animate drop & tumble onto the stone border
            var target = dieEntity.transform
            target.translation = SIMD3<Float>(boardEdgeX, 0.026, zOffset)
            target.rotation = simd_quatf(
                angle: Float.random(in: 0...(2 * .pi)),
                axis: normalize(SIMD3<Float>(
                    Float.random(in: -1...1),
                    Float.random(in: 0.2...1),
                    Float.random(in: -1...1)
                ))
            )
            dieEntity.move(to: target, relativeTo: container, duration: 0.42, timingFunction: .easeOut)
        }
        
        let result = DiceRollResult(dieType: type, values: values)
        self.lastRoll = result
        self.rollHistory.insert(result, at: 0)
        if self.rollHistory.count > 15 {
            self.rollHistory.removeLast()
        }
        
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            self.isRolling = false
        }
    }
    
    private func createArcaneDieEntity() -> ModelEntity {
        let mesh = MeshResource.generateBox(size: 0.044, cornerRadius: 0.007)
        var mat = PhysicallyBasedMaterial()
        mat.baseColor = .init(tint: NSColor(red: 0.09, green: 0.08, blue: 0.12, alpha: 1.0))
        mat.emissiveColor = .init(color: NSColor(red: 0.85, green: 0.52, blue: 0.18, alpha: 1.0))
        mat.emissiveIntensity = 1.1
        mat.metallic = .init(floatLiteral: 0.65)
        mat.roughness = .init(floatLiteral: 0.28)
        return ModelEntity(mesh: mesh, materials: [mat])
    }
}