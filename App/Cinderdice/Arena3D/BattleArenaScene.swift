import Foundation
import RealityKit
import SwiftUI
import simd
import AppKit
import CinderCore

/// What the 3D arena shows at one tick of its clock: the frame of the fight, the enemy and its phase, the camera and
/// the clock of the idle motion (torches, breath, floating; 0 with Reduce Motion).
struct BattleArenaState: Equatable {
    var frame: BattleArenaFrame
    var enemy: ContentID
    /// F6-8: the enemies of a group fight behind the front, in order.
    var waiting: [ContentID] = []
    var phase: Int
    var camera: BattleArenaCamera
    var time: Double
    var still: Bool
}

/// The fight's own place in 3D (F5-147, user 2026-12-13: "een aparte battle arena, waar ik met het poppetje die op het
/// bord rond loopt ook in de arena mee vecht"): a round stone dais with an ember rim and a gold inlay on a floor of
/// flagstones, a half ring of pillars with arches behind it, torches on the pillars, two braziers at the sides, a far
/// light in the enemy's colour (a boss's tint) and embers drifting up. On it the hero, the same knight as on the board
/// (`KnightRig`), and the enemy in the knight's style (`EnemyRig`). It holds no clock: `apply(_:)` puts everything in
/// the state of one moment, so speed, Skip, Instant and Reduce Motion work as for the rest of the arena.
@MainActor
final class BattleArenaScene {
    let root = Entity()
    private let camera = PerspectiveCamera()
    private let key = DirectionalLight()
    private let farLight = PointLight()
    private let farGlow: ModelEntity
    private var tintKey = ""
    private var torchFlames: [ModelEntity] = []
    private var braziers: [(flame: ModelEntity, light: PointLight)] = []
    private let embers = Entity()

    private let heroHolder = Entity()
    private let knight = KnightRig()
    private let heroShadow: ModelEntity
    private let enemyHolder = Entity()
    private let enemyShadow: ModelEntity
    private var enemyRig: EnemyRig?
    private var enemyID: ContentID?
    /// F6-8: the enemies of a group that wait behind the front, smaller, on the dais behind it.
    private let waitingHolder = Entity()
    private var waitingRigs: [EnemyRig] = []
    private var waitingIDs: [ContentID] = []

    private let hurtLight = PointLight()
    private let effectLight = PointLight()
    private let slashWhite: ModelEntity
    private let slashGold: ModelEntity
    /// The slash of the enemy's own attack, in its colour (F6-7: orange fire, violet runes); white without one.
    private let slashEnemy: ModelEntity
    private let impactRing: ModelEntity
    private let statusRing: ModelEntity
    private var sparks: [ModelEntity] = []
    private var motes: [ModelEntity] = []
    private var moteKey = ""

    /// The knight's size in the arena: as tall as a medium enemy's shoulders.
    private static let knightScale: Float = 1.3
    private static let heroYaw: Float = atan2(1, 0.45)
    private static let enemyYaw: Float = atan2(-1, 0.45)

