import Foundation
import RealityKit
import simd
import AppKit

/// The hero on the run's board: a small knight of boxes (the user's design, `KnightRig`) with hip pivots for the
/// legs, a body that bobs, a sword on a pivot and a glowing trail for its stroke. The rig holds no clock of its own:
/// `pose(stride:strike:)` puts it in the pose of a moment, and `RunTabletop` calls it every frame from the EventPlayer's
/// progress, so speed, Skip, Instant and Reduce Motion work as for everything else on the board.
@MainActor
final class KnightRig {
    /// The knight, its feet at the origin, facing +z before `face(yaw:)`.
    let root = Entity()
    private let bodyPivot = Entity()
    private let leftLegPivot = Entity()
    private let rightLegPivot = Entity()
    private let weaponPivot = Entity()
    private let slashArcEntity: ModelEntity

    /// Compact scale suited for board tiles.
    private let scaleFactor: Float = 0.72
    /// The body's height on its hips at rest.
    private static let bodyRest: Float = 0.028

    init(accentColor: NSColor = NSColor(red: 0.86, green: 0.64, blue: 0.24, alpha: 1.0)) {
        root.name = "HeroKnight"
        root.scale = SIMD3<Float>(repeating: scaleFactor)

        var armorMat = PhysicallyBasedMaterial()
        armorMat.baseColor = .init(tint: NSColor(red: 0.16, green: 0.16, blue: 0.20, alpha: 1.0))
        armorMat.metallic = .init(floatLiteral: 0.78)
        armorMat.roughness = .init(floatLiteral: 0.32)

        var trimMat = PhysicallyBasedMaterial()
        trimMat.baseColor = .init(tint: accentColor)
        trimMat.metallic = .init(floatLiteral: 0.85)
        trimMat.roughness = .init(floatLiteral: 0.26)

        var visorGlowMat = PhysicallyBasedMaterial()
        visorGlowMat.baseColor = .init(tint: NSColor(red: 0.98, green: 0.45, blue: 0.14, alpha: 1.0))
        visorGlowMat.emissiveColor = .init(color: NSColor(red: 1.0, green: 0.42, blue: 0.10, alpha: 1.0))
        visorGlowMat.emissiveIntensity = 2.6

        var bladeMat = PhysicallyBasedMaterial()
        bladeMat.baseColor = .init(tint: NSColor(red: 0.78, green: 0.82, blue: 0.90, alpha: 1.0))
        bladeMat.metallic = .init(floatLiteral: 0.92)
        bladeMat.roughness = .init(floatLiteral: 0.18)

        var slashMat = PhysicallyBasedMaterial()
        slashMat.baseColor = .init(tint: NSColor(red: 0.98, green: 0.52, blue: 0.18, alpha: 0.85))
        slashMat.emissiveColor = .init(color: NSColor(red: 1.0, green: 0.48, blue: 0.14, alpha: 1.0))
        slashMat.emissiveIntensity = 3.2
        slashMat.blending = .transparent(opacity: .init(floatLiteral: 0.75))

        // 1. Legs with hip pivots.
        leftLegPivot.position = SIMD3<Float>(-0.015, 0.028, 0)
        rightLegPivot.position = SIMD3<Float>(0.015, 0.028, 0)

        let legMesh = MeshResource.generateBox(size: SIMD3<Float>(0.016, 0.028, 0.018), cornerRadius: 0.003)
        let leftLeg = ModelEntity(mesh: legMesh, materials: [armorMat])
        leftLeg.position = SIMD3<Float>(0, -0.014, 0)
        leftLegPivot.addChild(leftLeg)

        let rightLeg = ModelEntity(mesh: legMesh, materials: [armorMat])
        rightLeg.position = SIMD3<Float>(0, -0.014, 0)
        rightLegPivot.addChild(rightLeg)

        root.addChild(leftLegPivot)
        root.addChild(rightLegPivot)

        // 2. Torso, pauldrons and helmet inside the body pivot.
        bodyPivot.position = SIMD3<Float>(0, Self.bodyRest, 0)
        root.addChild(bodyPivot)

        let torso = ModelEntity(
            mesh: MeshResource.generateBox(size: SIMD3<Float>(0.044, 0.042, 0.028), cornerRadius: 0.005),
            materials: [armorMat]
        )
        torso.position = SIMD3<Float>(0, 0.021, 0)
        bodyPivot.addChild(torso)

        for side: Float in [-1.0, 1.0] {
            let pauldron = ModelEntity(
                mesh: MeshResource.generateBox(size: SIMD3<Float>(0.020, 0.018, 0.026), cornerRadius: 0.004),
                materials: [trimMat]
            )
            pauldron.position = SIMD3<Float>(side * 0.028, 0.036, 0)
            bodyPivot.addChild(pauldron)
        }

        let helm = ModelEntity(
            mesh: MeshResource.generateBox(size: SIMD3<Float>(0.032, 0.030, 0.032), cornerRadius: 0.005),
            materials: [armorMat]
        )
        helm.position = SIMD3<Float>(0, 0.058, 0)
        bodyPivot.addChild(helm)

        let visorSlit = ModelEntity(
            mesh: MeshResource.generateBox(size: SIMD3<Float>(0.022, 0.005, 0.006), cornerRadius: 0.001),
            materials: [visorGlowMat]
        )
        visorSlit.position = SIMD3<Float>(0, 0.058, 0.015)
        bodyPivot.addChild(visorSlit)

        let plume = ModelEntity(
            mesh: MeshResource.generateCone(height: 0.022, radius: 0.008),
            materials: [trimMat]
        )
        plume.position = SIMD3<Float>(0, 0.080, -0.004)
        plume.orientation = simd_quatf(angle: -0.35, axis: SIMD3<Float>(1, 0, 0))
        bodyPivot.addChild(plume)

        // 3. The sword on a pivot at the right side, for the sweeping stroke.
        weaponPivot.position = SIMD3<Float>(0.034, 0.036, 0.005)
        bodyPivot.addChild(weaponPivot)

        let hilt = ModelEntity(
            mesh: MeshResource.generateBox(size: SIMD3<Float>(0.022, 0.006, 0.008), cornerRadius: 0.001),
            materials: [trimMat]
        )
        hilt.position = SIMD3<Float>(0, 0.006, 0.006)
        weaponPivot.addChild(hilt)

        let blade = ModelEntity(
            mesh: MeshResource.generateBox(size: SIMD3<Float>(0.008, 0.054, 0.004), cornerRadius: 0.001),
            materials: [bladeMat]
        )
        blade.position = SIMD3<Float>(0, 0.035, 0.006)
        weaponPivot.addChild(blade)

        // 4. The glowing trail of the stroke, hidden outside it.
        let arcMesh = MeshResource.generateBox(size: SIMD3<Float>(0.075, 0.004, 0.036), cornerRadius: 0.008)
        slashArcEntity = ModelEntity(mesh: arcMesh, materials: [slashMat])
        slashArcEntity.position = SIMD3<Float>(0.015, 0.044, 0.045)
        slashArcEntity.orientation = simd_quatf(angle: 0.45, axis: SIMD3<Float>(0, 0, 1))
        slashArcEntity.isEnabled = false
        bodyPivot.addChild(slashArcEntity)
    }

