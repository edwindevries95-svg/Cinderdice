import Foundation
import RealityKit
import SwiftUI
import simd
import AppKit
import CinderCore

/// An enemy of the 3D arena (F5-147, user 2026-12-13: "3D in ridderstijl"): a figure of boxes, cones and spheres in the
/// style of the user's knight (`KnightRig`), one build per kind of enemy (armoured, hooded, ghost, beast, crawler, moth,
/// serpent, colossus) with the colours, eyes and weapon of its 2D drawing (`EnemyFigureRenderer.kind(of:)`), sized by
/// its weight class, a boss with a gold crown. The horned knight, the Sintelhond, the skeleton mage and the gargoyle are
/// the user's designs of 2026-12-13 (F6-7); each strikes in the same three parts (wind-up, strike, recovery). Like the knight it holds no clock: `pose(stride:attack:time:)` puts it in
/// the pose of a moment. Built facing +z, feet at the origin.
@MainActor
final class EnemyRig {
    let root = Entity()
    /// The height of its chest and of the top of its head, in the arena's metres (after its weight scale).
    private(set) var chest: Float = 0.05
    private(set) var top: Float = 0.09
    /// Whether it floats above the floor (ghosts and moths, and the light class).
    let floats: Bool

    private let kind: EnemyFigureRenderer.Kind
    private let scale: Float
    private let body = Entity()
    private var bodyRest = SIMD3<Float>(0, 0, 0)
    /// The pivots that swing with a blow (weapon arm, both arms of a colossus, a serpent's head).
    private var arms: [Entity] = []
    private var armRest: [simd_quatf] = []
    private var legs: [Entity] = []
    /// A moth's wings with the side they spread to (−1 left, 1 right).
    private var wings: [(pivot: Entity, side: Float)] = []
    private var tail: Entity?
    /// Bites and pounces with its body (beast, crawler, moth, serpent) instead of swinging a weapon.
    private var lunges = false

    init(enemy: ContentID) {
        kind = EnemyFigureRenderer.kind(of: enemy)
        let weight = EnemyWeight.of(enemy)
        scale = Float(weight.scale)
        floats = weight.floats || kind.shape == .ghost || kind.shape == .moth
        root.name = "Enemy"
        root.scale = SIMD3<Float>(repeating: scale)
        root.addChild(body)
        let paint = Paint(kind: kind)
        var head: SIMD3<Float>
        switch kind.shape {
        case .armoured: head = buildArmoured(paint)
        case .hooded: head = buildHooded(paint)
        case .ghost: head = buildGhost(paint)
        case .beast: head = buildBeast(paint)
        case .crawler: head = buildCrawler(paint)
        case .moth: head = buildMoth(paint)
        case .serpent: head = buildSerpent(paint)
        case .colossus: head = buildColossus(paint)
        case .horned: head = buildHorned(paint)
        case .hound: head = buildHound(paint)
        case .magus: head = buildMagus(paint)
        case .gargoyle: head = buildGargoyle(paint)
        }
        if kind.crown {
            addCrown(paint, at: head)
            head.y += 0.014
        }
        top = head.y * scale
        chest = head.y * 0.62 * scale
        let glow = PointLight()
        glow.light.color = NSColor(kind.glow)
        glow.light.intensity = 240
        glow.light.attenuationRadius = 0.28
        glow.position = SIMD3<Float>(0, head.y * 0.7, 0.05)
        root.addChild(glow)
        armRest = arms.map(\.orientation)
        bodyRest = body.position
    }

    // MARK: Pose

    /// The pose of one moment: `stride` (0…1) one swing of the legs while it runs; `attack` (0…1) its blow (wind-up,
    /// sweep through the impact, back to rest; nil for none); `time` the clock of its breath, its floating and its
    /// wings (0 stands still, for Reduce Motion).
    func pose(stride: Double, attack: Double?, time: Double) {
        let wave = Float(sin(min(max(stride, 0), 1) * 2 * .pi))
        for (i, leg) in legs.enumerated() {
            let sign: Float = i % 2 == 0 ? 1 : -1
            if kind.shape == .crawler {
                leg.orientation = simd_quatf(angle: sign * 0.45 * wave, axis: SIMD3<Float>(0, 1, 0))
            } else {
                leg.orientation = simd_quatf(angle: sign * 0.55 * wave, axis: SIMD3<Float>(1, 0, 0))
            }
        }
        let breath = Float(sin(time * 2 * .pi / 3.2))
        var position = bodyRest
        position.y += 0.004 * abs(wave)
        if floats { position.y += 0.006 * Float(sin(time * 1.7)) }
        var lean = simd_quatf(angle: 0, axis: SIMD3<Float>(1, 0, 0))
        var swing = armRest
        if let attack {
            let t = Float(min(max(attack, 0), 1))
            // The same three parts as the knight's stroke: 145, 150 and 160 of 455 ms.
            let windUpEnd: Float = 145.0 / 455.0, sweepEnd: Float = 295.0 / 455.0
            // `back`: how far it has wound up; `forward`: how far it has swung through.
            var back: Float = 0, forward: Float = 0
            if t < windUpEnd {
                back = Self.ease(t / windUpEnd)
            } else if t < sweepEnd {
                let k = Self.ease((t - windUpEnd) / (sweepEnd - windUpEnd))
                back = 1 - k
                forward = k
            } else {
                forward = 1 - Self.ease((t - sweepEnd) / (1 - sweepEnd))
            }
            if lunges {
                // Crouch back, then bite or pounce forward and down.
                lean = simd_quatf(angle: -0.3 * back + 0.4 * forward, axis: SIMD3<Float>(1, 0, 0))
                position += SIMD3<Float>(0, -0.006 * back + 0.004 * forward, -0.01 * back + 0.024 * forward)
                if kind.shape == .moth { position.y -= 0.02 * forward }
            } else {
                lean = simd_quatf(angle: -0.14 * back + 0.24 * forward, axis: SIMD3<Float>(1, 0, 0))
                position += SIMD3<Float>(0, 0.004 * back, 0.012 * forward)
            }
            swing = armRest.map { rest in
                rest * simd_quatf(angle: -1.35 * back + 1.3 * forward, axis: SIMD3<Float>(1, 0, 0))
            }
        }
        body.position = position
        body.orientation = lean
        body.scale = SIMD3<Float>(1, 1 + 0.014 * breath, 1)
        for (arm, turn) in zip(arms, swing) { arm.orientation = turn }
        // A moth flutters; a gargoyle's stone wings beat slowly.
        let flap = Float(sin(time * (kind.shape == .gargoyle ? 2.2 : 9)))
        for wing in wings {
            // Both sides beat up and down together, mirrored.
            wing.pivot.orientation = simd_quatf(angle: wing.side * (0.25 + 0.5 * flap), axis: SIMD3<Float>(0, 0, 1))
        }
        tail?.orientation = simd_quatf(angle: 0.35 * Float(sin(time * 1.4)), axis: SIMD3<Float>(0, 1, 0))
            * simd_quatf(angle: 0.5, axis: SIMD3<Float>(1, 0, 0))
    }