    init() {
        root.name = "BattleArena"
        farGlow = ModelEntity(mesh: .generateCylinder(height: 0.001, radius: 0.2), materials: [Self.unlit(.orange, opacity: 0.3)])
        heroShadow = Self.blob()
        enemyShadow = Self.blob()
        slashWhite = ModelEntity(mesh: Self.crescent(), materials: [Self.unlit(.white, opacity: 1)])
        slashGold = ModelEntity(mesh: Self.crescent(), materials: [Self.unlit(NSColor(red: 1, green: 0.82, blue: 0.32, alpha: 1), opacity: 1)])
        slashEnemy = ModelEntity(mesh: Self.crescent(), materials: [Self.unlit(.white, opacity: 1)])
        impactRing = ModelEntity(mesh: Self.annulus(), materials: [Self.unlit(.white, opacity: 1)])
        statusRing = ModelEntity(mesh: Self.annulus(), materials: [Self.unlit(NSColor(red: 0.72, green: 0.38, blue: 1, alpha: 1), opacity: 1)])

        buildFloor()
        buildPillars()
        buildBraziers()
        buildLights()
        buildEmbers()

        knight.face(yaw: Self.heroYaw)
        heroHolder.addChild(knight.root)
        heroHolder.scale = SIMD3<Float>(repeating: Self.knightScale)
        root.addChild(heroHolder)
        root.addChild(enemyHolder)
        root.addChild(waitingHolder)
        root.addChild(heroShadow)
        root.addChild(enemyShadow)

        for effect in [slashWhite, slashGold, slashEnemy, impactRing, statusRing] {
            effect.isEnabled = false
            root.addChild(effect)
        }
        let sparkMesh = MeshResource.generateSphere(radius: 0.0022)
        for i in 0..<22 {
            let colour = i % 2 == 0 ? NSColor(red: 1, green: 0.78, blue: 0.32, alpha: 1) : NSColor(red: 1, green: 0.45, blue: 0.15, alpha: 1)
            let spark = ModelEntity(mesh: sparkMesh, materials: [Self.unlit(colour, opacity: 1)])
            spark.isEnabled = false
            sparks.append(spark)
            root.addChild(spark)
        }
        let moteMesh = MeshResource.generateSphere(radius: 0.0018)
        for _ in 0..<18 {
            let mote = ModelEntity(mesh: moteMesh, materials: [Self.unlit(.white, opacity: 1)])
            mote.isEnabled = false
            motes.append(mote)
            root.addChild(mote)
        }

        root.addChild(camera)
        camera.camera.fieldOfViewInDegrees = BattleArenaCamera.fieldOfView
        camera.look(at: BattleArenaCamera().target, from: BattleArenaCamera().position, relativeTo: nil)
    }

    // MARK: Apply

