import SwiftUI
import RealityKit
import AppKit
import CinderCore
import CinderSession

/// What the run's board shows (F5-123), built by `BoardView` from `RunScreen`: the engine's tiles in their order round
/// the board, the pawn, the dice of the previewed roll and the tile the player clicked.
/// Presentation only: which tile lies where and what it does comes from the engine.
struct RunTabletopState: Equatable {
    struct Tile: Equatable {
        let index: Int
        let content: ContentID
        let isCorner: Bool
        let isLanding: Bool
        let isOnPath: Bool
        let hasShadow: Bool
        let hasBeacon: Bool
    }

    /// The pawn's place: on tile `from`, or `progress` (0…1, eased) of the way to tile `to` while the walk plays, and
    /// its hop (0…1).
    struct Pawn: Equatable {
        let from: Int
        let to: Int
        let progress: Double
        let hop: Double
    }

    /// The number of tiles on the board (24 in the core game).
    var count: Int
    var tiles: [Tile]
    /// The engine tile the player clicked; nil for none.
    var selected: Int?
    var pawn: Pawn?
    /// The dice of the previewed roll, as the engine rolled them; empty when there is none.
    var dice: [Int]
    /// The floating ash and dust; off with Reduce Motion.
    var particles: Bool
}

/// The run's board in RealityKit (F5-123, the user's design: the floating stone tabletop of `BoardScene` with the raised
/// outer track of 36 tiles, four corner bastions, the retaining wall and the sunken arena in the middle, ruins, lights
/// and ash). The engine's tiles lie on the outer track in their order (`cell(of:count:)`): its four corners on the
/// bastions, the tiles between them spread evenly over each side; the track's other cells, wall and arena are decor
/// only. A tile of the engine carries the glyph of its family in its colour; the landing of a previewed roll is lit gold,
/// the path to it blue, a shadow red, a beacon stands as a small gold pillar. The hero is a glowing ember pawn that
/// walks with the EventPlayer; the dice of a previewed roll drop onto the board's edge with the engine's values.
@MainActor
final class RunTabletop {
    let scene = BoardScene()
    private let tileManager = TileManager()
    private let dice = DiceManager()
    private let interaction = TileInteractionManager()
    private let marks = Entity()
    private let hero: ModelEntity
    private var decals: [GridCoordinate: ModelEntity] = [:]
    private var beacons: [GridCoordinate: ModelEntity] = [:]
    private var glyphMaterials: [String: UnlitMaterial] = [:]
    private var shown: RunTabletopState?

    init() {
        hero = Self.makeHero()
        hero.isEnabled = false
        marks.name = "RunMarks"
        scene.boardAnchor.addChild(marks)
        scene.piecesContainer.addChild(hero)
        scene.syncTiles(tileManager.tiles)
    }

    /// The cell of engine tile `index` on the outer track, walked as `BoardLayout` walks the square: De Poort (index 0)
    /// at the front-left corner (bottom-left of the grid), up the left side, along the back, down the right side and
    /// back along the front. The four corners of the engine fall on the four bastions; the tiles of a side spread
    /// evenly over the track's side (one to one when the board has 36 tiles). Nil when the board cannot be a square
    /// or has more tiles than the track.
    static func cell(of index: Int, count: Int) -> GridCoordinate? {
        let track = AppConfiguration.gridColumns - 1
        guard count > 0, count % 4 == 0, (0..<count).contains(index) else { return nil }
        let edge = count / 4
        guard edge <= track else { return nil }
        let step = Int((Double(index % edge) * Double(track) / Double(edge)).rounded())
        switch index / edge {
        case 0: return GridCoordinate(column: 0, row: track - step)
        case 1: return GridCoordinate(column: step, row: 0)
        case 2: return GridCoordinate(column: track, row: step)
        default: return GridCoordinate(column: track - step, row: track)
        }
    }

    /// Brings the scene to `state`; only what changed is redone (the pawn moves every frame of a walk).
    func apply(_ state: RunTabletopState) {
        let old = shown
        shown = state
        if old?.tiles != state.tiles || old?.count != state.count || old?.selected != state.selected {
            layTiles(state)
        }
        if old?.pawn != state.pawn || old?.count != state.count {
            placeHero(state)
        }
        if old?.dice != state.dice, !state.dice.isEmpty {
            dice.show(values: state.dice, in: scene.diceContainer)
        }
        if old?.particles != state.particles {
            scene.setParticlesEnabled(state.particles)
        }
    }

