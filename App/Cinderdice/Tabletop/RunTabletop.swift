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
    /// How far the hero's sword stroke has played (0…1) as a fight begins; nil for none.
    var strike: Double?
    /// The dice of the previewed roll, as the engine rolled them; empty when there is none.
    var dice: [Int]
    /// The floating ash and dust; off with Reduce Motion.
    var particles: Bool
}

/// The run's board in RealityKit (F5-123, the user's design: the floating stone tabletop of `BoardScene` with the raised
/// outer track, four corner bastions, the retaining wall and the sunken arena in the middle, ruins, lights and ash),
/// as large as the engine's square: 7 × 7 for 24 tiles, so the outer track is exactly the engine's tiles in their order
/// (`cell(of:count:)`), its corners on the bastions; wall and arena are decor only. A tile of the engine carries the glyph of its family in its colour; the landing of a previewed roll is lit gold,
/// the path to it blue, a shadow red, a beacon stands as a small gold pillar. The hero is a small knight with its own
/// glow (`KnightRig`, the user's design) that walks with the EventPlayer and strikes as a fight begins; the dice of a previewed roll drop onto the board's edge with the engine's values.
@MainActor
final class RunTabletop {
    /// Tiles per side of the board: the engine's square (7 for 24 tiles), so the outer track holds exactly its tiles.
    let side: Int
    let scene: BoardScene
    private let tileManager: TileManager
    private let dice = DiceManager()
    private let interaction: TileInteractionManager
    private let marks = Entity()
    /// The hero: the knight and its glow, placed every frame of a walk.
    private let hero = Entity()
    private let knight: KnightRig
    /// Where the knight looks (radians around +y); kept while it stands, so it keeps facing the way it walked.
    private var heroYaw: Float?
    private var decals: [GridCoordinate: ModelEntity] = [:]
    private var beacons: [GridCoordinate: ModelEntity] = [:]
    private var glyphMaterials: [String: UnlitMaterial] = [:]
    private var shown: RunTabletopState?

    init(side: Int) {
        self.side = side
        scene = BoardScene(size: side)
        tileManager = TileManager(size: side)
        interaction = TileInteractionManager(size: side)
        knight = KnightRig()
        hero.name = "HeroPawn"
        hero.addChild(knight.root)
        hero.addChild(Self.makeGlow())
        hero.isEnabled = false
        marks.name = "RunMarks"
        scene.boardAnchor.addChild(marks)
        scene.piecesContainer.addChild(hero)
        scene.syncTiles(tileManager.tiles)
        buildSanctum()
    }

    /// The cell of engine tile `index` on the outer track: the board is the engine's own square (`BoardLayout`), so
    /// every tile of the track is one tile of the engine and the hero steps on each of them (F5-123, user: "hij moet op
    /// elke buitenste tegel lopen"). De Poort (index 0) at the front-left corner, up the left side, along the back, down
    /// the right side and back along the front. Nil when the board cannot be a square.
    static func cell(of index: Int, count: Int) -> GridCoordinate? {
        BoardLayout.cell(of: index, boardSize: count).map { GridCoordinate(column: $0.column, row: $0.row) }
    }