    func apply(_ state: BattleArenaState) {
        if state.enemy != enemyID { setEnemy(state.enemy) }
        if state.waiting != waitingIDs { setWaiting(state.waiting) }
        for (i, rig) in waitingRigs.enumerated() {
            rig.pose(stride: 0, attack: nil, time: state.time + Double(i) * 0.7)
        }
        applyTint(enemy: state.enemy, phase: state.phase)
        let frame = state.frame, time = state.time

        // The camera, shaken after a crit and at a boss's change of phase.
        let shake = Float(frame.shake)
        let jolt = SIMD3<Float>(Float(sin(time * 90)) * 0.004, Float(cos(time * 70)) * 0.0025, 0) * shake
        camera.look(at: state.camera.target + jolt, from: state.camera.position + jolt, relativeTo: nil)

        // The fighters.
        let enemyScale = enemyRig.map { _ in Float(EnemyWeight.of(state.enemy).scale) } ?? 1
        let run = 2 * BattleArenaCamera.half - (0.055 + 0.02 * enemyScale)
        let heroPosition = place(frame.hero, home: -BattleArenaCamera.half, toward: 1, run: run)
        let enemyPosition = place(frame.enemy, home: BattleArenaCamera.half, toward: -1, run: run)
        heroHolder.position = heroPosition
        let fall = Float(min(max(frame.hero.fallen, 0), 1))
        heroHolder.orientation = simd_quatf(angle: fall * .pi * 0.45, axis: SIMD3<Float>(0, 0, 1))
        let breath = frame.hero.attack == nil && frame.hero.stride == 0 && fall == 0 ? Float(sin(time * 2 * .pi / 3.4)) : 0
        heroHolder.scale = SIMD3<Float>(1, 1 + 0.012 * breath, 1) * Self.knightScale
        knight.pose(stride: frame.hero.stride, strike: frame.hero.attack)
        heroShadow.position = SIMD3<Float>(heroPosition.x, BattleArenaCamera.floorY + 0.0006, heroPosition.z)

        let crumble = Float(min(max(frame.enemy.fallen, 0), 1))
        enemyHolder.position = enemyPosition - SIMD3<Float>(0, 0.02 * crumble, 0)
        enemyHolder.scale = SIMD3<Float>(repeating: 1 - 0.3 * crumble)
        enemyHolder.components.set(OpacityComponent(opacity: 1 - crumble))
        enemyHolder.isEnabled = crumble < 1
        enemyRig?.pose(stride: frame.enemy.stride, attack: frame.enemy.attack, time: time)
        enemyShadow.position = SIMD3<Float>(enemyPosition.x, BattleArenaCamera.floorY + 0.0006, enemyPosition.z)
        enemyShadow.isEnabled = crumble < 1
        let enemyChest = enemyRig?.chest ?? 0.05, enemyTop = enemyRig?.top ?? 0.09
        let heroChest: Float = 0.05

        // The red of a hit taken.
        let hurtSide: RollSide = frame.hero.hurt >= frame.enemy.hurt ? .hero : .enemy
        let hurt = Float(max(frame.hero.hurt, frame.enemy.hurt))
        let hurtAt = hurtSide == .hero ? heroPosition + SIMD3<Float>(0.02, heroChest, 0.06)
                                       : enemyPosition + SIMD3<Float>(-0.02, enemyChest, 0.06)
        hurtLight.position = hurtAt
        hurtLight.light.intensity = hurt * 1100

        // The slash over the defender, the sparks and the ring of a hit.
        slashWhite.isEnabled = false
        slashGold.isEnabled = false
        slashEnemy.isEnabled = false
        impactRing.isEnabled = false
        for spark in sparks { spark.isEnabled = false }
        if let slash = frame.slash {
            let onEnemy = slash.on == .enemy
            let centre = (onEnemy ? enemyPosition + SIMD3<Float>(0, enemyChest, 0) : heroPosition + SIMD3<Float>(0, heroChest, 0))
                + SIMD3<Float>(0, 0, 0.035)
            showSlash(slash, at: centre, size: onEnemy ? 0.05 * enemyScale : 0.05, fromLeft: onEnemy)
        }

        // Heal, potion and status: motes rising and a light; a defeated enemy crumbles to rising embers.
        effectLight.light.intensity = 0
        statusRing.isEnabled = false
        if crumble > 0 && crumble < 1 {
            showMotes(key: "ember", colour: NSColor(red: 1, green: 0.55, blue: 0.2, alpha: 1), at: enemyPosition,
                      height: enemyTop, progress: Double(crumble))
        } else if let glow = frame.glow {
            let at = glow.on == .hero ? heroPosition : enemyPosition
            let chest = glow.on == .hero ? heroChest : enemyChest
            let colour: NSColor
            switch glow.kind {
            case .heal: colour = NSColor(red: 0.45, green: 0.95, blue: 0.5, alpha: 1)
            case .potion: colour = NSColor(red: 1, green: 0.45, blue: 0.55, alpha: 1)
            case .status: colour = NSColor(red: 0.72, green: 0.38, blue: 1, alpha: 1)
            }
            let pulse = Float(sin(.pi * min(max(glow.progress, 0), 1)))
            effectLight.light.color = colour
            effectLight.light.intensity = 700 * pulse
            effectLight.position = at + SIMD3<Float>(0, chest, 0.07)
            if glow.kind == .status {
                let k = Float(glow.progress)
                statusRing.isEnabled = true
                statusRing.position = at + SIMD3<Float>(0, chest, 0.03)
                statusRing.scale = SIMD3<Float>(repeating: 0.02 + 0.035 * k)
                statusRing.components.set(OpacityComponent(opacity: 0.85 * (1 - k)))
                hideMotes()
            } else {
                showMotes(key: glow.kind == .heal ? "heal" : "potion", colour: colour, at: at, height: chest * 2,
                          progress: glow.progress)
            }
        } else {
            hideMotes()
        }

        // Torches and braziers flicker; a lost fight dims the arena.
        let dim: Float = frame.defeated ? 0.45 : 1
        key.light.intensity = 2400 * dim
        for (i, flame) in torchFlames.enumerated() {
            let f = Float(sin(time * 11 + Double(i) * 1.7) * 0.5 + sin(time * 17 + Double(i)) * 0.5)
            flame.scale = SIMD3<Float>(1 + 0.08 * f, 1.8 + 0.25 * f, 1 + 0.08 * f)
        }
        for (i, brazier) in braziers.enumerated() {
            let f = Float(sin(time * 9 + Double(i) * 2.3) * 0.6 + sin(time * 23 + Double(i)) * 0.4)
            brazier.flame.scale = SIMD3<Float>(1 + 0.1 * f, 1.6 + 0.3 * f, 1 + 0.1 * f)
            brazier.light.light.intensity = (560 + 90 * f) * dim
        }
        farLight.light.intensity = 1300 * dim
        embers.isEnabled = !state.still
    }