    private static func ease(_ x: Float) -> Float {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }

    // MARK: Materials

    private struct Paint {
        let dark: PhysicallyBasedMaterial
        let armour: PhysicallyBasedMaterial
        let trim: PhysicallyBasedMaterial
        let eyes: PhysicallyBasedMaterial
        let glow: PhysicallyBasedMaterial
        let ghost: PhysicallyBasedMaterial
        let blade: PhysicallyBasedMaterial
        let gold: PhysicallyBasedMaterial
        let bronze: PhysicallyBasedMaterial
        let bone: PhysicallyBasedMaterial
        let stone: PhysicallyBasedMaterial

        init(kind: EnemyFigureRenderer.Kind) {
            let glowColour = NSColor(kind.glow), eyeColour = NSColor(kind.eyes)
            func pbr(_ colour: NSColor, metallic: Float, roughness: Float) -> PhysicallyBasedMaterial {
                var m = PhysicallyBasedMaterial()
                m.baseColor = .init(tint: colour)
                m.metallic = .init(floatLiteral: metallic)
                m.roughness = .init(floatLiteral: roughness)
                return m
            }
            dark = pbr(NSColor(red: 0.075, green: 0.06, blue: 0.065, alpha: 1), metallic: 0.15, roughness: 0.75)
            armour = pbr(NSColor(red: 0.13, green: 0.12, blue: 0.14, alpha: 1), metallic: 0.78, roughness: 0.34)
            // The trim takes the enemy's colour, darkened, as the knight's takes the gold of the Ashen Order.
            trim = pbr(glowColour.blended(withFraction: 0.45, of: .black) ?? glowColour, metallic: 0.8, roughness: 0.3)
            blade = pbr(NSColor(red: 0.74, green: 0.76, blue: 0.82, alpha: 1), metallic: 0.92, roughness: 0.2)
            gold = pbr(NSColor(red: 0.95, green: 0.74, blue: 0.3, alpha: 1), metallic: 0.95, roughness: 0.22)
            bronze = pbr(NSColor(red: 0.55, green: 0.4, blue: 0.22, alpha: 1), metallic: 0.85, roughness: 0.35)
            bone = pbr(NSColor(red: 0.78, green: 0.73, blue: 0.6, alpha: 1), metallic: 0.05, roughness: 0.8)
            stone = pbr(NSColor(red: 0.3, green: 0.29, blue: 0.3, alpha: 1), metallic: 0.05, roughness: 0.92)
            var e = PhysicallyBasedMaterial()
            e.baseColor = .init(tint: eyeColour)
            e.emissiveColor = .init(color: eyeColour)
            e.emissiveIntensity = 3.4
            eyes = e
            var g = PhysicallyBasedMaterial()
            g.baseColor = .init(tint: glowColour)
            g.emissiveColor = .init(color: glowColour)
            g.emissiveIntensity = 2.4
            glow = g
            var s = PhysicallyBasedMaterial()
            s.baseColor = .init(tint: glowColour.blended(withFraction: 0.5, of: .white) ?? glowColour)
            s.emissiveColor = .init(color: glowColour)
            s.emissiveIntensity = 0.9
            s.roughness = .init(floatLiteral: 0.6)
            s.blending = .transparent(opacity: .init(floatLiteral: 0.62))
            ghost = s
        }
    }

    // MARK: Parts

    @discardableResult
    private func box(_ size: SIMD3<Float>, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>, in parent: Entity,
                     turn: simd_quatf? = nil, corner: Float = 0.002) -> ModelEntity {
        let e = ModelEntity(mesh: .generateBox(size: size, cornerRadius: min(corner, size.min() / 2)), materials: [material])
        e.position = position
        if let turn { e.orientation = turn }
        parent.addChild(e)
        return e
    }

    @discardableResult
    private func ball(_ radius: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>, in parent: Entity,
                      stretch: SIMD3<Float> = .one) -> ModelEntity {
        let e = ModelEntity(mesh: .generateSphere(radius: radius), materials: [material])
        e.position = position
        e.scale = stretch
        parent.addChild(e)
        return e
    }

    @discardableResult
    private func cone(_ height: Float, _ radius: Float, _ material: PhysicallyBasedMaterial, at position: SIMD3<Float>,
                      in parent: Entity, turn: simd_quatf? = nil) -> ModelEntity {
        let e = ModelEntity(mesh: .generateCone(height: height, radius: radius), materials: [material])
        e.position = position
        if let turn { e.orientation = turn }
        parent.addChild(e)
        return e
    }

