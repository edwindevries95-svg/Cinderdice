import SpriteKit
import CoreImage
import SwiftUI

/// The start screen's living background as a SpriteKit scene (F5-122): the knight painting (`StartKnight`) at full
/// height with its sides fading into a blurred, darkened copy; a slow zoom; layers that shift a little with the
/// pointer (parallax); fog drifting low over the ground; embers rising from below and violet motes; an ember glow
/// that breathes high up; now and then a faint violet flash, as of lightning far away; a dark fade under the title and a
/// vignette. The title, the die and the button stay SwiftUI over it. Everything stands still with Reduce Motion.
final class StartScene: SKScene {
    private var builtSize: CGSize = .zero
    private var still: Bool?
    private var image = "StartKnight"

    private let world = SKNode()
    private let backLayer = SKNode()
    private let paintingLayer = SKNode()
    private let fogLayer = SKNode()
    private var emitters: [SKEmitterNode] = []

    /// Sets the scene's size, the painting and Reduce Motion; rebuilds only when the size changes.
    func apply(size newSize: CGSize, image newImage: String, still newStill: Bool) {
        guard newSize.width > 1, newSize.height > 1 else { return }
        if world.parent == nil {
            backgroundColor = NSColor(Theme.coal)
            scaleMode = .resizeFill
            addChild(world)
        }
        if newSize != builtSize || newImage != image {
            builtSize = newSize
            image = newImage
            size = newSize
            build()
            still = nil
        }
        if still != newStill {
            still = newStill
            setStill(newStill)
        }
    }

    /// The pointer as a fraction of the screen from its middle (−1…1 on both axes); nil when it leaves.
    func pointer(_ unit: CGPoint?) {
        guard still == false else { return }
        let u = unit ?? .zero
        let move = { (node: SKNode, amount: CGFloat) in
            node.removeAction(forKey: "parallax")
            let target = CGPoint(x: -u.x * amount, y: u.y * amount)
            let action = SKAction.move(to: target, duration: 0.6)
            action.timingMode = .easeOut
            node.run(action, withKey: "parallax")
        }
        move(backLayer, 6)
        move(paintingLayer, 12)
        move(fogLayer, 26)
    }

    // MARK: Building