    /// A fighter's place: its home on the x axis, run in `toward` the other by `advance` × `run`, knocked back, shaken
    /// and hopping aside to dodge.
    private func place(_ pose: BattleFighterPose, home: Float, toward: Float, run: Float) -> SIMD3<Float> {
        var x = home + toward * Float(pose.advance) * run
        x -= toward * 0.03 * Float(pose.knock)
        x += 0.005 * Float(pose.shake)
        x -= toward * 0.02 * Float(pose.dodge)
        let lift = pose.stride > 0 && pose.stride < 1 ? 0.004 * Float(abs(sin(pose.stride * .pi))) : 0
        return SIMD3<Float>(x, BattleArenaCamera.floorY + lift + 0.018 * Float(pose.dodge), -0.015 * Float(pose.dodge))
    }

    private func setEnemy(_ enemy: ContentID) {
        enemyRig?.root.removeFromParent()
        let rig = EnemyRig(enemy: enemy)
        rig.root.orientation = simd_quatf(angle: Self.enemyYaw, axis: SIMD3<Float>(0, 1, 0))
        enemyHolder.addChild(rig.root)
        enemyRig = rig
        enemyID = enemy
        let size = Float(EnemyWeight.of(enemy).scale)
        let colour = EnemyFigureRenderer.kind(of: enemy).slash.map { NSColor($0) } ?? .white
        slashEnemy.model?.materials = [Self.unlit(colour, opacity: 1)]
        enemyShadow.scale = SIMD3<Float>(size, 1, size) * (rig.floats ? 0.75 : 1)
    }

    /// Places the waiting enemies of a group behind the front, to the far side, one behind the other (F6-8).
    private func setWaiting(_ ids: [ContentID]) {
        for rig in waitingRigs { rig.root.removeFromParent() }
        waitingRigs = ids.enumerated().map { i, id in
            let rig = EnemyRig(enemy: id)
            let k = Float(i + 1)
            rig.root.position = SIMD3<Float>(BattleArenaCamera.half + 0.035 * k, BattleArenaCamera.floorY, -0.05 * k)
            rig.root.orientation = simd_quatf(angle: Self.enemyYaw, axis: SIMD3<Float>(0, 1, 0))
            rig.root.scale *= 0.85
            waitingHolder.addChild(rig.root)
            return rig
        }
        waitingIDs = ids
    }

    private func applyTint(enemy: ContentID, phase: Int) {
        let tint = BossTint.color(enemy, phase: phase).map { NSColor($0) }
            ?? NSColor(red: 0.98, green: 0.5, blue: 0.18, alpha: 1)
        let tintKey = "\(enemy.rawValue) \(phase)"
        guard tintKey != self.tintKey else { return }
        self.tintKey = tintKey
        farLight.light.color = tint
        farGlow.model?.materials = [Self.unlit(tint, opacity: 0.3)]
    }