    /// The engine tile on a grid cell; nil for a cell that is decor.
    func tileIndex(at coordinate: GridCoordinate) -> Int? {
        guard let state = shown else { return nil }
        return state.tiles.first { Self.cell(of: $0.index, count: state.count) == coordinate }?.index
    }

    /// The board's own tile on a grid cell (its zone, type and lore), for a click on the decor.
    func decorTile(at coordinate: GridCoordinate) -> TileData? {
        tileIndex(at: coordinate) == nil ? tileManager.tile(at: coordinate) : nil
    }

    /// The grid cell of a clicked entity.
    func coordinate(of entity: Entity) -> GridCoordinate? {
        interaction.extractCoordinate(from: entity)
    }

    // MARK: Tiles

    private func layTiles(_ state: RunTabletopState) {
        tileManager.generateCuratedAncientBoard()
        var ring: Set<GridCoordinate> = []
        for tile in state.tiles {
            guard let coordinate = Self.cell(of: tile.index, count: state.count),
                  var data = tileManager.tile(at: coordinate) else { continue }
            ring.insert(coordinate)
            // The track's own stone and height; the glyph on top tells what the tile is.
            data.status = tile.isLanding ? .selected
                : tile.isOnPath ? .availableMovement
                : tile.hasShadow ? .restrictedArea
                : data.status
            tileManager.updateTile(data)
            placeDecal(for: tile, at: coordinate, lift: data.heightOffset)
            placeBeacon(tile.hasBeacon, at: coordinate, lift: data.heightOffset)
        }
        for coordinate in decals.keys where !ring.contains(coordinate) {
            decals.removeValue(forKey: coordinate)?.removeFromParent()
        }
        for coordinate in beacons.keys where !ring.contains(coordinate) {
            beacons.removeValue(forKey: coordinate)?.removeFromParent()
        }
        scene.syncTiles(tileManager.tiles)
        let selected = state.selected.flatMap { index in state.tiles.first { $0.index == index } }
        scene.setHoveredCoordinate(selected.flatMap { Self.cell(of: $0.index, count: state.count) })
    }

    /// The glyph of the tile's family, in its colour, lying on the tile.
    private func placeDecal(for tile: RunTabletopState.Tile, at coordinate: GridCoordinate, lift: Float) {
        guard let material = glyphMaterial(for: tile.content) else { return }
        let decal: ModelEntity
        if let existing = decals[coordinate] {
            decal = existing
        } else {
            let size = AppConfiguration.tileSize * 0.86
            decal = ModelEntity(mesh: .generatePlane(width: size, depth: size), materials: [material])
            marks.addChild(decal)
            decals[coordinate] = decal
        }
        decal.model?.materials = [material]
        var position = interaction.worldPosition(for: coordinate, heightOffset: lift)
        position.y += AppConfiguration.tileHeight / 2.0 + 0.0055
        decal.position = position
    }

    private func placeBeacon(_ present: Bool, at coordinate: GridCoordinate, lift: Float) {
        guard present else {
            beacons.removeValue(forKey: coordinate)?.removeFromParent()
            return
        }
        let beacon: ModelEntity
        if let existing = beacons[coordinate] {
            beacon = existing
        } else {
            var gold = PhysicallyBasedMaterial()
            gold.baseColor = .init(tint: NSColor(red: 0.76, green: 0.61, blue: 0.31, alpha: 1))
            gold.emissiveColor = .init(color: NSColor(red: 0.95, green: 0.72, blue: 0.30, alpha: 1))
            gold.emissiveIntensity = 1.4
            gold.metallic = .init(floatLiteral: 0.85)
            gold.roughness = .init(floatLiteral: 0.35)
            beacon = ModelEntity(mesh: .generateCylinder(height: 0.06, radius: 0.011), materials: [gold])
            marks.addChild(beacon)
            beacons[coordinate] = beacon
        }
        let base = interaction.worldPosition(for: coordinate)
        let corner = AppConfiguration.tileSize * 0.32
        beacon.position = SIMD3<Float>(base.x + corner, AppConfiguration.tileHeight + lift + 0.03, base.z - corner)
    }