    private func build() {
        // The layers move to new holders: take them out of the old ones first (a node has one parent).
        for layer in [backLayer, paintingLayer, fogLayer] { layer.removeFromParent() }
        world.removeAllChildren()
        backLayer.removeAllChildren()
        paintingLayer.removeAllChildren()
        fogLayer.removeAllChildren()
        emitters = []
        let w = size.width, h = size.height
        let middle = CGPoint(x: w / 2, y: h / 2)
        let texture = SKTexture(imageNamed: image)
        let aspect = texture.size().width / max(texture.size().height, 1)

        // The blurred, darkened copy that fills the window.
        let blur = SKEffectNode()
        blur.filter = CIFilter(name: "CIGaussianBlur", parameters: ["inputRadius": 28])
        blur.shouldRasterize = true
        let fill = SKSpriteNode(texture: texture)
        let fillScale = max(w / max(texture.size().width, 1), h / max(texture.size().height, 1)) * 1.12
        fill.size = CGSize(width: texture.size().width * fillScale, height: texture.size().height * fillScale)
        fill.color = .black
        fill.colorBlendFactor = 0.55
        blur.addChild(fill)
        blur.position = middle
        backLayer.addChild(blur)
        backLayer.zPosition = 0
        world.addChild(backLayer)

        // The painting at full height, its sides fading out.
        let paintingHeight = h * 1.04
        let painting = SKSpriteNode(texture: texture, size: CGSize(width: paintingHeight * aspect, height: paintingHeight))
        let crop = SKCropNode()
        let mask = SKSpriteNode(texture: SceneTextures.sideFade, size: painting.size)
        crop.maskNode = mask
        crop.addChild(painting)
        paintingLayer.addChild(crop)
        paintingLayer.position = .zero
        let holder = SKNode()
        holder.position = middle
        holder.addChild(paintingLayer)
        holder.zPosition = 1
        world.addChild(holder)
        let zoom = SKAction.sequence([.scale(to: 1.03, duration: 24), .scale(to: 1, duration: 24)])
        zoom.timingMode = .easeInEaseOut
        crop.run(.repeatForever(zoom), withKey: "ambient")

        // The ember glow high up, breathing slowly.
        let glow = SKSpriteNode(texture: SceneTextures.radial, size: CGSize(width: max(w, h) * 0.9, height: max(w, h) * 0.9))
        glow.position = CGPoint(x: w * 0.5, y: h * 0.75)
        glow.color = NSColor(red: 200 / 255, green: 80 / 255, blue: 20 / 255, alpha: 1)
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.alpha = 0.12
        glow.zPosition = 2
        world.addChild(glow)
        let breathe = SKAction.sequence([.fadeAlpha(to: 0.2, duration: 3.5), .fadeAlpha(to: 0.08, duration: 3.5)])
        breathe.timingMode = .easeInEaseOut
        glow.run(.repeatForever(breathe), withKey: "ambient")

        // Fog: soft, wide blobs drifting sideways near the ground, wrapping round.
        let holderFog = SKNode()
        holderFog.zPosition = 3
        holderFog.addChild(fogLayer)
        world.addChild(holderFog)
        let span = w + 700
        for index in 0..<8 {
            let i = CGFloat(index)
            let blob = SKSpriteNode(texture: SceneTextures.radial, size: CGSize(width: 520, height: 150))
            blob.color = NSColor(red: 0xD1 / 255, green: 0xCB / 255, blue: 0xD4 / 255, alpha: 1)
            blob.colorBlendFactor = 1
            blob.alpha = 0.16
            let y = h * (0.38 - 0.05 * i.truncatingRemainder(dividingBy: 4))
            let start = (i * 0.37 * span).truncatingRemainder(dividingBy: span) - 350
            blob.position = CGPoint(x: start, y: y)
            let speed = 6 + 3 * i.truncatingRemainder(dividingBy: 3)
            let first = SKAction.moveTo(x: w + 350, duration: TimeInterval((w + 350 - start) / speed))
            let jump = SKAction.moveTo(x: -350, duration: 0)
            let loop = SKAction.moveTo(x: w + 350, duration: TimeInterval(span / speed))
            let bob = SKAction.sequence([.moveBy(x: 0, y: 10, duration: 5 + Double(i)), .moveBy(x: 0, y: -10, duration: 5 + Double(i))])
            bob.timingMode = .easeInEaseOut
            blob.run(.group([.sequence([first, .repeatForever(.sequence([jump, loop]))]), .repeatForever(bob)]), withKey: "ambient")
            fogLayer.addChild(blob)
        }

        // Embers rising from the ground and violet motes in the air.
        let embers = Self.emitter(color: NSColor(red: 1, green: 0.55, blue: 0.2, alpha: 1), rate: 14, lifetime: 7,
                                  speed: 34, range: CGVector(dx: w, dy: 10), scale: 0.4)
        embers.position = CGPoint(x: w / 2, y: -10)
        embers.xAcceleration = 3
        embers.zPosition = 4
        world.addChild(embers)
        emitters.append(embers)
        let motes = Self.emitter(color: NSColor(Theme.violet), rate: 4, lifetime: 6, speed: 8,
                                 range: CGVector(dx: w * 0.7, dy: h * 0.6), scale: 0.3)
        motes.position = CGPoint(x: w / 2, y: h * 0.55)
        motes.zPosition = 4
        world.addChild(motes)
        emitters.append(motes)

        // A faint violet flash now and then, as of lightning far away.
        let flash = SKSpriteNode(color: NSColor(red: 0.7, green: 0.55, blue: 1, alpha: 1), size: size)
        flash.position = middle
        flash.blendMode = .add
        flash.alpha = 0
        flash.zPosition = 5
        world.addChild(flash)
        let strike = SKAction.sequence([.wait(forDuration: 9, withRange: 8),
                                        .fadeAlpha(to: 0.09, duration: 0.06), .fadeAlpha(to: 0.02, duration: 0.1),
                                        .fadeAlpha(to: 0.06, duration: 0.05), .fadeAlpha(to: 0, duration: 0.6)])
        flash.run(.repeatForever(strike), withKey: "ambient")

        // A dark fade at the bottom, so the title and the button stand out, and the vignette.
        let fade = SKSpriteNode(texture: SceneTextures.bottomFade, size: CGSize(width: w, height: h * 0.5))
        fade.anchorPoint = CGPoint(x: 0.5, y: 0)
        fade.position = CGPoint(x: w / 2, y: 0)
        fade.zPosition = 6
        world.addChild(fade)
        let vignette = SKSpriteNode(texture: SceneTextures.vignette, size: CGSize(width: w * 1.02, height: h * 1.02))
        vignette.position = middle
        vignette.zPosition = 7
        world.addChild(vignette)
    }

    private func setStill(_ still: Bool) {
        world.isPaused = still
        backLayer.isPaused = still
        paintingLayer.isPaused = still
        fogLayer.isPaused = still
        for e in emitters {
            if still {
                e.particleBirthRate = 0
                e.resetSimulation()
            } else {
                e.particleBirthRate = (e.userData?["rate"] as? CGFloat) ?? 4
                e.advanceSimulationTime(6)
            }
        }
        if still {
            for layer in [backLayer, paintingLayer, fogLayer] {
                layer.removeAction(forKey: "parallax")
                layer.position = .zero
            }
        }
    }

    // MARK: Particles

    private static func emitter(color: NSColor, rate: CGFloat, lifetime: CGFloat, speed: CGFloat, range: CGVector,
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
        e.particleSpeedRange = speed * 0.6
        e.particleAlpha = 0.85
        e.particleAlphaRange = 0.3
        e.particleAlphaSpeed = -0.85 / lifetime
        e.particleScale = scale
        e.particleScaleRange = scale * 0.6
        e.particleColor = color
        e.particleColorBlendFactor = 1
        e.particleBlendMode = .add
        e.userData = ["rate": rate]
        return e
    }
}