    /// Brings the scene to `state`; only what changed is redone (the pawn moves every frame of a walk).
    func apply(_ state: RunTabletopState) {
        let old = shown
        shown = state
        if old?.tiles != state.tiles || old?.count != state.count || old?.selected != state.selected {
            layTiles(state)
        }
        if old?.pawn != state.pawn || old?.strike != state.strike || old?.count != state.count {
            placeHero(state)
        }
        if old?.dice != state.dice, !state.dice.isEmpty {
            dice.show(values: state.dice, in: scene.diceContainer, span: AppConfiguration.boardSpan(size: side))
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
            // The track's height; the stone in the tone of the tile's family as in the user's concept (blue runes for
            // fortune and chance, glowing ember for fights, doom and the forge, violet-grey stone for the rest); the
            // glyph on top tells what the tile is.
            data.type = Self.stone(for: tile.content)
            data.status = tile.isLanding ? .selected
                : tile.isOnPath ? .availableMovement
                : tile.hasShadow ? .restrictedArea
                : data.status
            tileManager.updateTile(data)
            placeDecal(for: tile, at: coordinate, lift: data.heightOffset)
            placeBeacon(tile.hasBeacon, at: coordinate, lift: data.heightOffset)
        }
        // The retaining wall stands as a wall with battlements (`buildSanctum`), not as a grey obstacle mark.
        for wall in tileManager.tiles where wall.zone == .sanctumWall && wall.status == .obstacle {
            var plain = wall
            plain.status = .normal
            tileManager.updateTile(plain)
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

    /// The stone of an engine tile, by its family (art only).
    static func stone(for content: ContentID) -> TileType {
        switch TileArt.family(content) {
        case .combat, .doom, .forge: return .ember
        case .fortune, .chance, .gate: return .rune
        case .trade, .rest: return .ruined
        }
    }

    // MARK: Sanctum

    /// The set pieces of the user's concept: battlements on the retaining wall, the horned boss chained in the sunken
    /// arena (chains to the four braziers) and a gate arch with violet light over De Poort. Decor only.
    private func buildSanctum() {
        let sanctum = Entity()
        sanctum.name = "Sanctum"
        marks.addChild(sanctum)

        var stone = PhysicallyBasedMaterial()
        stone.baseColor = .init(tint: NSColor(red: 0.16, green: 0.15, blue: 0.18, alpha: 1.0))
        stone.roughness = .init(floatLiteral: 0.9)

        // Battlements: a merlon on every other wall tile.
        for wall in tileManager.tiles where wall.zone == .sanctumWall && (wall.coordinate.column + wall.coordinate.row) % 2 == 0 {
            let merlon = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.07, 0.05, 0.07), cornerRadius: 0.004),
                                     materials: [stone])
            var position = interaction.worldPosition(for: wall.coordinate, heightOffset: wall.heightOffset)
            position.y += AppConfiguration.tileHeight / 2.0 + 0.025
            merlon.position = position
            sanctum.addChild(merlon)
        }

        // The boss in the middle of the pit.
        let middle = GridCoordinate(column: side / 2, row: side / 2)
        let floor = tileManager.tile(at: middle)?.heightOffset ?? -0.026
        var base = interaction.worldPosition(for: middle, heightOffset: floor)
        base.y += AppConfiguration.tileHeight / 2.0
        let boss = Self.makeBoss()
        boss.position = base
        sanctum.addChild(boss)