    private func pivot(at position: SIMD3<Float>, in parent: Entity) -> Entity {
        let p = Entity()
        p.position = position
        parent.addChild(p)
        return p
    }

    private static func pitch(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: SIMD3<Float>(1, 0, 0)) }
    private static func roll(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: SIMD3<Float>(0, 0, 1)) }

    private func eyes(_ paint: Paint, at y: Float, z: Float, apart: Float, size: Float = 0.006, in parent: Entity) {
        for side: Float in [-1, 1] {
            box(SIMD3<Float>(size, size * 0.5, 0.002), paint.eyes, at: SIMD3<Float>(side * apart, y, z), in: parent, corner: 0.0005)
        }
    }

    /// The weapon or attribute in a hand: `hand` is the hand's place in the arm pivot.
    private func attribute(_ paint: Paint, on arm: Entity, hand: SIMD3<Float>) {
        switch kind.attribute {
        case .none, .cracks:
            break
        case .sword:
            box(SIMD3<Float>(0.02, 0.005, 0.007), paint.trim, at: hand, in: arm)
            box(SIMD3<Float>(0.006, 0.05, 0.003), paint.blade, at: hand + SIMD3<Float>(0, 0.028, 0), in: arm)
        case .greatsword:
            box(SIMD3<Float>(0.026, 0.006, 0.008), paint.trim, at: hand, in: arm)
            box(SIMD3<Float>(0.009, 0.074, 0.004), paint.blade, at: hand + SIMD3<Float>(0, 0.04, 0), in: arm)
            box(SIMD3<Float>(0.004, 0.06, 0.0045), paint.glow, at: hand + SIMD3<Float>(0, 0.038, 0), in: arm, corner: 0.0005)
        case .dagger:
            box(SIMD3<Float>(0.012, 0.004, 0.005), paint.trim, at: hand, in: arm)
            box(SIMD3<Float>(0.004, 0.024, 0.002), paint.blade, at: hand + SIMD3<Float>(0, 0.014, 0), in: arm)
        case .staff:
            box(SIMD3<Float>(0.004, 0.1, 0.004), paint.bronze, at: hand + SIMD3<Float>(0, 0.02, 0), in: arm)
            ball(0.007, paint.glow, at: hand + SIMD3<Float>(0, 0.074, 0), in: arm)
        case .lantern:
            box(SIMD3<Float>(0.003, 0.016, 0.003), paint.bronze, at: hand + SIMD3<Float>(0, -0.008, 0), in: arm)
            box(SIMD3<Float>(0.014, 0.018, 0.014), paint.bronze, at: hand + SIMD3<Float>(0, -0.024, 0), in: arm)
            ball(0.0055, paint.glow, at: hand + SIMD3<Float>(0, -0.024, 0), in: arm)
            let light = PointLight()
            light.light.color = NSColor(kind.glow)
            light.light.intensity = 120
            light.light.attenuationRadius = 0.15
            light.position = hand + SIMD3<Float>(0, -0.024, 0.01)
            arm.addChild(light)
        case .bell:
            box(SIMD3<Float>(0.004, 0.02, 0.004), paint.bronze, at: hand + SIMD3<Float>(0, -0.008, 0), in: arm)
            cone(0.022, 0.014, paint.bronze, at: hand + SIMD3<Float>(0, -0.026, 0), in: arm)
            ball(0.004, paint.glow, at: hand + SIMD3<Float>(0, -0.038, 0), in: arm)
        case .cleaver:
            // A heavy, wide cleaver with a glowing edge, longer than the knight's arm.
            box(SIMD3<Float>(0.005, 0.022, 0.005), paint.dark, at: hand + SIMD3<Float>(0, 0.004, 0), in: arm)
            box(SIMD3<Float>(0.024, 0.005, 0.008), paint.trim, at: hand + SIMD3<Float>(0, 0.016, 0), in: arm)
            box(SIMD3<Float>(0.026, 0.07, 0.004), paint.armour, at: hand + SIMD3<Float>(0.004, 0.054, 0), in: arm, corner: 0.001)
            box(SIMD3<Float>(0.003, 0.066, 0.0045), paint.glow, at: hand + SIMD3<Float>(0.0175, 0.054, 0), in: arm, corner: 0.0005)
        case .crystalStaff:
            box(SIMD3<Float>(0.004, 0.1, 0.004), paint.bone, at: hand + SIMD3<Float>(0, 0.02, 0), in: arm)
            cone(0.016, 0.006, paint.glow, at: hand + SIMD3<Float>(0, 0.08, 0), in: arm)
            cone(0.008, 0.006, paint.glow, at: hand + SIMD3<Float>(0, 0.068, 0), in: arm, turn: Self.pitch(.pi))
            let light = PointLight()
            light.light.color = NSColor(kind.glow)
            light.light.intensity = 140
            light.light.attenuationRadius = 0.16
            light.position = hand + SIMD3<Float>(0, 0.078, 0.01)
            arm.addChild(light)
        case .chains:
            // Links hanging from the hand, turned a quarter each, the last one glowing.
            for i in 0..<6 {
                let turn = simd_quatf(angle: i % 2 == 0 ? 0 : .pi / 2, axis: SIMD3<Float>(0, 1, 0))
                box(SIMD3<Float>(0.007, 0.01, 0.002), i == 5 ? paint.glow : paint.armour,
                    at: hand + SIMD3<Float>(0, -0.006 - Float(i) * 0.009, 0), in: arm, turn: turn, corner: 0.001)
            }
        }
    }

    private func addArm(at position: SIMD3<Float>, rest: Float = 0.25) -> Entity {
        let arm = pivot(at: position, in: body)
        arm.orientation = Self.pitch(rest)
        arms.append(arm)
        return arm
    }

    private func addCrown(_ paint: Paint, at head: SIMD3<Float>) {
        let crown = pivot(at: head + SIMD3<Float>(0, 0.004, 0), in: body)
        let band = ModelEntity(mesh: .generateCylinder(height: 0.004, radius: 0.014), materials: [paint.gold])
        crown.addChild(band)
        for i in 0..<5 {
            let angle = Float(i) / 5 * 2 * .pi
            cone(0.01, 0.003, paint.gold, at: SIMD3<Float>(sin(angle) * 0.012, 0.006, cos(angle) * 0.012), in: crown)
        }
    }

    // MARK: Builds (each returns the top of its head, in the body's coordinates)

    private func buildArmoured(_ paint: Paint) -> SIMD3<Float> {
        for side: Float in [-1, 1] {
            let leg = pivot(at: SIMD3<Float>(side * 0.012, 0.032, 0), in: root)
            box(SIMD3<Float>(0.017, 0.032, 0.019), paint.armour, at: SIMD3<Float>(0, -0.016, 0), in: leg)
            legs.append(leg)
        }
        body.position = SIMD3<Float>(0, 0.032, 0)
        box(SIMD3<Float>(0.05, 0.046, 0.03), paint.armour, at: SIMD3<Float>(0, 0.022, 0), in: body, corner: 0.005)
        box(SIMD3<Float>(0.052, 0.006, 0.032), paint.trim, at: SIMD3<Float>(0, 0.004, 0), in: body)
        box(SIMD3<Float>(0.03, 0.004, 0.002), paint.glow, at: SIMD3<Float>(0, 0.03, 0.0155), in: body, corner: 0.0005)
        for side: Float in [-1, 1] {
            box(SIMD3<Float>(0.022, 0.016, 0.03), paint.trim, at: SIMD3<Float>(side * 0.031, 0.04, 0), in: body, corner: 0.004)
            cone(0.012, 0.004, paint.trim, at: SIMD3<Float>(side * 0.034, 0.054, 0), in: body)
        }
        box(SIMD3<Float>(0.048, 0.062, 0.003), paint.dark, at: SIMD3<Float>(0, 0.012, -0.018), in: body, turn: Self.pitch(-0.12))
        box(SIMD3<Float>(0.031, 0.032, 0.032), paint.armour, at: SIMD3<Float>(0, 0.062, 0), in: body, corner: 0.005)
        box(SIMD3<Float>(0.004, 0.012, 0.026), paint.trim, at: SIMD3<Float>(0, 0.083, 0), in: body)
        eyes(paint, at: 0.064, z: 0.0165, apart: 0.007, in: body)
        let arm = addArm(at: SIMD3<Float>(0.034, 0.036, 0.006))
        box(SIMD3<Float>(0.012, 0.028, 0.014), paint.armour, at: SIMD3<Float>(0, -0.008, 0), in: arm)
        attribute(paint, on: arm, hand: SIMD3<Float>(0, -0.02, 0.008))
        return SIMD3<Float>(0, 0.032 + 0.089, 0)
    }

    private func buildHooded(_ paint: Paint) -> SIMD3<Float> {
        body.position = .zero
        cone(0.072, 0.033, paint.dark, at: SIMD3<Float>(0, 0.036, 0), in: body)
        box(SIMD3<Float>(0.03, 0.004, 0.02), paint.trim, at: SIMD3<Float>(0, 0.044, 0.006), in: body)
        ball(0.02, paint.dark, at: SIMD3<Float>(0, 0.058, 0), in: body, stretch: SIMD3<Float>(1.3, 0.55, 0.85))
        ball(0.019, paint.dark, at: SIMD3<Float>(0, 0.074, 0), in: body, stretch: SIMD3<Float>(1, 1.15, 1))
        cone(0.016, 0.011, paint.dark, at: SIMD3<Float>(0, 0.093, -0.004), in: body, turn: Self.pitch(-0.35))
        let face = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.019, 0.017, 0.004), cornerRadius: 0.002),
                               materials: [UnlitMaterial(color: .black)])
        face.position = SIMD3<Float>(0, 0.072, 0.0165)
        body.addChild(face)
        eyes(paint, at: 0.074, z: 0.019, apart: 0.005, size: 0.005, in: body)
        let arm = addArm(at: SIMD3<Float>(0.027, 0.058, 0.004), rest: 0.35)
        box(SIMD3<Float>(0.012, 0.03, 0.013), paint.dark, at: SIMD3<Float>(0, -0.012, 0), in: arm)
        attribute(paint, on: arm, hand: SIMD3<Float>(0, -0.026, 0.006))
        return SIMD3<Float>(0, 0.1, 0)
    }

    private func buildGhost(_ paint: Paint) -> SIMD3<Float> {
        body.position = SIMD3<Float>(0, 0.014, 0)
        cone(0.062, 0.029, paint.ghost, at: SIMD3<Float>(0, 0.032, 0), in: body)
        ball(0.017, paint.ghost, at: SIMD3<Float>(0, 0.07, 0), in: body)
        for x: Float in [-0.012, 0, 0.012] {
            cone(0.018, 0.007, paint.ghost, at: SIMD3<Float>(x, -0.004, 0), in: body, turn: Self.pitch(.pi))
        }
        let sockets = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.018, 0.007, 0.003), cornerRadius: 0.002),
                                  materials: [UnlitMaterial(color: NSColor(white: 0.02, alpha: 1))])
        sockets.position = SIMD3<Float>(0, 0.072, 0.0155)
        body.addChild(sockets)
        eyes(paint, at: 0.072, z: 0.0172, apart: 0.0045, size: 0.004, in: body)
        for side: Float in [-1, 1] {
            let arm = addArm(at: SIMD3<Float>(side * 0.022, 0.056, 0.004), rest: 0.9)
            box(SIMD3<Float>(0.008, 0.034, 0.008), paint.ghost, at: SIMD3<Float>(0, -0.014, 0), in: arm)
        }
        return SIMD3<Float>(0, 0.014 + 0.087, 0)
    }

    private func buildBeast(_ paint: Paint) -> SIMD3<Float> {
        lunges = true
        // Front left and back right swing together, as in a trot.
        for (x, z): (Float, Float) in [(-0.012, 0.02), (0.012, 0.02), (0.012, -0.022), (-0.012, -0.022)] {
            let leg = pivot(at: SIMD3<Float>(x, 0.03, z), in: root)
            box(SIMD3<Float>(0.01, 0.03, 0.011), paint.dark, at: SIMD3<Float>(0, -0.015, 0), in: leg)
            legs.append(leg)
        }
        body.position = SIMD3<Float>(0, 0.03, 0)
        box(SIMD3<Float>(0.032, 0.028, 0.062), paint.dark, at: SIMD3<Float>(0, 0.012, 0), in: body, corner: 0.006)
        box(SIMD3<Float>(0.036, 0.014, 0.024), paint.trim, at: SIMD3<Float>(0, 0.026, 0.02), in: body, corner: 0.004)
        box(SIMD3<Float>(0.025, 0.022, 0.026), paint.dark, at: SIMD3<Float>(0, 0.03, 0.038), in: body, corner: 0.005)
        box(SIMD3<Float>(0.014, 0.011, 0.018), paint.dark, at: SIMD3<Float>(0, 0.025, 0.058), in: body, corner: 0.003)
        for side: Float in [-1, 1] {
            cone(0.013, 0.005, paint.dark, at: SIMD3<Float>(side * 0.008, 0.046, 0.032), in: body)
            cone(0.006, 0.0015, paint.blade, at: SIMD3<Float>(side * 0.004, 0.017, 0.064), in: body, turn: Self.pitch(.pi))
        }
        eyes(paint, at: 0.034, z: 0.0515, apart: 0.0075, size: 0.005, in: body)
        let tailPivot = pivot(at: SIMD3<Float>(0, 0.022, -0.03), in: body)
        box(SIMD3<Float>(0.008, 0.008, 0.032), paint.dark, at: SIMD3<Float>(0, 0, -0.016), in: tailPivot)
        tail = tailPivot
        return SIMD3<Float>(0, 0.03 + 0.052, 0.032)
    }

    private func buildCrawler(_ paint: Paint) -> SIMD3<Float> {
        lunges = true
        body.position = SIMD3<Float>(0, 0.012, 0)
        ball(0.025, paint.dark, at: SIMD3<Float>(0, 0.012, -0.012), in: body, stretch: SIMD3<Float>(1, 0.62, 1.15))
        box(SIMD3<Float>(0.03, 0.004, 0.03), paint.glow, at: SIMD3<Float>(0, 0.026, -0.012), in: body, corner: 0.001)
        ball(0.013, paint.dark, at: SIMD3<Float>(0, 0.014, 0.024), in: body, stretch: SIMD3<Float>(1.2, 0.85, 1))
        for side: Float in [-1, 1] {
            cone(0.012, 0.003, paint.blade, at: SIMD3<Float>(side * 0.007, 0.01, 0.038), in: body, turn: Self.pitch(.pi / 2))
            for z: Float in [-0.024, -0.008, 0.008] {
                let leg = pivot(at: SIMD3<Float>(side * 0.018, 0.012, z), in: body)
                box(SIMD3<Float>(0.03, 0.004, 0.005), paint.dark, at: SIMD3<Float>(side * 0.013, -0.006, 0), in: leg,
                    turn: Self.roll(side * -0.55), corner: 0.001)
                legs.append(leg)
            }
        }
        for (x, y): (Float, Float) in [(-0.007, 0.02), (0.007, 0.02), (-0.004, 0.025), (0.004, 0.025)] {
            box(SIMD3<Float>(0.0035, 0.0035, 0.002), paint.eyes, at: SIMD3<Float>(x, y, 0.035), in: body, corner: 0.0005)
        }
        return SIMD3<Float>(0, 0.012 + 0.03, 0.02)
    }

    private func buildMoth(_ paint: Paint) -> SIMD3<Float> {
        lunges = true
        body.position = SIMD3<Float>(0, 0.045, 0)
        ball(0.011, paint.dark, at: .zero, in: body, stretch: SIMD3<Float>(1, 1, 1.5))
        ball(0.009, paint.dark, at: SIMD3<Float>(0, -0.004, -0.02), in: body, stretch: SIMD3<Float>(1, 1, 1.8))
        ball(0.007, paint.dark, at: SIMD3<Float>(0, 0.004, 0.016), in: body)
        eyes(paint, at: 0.006, z: 0.022, apart: 0.004, size: 0.004, in: body)
        for side: Float in [-1, 1] {
            box(SIMD3<Float>(0.0015, 0.016, 0.0015), paint.trim, at: SIMD3<Float>(side * 0.004, 0.016, 0.02), in: body,
                turn: Self.roll(side * -0.4), corner: 0.0005)
            for (z, size): (Float, Float) in [(0.004, 0.034), (-0.014, 0.026)] {
                let wing = pivot(at: SIMD3<Float>(side * 0.006, 0.006, z), in: body)
                box(SIMD3<Float>(size * 1.4, 0.0015, size), paint.ghost, at: SIMD3<Float>(side * size * 0.7, 0, 0), in: wing,
                    corner: 0.0005)
                box(SIMD3<Float>(size * 0.35, 0.0018, size * 0.35), paint.glow,
                    at: SIMD3<Float>(side * size * 0.85, 0.0004, 0), in: wing, corner: 0.0005)
                wings.append((wing, side))
            }
        }
        return SIMD3<Float>(0, 0.045 + 0.02, 0)
    }

    private func buildSerpent(_ paint: Paint) -> SIMD3<Float> {
        lunges = true
        body.position = .zero
        let coil: [(SIMD3<Float>, Float)] = [
            (SIMD3<Float>(-0.012, 0.008, -0.028), 0.009), (SIMD3<Float>(0.006, 0.01, -0.03), 0.011),
            (SIMD3<Float>(0.018, 0.012, -0.012), 0.012), (SIMD3<Float>(0.006, 0.018, 0.004), 0.012),
            (SIMD3<Float>(-0.008, 0.028, 0.004), 0.011), (SIMD3<Float>(-0.004, 0.04, 0.002), 0.01),
            (SIMD3<Float>(0.002, 0.052, 0.004), 0.009),
        ]
        for (i, (position, radius)) in coil.enumerated() {
            ball(radius, i % 2 == 0 ? paint.dark : paint.trim, at: position, in: body)
        }
        let head = addArm(at: SIMD3<Float>(0.002, 0.06, 0.006), rest: 0)
        box(SIMD3<Float>(0.02, 0.013, 0.03), paint.dark, at: SIMD3<Float>(0, 0.004, 0.01), in: head, corner: 0.005)
        box(SIMD3<Float>(0.022, 0.003, 0.012), paint.trim, at: SIMD3<Float>(0, 0.011, 0.002), in: head, corner: 0.001)
        eyes(paint, at: 0.009, z: 0.022, apart: 0.0065, size: 0.004, in: head)
        for side: Float in [-1, 1] {
            cone(0.007, 0.0015, paint.blade, at: SIMD3<Float>(side * 0.005, -0.004, 0.022), in: head, turn: Self.pitch(.pi))
        }
        return SIMD3<Float>(0, 0.078, 0.008)
    }

    private func buildColossus(_ paint: Paint) -> SIMD3<Float> {
        for side: Float in [-1, 1] {
            let leg = pivot(at: SIMD3<Float>(side * 0.017, 0.03, 0), in: root)
            box(SIMD3<Float>(0.022, 0.03, 0.024), paint.dark, at: SIMD3<Float>(0, -0.015, 0), in: leg, corner: 0.004)
            legs.append(leg)
        }
        body.position = SIMD3<Float>(0, 0.03, 0)
        box(SIMD3<Float>(0.064, 0.05, 0.038), paint.dark, at: SIMD3<Float>(0, 0.026, 0), in: body, corner: 0.008)
        if kind.attribute == .cracks || kind.attribute == .chains {
            // Molten cracks over the chest.
            for (y, angle, width): (Float, Float, Float) in [(0.034, 0.35, 0.04), (0.02, -0.25, 0.034), (0.044, -0.6, 0.02)] {
                box(SIMD3<Float>(width, 0.0025, 0.002), paint.glow, at: SIMD3<Float>(0, y, 0.0195), in: body,
                    turn: Self.roll(angle), corner: 0.0005)
            }
        }
        box(SIMD3<Float>(0.024, 0.022, 0.024), paint.dark, at: SIMD3<Float>(0, 0.06, 0.004), in: body, corner: 0.005)
        eyes(paint, at: 0.062, z: 0.0165, apart: 0.006, size: 0.005, in: body)
        for side: Float in [-1, 1] {
            let arm = addArm(at: SIMD3<Float>(side * 0.042, 0.044, 0), rest: 0.1)
            box(SIMD3<Float>(0.02, 0.046, 0.022), paint.dark, at: SIMD3<Float>(0, -0.02, 0), in: arm, corner: 0.005)
            box(SIMD3<Float>(0.026, 0.02, 0.026), paint.armour, at: SIMD3<Float>(0, -0.048, 0), in: arm, corner: 0.005)
            if side > 0 && kind.attribute == .chains {
                attribute(paint, on: arm, hand: SIMD3<Float>(0, -0.058, 0))
            }
        }
        return SIMD3<Float>(0, 0.03 + 0.071, 0.004)
    }

    // MARK: The user's designs (F6-7)

    /// The heavy horned knight: broad plate, a visor that glows, two great horns, a cleaver in both hands' reach.
    private func buildHorned(_ paint: Paint) -> SIMD3<Float> {
        for side: Float in [-1, 1] {
            let leg = pivot(at: SIMD3<Float>(side * 0.014, 0.034, 0), in: root)
            box(SIMD3<Float>(0.02, 0.034, 0.022), paint.armour, at: SIMD3<Float>(0, -0.017, 0), in: leg, corner: 0.003)
            box(SIMD3<Float>(0.022, 0.006, 0.024), paint.trim, at: SIMD3<Float>(0, -0.008, 0.001), in: leg)
            legs.append(leg)
        }
        body.position = SIMD3<Float>(0, 0.034, 0)
        box(SIMD3<Float>(0.058, 0.05, 0.034), paint.armour, at: SIMD3<Float>(0, 0.024, 0), in: body, corner: 0.006)
        box(SIMD3<Float>(0.06, 0.007, 0.036), paint.trim, at: SIMD3<Float>(0, 0.004, 0), in: body)
        // A molten seam down the breastplate.
        box(SIMD3<Float>(0.003, 0.03, 0.002), paint.glow, at: SIMD3<Float>(0, 0.026, 0.0175), in: body, corner: 0.0005)
        for side: Float in [-1, 1] {
            box(SIMD3<Float>(0.026, 0.02, 0.034), paint.armour, at: SIMD3<Float>(side * 0.036, 0.044, 0), in: body, corner: 0.006)
            for k: Float in [0, 1] {
                cone(0.012, 0.0035, paint.trim, at: SIMD3<Float>(side * (0.03 + 0.01 * k), 0.058, -0.006 + 0.01 * k), in: body)
            }
        }
        box(SIMD3<Float>(0.056, 0.066, 0.003), paint.dark, at: SIMD3<Float>(0, 0.012, -0.02), in: body, turn: Self.pitch(-0.12))
        box(SIMD3<Float>(0.03, 0.03, 0.032), paint.armour, at: SIMD3<Float>(0, 0.066, 0.002), in: body, corner: 0.006)
        box(SIMD3<Float>(0.022, 0.004, 0.002), paint.glow, at: SIMD3<Float>(0, 0.067, 0.0185), in: body, corner: 0.0005)
        eyes(paint, at: 0.067, z: 0.019, apart: 0.006, in: body)
        // Horns: out to the side, then up.
        for side: Float in [-1, 1] {
            let horn = pivot(at: SIMD3<Float>(side * 0.015, 0.074, 0), in: body)
            horn.orientation = Self.roll(side * -1.1)
            cone(0.024, 0.0055, paint.bone, at: SIMD3<Float>(0, 0.012, 0), in: horn)
            let tip = pivot(at: SIMD3<Float>(0, 0.022, 0), in: horn)
            tip.orientation = Self.roll(side * 0.9)
            cone(0.014, 0.0032, paint.bone, at: SIMD3<Float>(0, 0.007, 0), in: tip)
        }
        let arm = addArm(at: SIMD3<Float>(0.04, 0.04, 0.008), rest: 0.2)
        box(SIMD3<Float>(0.015, 0.032, 0.017), paint.armour, at: SIMD3<Float>(0, -0.01, 0), in: arm, corner: 0.003)
        attribute(paint, on: arm, hand: SIMD3<Float>(0, -0.024, 0.01))
        return SIMD3<Float>(0, 0.034 + 0.096, 0)
    }

    /// The Sintelhond: a lean wolf of dark stone with lava in the cracks, a burning mane and a glowing maw.
    private func buildHound(_ paint: Paint) -> SIMD3<Float> {
        lunges = true
        for (x, z): (Float, Float) in [(-0.012, 0.022), (0.012, 0.022), (0.012, -0.022), (-0.012, -0.022)] {
            let leg = pivot(at: SIMD3<Float>(x, 0.032, z), in: root)
            box(SIMD3<Float>(0.009, 0.032, 0.01), paint.dark, at: SIMD3<Float>(0, -0.016, 0), in: leg)
            box(SIMD3<Float>(0.002, 0.022, 0.0105), paint.glow, at: SIMD3<Float>(0, -0.016, 0), in: leg, corner: 0.0005)
            legs.append(leg)
        }
        body.position = SIMD3<Float>(0, 0.032, 0)
        box(SIMD3<Float>(0.03, 0.026, 0.064), paint.dark, at: SIMD3<Float>(0, 0.012, 0), in: body, corner: 0.006)
        for (z, angle): (Float, Float) in [(-0.02, 0.4), (-0.002, -0.3), (0.014, 0.5)] {
            box(SIMD3<Float>(0.031, 0.0025, 0.014), paint.glow, at: SIMD3<Float>(0, 0.016, z), in: body,
                turn: Self.roll(angle), corner: 0.0005)
        }
        // The mane: flames standing up along the neck.
        for k in 0..<5 {
            let z = 0.012 + Float(k) * 0.006
            cone(0.014 - Float(k) * 0.0015, 0.004, k % 2 == 0 ? paint.glow : paint.dark,
                 at: SIMD3<Float>(0, 0.03 + Float(k) * 0.002, z), in: body, turn: Self.pitch(-0.35))
        }
        box(SIMD3<Float>(0.023, 0.021, 0.026), paint.dark, at: SIMD3<Float>(0, 0.03, 0.04), in: body, corner: 0.005)
        box(SIMD3<Float>(0.014, 0.01, 0.02), paint.dark, at: SIMD3<Float>(0, 0.024, 0.06), in: body, corner: 0.003)
        box(SIMD3<Float>(0.012, 0.003, 0.016), paint.glow, at: SIMD3<Float>(0, 0.019, 0.062), in: body, corner: 0.0005)
        for side: Float in [-1, 1] {
            cone(0.014, 0.005, paint.dark, at: SIMD3<Float>(side * 0.008, 0.046, 0.034), in: body)
            cone(0.007, 0.0016, paint.bone, at: SIMD3<Float>(side * 0.004, 0.015, 0.067), in: body, turn: Self.pitch(.pi))
        }
        eyes(paint, at: 0.034, z: 0.0535, apart: 0.007, size: 0.005, in: body)
        let tailPivot = pivot(at: SIMD3<Float>(0, 0.022, -0.032), in: body)
        box(SIMD3<Float>(0.007, 0.007, 0.03), paint.dark, at: SIMD3<Float>(0, 0, -0.015), in: tailPivot)
        cone(0.012, 0.004, paint.glow, at: SIMD3<Float>(0, 0, -0.034), in: tailPivot, turn: Self.pitch(-.pi / 2))
        tail = tailPivot
        return SIMD3<Float>(0, 0.032 + 0.054, 0.034)
    }

    /// The skeleton mage: a ragged robe, ribs and a horned skull of bone, a staff with a violet crystal.
    private func buildMagus(_ paint: Paint) -> SIMD3<Float> {
        body.position = .zero
        cone(0.06, 0.03, paint.dark, at: SIMD3<Float>(0, 0.03, 0), in: body)
        for k in 0..<4 {
            box(SIMD3<Float>(0.03 - Float(k) * 0.003, 0.003, 0.014), paint.bone,
                at: SIMD3<Float>(0, 0.05 + Float(k) * 0.006, 0.006), in: body, corner: 0.001)
        }
        box(SIMD3<Float>(0.004, 0.028, 0.004), paint.bone, at: SIMD3<Float>(0, 0.06, 0.002), in: body)
        for side: Float in [-1, 1] {
            ball(0.008, paint.dark, at: SIMD3<Float>(side * 0.02, 0.074, 0), in: body, stretch: SIMD3<Float>(1.3, 0.8, 1))
        }
        ball(0.014, paint.bone, at: SIMD3<Float>(0, 0.088, 0.002), in: body, stretch: SIMD3<Float>(1, 1.1, 1.05))
        box(SIMD3<Float>(0.016, 0.006, 0.012), paint.bone, at: SIMD3<Float>(0, 0.077, 0.006), in: body, corner: 0.002)
        let sockets = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.018, 0.006, 0.003), cornerRadius: 0.002),
                                  materials: [UnlitMaterial(color: NSColor(white: 0.02, alpha: 1))])
        sockets.position = SIMD3<Float>(0, 0.089, 0.0145)
        body.addChild(sockets)
        eyes(paint, at: 0.089, z: 0.0165, apart: 0.0045, size: 0.004, in: body)
        for side: Float in [-1, 1] {
            let horn = pivot(at: SIMD3<Float>(side * 0.01, 0.097, -0.002), in: body)
            horn.orientation = Self.roll(side * -0.7) * Self.pitch(-0.4)
            cone(0.02, 0.004, paint.bone, at: SIMD3<Float>(0, 0.01, 0), in: horn)
        }
        let arm = addArm(at: SIMD3<Float>(0.024, 0.07, 0.004), rest: 0.3)
        box(SIMD3<Float>(0.004, 0.03, 0.004), paint.bone, at: SIMD3<Float>(0, -0.014, 0), in: arm)
        attribute(paint, on: arm, hand: SIMD3<Float>(0, -0.028, 0.006))
        return SIMD3<Float>(0, 0.112, 0)
    }

    /// The gargoyle: a crouched demon of stone with horns, slow stone wings and claws that burn.
    private func buildGargoyle(_ paint: Paint) -> SIMD3<Float> {
        for side: Float in [-1, 1] {
            let leg = pivot(at: SIMD3<Float>(side * 0.016, 0.026, -0.004), in: root)
            box(SIMD3<Float>(0.016, 0.026, 0.024), paint.stone, at: SIMD3<Float>(0, -0.013, 0.003), in: leg, corner: 0.004)
            legs.append(leg)
        }
        body.position = SIMD3<Float>(0, 0.026, 0)
        box(SIMD3<Float>(0.05, 0.046, 0.034), paint.stone, at: SIMD3<Float>(0, 0.024, 0.004), in: body,
            turn: Self.pitch(0.2), corner: 0.008)
        for (y, angle, width): (Float, Float, Float) in [(0.03, 0.4, 0.03), (0.018, -0.3, 0.024)] {
            box(SIMD3<Float>(width, 0.0022, 0.002), paint.glow, at: SIMD3<Float>(0, y, 0.022), in: body,
                turn: Self.roll(angle), corner: 0.0005)
        }
        box(SIMD3<Float>(0.026, 0.022, 0.024), paint.stone, at: SIMD3<Float>(0, 0.054, 0.014), in: body, corner: 0.005)
        box(SIMD3<Float>(0.016, 0.006, 0.01), paint.stone, at: SIMD3<Float>(0, 0.046, 0.026), in: body, corner: 0.002)
        eyes(paint, at: 0.057, z: 0.0265, apart: 0.006, size: 0.005, in: body)
        for side: Float in [-1, 1] {
            let horn = pivot(at: SIMD3<Float>(side * 0.009, 0.064, 0.01), in: body)
            horn.orientation = Self.roll(side * -0.5) * Self.pitch(-0.6)
            cone(0.02, 0.004, paint.dark, at: SIMD3<Float>(0, 0.01, 0), in: horn)
            // Wings from the shoulder blades: a bony spar and a membrane.
            let wing = pivot(at: SIMD3<Float>(side * 0.02, 0.046, -0.014), in: body)
            box(SIMD3<Float>(0.05, 0.004, 0.004), paint.stone, at: SIMD3<Float>(side * 0.025, 0.012, 0), in: wing,
                turn: Self.roll(side * 0.45), corner: 0.001)
            box(SIMD3<Float>(0.046, 0.034, 0.0015), paint.dark, at: SIMD3<Float>(side * 0.026, -0.004, -0.001), in: wing,
                turn: Self.roll(side * 0.2), corner: 0.0005)
            wings.append((wing, side))
        }
        for side: Float in [-1, 1] {
            let arm = addArm(at: SIMD3<Float>(side * 0.03, 0.04, 0.012), rest: 0.35)
            box(SIMD3<Float>(0.012, 0.034, 0.013), paint.stone, at: SIMD3<Float>(0, -0.014, 0), in: arm, corner: 0.003)
            for k: Float in [-1, 0, 1] {
                cone(0.01, 0.0018, paint.glow, at: SIMD3<Float>(k * 0.004, -0.034, 0.004), in: arm, turn: Self.pitch(.pi))
            }
        }
        let tailPivot = pivot(at: SIMD3<Float>(0, 0.008, -0.016), in: body)
        box(SIMD3<Float>(0.006, 0.006, 0.036), paint.stone, at: SIMD3<Float>(0, 0, -0.018), in: tailPivot)
        cone(0.01, 0.004, paint.dark, at: SIMD3<Float>(0, 0, -0.038), in: tailPivot, turn: Self.pitch(-.pi / 2))
        tail = tailPivot
        return SIMD3<Float>(0, 0.026 + 0.072, 0.012)
    }
}
