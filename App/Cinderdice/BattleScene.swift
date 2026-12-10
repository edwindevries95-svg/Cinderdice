import SpriteKit
import SwiftUI
import CinderCore
import CinderSession

/// The place of a fight (F5-122, user 2026-12-10: "a whole new screen for the fight, another surrounding, without the
/// board"): a crypt seen from its floor. A back wall of gothic arches between stone pillars with a torch on each,
/// a floor of stone slabs running towards the arches, fog drifting low, embers rising and a light of the enemy's tint
/// (a boss's colour) glowing in the far arch. SwiftUI lays the arena card and the equipment over it. Art only; stands
/// still with Reduce Motion.
final class BattleScene: SKScene {
    private var key = ""
    private var still: Bool?
    private let world = SKNode()
    private var emitters: [SKEmitterNode] = []

    func apply(size newSize: CGSize, tint: NSColor?, still newStill: Bool) {
        guard newSize.width > 1, newSize.height > 1 else { return }
        if world.parent == nil {
            backgroundColor = NSColor(red: 0.05, green: 0.035, blue: 0.03, alpha: 1)
            scaleMode = .resizeFill
            addChild(world)
        }
        let newKey = "\(Int(newSize.width))×\(Int(newSize.height)) \(tint?.description ?? "-")"
        if newKey != key {
            key = newKey
            size = newSize
            build(tint: tint ?? NSColor(Theme.emberHot))
            still = nil
        }
        if still != newStill {
            still = newStill
            world.isPaused = newStill
            for e in emitters {
                if newStill {
                    e.particleBirthRate = 0
                    e.resetSimulation()
                } else {
                    e.particleBirthRate = (e.userData?["rate"] as? CGFloat) ?? 4
                    e.advanceSimulationTime(5)
                }
            }
        }
    }

