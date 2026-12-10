import SpriteKit
import SwiftUI
import CinderCore

/// What the board scene shows (F5-122): built by `BoardView` from `RunScreen` and the EventPlayer every time either
/// changes. Presentation only: no rule is decided here.
struct BoardSceneState: Equatable {
    struct Tile: Equatable {
        let index: Int
        let row: Int
        let column: Int
        let content: ContentID
        let isCorner: Bool
        var hasBeacon = false
        var hasShadow = false
        var isLanding = false
        var isOnPath = false
        var isPassed = false
        /// How far the tile springs up as the pawn lands on it (0…1).
        var bounce: Double = 0
        /// How far its beacon has risen (0…1).
        var beaconRise: Double = 1
    }

    /// The pawn: a cell, or a point between two cells while it walks, and its hop (0…1).
    struct Pawn: Equatable {
        var row: Double
        var column: Double
        var hop: Double
    }

    var size: CGSize
    var side: Int
    /// The board's tiles; empty before `beginRun` (then the empty sockets show).
    var tiles: [Tile]
    /// The cells of the empty sockets before `beginRun`.
    var sockets: [BoardSceneSocket]
    var hovered: Int?
    var pawn: Pawn?
    /// How strongly the figure behind the board watches (0…1): shadows on the board, a fight.
    var menace: Double
    /// Reduce Motion: no ambient motion, no particles.
    var still: Bool
}

struct BoardSceneSocket: Equatable {
    let row: Int
    let column: Int
}

/// The board as a SpriteKit scene (F5-122): a square board of dark stone seen from above at an angle, standing on the
/// table as a slab with a gold rim; the 24 tiles as stone tiles with the glyph and the colour of their family; in the
/// middle a pedestal with a glowing die under a glass dome; behind the board the hooded figure of the Asvorst with
/// violet eyes, more awake as shadows lie on the board; braziers on the side corners, rising embers and violet motes.
/// The hero's pawn walks over the tiles as the EventPlayer plays the walk. The SwiftUI overlays (cards, arena,
/// Fortuinrad, banners) lie over this scene. Holds no rules.
final class BoardScene: SKScene {
    private var layoutKey = ""
    private var built = false
    private var stillMode: Bool?
    private var height: CGFloat = 0

    private let decor = SKNode()
    private let tileLayer = SKNode()
    private var tileNodes: [Int: BoardTileNode] = [:]
    private let pawn = BoardPawnNode()
    private var emitters: [SKEmitterNode] = []
    private var eyes: [SKShapeNode] = []
    private var figureGlow: SKShapeNode?
    private var domeDie = SKNode()

    // MARK: State

    func apply(_ state: BoardSceneState) {
        guard state.size.width > 1, state.size.height > 1 else { return }
        if !built {
            built = true
            backgroundColor = .clear
            scaleMode = .resizeFill
            addChild(decor)
            addChild(tileLayer)
            tileLayer.addChild(pawn)
        }
        if size != state.size { size = state.size }
        height = state.size.height
        let board = IsoBoard(side: state.side, size: state.size)
        let key = "\(Int(state.size.width))×\(Int(state.size.height)) \(state.side) "
            + state.tiles.map { "\($0.index):\($0.content.rawValue)" }.joined(separator: ",")
        if key != layoutKey {
            layoutKey = key
            rebuild(board, state)
            stillMode = nil
        }
        if stillMode != state.still {
            stillMode = state.still
            setStill(state.still)
        }
        for tile in state.tiles {
            tileNodes[tile.index]?.update(tile, hovered: state.hovered == tile.index, board: board, still: state.still)
        }
        updatePawn(state.pawn, board: board)
        let watch = 0.45 + 0.55 * min(max(state.menace, 0), 1)
        for eye in eyes { eye.alpha = watch }
        figureGlow?.alpha = 0.25 + 0.5 * min(max(state.menace, 0), 1)
    }