    /// A transparent texture with the glyph of the tile's family in its colour inside a thin ring; one per content.
    private func glyphMaterial(for content: ContentID) -> UnlitMaterial? {
        if let cached = glyphMaterials[content.rawValue] { return cached }
        let size = 128
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let colour = (NSColor(TileArt.color(content)).usingColorSpace(.deviceRGB) ?? .orange).cgColor
        context.translateBy(x: 0, y: CGFloat(size))
        context.scaleBy(x: 1, y: -1)
        let inset = CGFloat(size) * 0.06
        context.setStrokeColor(colour.copy(alpha: 0.55) ?? colour)
        context.setLineWidth(3)
        context.strokeEllipse(in: CGRect(x: inset, y: inset, width: CGFloat(size) - 2 * inset, height: CGFloat(size) - 2 * inset))
        let glyph = TileArt.glyph(content)
        let rect = CGRect(x: CGFloat(size) * 0.2, y: CGFloat(size) * 0.2, width: CGFloat(size) * 0.6, height: CGFloat(size) * 0.6)
        context.addPath(glyph.strokePath(in: rect).cgPath)
        context.setStrokeColor(colour)
        context.setLineWidth(5)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.strokePath()
        context.addPath(glyph.fillPath(in: rect).cgPath)
        context.setFillColor(colour)
        context.fillPath()
        guard let image = context.makeImage(),
              let texture = try? TextureResource(image: image, options: .init(semantic: .color)) else { return nil }
        var material = UnlitMaterial()
        material.color = .init(tint: .white, texture: .init(texture))
        material.blending = .transparent(opacity: .init(floatLiteral: 1.0))
        glyphMaterials[content.rawValue] = material
        return material
    }

    // MARK: Hero

    private func placeHero(_ state: RunTabletopState) {
        guard let pawn = state.pawn, let from = Self.cell(of: pawn.from, count: state.count),
              let to = Self.cell(of: pawn.to, count: state.count) else {
            hero.isEnabled = false
            return
        }
        // Two tiles in a row always share a side of the track, so the straight line between them runs over it.
        let p = min(max(pawn.progress, 0), 1)
        let column = Double(from.column) + Double(to.column - from.column) * p
        let row = Double(from.row) + Double(to.row - from.row) * p
        let lift = (tileManager.tile(at: from)?.heightOffset ?? 0) * Float(1 - p) + (tileManager.tile(at: to)?.heightOffset ?? 0) * Float(p)
        var position = interaction.worldPosition(column: column, row: row)
        position.y = AppConfiguration.tileHeight + lift + 0.045 + Float(pawn.hop) * 0.06
        hero.position = position
        hero.isEnabled = true
    }

    /// The hero's pawn: an ember piece in the sandbox's style (the Ashen Order's colours) with a head and its own glow.
    private static func makeHero() -> ModelEntity {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: NSColor(red: 0.72, green: 0.45, blue: 0.22, alpha: 1.0))
        material.emissiveColor = .init(color: NSColor(red: 0.95, green: 0.40, blue: 0.12, alpha: 1.0))
        material.emissiveIntensity = 0.85
        material.metallic = .init(floatLiteral: 0.78)
        material.roughness = .init(floatLiteral: 0.30)
        let body = ModelEntity(mesh: .generateCylinder(height: 0.085, radius: 0.036), materials: [material])
        body.name = "HeroPawn"
        let head = ModelEntity(mesh: .generateSphere(radius: 0.026), materials: [material])
        head.position = SIMD3<Float>(0, 0.064, 0)
        body.addChild(head)
        let glow = PointLight()
        glow.light.color = NSColor(red: 0.98, green: 0.55, blue: 0.20, alpha: 1.0)
        glow.light.intensity = 300
        glow.light.attenuationRadius = 0.5
        glow.position = SIMD3<Float>(0, 0.14, 0)
        body.addChild(glow)
        return body
    }
}

/// The RealityKit view of the run's board: the scene in a `RealityView`, brought up to date with each new state; a
/// click on a tile reports its grid cell.
struct RunTabletopView: View {
    let tabletop: RunTabletop
    let state: RunTabletopState
    let onTap: (GridCoordinate) -> Void

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.12, green: 0.08, blue: 0.20), Color(red: 0.04, green: 0.04, blue: 0.06),
                                    Color(red: 0.01, green: 0.01, blue: 0.02).opacity(0)],
                           center: .center, startRadius: 80, endRadius: 850)
            RealityView { content in
                content.add(tabletop.scene.rootEntity)
            }
            .gesture(
                SpatialTapGesture()
                    .targetedToAnyEntity()
                    .onEnded { value in
                        if let coordinate = tabletop.coordinate(of: value.entity) { onTap(coordinate) }
                    }
            )
        }
        .onAppear { tabletop.apply(state) }
        .onChange(of: state) { _, new in tabletop.apply(new) }
    }
}