    private func showSlash(_ slash: BattleArenaFrame.Slash, at centre: SIMD3<Float>, size: Float, fromLeft: Bool) {
        let t = slash.progress, impact = ArenaMoment.impactAt
        let sweep = Float(min(max((t - (impact - 0.08)) / 0.22, 0), 1))
        let fade = Float(1 - min(max((t - impact - 0.12) / 0.3, 0), 1))
        if sweep > 0 && fade > 0 {
            // The hero's crit is gold; an enemy with its own colour strikes in that colour, crit or not.
            let own = slash.on == .hero && EnemyFigureRenderer.kind(of: enemyID ?? "").slash != nil
            let arc = own ? slashEnemy : (slash.crit ? slashGold : slashWhite)
            arc.isEnabled = true
            arc.position = centre
            // Sweeping down through the defender: clockwise from the left, mirrored from the right.
            arc.orientation = simd_quatf(angle: 0.7 - 2.1 * sweep, axis: SIMD3<Float>(0, 0, 1))
            arc.scale = SIMD3<Float>(fromLeft ? size : -size, size, size) * (slash.crit ? 1.2 : 1)
            arc.components.set(OpacityComponent(opacity: fade * (slash.hit ? 0.95 : 0.35)))
        }
        guard slash.hit, t >= impact else { return }
        let k = Float((t - impact) / (1 - impact))
        let count = slash.crit ? sparks.count : 14
        for (i, spark) in sparks.prefix(count).enumerated() {
            let angle = Float(i) / Float(count) * 2 * .pi + Float(i % 3) * 0.4
            let speed = (0.6 + Float((i * 37) % 10) / 20) * size * 0.9
            let d = Self.easeOut(k) * speed
            spark.isEnabled = true
            spark.position = centre + SIMD3<Float>(cos(angle) * d, sin(angle) * d - k * k * size * 0.5, Float(i % 4) * 0.003)
            spark.scale = SIMD3<Float>(repeating: (1 - k) * (slash.crit ? 1.4 : 1))
        }
        impactRing.isEnabled = true
        impactRing.position = centre
        impactRing.scale = SIMD3<Float>(repeating: max(Self.easeOut(k) * size * 0.9, 0.001))
        impactRing.components.set(OpacityComponent(opacity: 0.6 * (1 - k)))
    }

    private func showMotes(key: String, colour: NSColor, at base: SIMD3<Float>, height: Float, progress: Double) {
        if key != moteKey {
            moteKey = key
            for mote in motes { mote.model?.materials = [Self.unlit(colour, opacity: 1)] }
        }
        let k = Float(min(max(progress, 0), 1))
        for (i, mote) in motes.enumerated() {
            let x = (Float((i * 53) % 100) - 50) / 50 * 0.03
            let z = (Float((i * 29) % 100) - 50) / 50 * 0.02
            let rise = k * height * (1.1 + Float(i % 4) * 0.15)
            mote.isEnabled = true
            mote.position = base + SIMD3<Float>(x, 0.008 + rise, z + 0.01)
            mote.components.set(OpacityComponent(opacity: sin(.pi * k)))
        }
    }

    private func hideMotes() {
        for mote in motes { mote.isEnabled = false }
    }

    private static func easeOut(_ x: Float) -> Float {
        let c = min(max(x, 0), 1)
        return 1 - (1 - c) * (1 - c) * (1 - c)
    }

    // MARK: Build