    /// A view point (y down) as a scene point (y up).
    private func sk(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: height - p.y) }

    private func polygon(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points.map(sk))
        path.closeSubpath()
        return path
    }

    // MARK: Building

    private func rebuild(_ board: IsoBoard, _ state: BoardSceneState) {
        decor.removeAllChildren()
        for node in tileNodes.values { node.removeFromParent() }
        for node in decorInTileLayer { node.removeFromParent() }
        tileNodes = [:]
        decorInTileLayer = []
        emitters = []
        eyes = []

        buildFigure(board)
        buildSlab(board)
        buildCentre(board)
        buildBraziers(board)
        buildAmbient(board)

        if state.tiles.isEmpty {
            for socket in state.sockets {
                let node = SKShapeNode(path: polygon(board.diamond(row: socket.row, column: socket.column, inset: 0.14)))
                node.fillColor = NSColor.black.withAlphaComponent(0.35)
                node.strokeColor = NSColor(Theme.gold).withAlphaComponent(0.3)
                node.lineWidth = 1
                node.zPosition = 100 + board.depth(row: socket.row, column: socket.column) * 0.01
                decor.addChild(node)
            }
        }
        for tile in state.tiles {
            let node = BoardTileNode(tile: tile, board: board)
            node.position = sk(board.point(row: tile.row, column: tile.column))
            node.zPosition = 100 + board.depth(row: tile.row, column: tile.column) * 0.01
            tileLayer.addChild(node)
            tileNodes[tile.index] = node
        }
        pawn.build(halfWidth: board.halfWidth)
    }

    /// The hooded figure of the Asvorst behind the board, watching with violet eyes.
    private func buildFigure(_ board: IsoBoard) {
        let back = board.outline(margin: 0.35)[1]
        // As large as the room above the board allows: the hood's top stays in view.
        let wanted = min(board.size.width * 0.26, board.halfWidth * 4.2) * 1.25
        let h = min(wanted, max(back.y, 1) / 0.85)
        let w = h / 1.25
        let base = CGPoint(x: back.x, y: back.y + h * 0.18)          // view coordinates, shoulders behind the back corner
        let figure = SKNode()
        figure.position = sk(base)
        figure.zPosition = 1

        // Hood and shoulders (local coordinates, y up, origin at the shoulders' bottom middle).
        let hood = CGMutablePath()
        hood.move(to: CGPoint(x: -w * 0.5, y: 0))
        hood.addCurve(to: CGPoint(x: -w * 0.2, y: h * 0.62), control1: CGPoint(x: -w * 0.48, y: h * 0.3),
                      control2: CGPoint(x: -w * 0.3, y: h * 0.45))
        hood.addCurve(to: CGPoint(x: 0, y: h), control1: CGPoint(x: -w * 0.16, y: h * 0.86),
                      control2: CGPoint(x: -w * 0.08, y: h * 0.97))
        hood.addCurve(to: CGPoint(x: w * 0.2, y: h * 0.62), control1: CGPoint(x: w * 0.08, y: h * 0.97),
                      control2: CGPoint(x: w * 0.16, y: h * 0.86))
        hood.addCurve(to: CGPoint(x: w * 0.5, y: 0), control1: CGPoint(x: w * 0.3, y: h * 0.45),
                      control2: CGPoint(x: w * 0.48, y: h * 0.3))
        hood.closeSubpath()
        let glow = SKShapeNode(path: hood)
        glow.fillColor = .clear
        glow.strokeColor = NSColor(Theme.violet).withAlphaComponent(0.55)
        glow.lineWidth = 2
        glow.glowWidth = 14
        glow.alpha = 0.3
        figure.addChild(glow)
        figureGlow = glow
        let body = SKShapeNode(path: hood)
        body.fillColor = NSColor(red: 0.07, green: 0.05, blue: 0.1, alpha: 0.96)
        body.strokeColor = NSColor(Theme.violet).withAlphaComponent(0.35)
        body.lineWidth = 1.2
        figure.addChild(body)

        // The dark of the face and the eyes in it.
        let face = SKShapeNode(ellipseOf: CGSize(width: w * 0.24, height: h * 0.2))
        face.position = CGPoint(x: 0, y: h * 0.66)
        face.fillColor = NSColor(red: 0.01, green: 0.0, blue: 0.02, alpha: 1)
        face.strokeColor = .clear
        figure.addChild(face)
        for side in [-1.0, 1.0] {
            let eye = SKShapeNode(ellipseOf: CGSize(width: w * 0.05, height: w * 0.022))
            eye.position = CGPoint(x: CGFloat(side) * w * 0.05, y: h * 0.67)
            eye.fillColor = NSColor(red: 0.78, green: 0.55, blue: 1, alpha: 1)
            eye.strokeColor = .clear
            eye.glowWidth = w * 0.03
            figure.addChild(eye)
            eyes.append(eye)
        }
        // Clasped hands over the board's back edge.
        let hands = SKShapeNode(ellipseOf: CGSize(width: w * 0.22, height: h * 0.09))
        hands.position = CGPoint(x: 0, y: h * 0.18)
        hands.fillColor = NSColor(red: 0.1, green: 0.08, blue: 0.13, alpha: 1)
        hands.strokeColor = NSColor(Theme.violet).withAlphaComponent(0.3)
        figure.addChild(hands)

        let breathe = SKAction.sequence([.scaleY(to: 1.015, duration: 2.6), .scaleY(to: 1, duration: 2.6)])
        breathe.timingMode = .easeInEaseOut
        figure.run(.repeatForever(breathe), withKey: "ambient")
        decor.addChild(figure)
    }

    /// The board's slab: a dark stone top with a gold rim and its two front sides, and the inner court.
    private func buildSlab(_ board: IsoBoard) {
        let top = board.outline(margin: 0.32)
        let depth = board.halfWidth * 0.55
        func down(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: p.y + depth) }
        let shadow = SKShapeNode(path: polygon(board.outline(margin: 0.6).map { CGPoint(x: $0.x, y: $0.y + depth * 1.4) }))
        shadow.fillColor = NSColor.black.withAlphaComponent(0.55)
        shadow.strokeColor = .clear
        shadow.glowWidth = 18
        shadow.zPosition = 2
        decor.addChild(shadow)

        let leftSide = SKShapeNode(path: polygon([top[0], top[3], down(top[3]), down(top[0])]))
        leftSide.fillColor = NSColor(red: 0.09, green: 0.075, blue: 0.07, alpha: 1)
        leftSide.strokeColor = NSColor(Theme.goldDeep).withAlphaComponent(0.6)
        leftSide.zPosition = 3
        decor.addChild(leftSide)
        let rightSide = SKShapeNode(path: polygon([top[3], top[2], down(top[2]), down(top[3])]))
        rightSide.fillColor = NSColor(red: 0.06, green: 0.05, blue: 0.045, alpha: 1)
        rightSide.strokeColor = NSColor(Theme.goldDeep).withAlphaComponent(0.6)
        rightSide.zPosition = 3
        decor.addChild(rightSide)

        let plate = SKShapeNode(path: polygon(top))
        plate.fillColor = NSColor(red: 0.12, green: 0.105, blue: 0.1, alpha: 1)
        plate.strokeColor = NSColor(Theme.gold)
        plate.lineWidth = 2
        plate.glowWidth = 1.5
        plate.zPosition = 4
        decor.addChild(plate)

        // The inner court, sunken and dark, with a violet seam of light.
        let inner = SKShapeNode(path: polygon(board.outline(margin: -1.12)))
        inner.fillColor = NSColor(red: 0.045, green: 0.035, blue: 0.05, alpha: 1)
        inner.strokeColor = NSColor(Theme.violet).withAlphaComponent(0.45)
        inner.lineWidth = 1.5
        inner.glowWidth = 5
        inner.zPosition = 5
        decor.addChild(inner)
        let rim = SKShapeNode(path: polygon(board.outline(margin: -1.0)))
        rim.fillColor = .clear
        rim.strokeColor = NSColor(Theme.goldDeep)
        rim.lineWidth = 1
        rim.zPosition = 5
        decor.addChild(rim)
    }

    /// The pedestal in the middle with the glowing die under its glass dome.
    private func buildCentre(_ board: IsoBoard) {
        let c = board.centre
        let r = board.halfWidth * 1.25
        let node = SKNode()
        node.position = sk(c)
        node.zPosition = 100 + c.y * 0.01

        let halo = SKShapeNode(ellipseOf: CGSize(width: r * 2.6, height: r * 2.6 * IsoBoard.squash))
        halo.fillColor = NSColor(Theme.violet).withAlphaComponent(0.12)
        halo.strokeColor = NSColor(Theme.violet).withAlphaComponent(0.5)
        halo.glowWidth = 10
        node.addChild(halo)
        let pulse = SKAction.sequence([.fadeAlpha(to: 0.55, duration: 1.8), .fadeAlpha(to: 1, duration: 1.8)])
        pulse.timingMode = .easeInEaseOut
        halo.run(.repeatForever(pulse), withKey: "ambient")

        for (scale, lift, color) in [(1.7, 0.0, Theme.goldDeep), (1.45, 0.1, Theme.gold), (1.2, 0.2, Theme.goldDeep)] {
            let ring = SKShapeNode(ellipseOf: CGSize(width: r * CGFloat(scale), height: r * CGFloat(scale) * IsoBoard.squash))
            ring.position = CGPoint(x: 0, y: r * CGFloat(lift))
            ring.fillColor = NSColor(red: 0.1, green: 0.085, blue: 0.075, alpha: 1)
            ring.strokeColor = NSColor(color)
            ring.lineWidth = 1.5
            node.addChild(ring)
        }

        // The die: a cube of bone seen from above at an angle, violet light under it.
        let s = r * 0.42
        domeDie = SKNode()
        domeDie.position = CGPoint(x: 0, y: r * 0.75)
        let light = SKShapeNode(ellipseOf: CGSize(width: s * 2.4, height: s * 1.1))
        light.position = CGPoint(x: 0, y: -s * 1.05)
        light.fillColor = NSColor(Theme.violet).withAlphaComponent(0.6)
        light.strokeColor = .clear
        light.glowWidth = s * 0.6
        domeDie.addChild(light)
        let h = s * IsoBoard.squash
        let topFace = [CGPoint(x: -s, y: 0), CGPoint(x: 0, y: h), CGPoint(x: s, y: 0), CGPoint(x: 0, y: -h)]
        let leftFace = [CGPoint(x: -s, y: 0), CGPoint(x: 0, y: -h), CGPoint(x: 0, y: -h - s * 1.05), CGPoint(x: -s, y: -s * 1.05)]
        let rightFace = [CGPoint(x: 0, y: -h), CGPoint(x: s, y: 0), CGPoint(x: s, y: -s * 1.05), CGPoint(x: 0, y: -h - s * 1.05)]
        for (points, shade) in [(leftFace, 0.78), (rightFace, 0.62), (topFace, 0.95)] {
            let path = CGMutablePath()
            path.addLines(between: points)
            path.closeSubpath()
            let face = SKShapeNode(path: path)
            face.fillColor = NSColor(red: 0.96 * shade, green: 0.92 * shade, blue: 0.82 * shade, alpha: 1)
            face.strokeColor = NSColor(Theme.goldDeep)
            face.lineWidth = 1
            domeDie.addChild(face)
        }
        // Five pips on the top face.
        for (x, y) in [(0.0, 0.0), (-0.45, 0.0), (0.45, 0.0), (0.0, 0.45), (0.0, -0.45)] {
            let pip = SKShapeNode(ellipseOf: CGSize(width: s * 0.2, height: s * 0.2 * IsoBoard.squash))
            pip.position = CGPoint(x: CGFloat(x) * s, y: CGFloat(y) * h)
            pip.fillColor = NSColor(red: 0.16, green: 0.1, blue: 0.2, alpha: 1)
            pip.strokeColor = .clear
            domeDie.addChild(pip)
        }
        let bob = SKAction.sequence([.moveBy(x: 0, y: s * 0.18, duration: 1.6), .moveBy(x: 0, y: -s * 0.18, duration: 1.6)])
        bob.timingMode = .easeInEaseOut
        domeDie.run(.repeatForever(bob), withKey: "ambient")
        node.addChild(domeDie)

        // The glass dome over it, with a highlight.
        let domeRadius = r * 0.78
        let dome = CGMutablePath()
        dome.move(to: CGPoint(x: -domeRadius, y: r * 0.2))
        dome.addCurve(to: CGPoint(x: domeRadius, y: r * 0.2), control1: CGPoint(x: -domeRadius, y: r * 0.2 + domeRadius * 2.1),
                      control2: CGPoint(x: domeRadius, y: r * 0.2 + domeRadius * 2.1))
        dome.addEllipse(in: CGRect(x: -domeRadius, y: r * 0.2 - domeRadius * IsoBoard.squash * 0.5,
                                   width: domeRadius * 2, height: domeRadius * IsoBoard.squash))
        let glass = SKShapeNode(path: dome)
        glass.fillColor = NSColor(red: 0.8, green: 0.75, blue: 1, alpha: 0.07)
        glass.strokeColor = NSColor.white.withAlphaComponent(0.35)
        glass.lineWidth = 1.2
        node.addChild(glass)
        let shine = CGMutablePath()
        shine.addArc(center: CGPoint(x: 0, y: r * 0.2 + domeRadius * 0.55), radius: domeRadius * 0.82,
                     startAngle: .pi * 0.6, endAngle: .pi * 0.85, clockwise: false)
        let highlight = SKShapeNode(path: shine)
        highlight.strokeColor = NSColor.white.withAlphaComponent(0.5)
        highlight.lineWidth = 2.5
        highlight.lineCap = .round
        node.addChild(highlight)

        tileLayer.addChild(node)
        decorInTileLayer.append(node)
    }

    /// Nodes of the decor that must sort with the tiles (the dome stands between back and front tiles).
    private var decorInTileLayer: [SKNode] = []

    /// Braziers on the left and right corners of the board.
    private func buildBraziers(_ board: IsoBoard) {
        let corners = board.outline(margin: 0.32)
        for corner in [corners[0], corners[2]] {
            let node = SKNode()
            node.position = sk(CGPoint(x: corner.x, y: corner.y - board.halfHeight * 0.3))
            node.zPosition = 100 + corner.y * 0.01
            let bowl = SKShapeNode(ellipseOf: CGSize(width: board.halfWidth * 0.7, height: board.halfWidth * 0.26))
            bowl.fillColor = NSColor(Theme.goldDeep)
            bowl.strokeColor = NSColor(Theme.gold)
            node.addChild(bowl)
            let stem = SKShapeNode(rectOf: CGSize(width: board.halfWidth * 0.12, height: board.halfWidth * 0.5))
            stem.position = CGPoint(x: 0, y: -board.halfWidth * 0.3)
            stem.fillColor = NSColor(Theme.brass)
            stem.strokeColor = .clear
            stem.zPosition = -1
            node.addChild(stem)
            let glow = SKShapeNode(circleOfRadius: board.halfWidth * 0.18)
            glow.position = CGPoint(x: 0, y: board.halfWidth * 0.1)
            glow.fillColor = NSColor(Theme.emberHot).withAlphaComponent(0.8)
            glow.strokeColor = .clear
            glow.glowWidth = board.halfWidth * 0.35
            node.addChild(glow)
            let flame = emitter(color: NSColor(Theme.ember), rate: 26, lifetime: 1.1, speed: board.halfWidth * 0.9,
                                range: CGVector(dx: board.halfWidth * 0.3, dy: 2), size: 0.45)
            flame.position = CGPoint(x: 0, y: board.halfWidth * 0.12)
            node.addChild(flame)
            tileLayer.addChild(node)
            decorInTileLayer.append(node)
        }
    }

    /// Rising embers over the board and violet motes drifting round the dome.
    private func buildAmbient(_ board: IsoBoard) {
        let embers = emitter(color: NSColor(Theme.emberHot), rate: 6, lifetime: 6, speed: 18,
                             range: CGVector(dx: board.size.width * 0.8, dy: board.size.height * 0.2), size: 0.35)
        embers.position = sk(CGPoint(x: board.size.width / 2, y: board.size.height * 0.85))
        embers.zPosition = 900
        decor.addChild(embers)
        let motes = emitter(color: NSColor(Theme.violet), rate: 5, lifetime: 4, speed: 10,
                            range: CGVector(dx: board.halfWidth * 4, dy: board.halfWidth * 2), size: 0.3)
        motes.position = sk(board.centre)
        motes.zPosition = 901
        decor.addChild(motes)
    }

    private func emitter(color: NSColor, rate: CGFloat, lifetime: CGFloat, speed: CGFloat, range: CGVector,
                         size: CGFloat) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = SceneTextures.dot
        e.particleBirthRate = rate
        e.particleLifetime = lifetime
        e.particleLifetimeRange = lifetime * 0.5
        e.particlePositionRange = range
        e.emissionAngle = .pi / 2
        e.emissionAngleRange = .pi / 6
        e.particleSpeed = speed
        e.particleSpeedRange = speed * 0.5
        e.particleAlpha = 0.9
        e.particleAlphaRange = 0.2
        e.particleAlphaSpeed = -0.9 / lifetime
        e.particleScale = size
        e.particleScaleRange = size * 0.5
        e.particleScaleSpeed = -size / (lifetime * 1.5)
        e.particleColor = color
        e.particleColorBlendFactor = 1
        e.particleBlendMode = .add
        e.userData = ["rate": rate]
        emitters.append(e)
        return e
    }

    /// Reduce Motion: every ambient action and every particle stops; the scene stands still.
    private func setStill(_ still: Bool) {
        for e in emitters {
            if still {
                e.particleBirthRate = 0
                e.resetSimulation()
            } else {
                e.particleBirthRate = (e.userData?["rate"] as? CGFloat) ?? 4
                e.advanceSimulationTime(3)
            }
        }
        decor.isPaused = still
        for node in decorInTileLayer { node.isPaused = still }
    }

    // MARK: The pawn

    private func updatePawn(_ state: BoardSceneState.Pawn?, board: IsoBoard) {
        guard let state else {
            pawn.isHidden = true
            return
        }
        pawn.isHidden = false
        let p = board.point(row: CGFloat(state.row), column: CGFloat(state.column))
        pawn.position = sk(CGPoint(x: p.x, y: p.y - CGFloat(state.hop) * board.halfWidth * 0.55))
        // Above its own tile and the ones behind it.
        pawn.zPosition = 100 + p.y * 0.01 + 0.5
    }
}