    private func build(tint: NSColor) {
        world.removeAllChildren()
        emitters = []
        let w = size.width, h = size.height
        let horizon = h * 0.52
        let stone = NSColor(red: 0.13, green: 0.11, blue: 0.1, alpha: 1)
        let gold = NSColor(Theme.gold)

        // The far light: the enemy's colour glowing through the middle arch.
        let far = SKSpriteNode(texture: SceneTextures.radial, size: CGSize(width: w * 0.7, height: h * 0.8))
        far.position = CGPoint(x: w / 2, y: horizon + h * 0.12)
        far.color = tint
        far.colorBlendFactor = 1
        far.blendMode = .add
        far.alpha = 0.35
        far.zPosition = 1
        world.addChild(far)
        let breathe = SKAction.sequence([.fadeAlpha(to: 0.5, duration: 2.8), .fadeAlpha(to: 0.28, duration: 2.8)])
        breathe.timingMode = .easeInEaseOut
        far.run(.repeatForever(breathe))

        // The back wall: arches between pillars.
        let arches = 5
        let span = w / CGFloat(arches)
        let pillarWidth = span * 0.18
        for k in 0..<arches {
            let left = CGFloat(k) * span
            let archPath = CGMutablePath()
            let inner = CGRect(x: left + pillarWidth / 2, y: horizon, width: span - pillarWidth, height: h * 0.34)
            archPath.move(to: CGPoint(x: inner.minX, y: inner.minY))
            archPath.addLine(to: CGPoint(x: inner.minX, y: inner.minY + inner.height * 0.6))
            archPath.addQuadCurve(to: CGPoint(x: inner.midX, y: inner.maxY),
                                  control: CGPoint(x: inner.minX, y: inner.maxY - inner.height * 0.05))
            archPath.addQuadCurve(to: CGPoint(x: inner.maxX, y: inner.minY + inner.height * 0.6),
                                  control: CGPoint(x: inner.maxX, y: inner.maxY - inner.height * 0.05))
            archPath.addLine(to: CGPoint(x: inner.maxX, y: inner.minY))
            archPath.closeSubpath()
            let opening = SKShapeNode(path: archPath)
            opening.fillColor = NSColor(red: 0.02, green: 0.015, blue: 0.02, alpha: k == arches / 2 ? 0.55 : 0.92)
            opening.strokeColor = gold.withAlphaComponent(0.35)
            opening.lineWidth = 1.2
            opening.zPosition = 2
            world.addChild(opening)
        }
        // The wall above the arches and the pillars.
        let wall = SKShapeNode(rect: CGRect(x: 0, y: horizon + h * 0.34, width: w, height: h * 0.66))
        wall.fillColor = stone
        wall.strokeColor = .clear
        wall.zPosition = 1.5
        world.addChild(wall)
        for k in 0...arches {
            let x = CGFloat(k) * span
            let pillar = SKShapeNode(rect: CGRect(x: x - pillarWidth / 2, y: horizon - 4, width: pillarWidth, height: h))
            pillar.fillColor = NSColor(red: 0.16, green: 0.135, blue: 0.12, alpha: 1)
            pillar.strokeColor = NSColor.black.withAlphaComponent(0.6)
            pillar.zPosition = 3
            world.addChild(pillar)
            let edge = SKShapeNode(rect: CGRect(x: x - pillarWidth / 2, y: horizon - 4, width: 2, height: h))
            edge.fillColor = gold.withAlphaComponent(0.25)
            edge.strokeColor = .clear
            edge.zPosition = 3.1
            world.addChild(edge)
            // A torch on every inner pillar.
            guard k > 0 && k < arches else { continue }
            let torch = SKNode()
            torch.position = CGPoint(x: x, y: horizon + h * 0.2)
            torch.zPosition = 4
            let bracket = SKShapeNode(rectOf: CGSize(width: pillarWidth * 0.3, height: pillarWidth * 0.5), cornerRadius: 2)
            bracket.fillColor = NSColor(Theme.brass)
            bracket.strokeColor = .clear
            torch.addChild(bracket)
            let glow = SKSpriteNode(texture: SceneTextures.radial, size: CGSize(width: span * 0.9, height: span * 0.9))
            glow.position = CGPoint(x: 0, y: pillarWidth * 0.4)
            glow.color = NSColor(Theme.emberHot)
            glow.colorBlendFactor = 1
            glow.blendMode = .add
            glow.alpha = 0.3
            torch.addChild(glow)
            glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.42, duration: 0.25 + 0.05 * Double(k)),
                                               .fadeAlpha(to: 0.26, duration: 0.4)])))
            let flame = emitter(color: NSColor(Theme.ember), rate: 30, lifetime: 0.8, speed: pillarWidth * 1.4,
                                range: CGVector(dx: pillarWidth * 0.2, dy: 1), scale: 0.4)
            flame.position = CGPoint(x: 0, y: pillarWidth * 0.3)
            torch.addChild(flame)
            world.addChild(torch)
        }

        // The floor: stone slabs running towards the arches.
        let floor = SKShapeNode(rect: CGRect(x: 0, y: 0, width: w, height: horizon))
        floor.fillColor = NSColor(red: 0.085, green: 0.07, blue: 0.065, alpha: 1)
        floor.strokeColor = .clear
        floor.zPosition = 1.2
        world.addChild(floor)
        let joints = CGMutablePath()
        let vanishing = CGPoint(x: w / 2, y: horizon + h * 0.3)
        for k in -8...8 {
            let x = w / 2 + CGFloat(k) * w * 0.14
            let t = horizon / (vanishing.y)
            joints.move(to: CGPoint(x: x, y: 0))
            joints.addLine(to: CGPoint(x: x + (vanishing.x - x) * t, y: horizon))
        }
        var y: CGFloat = horizon
        var gap = horizon * 0.06
        while y > 0 {
            joints.move(to: CGPoint(x: 0, y: y))
            joints.addLine(to: CGPoint(x: w, y: y))
            y -= gap
            gap *= 1.35
        }
        let lines = SKShapeNode(path: joints)
        lines.strokeColor = NSColor.black.withAlphaComponent(0.55)
        lines.lineWidth = 1.2
        lines.zPosition = 1.3
        world.addChild(lines)
        // The light of the far arch on the floor.
        let pool = SKSpriteNode(texture: SceneTextures.radial, size: CGSize(width: w * 0.8, height: horizon * 0.7))
        pool.position = CGPoint(x: w / 2, y: horizon * 0.55)
        pool.color = tint
        pool.colorBlendFactor = 1
        pool.blendMode = .add
        pool.alpha = 0.16
        pool.zPosition = 1.4
        world.addChild(pool)

        // Fog drifting over the floor.
        for index in 0..<7 {
            let i = CGFloat(index)
            let blob = SKSpriteNode(texture: SceneTextures.radial, size: CGSize(width: w * 0.45, height: h * 0.12))
            blob.color = NSColor(red: 0.75, green: 0.7, blue: 0.75, alpha: 1)
            blob.colorBlendFactor = 1
            blob.alpha = 0.1
            blob.position = CGPoint(x: (i * 0.29).truncatingRemainder(dividingBy: 1) * w, y: horizon * (0.15 + 0.1 * i.truncatingRemainder(dividingBy: 4)))
            blob.zPosition = 5
            let drift = SKAction.sequence([.moveBy(x: w * 0.12, y: 0, duration: 9 + Double(index)),
                                           .moveBy(x: -w * 0.12, y: 0, duration: 9 + Double(index))])
            drift.timingMode = .easeInEaseOut
            blob.run(.repeatForever(drift))
            world.addChild(blob)
        }

        // Embers rising, and a dark fade round the edges.
        let embers = emitter(color: NSColor(red: 1, green: 0.55, blue: 0.2, alpha: 1), rate: 12, lifetime: 7, speed: 30,
                             range: CGVector(dx: w, dy: 10), scale: 0.35)
        embers.position = CGPoint(x: w / 2, y: -10)
        embers.zPosition = 6
        world.addChild(embers)
        let vignette = SKSpriteNode(texture: SceneTextures.vignette, size: CGSize(width: w * 1.02, height: h * 1.02))
        vignette.position = CGPoint(x: w / 2, y: h / 2)
        vignette.zPosition = 7
        world.addChild(vignette)
    }

    private func emitter(color: NSColor, rate: CGFloat, lifetime: CGFloat, speed: CGFloat, range: CGVector,
                         scale: CGFloat) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = SceneTextures.dot
        e.particleBirthRate = rate
        e.particleLifetime = lifetime
        e.particleLifetimeRange = lifetime * 0.5
        e.particlePositionRange = range
        e.emissionAngle = .pi / 2
        e.emissionAngleRange = .pi / 8
        e.particleSpeed = speed
        e.particleSpeedRange = speed * 0.5
        e.particleAlpha = 0.9
        e.particleAlphaSpeed = -0.9 / lifetime
        e.particleScale = scale
        e.particleScaleRange = scale * 0.5
        e.particleColor = color
        e.particleColorBlendFactor = 1
        e.particleBlendMode = .add
        e.userData = ["rate": rate]
        emitters.append(e)
        return e
    }
}