    /// Turns the knight to look along `yaw` (radians around +y; 0 looks along +z, `atan2(dx, dz)` looks along (dx, dz)).
    func face(yaw: Float) {
        root.orientation = simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0))
    }

    /// The pose of one moment. `stride` (0…1) is how far one step from a tile to the next has played: one full swing
    /// of the legs with the body bobbing on each half; 0 and 1 stand still. `strike` (0…1) is how far a sword stroke has
    /// played: wind-up, sweep with the glowing trail, and back to rest (the user's 145, 150 and 160 ms); nil for none.
    func pose(stride: Double, strike: Double?) {
        let wave = Float(sin(min(max(stride, 0), 1) * 2 * .pi))
        let swing: Float = 0.55 * wave
        leftLegPivot.orientation = simd_quatf(angle: swing, axis: SIMD3<Float>(1, 0, 0))
        rightLegPivot.orientation = simd_quatf(angle: -swing, axis: SIMD3<Float>(1, 0, 0))
        var bodyPosition = SIMD3<Float>(0, Self.bodyRest + 0.005 * abs(wave), 0)
        var bodyTurn = simd_quatf(angle: 0, axis: SIMD3<Float>(0, 1, 0))
        var weaponTurn = simd_quatf(angle: 0, axis: SIMD3<Float>(1, 0, 0))
        slashArcEntity.isEnabled = false

        if let strike {
            let rest = simd_quatf(angle: 0, axis: SIMD3<Float>(0, 1, 0))
            let windUpWeapon = simd_quatf(angle: 1.15, axis: SIMD3<Float>(1, 0, 0)) * simd_quatf(angle: -0.45, axis: SIMD3<Float>(0, 0, 1))
            let windUpBody = simd_quatf(angle: -0.25, axis: SIMD3<Float>(0, 1, 0))
            let slashWeapon = simd_quatf(angle: -1.35, axis: SIMD3<Float>(1, 0, 0)) * simd_quatf(angle: 0.55, axis: SIMD3<Float>(0, 0, 1))
            let slashBody = simd_quatf(angle: 0.32, axis: SIMD3<Float>(0, 1, 0))
            let lunge = SIMD3<Float>(0, 0.025, 0.008)
            let rested = SIMD3<Float>(0, Self.bodyRest, 0)
            // The three parts of the stroke as shares of its length: 145, 150 and 160 of 455 ms.
            let t = Float(min(max(strike, 0), 1))
            let windUpEnd: Float = 145.0 / 455.0, sweepEnd: Float = 295.0 / 455.0
            if t < windUpEnd {
                let k = Self.ease(t / windUpEnd)
                weaponTurn = simd_slerp(rest, windUpWeapon, k)
                bodyTurn = simd_slerp(rest, windUpBody, k)
            } else if t < sweepEnd {
                let k = Self.ease((t - windUpEnd) / (sweepEnd - windUpEnd))
                weaponTurn = simd_slerp(windUpWeapon, slashWeapon, k)
                bodyTurn = simd_slerp(windUpBody, slashBody, k)
                bodyPosition = rested + (lunge - rested) * k
                slashArcEntity.isEnabled = true
            } else {
                let k = Self.ease((t - sweepEnd) / (1 - sweepEnd))
                weaponTurn = simd_slerp(slashWeapon, rest, k)
                bodyTurn = simd_slerp(slashBody, rest, k)
                bodyPosition = lunge + (rested - lunge) * k
            }
        }
        bodyPivot.position = bodyPosition
        bodyPivot.orientation = bodyTurn
        weaponPivot.orientation = weaponTurn
    }

    private static func ease(_ x: Float) -> Float {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