    private static func pbr(_ colour: NSColor, metallic: Float = 0.1, roughness: Float = 0.85) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: colour)
        m.metallic = .init(floatLiteral: metallic)
        m.roughness = .init(floatLiteral: roughness)
        return m
    }

    private static func flameMaterial(_ colour: NSColor) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: colour)
        m.emissiveColor = .init(color: colour)
        m.emissiveIntensity = 4
        return m
    }

    private static func unlit(_ colour: NSColor, opacity: Float) -> UnlitMaterial {
        var m = UnlitMaterial(color: colour)
        m.blending = .transparent(opacity: .init(floatLiteral: opacity))
        return m
    }

    private static func blob() -> ModelEntity {
        let e = ModelEntity(mesh: .generateCylinder(height: 0.0005, radius: 0.03), materials: [unlit(.black, opacity: 0.4)])
        return e
    }

    private func add(_ mesh: MeshResource, _ material: any RealityKit.Material, at position: SIMD3<Float>,
                     turn: simd_quatf? = nil, to parent: Entity? = nil) -> ModelEntity {
        let e = ModelEntity(mesh: mesh, materials: [material])
        e.position = position
        if let turn { e.orientation = turn }
        (parent ?? root).addChild(e)
        return e
    }

    private func buildFloor() {
        let stone = Self.pbr(NSColor(red: 0.085, green: 0.075, blue: 0.08, alpha: 1))
        let dais = Self.pbr(NSColor(red: 0.14, green: 0.12, blue: 0.115, alpha: 1), roughness: 0.8)
        let seam = Self.pbr(NSColor(red: 0.03, green: 0.025, blue: 0.03, alpha: 1))
        let gold = Self.pbr(NSColor(red: 0.8, green: 0.6, blue: 0.25, alpha: 1), metallic: 0.9, roughness: 0.3)
        _ = add(.generateCylinder(height: 0.02, radius: 0.75), stone, at: SIMD3<Float>(0, -0.01, 0))
        // Flagstone seams running out from the dais.
        for i in 0..<14 {
            let angle = Float(i) / 14 * 2 * .pi
            _ = add(.generateBox(size: SIMD3<Float>(0.003, 0.0012, 0.48)), seam,
                    at: SIMD3<Float>(sin(angle) * 0.5, 0.0004, cos(angle) * 0.5),
                    turn: simd_quatf(angle: angle, axis: SIMD3<Float>(0, 1, 0)))
        }
        for radius: Float in [0.36, 0.52] {
            _ = add(.generateCylinder(height: 0.0012, radius: radius + 0.002), seam, at: SIMD3<Float>(0, 0.0002, 0))
            _ = add(.generateCylinder(height: 0.0014, radius: radius), stone, at: SIMD3<Float>(0, 0.0003, 0))
        }
        // The dais with its ember rim and a gold inlay of two rings.
        _ = add(.generateCylinder(height: 0.007, radius: 0.248), Self.unlit(NSColor(red: 0.95, green: 0.45, blue: 0.14, alpha: 1), opacity: 0.65),
                at: SIMD3<Float>(0, 0.0035, 0))
        _ = add(.generateCylinder(height: 0.01, radius: 0.24), dais, at: SIMD3<Float>(0, 0.005, 0))
        for radius: Float in [0.19, 0.075] {
            _ = add(.generateCylinder(height: 0.0008, radius: radius + 0.003), gold, at: SIMD3<Float>(0, 0.0102, 0))
            _ = add(.generateCylinder(height: 0.001, radius: radius), dais, at: SIMD3<Float>(0, 0.0104, 0))
        }
    }

    private func buildPillars() {
        let stone = Self.pbr(NSColor(red: 0.13, green: 0.115, blue: 0.11, alpha: 1), roughness: 0.9)
        let dark = Self.pbr(NSColor(red: 0.05, green: 0.045, blue: 0.05, alpha: 1))
        let iron = Self.pbr(NSColor(red: 0.2, green: 0.19, blue: 0.2, alpha: 1), metallic: 0.8, roughness: 0.4)
        let flame = Self.flameMaterial(NSColor(red: 1, green: 0.55, blue: 0.16, alpha: 1))
        let radius: Float = 0.5
        let degrees: [Float] = [196, 224, 252, 288, 316, 344]
        let places = degrees.map { d -> SIMD3<Float> in
            let a = d * .pi / 180
            return SIMD3<Float>(cos(a) * radius, 0, sin(a) * radius)
        }
        // The back wall, dark, behind the pillars.
        _ = add(.generateBox(size: SIMD3<Float>(1.8, 0.7, 0.03)), dark, at: SIMD3<Float>(0, 0.3, -0.62))
        for (i, p) in places.enumerated() {
            _ = add(.generateBox(size: SIMD3<Float>(0.07, 0.03, 0.07), cornerRadius: 0.004), stone, at: p + SIMD3<Float>(0, 0.015, 0))
            _ = add(.generateBox(size: SIMD3<Float>(0.048, 0.34, 0.048), cornerRadius: 0.004), stone, at: p + SIMD3<Float>(0, 0.17, 0))
            _ = add(.generateBox(size: SIMD3<Float>(0.068, 0.024, 0.068), cornerRadius: 0.004), stone, at: p + SIMD3<Float>(0, 0.352, 0))
            if i + 1 < places.count {
                // The arch to the next pillar: a lintel with a pointed crown.
                let q = places[i + 1]
                let mid = (p + q) / 2, span = simd_length(q - p)
                let yaw = atan2(q.x - p.x, q.z - p.z)
                let turn = simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0))
                _ = add(.generateBox(size: SIMD3<Float>(0.04, 0.03, span)), stone, at: mid + SIMD3<Float>(0, 0.376, 0), turn: turn)
                for side: Float in [-1, 1] {
                    let tilt = simd_quatf(angle: side * 0.55, axis: SIMD3<Float>(1, 0, 0))
                    _ = add(.generateBox(size: SIMD3<Float>(0.036, 0.024, span * 0.56)), stone,
                            at: mid + simd_act(turn, SIMD3<Float>(0, 0.4, side * span * 0.23)), turn: turn * tilt)
                }
            }
            if (1...4).contains(i) {
                // A torch on the inner side of the pillar.
                let inward = simd_normalize(SIMD3<Float>(-p.x, 0, -p.z))
                let yaw = atan2(inward.x, inward.z)
                _ = add(.generateBox(size: SIMD3<Float>(0.01, 0.01, 0.03), cornerRadius: 0.002), iron,
                        at: p + inward * 0.03 + SIMD3<Float>(0, 0.2, 0), turn: simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0)))
                _ = add(.generateCylinder(height: 0.012, radius: 0.007), iron, at: p + inward * 0.045 + SIMD3<Float>(0, 0.21, 0))
                torchFlames.append(add(.generateSphere(radius: 0.006), flame, at: p + inward * 0.045 + SIMD3<Float>(0, 0.226, 0)))
            }
        }
    }

    private func buildBraziers() {
        let bronze = Self.pbr(NSColor(red: 0.42, green: 0.3, blue: 0.18, alpha: 1), metallic: 0.85, roughness: 0.4)
        let coal = Self.flameMaterial(NSColor(red: 0.9, green: 0.28, blue: 0.08, alpha: 1))
        let flame = Self.flameMaterial(NSColor(red: 1, green: 0.6, blue: 0.2, alpha: 1))
        for side: Float in [-1, 1] {
            let base = SIMD3<Float>(side * 0.29, 0, -0.06)
            _ = add(.generateBox(size: SIMD3<Float>(0.03, 0.006, 0.03), cornerRadius: 0.002), bronze, at: base + SIMD3<Float>(0, 0.003, 0))
            _ = add(.generateBox(size: SIMD3<Float>(0.008, 0.06, 0.008), cornerRadius: 0.002), bronze, at: base + SIMD3<Float>(0, 0.033, 0))
            _ = add(.generateCylinder(height: 0.016, radius: 0.024), bronze, at: base + SIMD3<Float>(0, 0.068, 0))
            _ = add(.generateCylinder(height: 0.004, radius: 0.02), coal, at: base + SIMD3<Float>(0, 0.077, 0))
            let fire = add(.generateSphere(radius: 0.011), flame, at: base + SIMD3<Float>(0, 0.088, 0))
            let light = PointLight()
            light.light.color = NSColor(red: 1, green: 0.55, blue: 0.2, alpha: 1)
            light.light.intensity = 560
            light.light.attenuationRadius = 0.5
            light.position = base + SIMD3<Float>(0, 0.11, 0.02)
            root.addChild(light)
            braziers.append((fire, light))
        }
    }

    private func buildLights() {
        key.light.color = NSColor(red: 0.98, green: 0.86, blue: 0.70, alpha: 1)
        key.light.intensity = 2400
        key.shadow = DirectionalLightComponent.Shadow(maximumDistance: 1.5, depthBias: 1.5)
        key.look(at: SIMD3<Float>(0, 0.04, 0), from: SIMD3<Float>(-0.3, 0.55, 0.5), relativeTo: nil)
        root.addChild(key)

        // The far light in the enemy's colour, glowing through the middle arch.
        farLight.light.color = NSColor(red: 0.98, green: 0.5, blue: 0.18, alpha: 1)
        farLight.light.intensity = 1300
        farLight.light.attenuationRadius = 0.9
        farLight.position = SIMD3<Float>(0, 0.18, -0.42)
        root.addChild(farLight)
        farGlow.position = SIMD3<Float>(0, 0.2, -0.6)
        farGlow.orientation = simd_quatf(angle: .pi / 2, axis: SIMD3<Float>(1, 0, 0))
        root.addChild(farGlow)

        hurtLight.light.color = NSColor(red: 1, green: 0.18, blue: 0.12, alpha: 1)
        hurtLight.light.intensity = 0
        hurtLight.light.attenuationRadius = 0.3
        root.addChild(hurtLight)
        effectLight.light.intensity = 0
        effectLight.light.attenuationRadius = 0.3
        root.addChild(effectLight)
    }

    private func buildEmbers() {
        var particles = ParticleEmitterComponent()
        particles.emitterShape = .box
        particles.emitterShapeSize = SIMD3<Float>(0.9, 0.2, 0.5)
        particles.birthLocation = .volume
        particles.mainEmitter.birthRate = 22
        particles.mainEmitter.lifeSpan = 6
        particles.mainEmitter.size = 0.0018
        particles.mainEmitter.sizeVariation = 0.001
        particles.speed = 0.01
        particles.mainEmitter.acceleration = SIMD3<Float>(0.001, 0.005, 0)
        particles.mainEmitter.color = .evolving(
            start: .single(NSColor(red: 0.98, green: 0.52, blue: 0.18, alpha: 0.7)),
            end: .single(NSColor(red: 0.55, green: 0.30, blue: 0.95, alpha: 0.0))
        )
        particles.mainEmitter.blendMode = .additive
        embers.position = SIMD3<Float>(0, 0.06, -0.1)
        embers.components.set(particles)
        root.addChild(embers)
    }

    // MARK: Meshes

    /// A crescent in the xy plane: an arc of 2.4 rad from the +x axis, thickest in its middle; both faces drawn.
    private static func crescent() -> MeshResource {
        let n = 24, sweep: Float = 2.4
        var points: [SIMD3<Float>] = []
        for i in 0...n {
            let f = Float(i) / Float(n), a = f * sweep
            let inner = 1 - (0.24 * sin(.pi * f) + 0.01)
            points.append(SIMD3<Float>(cos(a), sin(a), 0))
            points.append(SIMD3<Float>(cos(a) * inner, sin(a) * inner, 0))
        }
        return mesh(named: "slash", points: points, segments: n)
    }

    /// A thin ring of radius 1 in the xy plane; both faces drawn.
    private static func annulus() -> MeshResource {
        let n = 40
        var points: [SIMD3<Float>] = []
        for i in 0...n {
            let a = Float(i) / Float(n) * 2 * .pi
            points.append(SIMD3<Float>(cos(a), sin(a), 0))
            points.append(SIMD3<Float>(cos(a) * 0.9, sin(a) * 0.9, 0))
        }
        return mesh(named: "ring", points: points, segments: n)
    }

    /// A strip of quads between pairs of points (outer, inner), with both windings so it shows from either side.
    private static func mesh(named name: String, points: [SIMD3<Float>], segments: Int) -> MeshResource {
        var indices: [UInt32] = []
        for i in 0..<segments {
            let a = UInt32(i * 2), b = a + 1, c = a + 2, d = a + 3
            indices += [a, b, c, b, d, c, a, c, b, b, c, d]
        }
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffers.Positions(points)
        descriptor.primitives = .triangles(indices)
        return (try? MeshResource.generate(from: [descriptor])) ?? .generateBox(size: 0.0001)
    }
}

/// The 3D arena in a `RealityView` (F5-147), brought to the state of each moment; the idle motion runs on its own
/// clock at 30 frames a second, paused with Reduce Motion.
struct BattleArenaView: View {
    let enemy: ContentID
    var waiting: [ContentID] = []
    let phase: Int
    let frame: BattleArenaFrame
    let camera: BattleArenaCamera
    let reduceMotion: Bool
    /// Built once, on first use: a `@State` default value is evaluated at every redraw (only the first is kept), so the
    /// scene itself must not be that value.
    @State private var holder = SceneHolder()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let state = BattleArenaState(frame: frame, enemy: enemy, waiting: waiting, phase: phase, camera: camera,
                                         time: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate,
                                         still: reduceMotion)
            RealityView { content in
                content.add(holder.scene.root)
            }
            .onAppear { holder.scene.apply(state) }
            .onChange(of: state) { _, new in holder.scene.apply(new) }
        }
        .accessibilityHidden(true)
    }

    @MainActor
    private final class SceneHolder {
        lazy var scene = BattleArenaScene()
    }
}