/// The fight as its own screen (F5-122): the crypt (`BattleScene`) filling the table, the arena card in front of it
/// and the hero's equipment below it, or in the hero wing when that is shown. The board is not shown while a fight
/// lasts.
struct CombatStage: View {
    let model: AppModel
    let session: GameSession
    let screen: RunScreen
    let arena: CombatScreen
    /// The equipment tray below the arena; off when the hero wing shows the equipment.
    var showTray = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene = BattleScene()

    var body: some View {
        GeometryReader { proxy in
            let tint = BossTint.color(arena.enemy, phase: arena.phase).map { NSColor($0) }
            ZStack {
                SpriteView(scene: scene)
                    .onAppear { scene.apply(size: proxy.size, tint: tint, still: reduceMotion) }
                    .onChange(of: proxy.size) { _, size in scene.apply(size: size, tint: tint, still: reduceMotion) }
                    .onChange(of: arena.phase) { _, _ in scene.apply(size: proxy.size, tint: tint, still: reduceMotion) }
                    .accessibilityHidden(true)
                VStack(spacing: 12) {
                    ArenaView(model: model, session: session, screen: arena)
                        .frame(maxWidth: 1100)
                        .frame(maxHeight: .infinity)
                        .layoutPriority(1)
                    if showTray {
                        DiceTrayView(model: model, session: session, panel: screen.panel, equipment: screen.equipment,
                                     row: screen.effects.rowSlots)
                            .frame(maxWidth: 720)
                            .frame(height: screen.equipment == nil ? 186 : 150)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 18)
            }
        }
    }
}