// MARK: - A tile

/// One tile: a stone with its thickness, its top in the colour of its family with the glyph lying on it, a violet
/// mist for a shadow and a small brass tower for a beacon.
final class BoardTileNode: SKNode {
    private let top: SKShapeNode
    private let glyph: SKShapeNode
    private let mist: SKShapeNode
    private let beacon: SKNode
    private let colour: NSColor
    private let lift = SKNode()

    init(tile: BoardSceneState.Tile, board: IsoBoard) {
        let w = board.halfWidth * 0.92, h = board.halfHeight * 0.92, t = board.thickness
        colour = NSColor(TileArt.color(tile.content))
        top = SKShapeNode(path: Self.path([CGPoint(x: -w, y: 0), CGPoint(x: 0, y: h), CGPoint(x: w, y: 0), CGPoint(x: 0, y: -h)]))
        let size = board.halfWidth * (tile.isCorner ? 0.95 : 0.78)
        let rect = CGRect(x: -size / 2, y: -size / 2, width: size, height: size)
        var flip = CGAffineTransform(scaleX: 1, y: -IsoBoard.squash)
        let symbol = TileArt.glyph(tile.content)
        let glyphPath = CGMutablePath()
        if let stroke = symbol.strokePath(in: rect).cgPath.copy(using: &flip) { glyphPath.addPath(stroke) }
        if let fill = symbol.fillPath(in: rect).cgPath.copy(using: &flip) { glyphPath.addPath(fill) }
        glyph = SKShapeNode(path: glyphPath)
        mist = SKShapeNode(ellipseOf: CGSize(width: w * 1.7, height: h * 1.7))
        beacon = SKNode()
        super.init()

        addChild(lift)
        let leftSide = SKShapeNode(path: Self.path([CGPoint(x: -w, y: 0), CGPoint(x: 0, y: -h), CGPoint(x: 0, y: -h - t),
                                                    CGPoint(x: -w, y: -t)]))
        leftSide.fillColor = Self.shade(colour, 0.22)
        leftSide.strokeColor = NSColor.black.withAlphaComponent(0.6)
        leftSide.lineWidth = 0.8
        lift.addChild(leftSide)
        let rightSide = SKShapeNode(path: Self.path([CGPoint(x: 0, y: -h), CGPoint(x: w, y: 0), CGPoint(x: w, y: -t),
                                                     CGPoint(x: 0, y: -h - t)]))
        rightSide.fillColor = Self.shade(colour, 0.14)
        rightSide.strokeColor = NSColor.black.withAlphaComponent(0.6)
        rightSide.lineWidth = 0.8
        lift.addChild(rightSide)

        top.fillColor = Self.shade(colour, tile.isCorner ? 0.4 : 0.3)
        top.strokeColor = colour.withAlphaComponent(0.75)
        top.lineWidth = tile.isCorner ? 2 : 1.3
        lift.addChild(top)
        // An inner engraved line.
        let inner = SKShapeNode(path: Self.path([CGPoint(x: -w * 0.72, y: 0), CGPoint(x: 0, y: h * 0.72),
                                                 CGPoint(x: w * 0.72, y: 0), CGPoint(x: 0, y: -h * 0.72)]))
        inner.fillColor = .clear
        inner.strokeColor = colour.withAlphaComponent(0.25)
        inner.lineWidth = 0.8
        lift.addChild(inner)

        glyph.strokeColor = colour
        glyph.fillColor = .clear
        glyph.lineWidth = max(1, size / 24 * 1.6)
        glyph.lineCap = .round
        glyph.lineJoin = .round
        glyph.glowWidth = 1.5
        lift.addChild(glyph)

        mist.fillColor = NSColor(Theme.violet).withAlphaComponent(0.35)
        mist.strokeColor = NSColor(Theme.violet).withAlphaComponent(0.8)
        mist.glowWidth = w * 0.25
        mist.isHidden = true
        let pulse = SKAction.sequence([.fadeAlpha(to: 0.45, duration: 1.2), .fadeAlpha(to: 1, duration: 1.2)])
        pulse.timingMode = .easeInEaseOut
        mist.run(.repeatForever(pulse), withKey: "ambient")
        lift.addChild(mist)

        let tower = SKShapeNode(rectOf: CGSize(width: w * 0.22, height: w * 0.5), cornerRadius: 1)
        tower.position = CGPoint(x: 0, y: w * 0.25)
        tower.fillColor = NSColor(Theme.brass)
        tower.strokeColor = NSColor(Theme.gold)
        beacon.addChild(tower)
        let fire = SKShapeNode(circleOfRadius: w * 0.09)
        fire.position = CGPoint(x: 0, y: w * 0.56)
        fire.fillColor = NSColor(Theme.emberHot)
        fire.strokeColor = .clear
        fire.glowWidth = w * 0.12
        beacon.addChild(fire)
        beacon.position = CGPoint(x: w * 0.45, y: h * 0.1)
        beacon.isHidden = true
        lift.addChild(beacon)
    }

