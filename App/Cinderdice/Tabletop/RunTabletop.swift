import SwiftUI
import RealityKit
import AppKit
import CinderCore
import CinderSession

/// What the run's board shows (F5-123), built by `BoardView` from `RunScreen`: the engine's tiles with their place on
/// the square board (`BoardLayout`), the pawn, the dice of the previewed roll and the tile the player clicked.
/// Presentation only: which tile lies where and what it does comes from the engine.
struct RunTabletopState: Equatable {
    struct Tile: Equatable {
        let index: Int
        let row: Int
        let column: Int
        let content: ContentID
        let isCorner: Bool
        let isLanding: Bool
        let isOnPath: Bool
        let hasShadow: Bool
        let hasBeacon: Bool
    }

    /// The pawn's place: a cell, or a point between two cells while the walk plays, and its hop (0…1).
    struct Pawn: Equatable {
        let row: Double
        let column: Double
        let hop: Double
    }

    var side: Int
    var tiles: [Tile]
    /// The engine tile the player clicked; nil for none.
    var selected: Int?
    var pawn: Pawn?
    /// The dice of the previewed roll, as the engine rolled them; empty when there is none.
    var dice: [Int]
    /// The floating ash and dust; off with Reduce Motion.
    var particles: Bool
}

/// The run's board in RealityKit (F5-123, the user's design: the floating stone tabletop of `BoardScene` with its plinth,
/// pillars, crystals, lights and ash). The engine's square ring of tiles (`BoardLayout`, 7 × 7 for 24 tiles) lies in the
/// middle of the 10 × 10 grid; every other cell is the curated sanctum around it (rune core, leylines, ruins), decor
/// only. A tile of the ring carries the glyph of its family in its colour; the landing of a previewed roll is lit gold,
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

    /// Where the engine's ring starts in the 10 × 10 grid: in the middle, a cell further back when it cannot be exact.
    static func offset(side: Int) -> Int { max(0, (AppConfiguration.gridColumns - side + 1) / 2) }

    /// Brings the scene to `state`; only what changed is redone (the pawn moves every frame of a walk).
    func apply(_ state: RunTabletopState) {
        let old = shown
        shown = state
        if old?.tiles != state.tiles || old?.side != state.side || old?.selected != state.selected {
            layTiles(state)
        }
        if old?.pawn != state.pawn || old?.side != state.side {
            placeHero(state)
        }
        if old?.dice != state.dice, !state.dice.isEmpty {
            dice.show(values: state.dice, in: scene.diceContainer)
        }
        if old?.particles != state.particles {
            scene.setParticlesEnabled(state.particles)
        }
    }

    /// The grid cell of an engine tile; nil when it falls outside the 10 × 10 grid.
    func coordinate(row: Int, column: Int, side: Int) -> GridCoordinate? {
        let offset = Self.offset(side: side)
        let coordinate = GridCoordinate(column: column + offset, row: row + offset)
        guard (0..<AppConfiguration.gridColumns).contains(coordinate.column),
              (0..<AppConfiguration.gridRows).contains(coordinate.row) else { return nil }
        return coordinate
    }

    /// The engine tile on a grid cell; nil for a cell of the sanctum around the ring.
    func tileIndex(at coordinate: GridCoordinate) -> Int? {
        guard let state = shown else { return nil }
        return state.tiles.first { self.coordinate(row: $0.row, column: $0.column, side: state.side) == coordinate }?.index
    }

    /// The sanctum's own tile on a grid cell (its type and lore), for a click beside the ring.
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
            guard let coordinate = coordinate(row: tile.row, column: tile.column, side: state.side),
                  var data = tileManager.tile(at: coordinate) else { continue }
            ring.insert(coordinate)
            // Plain, slightly raised stone: the glyph on top tells what the tile is.
            data.type = .ruined
            data.variantIndex = tile.index % 4
            data.heightOffset = 0.002
            data.arcaneResonance = tile.isCorner ? 3 : 1
            data.status = tile.isLanding ? .selected
                : tile.isOnPath ? .availableMovement
                : tile.hasShadow ? .restrictedArea
                : .normal
            tileManager.updateTile(data)
            placeDecal(for: tile, at: coordinate, lift: data.heightOffset)
            placeBeacon(tile.hasBeacon, at: coordinate)
        }
        for coordinate in decals.keys where !ring.contains(coordinate) {
            decals.removeValue(forKey: coordinate)?.removeFromParent()
        }
        for coordinate in beacons.keys where !ring.contains(coordinate) {
            beacons.removeValue(forKey: coordinate)?.removeFromParent()
        }
        scene.syncTiles(tileManager.tiles)
        let selected = state.selected.flatMap { index in state.tiles.first { $0.index == index } }
        scene.setHoveredCoordinate(selected.flatMap { coordinate(row: $0.row, column: $0.column, side: state.side) })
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

    private func placeBeacon(_ present: Bool, at coordinate: GridCoordinate) {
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
        beacon.position = SIMD3<Float>(base.x + corner, AppConfiguration.tileHeight + 0.03, base.z - corner)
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
        guard let pawn = state.pawn else {
            hero.isEnabled = false
            return
        }
        let offset = Double(Self.offset(side: state.side))
        var position = interaction.worldPosition(column: pawn.column + offset, row: pawn.row + offset)
        position.y = AppConfiguration.tileHeight + 0.045 + Float(pawn.hop) * 0.06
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