        // Chains from the boss's chest to the four braziers on the corners of the pit.
        var iron = PhysicallyBasedMaterial()
        iron.baseColor = .init(tint: NSColor(red: 0.20, green: 0.19, blue: 0.22, alpha: 1.0))
        iron.metallic = .init(floatLiteral: 0.9)
        iron.roughness = .init(floatLiteral: 0.45)
        let chest = SIMD3<Float>(base.x, base.y + 0.09, base.z)
        let corner = AppConfiguration.boardStep * (Float(side) / 2.0 - 2.0)
        for (dx, dz) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] as [(Float, Float)] {
            let anchor = SIMD3<Float>(dx * corner, 0.05, dz * corner)
            let span = anchor - chest
            let length = simd_length(span)
            guard length > 0.01 else { continue }
            let chain = ModelEntity(mesh: .generateCylinder(height: length, radius: 0.0035), materials: [iron])
            chain.position = chest + span / 2
            chain.orientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: span / length)
            sanctum.addChild(chain)
        }

        // The gate arch over De Poort (tile 0).
        if let gate = Self.cell(of: 0, count: (side - 1) * 4) {
            let height = tileManager.tile(at: gate)?.heightOffset ?? 0
            var foot = interaction.worldPosition(for: gate, heightOffset: height)
            foot.y += AppConfiguration.tileHeight / 2.0
            let arch = Self.makeGateArch(stone: stone)
            arch.position = foot
            sanctum.addChild(arch)
        }
    }

    /// The horned boss of the concept (the user's own model): an armoured torso with a glowing core, a helm with
    /// glowing eyes and two horns, and a long blade.
    private static func makeBoss() -> Entity {
        var armour = PhysicallyBasedMaterial()
        armour.baseColor = .init(tint: NSColor(red: 0.12, green: 0.11, blue: 0.15, alpha: 1.0))
        armour.metallic = .init(floatLiteral: 0.65)
        armour.roughness = .init(floatLiteral: 0.38)
        var glow = PhysicallyBasedMaterial()
        glow.baseColor = .init(tint: NSColor(red: 0.98, green: 0.36, blue: 0.14, alpha: 1.0))
        glow.emissiveColor = .init(color: NSColor(red: 1.0, green: 0.32, blue: 0.12, alpha: 1.0))
        glow.emissiveIntensity = 3.0

        let boss = Entity()
        boss.name = "Boss"
        let legs = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.09, 0.07, 0.06), cornerRadius: 0.008), materials: [armour])
        legs.position = SIMD3<Float>(0, 0.035, 0)
        boss.addChild(legs)
        let torso = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.13, 0.11, 0.09), cornerRadius: 0.01), materials: [armour])
        torso.position = SIMD3<Float>(0, 0.12, 0)
        boss.addChild(torso)
        let core = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.03, 0.05, 0.02), cornerRadius: 0.004), materials: [glow])
        core.position = SIMD3<Float>(0, 0.12, 0.046)
        boss.addChild(core)
        let helm = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.06, 0.06, 0.06), cornerRadius: 0.012), materials: [armour])
        helm.position = SIMD3<Float>(0, 0.205, 0)
        boss.addChild(helm)
        for side: Float in [-1, 1] {
            let eye = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.012, 0.006, 0.004)), materials: [glow])
            eye.position = SIMD3<Float>(side * 0.013, 0.21, 0.031)
            boss.addChild(eye)
            let horn = ModelEntity(mesh: .generateCone(height: 0.07, radius: 0.014), materials: [armour])
            horn.position = SIMD3<Float>(side * 0.045, 0.255, 0)
            horn.orientation = simd_quatf(angle: side * -0.5, axis: SIMD3<Float>(0, 0, 1))
            boss.addChild(horn)
            let shoulder = ModelEntity(mesh: .generateSphere(radius: 0.032), materials: [armour])
            shoulder.position = SIMD3<Float>(side * 0.08, 0.16, 0)
            boss.addChild(shoulder)
        }
        let blade = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.014, 0.2, 0.004)), materials: [glow])
        blade.position = SIMD3<Float>(0.11, 0.1, 0.03)
        blade.orientation = simd_quatf(angle: 0.15, axis: SIMD3<Float>(0, 0, 1))
        boss.addChild(blade)
        let light = PointLight()
        light.light.color = NSColor(red: 1.0, green: 0.40, blue: 0.14, alpha: 1.0)
        light.light.intensity = 600
        light.light.attenuationRadius = 0.6
        light.position = SIMD3<Float>(0, 0.18, 0.12)
        boss.addChild(light)
        return boss
    }

    /// A stone arch with a violet glow between its pillars.
    private static func makeGateArch(stone: PhysicallyBasedMaterial) -> Entity {
        var violet = PhysicallyBasedMaterial()
        violet.baseColor = .init(tint: NSColor(red: 0.45, green: 0.22, blue: 0.88, alpha: 1.0))
        violet.emissiveColor = .init(color: NSColor(red: 0.62, green: 0.28, blue: 1.0, alpha: 1.0))
        violet.emissiveIntensity = 2.4
        let arch = Entity()
        arch.name = "GateArch"
        let reach = AppConfiguration.tileSize * 0.4
        for side: Float in [-1, 1] {
            let pillar = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.028, 0.15, 0.028), cornerRadius: 0.004), materials: [stone])
            pillar.position = SIMD3<Float>(side * reach, 0.075, -reach)
            arch.addChild(pillar)
            let rune = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.006, 0.09, 0.03)), materials: [violet])
            rune.position = SIMD3<Float>(side * (reach - 0.017), 0.08, -reach)
            arch.addChild(rune)
        }
        let lintel = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(reach * 2 + 0.05, 0.03, 0.034), cornerRadius: 0.005), materials: [stone])
        lintel.position = SIMD3<Float>(0, 0.165, -reach)
        arch.addChild(lintel)
        return arch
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
        // The knight's feet on the stone (the tile's top), lifted by the hop between two tiles.
        position.y = AppConfiguration.tileHeight + lift + 0.002 + Float(pawn.hop) * 0.035
        hero.position = position
        // It looks the way it walks, at the arena in the middle (where the fight and the boss wait) when it strikes,
        // and keeps its last look while it stands; at the start it looks at the middle.
        let start = interaction.worldPosition(for: from), end = interaction.worldPosition(for: to)
        if state.strike != nil || heroYaw == nil {
            heroYaw = atan2(-position.x, -position.z)
        } else if from != to {
            heroYaw = atan2(end.x - start.x, end.z - start.z)
        }
        knight.face(yaw: heroYaw ?? 0)
        knight.pose(stride: from == to ? 0 : p, strike: state.strike)
        hero.isEnabled = true
    }

    /// The hero's own glow over the knight, in the ember colour of the Ashen Order.
    private static func makeGlow() -> PointLight {
        let glow = PointLight()
        glow.light.color = NSColor(red: 0.98, green: 0.55, blue: 0.20, alpha: 1.0)
        glow.light.intensity = 300
        glow.light.attenuationRadius = 0.5
        glow.position = SIMD3<Float>(0, 0.16, 0)
        return glow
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