    required init?(coder: NSCoder) { nil }

    func update(_ tile: BoardSceneState.Tile, hovered: Bool, board: IsoBoard, still: Bool) {
        let raise = (hovered ? board.halfHeight * 0.25 : 0) + CGFloat(tile.bounce) * board.halfHeight * 0.6
        lift.position = CGPoint(x: 0, y: raise)
        lift.alpha = tile.isPassed ? 0.55 : 1
        if tile.isLanding {
            top.strokeColor = NSColor(Theme.goldHighlight)
            top.lineWidth = 2.4
            top.glowWidth = 5
        } else if hovered {
            top.strokeColor = NSColor(Theme.goldHighlight)
            top.lineWidth = 2
            top.glowWidth = 2
        } else if tile.isOnPath {
            top.strokeColor = NSColor(Theme.gold)
            top.lineWidth = 1.6
            top.glowWidth = 1.5
        } else {
            top.strokeColor = colour.withAlphaComponent(0.75)
            top.lineWidth = tile.isCorner ? 2 : 1.3
            top.glowWidth = 0
        }
        glyph.alpha = tile.isOnPath || tile.isLanding || hovered ? 1 : 0.8
        mist.isHidden = !tile.hasShadow
        mist.isPaused = still
        beacon.isHidden = !tile.hasBeacon
        beacon.yScale = CGFloat(max(0.05, tile.beaconRise))
    }

    private static func path(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }

    /// `colour` sunk into dark stone: `amount` of the colour over near-black.
    private static func shade(_ colour: NSColor, _ amount: CGFloat) -> NSColor {
        let stone = NSColor(red: 0.1, green: 0.09, blue: 0.085, alpha: 1)
        return stone.blended(withFraction: amount, of: colour) ?? stone
    }
}

// MARK: - The pawn

/// The hero's pawn: a gold figure on a round foot with the knight's medallion (`KnightToken`) as its head.
final class BoardPawnNode: SKNode {
    private var builtFor: CGFloat = 0

    func build(halfWidth: CGFloat) {
        guard abs(builtFor - halfWidth) > 0.5 else { return }
        builtFor = halfWidth
        removeAllChildren()
        let s = halfWidth * 0.9
        let shadow = SKShapeNode(ellipseOf: CGSize(width: s * 0.9, height: s * 0.36))
        shadow.fillColor = NSColor.black.withAlphaComponent(0.6)
        shadow.strokeColor = .clear
        shadow.glowWidth = 3
        addChild(shadow)
        let foot = SKShapeNode(ellipseOf: CGSize(width: s * 0.7, height: s * 0.28))
        foot.position = CGPoint(x: 0, y: s * 0.04)
        foot.fillColor = NSColor(Theme.gold)
        foot.strokeColor = NSColor(Theme.goldDeep)
        addChild(foot)
        let body = CGMutablePath()
        body.move(to: CGPoint(x: -s * 0.26, y: s * 0.06))
        body.addQuadCurve(to: CGPoint(x: -s * 0.1, y: s * 0.72), control: CGPoint(x: -s * 0.08, y: s * 0.3))
        body.addLine(to: CGPoint(x: s * 0.1, y: s * 0.72))
        body.addQuadCurve(to: CGPoint(x: s * 0.26, y: s * 0.06), control: CGPoint(x: s * 0.08, y: s * 0.3))
        body.closeSubpath()
        let column = SKShapeNode(path: body)
        column.fillColor = NSColor(Theme.gold)
        column.strokeColor = NSColor(Theme.goldDeep)
        addChild(column)

        let r = s * 0.3
        let head = SKCropNode()
        let mask = SKShapeNode(circleOfRadius: r)
        mask.fillColor = .white
        mask.strokeColor = .clear
        head.maskNode = mask
        let token = SKSpriteNode(imageNamed: "KnightToken")
        token.size = CGSize(width: r * 2, height: r * 2)
        head.addChild(token)
        head.position = CGPoint(x: 0, y: s * 0.92)
        addChild(head)
        let rim = SKShapeNode(circleOfRadius: r)
        rim.position = head.position
        rim.fillColor = .clear
        rim.strokeColor = NSColor(Theme.goldHighlight)
        rim.lineWidth = max(1.5, s * 0.05)
        rim.glowWidth = s * 0.06
        addChild(rim)
    }
}
