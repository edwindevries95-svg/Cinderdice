import SwiftUI
import CinderCore
import CinderSession

/// The board on the table: the Ember Circle (P2-4, F5-119; `docs/design/P2_4_VISUAL_DESIGN.md` §2). A round obsidian
/// plate with a gold rim, seen from slightly above (tilted 24°); the 24 tile stones lie on a sunken leather ring path
/// with brass arrows in the walking direction, the four corner tiles as larger keystones on the compass points (De Poort
/// at the bottom), and a burning brazier with the seal of Cinderdice in the middle, the board's only light. The hero's
/// pawn walks along the ring as the EventPlayer plays the walk. A choice lies as a card over the middle of the board and
/// a fight as an arena. Holds no rules: what a tile shows comes from `RunScreen` (`BoardTile`, `BoardRing`).
struct BoardView: View {
    let model: AppModel
    let session: GameSession
    let screen: RunScreen
    /// The tile under the pointer; the side panel's Tile tab shows it too (F5-119).
    @Binding var hovered: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The tilt of the board, as of a board lying on a table in front of the player.
    static let tilt = 24.0

    /// The panels that lie as a card on the board; roll, preview and begin are played at the dice tray.
    static func isCard(_ kind: RunPanel.Kind) -> Bool {
        switch kind {
        case .begin, .roll, .preview, .waiting: return false
        case .blessing, .crucible, .reward, .shop, .event, .twentyOne, .combat, .victory, .defeat: return true
        }
    }

    // MARK: Geometry (fractions of the board's diameter)

    nonisolated static let ringRadius: CGFloat = 0.415
    nonisolated static let stoneSize: CGFloat = 0.074
    nonisolated static let keystoneSize: CGFloat = 0.106

    private var count: Int { screen.tiles.isEmpty ? max(screen.side - 1, 2) * 4 : screen.tiles.count }

    private func centre(of index: Int, diameter: CGFloat) -> CGPoint {
        point(angle: BoardRing.angle(of: index, count: count), diameter: diameter)
    }

    private func point(angle: Double, diameter: CGFloat) -> CGPoint {
        let p = BoardRing.point(angle: angle, radius: Double(diameter * Self.ringRadius),
                                centre: (Double(diameter / 2), Double(diameter / 2)))
        return CGPoint(x: p.x, y: p.y)
    }

    /// The event the EventPlayer is playing and how far it has played (0…1); nil when idle.
    private var playing: (event: PlayedEvent, progress: Double)? {
        let player = session.player
        guard let current = player.current else { return nil }
        let total = player.duration(of: current.event)
        guard total > .zero else { return nil }
        let remaining = max(.zero, player.currentEnd - player.now)
        return (current.event, min(max(1 - remaining / total, 0), 1))
    }

    /// The pawn's angle on the ring and its hop (0…1): on the hero's tile, or between two tiles while the walk plays.
    private var heroPlace: (angle: Double, hop: Double, tile: Int)? {
        guard !screen.tiles.isEmpty else { return nil }
        guard let step = session.player.heroStep(boardSize: count) else {
            guard let hero = screen.tiles.first(where: \.isHero) else { return nil }
            return (BoardRing.angle(of: hero.index, count: count), 0, hero.index)
        }
        let p = reduceMotion ? 1 : step.progress
        let eased = p * p * (3 - 2 * p)
        return (BoardRing.angle(from: step.from, to: step.to, progress: eased, count: count),
                step.from == step.to ? 0 : sin(p * .pi), p < 0.5 ? step.from : step.to)
    }

    var body: some View {
        GeometryReader { proxy in
            // The tilted board looks lower than it is wide; it stands on the bottom edge of this area.
            let size = min(proxy.size.width * 0.96, proxy.size.height / 0.9)
            let bottom = proxy.size.height - 6
            let walking = !screen.tiles.isEmpty && session.player.heroStep(boardSize: count) != nil
            ZStack {
                board(diameter: size, walking: walking)
                    .frame(width: size, height: size)
                    .rotation3DEffect(.degrees(Self.tilt), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.45)
                    .position(x: proxy.size.width / 2, y: bottom - size / 2)

                if !walking, let arena = session.combatScreen {
                    // A fight slides over the board as an arena (P2-5, F5-115); the combat card is not shown then.
                    ArenaView(model: model, session: session, screen: arena)
                        .frame(width: size * 0.98, height: size * 0.86)
                        .position(x: proxy.size.width / 2, y: bottom - size * 0.45)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if Self.isCard(screen.panel.kind) && screen.panel.kind != .combat {
                    // The card waits until the pawn has arrived: what the landing brings shows when it is there.
                    // As tall as its content (up to the whole area), so it reads without scrolling.
                    RunPanelView(model: model, session: session, panel: screen.panel)
                        .frame(width: min(proxy.size.width - 24, max(size * 0.7, 460)))
                        .frame(maxHeight: proxy.size.height - 12)
                        .opacity(walking ? 0 : 1)
                        .allowsHitTesting(!walking)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        // #51: the card rises out of the board's stone, from lying flat to upright.
                        .transition(.asymmetric(insertion: .modifier(active: RiseFromStone(lift: 0), identity: RiseFromStone(lift: 1)),
                                                removal: .opacity))
                }

                if let fortune {
                    // The Fortuinrad turns over the brazier and stops on the face the engine rolled.
                    FortuneWheelView(face: fortune.face, line: fortune.line, progress: reduceMotion ? 1 : fortune.progress,
                                     diameter: size * 0.34)
                        .position(x: proxy.size.width / 2, y: bottom - size * 0.58)
                        .allowsHitTesting(false)
                }

                if let flight = itemFlight {
                    // #51: a gear piece, stone or potion just taken flies from the card to the HUD or the equipment bar.
                    FlyingItem(item: flight.item, progress: flight.progress)
                        .position(FlyingItem.point(progress: flight.progress, toHUD: flight.toHUD, in: proxy.size))
                        .allowsHitTesting(false)
                }

                if let banner = floorBanner {
                    // A new floor: its banner over the board while the EventPlayer plays it.
                    FloorBanner(text: model.text(UILine(.hudFloor, ["floor": "\(banner.floor)", "floors": "\(screen.hud.floors)"])),
                                progress: reduceMotion ? 0.5 : banner.progress)
                        .position(x: proxy.size.width / 2, y: max(60, bottom - size * 0.62))
                        .allowsHitTesting(false)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: Self.isCard(screen.panel.kind))
            .animation(reduceMotion ? nil : .spring(duration: 0.45), value: !walking && session.run?.combat != nil)
        }
    }

    // MARK: The flat board, before it is tilted

    private func board(diameter d: CGFloat, walking: Bool) -> some View {
        let place = heroPlace
        let playing = playing
        let path = screen.panel.preview?.path ?? []
        return ZStack(alignment: .topLeading) {
            ArtSlot("art_board_plate") {
                Canvas { context, size in
                    EmberCircleRenderer(count: count).draw(in: &context, size: size)
                }
            }
            .frame(width: d, height: d)
            .background {
                // The plate's thickness and its shadow on the table.
                Circle().fill(Color.black).offset(y: d * 0.022).blur(radius: d * 0.012)
                    .shadow(color: .black.opacity(0.9), radius: d * 0.05, y: d * 0.04)
            }

            Brazier(diameter: d * 0.34)
                .position(x: d / 2, y: d * 0.455)

            centreText(diameter: d)
                .frame(width: d * 0.5)
                .position(x: d / 2, y: d * 0.665)

            BoardEffects(diameter: d, count: count, path: path,
                         landing: screen.panel.preview?.landing, playing: playing.map { ($0.event, $0.progress) })
                .frame(width: d, height: d)
                .allowsHitTesting(false)

            if screen.tiles.isEmpty {
                // Before `beginRun` the board is not drawn yet: empty sockets mark where the tiles will lie.
                ForEach(0..<count, id: \.self) { index in
                    let size = d * (index % max(count / 4, 1) == 0 ? Self.keystoneSize : Self.stoneSize)
                    Circle().strokeBorder(Theme.gold.opacity(0.28), lineWidth: 1)
                        .background(Circle().fill(Color.black.opacity(0.35)))
                        .frame(width: size, height: size)
                        .position(centre(of: index, diameter: d))
                }
            }

            ForEach(screen.tiles) { tile in
                let size = d * (tile.isCorner ? Self.keystoneSize : Self.stoneSize)
                let shownHero = place?.tile ?? -1
                TileStone(tile: tile, name: session.contentName(tile.content),
                          passed: walking ? BoardTile.isPassed(tile.index, hero: shownHero) : tile.isPassed,
                          hovered: hovered == tile.index, bounce: bounce(of: tile.index, playing: playing),
                          beaconRise: beaconRise(of: tile.index, playing: playing))
                    .frame(width: size, height: size)
                    .position(centre(of: tile.index, diameter: d))
                    .onHover { inside in
                        if inside { hovered = tile.index } else if hovered == tile.index { hovered = nil }
                    }
            }

            if let place {
                // The pawn stands on its stone, or hops along the ring while the walk plays (UT-SCR-08).
                let p = point(angle: place.angle, diameter: d)
                HeroPawn(size: d * 0.085)
                    .position(x: p.x, y: p.y - d * 0.03 - CGFloat(place.hop) * d * 0.035)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: hovered)
    }

    /// How far a tile springs up as the pawn lands on it (0…1): while `tileReached` of that tile plays.
    /// How far the beacon on `index` has risen (0…1) while the EventPlayer plays the Bouwveld: the placed beacons rise
    /// one after the other; 1 otherwise and with Reduce Motion.
    private func beaconRise(of index: Int, playing: (event: PlayedEvent, progress: Double)?) -> Double {
        guard !reduceMotion, let playing, case .run(.beaconsBuilt(_, let placed)) = playing.event,
              let order = placed.firstIndex(of: index) else { return 1 }
        let t = min(max(playing.progress * Double(placed.count) - Double(order), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// The Fortuinrad the EventPlayer is playing: the face it stops on, the line of its outcome and the progress.
    private var fortune: (face: Int, line: String, progress: Double)? {
        guard let playing, case .run(let event) = playing.event, case .fortuneWheel(let face, _) = event else { return nil }
        let line = session.lines(for: event).map { session.text($0) }.joined(separator: " ")
        return (face, line, playing.progress)
    }

    /// #51: the item a reward or shop choice hands over while the EventPlayer plays it: gear and stones fly down to the
    /// equipment bar and the tray, a potion up to the HUD. Nil with Reduce Motion: the item is simply where it belongs.
    private var itemFlight: (item: FlyingItem.Item, toHUD: Bool, progress: Double)? {
        guard !reduceMotion, let playing, case .run(let event) = playing.event else { return nil }
        switch event {
        case .gearEquipped(let slot, _, _), .gearPurchased(let slot, _, _, _): return (.gear(slot), false, playing.progress)
        case .dieTaken(let id, _), .diePurchased(let id, _, _): return (.die(id), false, playing.progress)
        case .potionPurchased: return (.potion, true, playing.progress)
        default: return nil
        }
    }

    /// The floor the EventPlayer is announcing and how far it has played; nil otherwise.
    private var floorBanner: (floor: Int, progress: Double)? {
        guard let playing, case .run(.newFloor(let floor, _)) = playing.event else { return nil }
        return (floor, playing.progress)
    }

    private func bounce(of index: Int, playing: (event: PlayedEvent, progress: Double)?) -> Double {
        guard !reduceMotion, let playing, case .run(.tileReached(let reached, _)) = playing.event, reached == index else { return 0 }
        return sin(playing.progress * .pi)
    }

    /// The text under the brazier: the tile under the pointer, else the landing of the previewed roll, else the board's
    /// title and the floor.
    @ViewBuilder
    private func centreText(diameter d: CGFloat) -> some View {
        let tile = hovered.flatMap { index in screen.tiles.first { $0.index == index } }
            ?? screen.panel.preview.flatMap { preview in screen.tiles.first { $0.index == preview.landing } }
        VStack(spacing: d * 0.006) {
            if let tile {
                let family = TileArt.family(tile.content)
                Text(session.contentName(tile.content))
                    .font(.system(size: max(12, d * 0.032), weight: .semibold, design: .serif).smallCaps())
                    .tracking(1.5)
                    .foregroundStyle(family.color)
                if let description = session.contentDescription(tile.content) {
                    Text(description)
                        .font(.system(size: max(9, d * 0.018), design: .serif))
                        .foregroundStyle(Theme.ash.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                }
            } else {
                Text(model.text(.appTitle).uppercased())
                    .font(.system(size: max(13, d * 0.036), weight: .semibold, design: .serif))
                    .tracking(d * 0.008)
                    .foregroundStyle(Theme.goldGradient)
                    .shadow(color: Theme.emberHot.opacity(0.45), radius: 10)
                if !screen.tiles.isEmpty {
                    Text(model.text(UILine(.hudFloor, ["floor": "\(screen.hud.floor)", "floors": "\(screen.hud.floors)"])))
                        .font(.system(size: max(10, d * 0.02), design: .serif).smallCaps())
                        .tracking(1.2)
                        .foregroundStyle(Theme.ashDim)
                }
            }
        }
        .shadow(color: .black.opacity(0.9), radius: 2, y: 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: tile?.index)
        .allowsHitTesting(false)
    }
}

// MARK: - The plate

/// Pure drawing code for the Ember Circle's plate (replaceable as `art_board_plate`): obsidian disc, gold rim, an
/// engraved band with ticks and compass marks, the sunken leather ring path with its stitching and brass arrows in the
/// walking direction, and the inner field.
nonisolated struct EmberCircleRenderer {
    let count: Int

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let d = min(size.width, size.height)
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        func disc(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
        func at(_ angle: Double, _ r: CGFloat) -> CGPoint { CGPoint(x: c.x + CGFloat(cos(angle)) * r, y: c.y + CGFloat(sin(angle)) * r) }
        let outer = d / 2 - 1

        // Obsidian, lit from the brazier in the middle.
        context.fill(disc(outer), with: .radialGradient(
            Gradient(colors: [Color(red: 0.17, green: 0.14, blue: 0.12), Color(red: 0.08, green: 0.067, blue: 0.06),
                              Color(red: 0.03, green: 0.027, blue: 0.024)]),
            center: c, startRadius: 0, endRadius: outer))
        var grain = context
        grain.clip(to: disc(outer))
        StoneGrainRenderer(opacity: 0.05).draw(in: &grain, size: size)

        // The gold rim and a brass inner line.
        context.stroke(disc(outer - d * 0.006), with: .linearGradient(
            Gradient(colors: [Theme.goldHighlight, Theme.gold, Theme.goldDeep]), startPoint: CGPoint(x: c.x, y: c.y - outer),
            endPoint: CGPoint(x: c.x, y: c.y + outer)), lineWidth: d * 0.012)
        context.stroke(disc(outer - d * 0.02), with: .color(Theme.brass.opacity(0.6)), lineWidth: 1)

        // The engraved band between the rim and the ring path: ticks, and a diamond at each compass point.
        let ring = d * BoardView.ringRadius
        let half = d * 0.047
        let bandIn = ring + half + d * 0.008, bandOut = outer - d * 0.026
        var ticks = Path()
        for k in 0..<96 {
            let angle = Double(k) / 96 * 2 * .pi
            let long = k % 4 == 0
            ticks.move(to: at(angle, bandOut - (long ? d * 0.012 : d * 0.006)))
            ticks.addLine(to: at(angle, bandOut))
        }
        context.stroke(ticks, with: .color(Theme.gold.opacity(0.32)), lineWidth: 0.8)
        context.stroke(disc(bandIn), with: .color(Theme.gold.opacity(0.25)), lineWidth: 0.8)
        for quarter in 0..<4 {
            let angle = Double.pi / 2 + Double(quarter) * .pi / 2
            let m = at(angle, (bandIn + bandOut) / 2), s = d * 0.009
            var diamond = Path()
            diamond.move(to: CGPoint(x: m.x, y: m.y - s)); diamond.addLine(to: CGPoint(x: m.x + s, y: m.y))
            diamond.addLine(to: CGPoint(x: m.x, y: m.y + s)); diamond.addLine(to: CGPoint(x: m.x - s, y: m.y))
            diamond.closeSubpath()
            context.fill(diamond, with: .color(Theme.gold.opacity(0.8)))
        }

        // The ring path: dark leather sunk into the plate, stitched along both edges.
        var band = disc(ring + half)
        band.addPath(disc(ring - half))
        context.fill(band, with: .radialGradient(
            Gradient(stops: [.init(color: Theme.leatherDark, location: 0), .init(color: Theme.leatherDark, location: 0.80),
                             .init(color: Theme.leather, location: 0.9), .init(color: Theme.leatherDark, location: 1)]),
            center: c, startRadius: 0, endRadius: ring + half), style: FillStyle(eoFill: true))
        context.stroke(disc(ring + half), with: .color(Color.black.opacity(0.8)), lineWidth: 2)
        context.stroke(disc(ring - half), with: .color(Theme.gold.opacity(0.35)), lineWidth: 1)
        let stitch = StrokeStyle(lineWidth: 0.9, lineCap: .round, dash: [d * 0.006, d * 0.006])
        context.stroke(disc(ring + half - d * 0.008), with: .color(Theme.brass.opacity(0.55)), style: stitch)
        context.stroke(disc(ring - half + d * 0.008), with: .color(Theme.brass.opacity(0.55)), style: stitch)

        // Brass arrows between the stones, pointing the way the hero walks (clockwise on screen).
        let n = max(count, 1)
        for index in 0..<n {
            let angle = BoardRing.angle(of: index, count: n) + .pi / Double(n)
            let m = at(angle, ring)
            let tangent = CGPoint(x: -CGFloat(sin(angle)), y: CGFloat(cos(angle)))
            let normal = CGPoint(x: CGFloat(cos(angle)), y: CGFloat(sin(angle)))
            let s = d * 0.009
            var arrow = Path()
            arrow.move(to: CGPoint(x: m.x - tangent.x * s + normal.x * s, y: m.y - tangent.y * s + normal.y * s))
            arrow.addLine(to: CGPoint(x: m.x + tangent.x * s, y: m.y + tangent.y * s))
            arrow.addLine(to: CGPoint(x: m.x - tangent.x * s - normal.x * s, y: m.y - tangent.y * s - normal.y * s))
            context.stroke(arrow, with: .color(Theme.gold.opacity(0.7)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
        }

        // The inner field: a gold line and a faint warmer floor towards the brazier.
        let field = ring - half - d * 0.014
        context.stroke(disc(field), with: .linearGradient(Gradient(colors: [Theme.gold.opacity(0.6), Theme.goldDeep.opacity(0.4)]),
                                                         startPoint: CGPoint(x: c.x, y: c.y - field), endPoint: CGPoint(x: c.x, y: c.y + field)),
                       lineWidth: 1.2)
        context.stroke(disc(field - d * 0.012), with: .color(Theme.brass.opacity(0.25)), lineWidth: 0.8)
        context.fill(disc(field - d * 0.012), with: .radialGradient(
            Gradient(colors: [Theme.emberHot.opacity(0.10), Theme.glow.opacity(0.12), .clear]),
            center: CGPoint(x: c.x, y: c.y - d * 0.045), startRadius: 0, endRadius: field))
    }
}

// MARK: - The brazier

/// The brazier in the middle of the board (replaceable as `art_board_brazier`): a bronze bowl of glowing coals behind the
/// engraved hexagon seal (the die), a flickering flame and rising sparks. Still, unlit flame with Reduce Motion.
private struct Brazier: View {
    let diameter: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ArtSlot("art_board_brazier") {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
                let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    BrazierRenderer(time: time).draw(in: &context, size: size)
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

nonisolated struct BrazierRenderer {
    let time: Double

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let b = min(size.width, size.height)
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        func disc(_ r: CGFloat, _ centre: CGPoint? = nil) -> Path {
            let m = centre ?? c
            return Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r, width: 2 * r, height: 2 * r))
        }
        let flicker = 0.86 + 0.09 * sin(time * 3.7) + 0.05 * sin(time * 7.9 + 1.3)

        // The glow on the plate.
        context.fill(disc(b / 2), with: .radialGradient(
            Gradient(colors: [Theme.emberHot.opacity(0.42 * flicker), Theme.emberDeep.opacity(0.16 * flicker), .clear]),
            center: c, startRadius: 0, endRadius: b / 2))

        // The bowl: dark bronze with a gold rim and a stitched brass inner line.
        let bowl = b * 0.33
        context.fill(disc(bowl), with: .radialGradient(Gradient(colors: [Color(red: 0.16, green: 0.06, blue: 0.03), Color(red: 0.04, green: 0.025, blue: 0.02)]),
                                                     center: c, startRadius: 0, endRadius: bowl))
        // Glowing coals.
        for k in 0..<22 {
            let a = Self.noise(Double(k) * 1.7) * 2 * .pi
            let r = sqrt(Self.noise(Double(k) * 3.1)) * bowl * 0.62
            let p = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
            let heat = 0.55 + 0.45 * sin(time * (1.5 + Self.noise(Double(k)) * 2) + Double(k))
            let s = bowl * (0.07 + 0.05 * Self.noise(Double(k) * 7.3))
            context.fill(disc(s, p), with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.7, blue: 0.35).opacity(heat),
                                                                          Theme.emberDeep.opacity(0.6 * heat), .clear]),
                                                       center: p, startRadius: 0, endRadius: s))
        }
        context.stroke(disc(bowl), with: .linearGradient(Gradient(colors: [Theme.goldHighlight, Theme.gold, Theme.goldDeep]),
                                                       startPoint: CGPoint(x: c.x, y: c.y - bowl), endPoint: CGPoint(x: c.x, y: c.y + bowl)),
                       lineWidth: b * 0.018)
        context.stroke(disc(bowl * 0.84), with: .color(Theme.brass.opacity(0.6)),
                       style: StrokeStyle(lineWidth: 0.9, dash: [b * 0.012, b * 0.014]))

        // The seal: a hexagon (the die seen on its corner) with its three edges to the middle.
        let s = bowl * 0.62
        var hex = Path()
        for k in 0..<6 {
            let a = -Double.pi / 2 + Double(k) * .pi / 3
            let p = CGPoint(x: c.x + CGFloat(cos(a)) * s, y: c.y + CGFloat(sin(a)) * s)
            if k == 0 { hex.move(to: p) } else { hex.addLine(to: p) }
        }
        hex.closeSubpath()
        var edges = Path()
        for a in [Double.pi / 2, -Double.pi / 6, -5 * Double.pi / 6] {
            edges.move(to: c)
            edges.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * s, y: c.y + CGFloat(sin(a)) * s))
        }
        context.stroke(hex, with: .color(Color.black.opacity(0.6)), lineWidth: b * 0.016)
        context.stroke(hex, with: .linearGradient(Gradient(colors: [Theme.goldHighlight, Theme.gold]), startPoint: CGPoint(x: c.x, y: c.y - s),
                                                  endPoint: CGPoint(x: c.x, y: c.y + s)), lineWidth: b * 0.011)
        context.stroke(edges, with: .color(Theme.gold.opacity(0.7)), lineWidth: b * 0.007)

        // The flame: three layered tongues that sway and breathe.
        let sway = CGFloat(sin(time * 2.3) * 0.06 + sin(time * 5.1) * 0.03)
        for (height, width, colour) in [(0.62, 0.17, Theme.emberDeep.opacity(0.9)), (0.48, 0.12, Theme.emberHot),
                                        (0.32, 0.075, Theme.goldHighlight), (0.16, 0.04, Color.white.opacity(0.9))]
            as [(CGFloat, CGFloat, Color)] {
            let h = b * height * CGFloat(flicker), w = b * width
            let base = CGPoint(x: c.x, y: c.y + b * 0.04)
            let tip = CGPoint(x: c.x + sway * h, y: base.y - h)
            var tongue = Path()
            tongue.move(to: tip)
            tongue.addCurve(to: CGPoint(x: base.x, y: base.y), control1: CGPoint(x: tip.x + w * 0.6, y: tip.y + h * 0.45),
                            control2: CGPoint(x: base.x + w * 1.15, y: base.y))
            tongue.addCurve(to: tip, control1: CGPoint(x: base.x - w * 1.15, y: base.y),
                            control2: CGPoint(x: tip.x - w * 0.6, y: tip.y + h * 0.45))
            context.fill(tongue, with: .color(colour))
        }

        // Sparks rising out of the flame.
        for k in 0..<14 {
            let seed = Double(k) * 0.37
            let phase = (time * (0.28 + Self.noise(seed) * 0.2) + Self.noise(seed + 4)).truncatingRemainder(dividingBy: 1)
            let x = c.x + CGFloat(sin(seed * 20 + time * 1.3)) * b * 0.07 * CGFloat(phase) + CGFloat(Self.noise(seed + 9) - 0.5) * b * 0.08
            let y = c.y - CGFloat(phase) * b * 0.48
            let r = b * 0.006 * CGFloat(1 - phase * 0.5)
            context.fill(disc(r, CGPoint(x: x, y: y)), with: .color(Color(red: 1, green: 0.75, blue: 0.4).opacity((1 - phase) * 0.9)))
        }
    }

    static func noise(_ value: Double) -> Double {
        let s = sin(value * 12.9898 + 78.233) * 43758.5453
        return s - s.rounded(.down)
    }
}

// MARK: - Effects on the board

/// The board's moving light, drawn over the plate: the previewed path pulses stone by stone, the landing stone glows,
/// a stone the pawn lands on sends out a ring and sparks (`tileReached`), and passing De Poort sends a wave of gold
/// round the ring (`gatePassed`, `newFloor`). Timed by the EventPlayer; nothing with Reduce Motion but the steady marks.
private struct BoardEffects: View {
    let diameter: CGFloat
    let count: Int
    let path: [Int]
    let landing: Int?
    let playing: (PlayedEvent, Double)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || (path.isEmpty && playing == nil))) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                BoardEffectsRenderer(count: count, path: path, landing: landing, event: playing?.0, progress: playing?.1 ?? 0,
                                     time: time, still: reduceMotion).draw(in: &context, size: size)
            }
        }
    }
}

nonisolated struct BoardEffectsRenderer {
    let count: Int
    let path: [Int]
    let landing: Int?
    let event: PlayedEvent?
    let progress: Double
    let time: Double
    let still: Bool

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let d = min(size.width, size.height)
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let ring = d * BoardView.ringRadius
        func at(_ angle: Double, _ r: CGFloat) -> CGPoint { CGPoint(x: c.x + CGFloat(cos(angle)) * r, y: c.y + CGFloat(sin(angle)) * r) }
        func disc(_ r: CGFloat, _ m: CGPoint) -> Path { Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r, width: 2 * r, height: 2 * r)) }
        let n = max(count, 1)

        // The path of the previewed roll: a gold ring round each stone, lighting up one after the other.
        for (order, index) in path.enumerated() where index != landing {
            let m = at(BoardRing.angle(of: index, count: n), ring)
            let pulse = still ? 0.7 : 0.45 + 0.4 * (0.5 + 0.5 * sin(time * 3.2 - Double(order) * 0.7))
            context.stroke(disc(d * 0.046, m), with: .color(Theme.goldHighlight.opacity(pulse)),
                           style: StrokeStyle(lineWidth: 1.3, dash: [3, 3]))
        }
        // The landing stone: a glow that breathes.
        if let landing {
            let m = at(BoardRing.angle(of: landing, count: n), ring)
            let breathe = still ? 0.8 : 0.65 + 0.35 * sin(time * 2.6)
            context.fill(disc(d * 0.085, m), with: .radialGradient(Gradient(colors: [Theme.emberHot.opacity(0.55 * breathe), .clear]),
                                                                    center: m, startRadius: 0, endRadius: d * 0.085))
            context.stroke(disc(d * 0.05, m), with: .color(Theme.goldHighlight.opacity(0.9 * breathe)), lineWidth: 2)
        }

        guard !still, let event else { return }
        switch event {
        case .run(.tileReached(let index, _)):
            // A ring and sparks out of the stone the pawn lands on.
            let m = at(BoardRing.angle(of: index, count: n), ring)
            let p = CGFloat(progress)
            context.stroke(disc(d * (0.04 + 0.09 * p), m), with: .color(Theme.goldHighlight.opacity(Double(1 - p))), lineWidth: 2.5 * (1 - p) + 0.5)
            for k in 0..<10 {
                let a = Double(k) / 10 * 2 * .pi + Double(index)
                let r = d * (0.03 + 0.08 * p)
                let q = CGPoint(x: m.x + CGFloat(cos(a)) * r, y: m.y + CGFloat(sin(a)) * r)
                context.fill(disc(d * 0.004 * (1 - p) + 0.5, q), with: .color(Color(red: 1, green: 0.8, blue: 0.45).opacity(Double(1 - p))))
            }
        case .run(.gatePassed), .run(.newFloor):
            // A wave of gold that runs once round the ring from De Poort.
            let head = BoardRing.angle(of: 0, count: n) + progress * 2 * .pi
            for k in 0..<28 {
                let a = head - Double(k) * 0.045
                let fade = (1 - Double(k) / 28) * (1 - progress * 0.4)
                context.fill(disc(d * 0.02 * CGFloat(fade) + 1, at(a, ring)), with: .color(Theme.goldHighlight.opacity(fade * 0.9)))
            }
        default:
            break
        }
    }
}

// MARK: - Tile stones

/// One tile of the board: a round stone with a gold rim, an inner ring in the colour of its family and its engraved glyph
/// (replaceable as `art_<content id>`, e.g. `art_tile_blood_path`). Keystones (the corner tiles) are larger with gold
/// studs. Passed stones are dimmed; the stone under the pointer and the one the pawn lands on lift a little; a beacon
/// stands on its edge as a small brass tower, a shadow lies round it as violet smoke.
private struct TileStone: View {
    let tile: BoardTile
    let name: String
    let passed: Bool
    let hovered: Bool
    /// 0…1 while the pawn lands on it.
    let bounce: Double
    /// 0…1 while its beacon rises (Bouwveld); 1 at rest.
    var beaconRise: Double = 1

    var body: some View {
        GeometryReader { proxy in
            let s = min(proxy.size.width, proxy.size.height)
            let family = TileArt.family(tile.content)
            ZStack {
                // Its shadow on the leather.
                Circle().fill(Color.black.opacity(0.7))
                    .offset(x: s * 0.04, y: s * 0.1)
                    .blur(radius: s * 0.05)
                if tile.hasShadow {
                    Circle().stroke(Theme.violet.opacity(0.75), lineWidth: s * 0.1)
                        .blur(radius: s * 0.06)
                        .padding(-s * 0.1)
                }
                ArtSlot(ArtLibrary.name(for: tile.content)) {
                    StoneFace(glyph: TileArt.glyph(tile.content), color: family.color, keystone: tile.isCorner)
                }
                .saturation(passed ? 0.15 : 1)
                .overlay {
                    if passed { Circle().fill(Color.black.opacity(0.45)) }
                }
                if bounce > 0 {
                    // Activation: the glyph lights up in gold while the pawn lands (P2-4 §2.5).
                    GlyphView(glyph: TileArt.glyph(tile.content), color: Theme.goldHighlight, weight: 2.3, engraved: false)
                        .padding(s * 0.23)
                        .shadow(color: Theme.goldHighlight.opacity(0.9), radius: s * 0.18 * bounce)
                        .opacity(bounce)
                }
                if hovered {
                    Circle().strokeBorder(Theme.goldHighlight, lineWidth: 1.5).padding(-s * 0.06)
                        .shadow(color: family.color, radius: 6)
                }
                if tile.hasBeacon {
                    ZStack {
                        Circle().fill(Theme.obsidian)
                        Circle().strokeBorder(Theme.gold, lineWidth: 1)
                        GlyphView(glyph: .beacon, color: Theme.emberHot, weight: 2.2).padding(s * 0.05)
                    }
                    .frame(width: s * 0.42, height: s * 0.42)
                    .shadow(color: Theme.emberHot.opacity(beaconRise < 1 ? 0.9 : 0), radius: s * 0.2)
                    .scaleEffect(0.4 + 0.6 * beaconRise)
                    .opacity(beaconRise)
                    .offset(x: s * 0.36, y: -s * 0.36 + (1 - beaconRise) * s * 0.5)
                }
                if tile.hasShadow {
                    ZStack {
                        Circle().fill(Theme.obsidian)
                        Circle().strokeBorder(Theme.violet, lineWidth: 1)
                        GlyphView(glyph: .eclipse, color: Theme.violet, weight: 2.2).padding(s * 0.05)
                    }
                    .frame(width: s * 0.42, height: s * 0.42)
                    .offset(x: -s * 0.36, y: -s * 0.36)
                }
            }
            .frame(width: s, height: s)
            .scaleEffect(hovered ? 1.1 : 1)
            .offset(y: -CGFloat(bounce) * s * 0.22 - (hovered ? s * 0.06 : 0))
        }
        .help(name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(name))
    }
}

/// The face of a tile stone, drawn in code.
private struct StoneFace: View {
    let glyph: Glyph
    let color: Color
    let keystone: Bool

    var body: some View {
        GeometryReader { proxy in
            let s = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle().fill(RadialGradient(colors: [Theme.stoneLight, Theme.stone, Theme.obsidian], center: UnitPoint(x: 0.38, y: 0.3),
                                             startRadius: 0, endRadius: s * 0.75))
                StoneGrain(opacity: 0.07).clipShape(Circle())
                // A faint light on the top of the stone.
                Ellipse().fill(Color.white.opacity(0.07)).frame(width: s * 0.6, height: s * 0.28).offset(y: -s * 0.26)
                Circle().strokeBorder(color.opacity(0.75), lineWidth: max(1, s * 0.03)).padding(s * 0.12)
                GlyphView(glyph: glyph, color: color, weight: keystone ? 1.9 : 2.1).padding(s * (keystone ? 0.22 : 0.23))
                Circle().strokeBorder(Theme.goldGradient, lineWidth: max(1.2, s * (keystone ? 0.075 : 0.055)))
                if keystone {
                    // Four gold studs on the rim.
                    ForEach(0..<4, id: \.self) { k in
                        Circle().fill(Theme.goldHighlight)
                            .frame(width: s * 0.08, height: s * 0.08)
                            .offset(y: -s * 0.462)
                            .rotationEffect(.degrees(45 + Double(k) * 90))
                    }
                }
            }
            .frame(width: s, height: s)
        }
    }
}

// MARK: - The pawn

/// The hero on the board: a gold pawn on a round foot, crowned with a medallion of the knight of the user's own art
/// (`KnightToken`); replaceable as a whole by `art_hero_pawn`. It breathes with an ember glow (still with Reduce Motion).
private struct HeroPawn: View {
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glowing = false

    var body: some View {
        ArtSlot("art_hero_pawn") {
            ZStack(alignment: .bottom) {
                // Its shadow and foot.
                Ellipse().fill(Color.black.opacity(0.7)).frame(width: size * 0.95, height: size * 0.3).blur(radius: size * 0.05)
                    .offset(y: size * 0.08)
                Ellipse().fill(Theme.goldGradient).frame(width: size * 0.8, height: size * 0.24)
                    .overlay(Ellipse().strokeBorder(Theme.goldDeep, lineWidth: 1))
                // The body: a tapered gold column.
                PawnBody()
                    .fill(LinearGradient(colors: [Theme.goldDeep, Theme.goldHighlight, Theme.gold, Theme.goldDeep],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: size * 0.56, height: size * 0.62)
                    .offset(y: -size * 0.1)
                // The medallion with the knight.
                Image("KnightToken")
                    .resizable()
                    .scaledToFill()
                    .frame(width: size * 0.62, height: size * 0.62)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Theme.goldGradient, lineWidth: max(1.5, size * 0.06)))
                    .shadow(color: Theme.emberHot.opacity(glowing ? 0.9 : 0.45), radius: glowing ? 10 : 5)
                    .offset(y: -size * 0.66)
            }
            .frame(width: size, height: size * 1.4, alignment: .bottom)
        }
        .frame(width: size, height: size * 1.4)
        .shadow(color: .black.opacity(0.6), radius: 2, y: 2)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { glowing = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

nonisolated private struct PawnBody: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to: CGPoint(x: rect.minX + w * 0.05, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + w * 0.32, y: rect.minY + h * 0.18), control: CGPoint(x: rect.minX + w * 0.3, y: rect.minY + h * 0.6))
        p.addLine(to: CGPoint(x: rect.maxX - w * 0.32, y: rect.minY + h * 0.18))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - w * 0.05, y: rect.maxY), control: CGPoint(x: rect.maxX - w * 0.3, y: rect.minY + h * 0.6))
        p.closeSubpath()
        return p
    }
}

/// The banner of a new floor (P2-4 §2.5): an obsidian ribbon with gold rules and the floor in engraved gold. Fades in,
/// holds and fades out over the event's `progress` (0…1); 0.5 shows it fully (Reduce Motion).
/// #51: a card that rises out of the stone: at `lift` 0 it lies flat on the board, below its place and unseen; at 1 it
/// stands upright where it belongs.
private struct RiseFromStone: ViewModifier {
    let lift: Double

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(72 * (1 - lift)), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.5)
            .offset(y: 90 * (1 - lift))
            .opacity(lift)
    }
}

/// #51: the item a choice hands over, on its way from the card (the middle of the board area) to the HUD above or to
/// the equipment bar and tray below; it shrinks on the way and fades in the last part. Art only.
private struct FlyingItem: View {
    enum Item { case gear(GearSlot), die(ContentID), potion }
    let item: Item
    let progress: Double

    /// Where the item is at `progress`: eased, on a slight arc, leaving the area at the top or the bottom edge.
    static func point(progress: Double, toHUD: Bool, in size: CGSize) -> CGPoint {
        let t = progress * progress * (3 - 2 * progress)
        let start = CGPoint(x: size.width / 2, y: size.height / 2)
        let end = CGPoint(x: size.width / 2 + (toHUD ? 0.18 : -0.12) * size.width, y: toHUD ? -24 : size.height + 24)
        let arc = sin(t * .pi) * size.width * 0.06
        return CGPoint(x: start.x + (end.x - start.x) * t + arc, y: start.y + (end.y - start.y) * t)
    }

    var body: some View {
        let fade = progress < 0.85 ? 1 : max(0, (1 - progress) / 0.15)
        Group {
            switch item {
            case .gear(let slot):
                GlyphView(glyph: glyph(slot), color: Theme.goldHighlight, weight: 1.9)
                    .frame(width: 26, height: 26)
                    .padding(7)
                    .background(Circle().fill(Theme.obsidian).overlay(Circle().strokeBorder(Theme.gold, lineWidth: 1.2)))
            case .die(let id):
                DieView(kind: id, value: nil)
                    .frame(width: 38, height: 38)
            case .potion:
                GlyphView(glyph: .flask, color: Theme.heal, weight: 1.9)
                    .frame(width: 26, height: 26)
                    .padding(7)
                    .background(Circle().fill(Theme.obsidian))
            }
        }
        .shadow(color: Theme.emberHot.opacity(0.7), radius: 10)
        .scaleEffect(1 - 0.4 * progress)
        .opacity(fade)
        .accessibilityHidden(true)
    }

    private func glyph(_ slot: GearSlot) -> Glyph {
        switch slot {
        case .weapon: return .weapon
        case .shield: return .shield
        case .gloves: return .glove
        case .boots: return .boot
        }
    }
}

private struct FloorBanner: View {
    let text: String
    let progress: Double

    var body: some View {
        let fade = min(1, min(progress / 0.18, (1 - progress) / 0.25))
        VStack(spacing: 6) {
            GoldRule().frame(width: 260)
            EngravedTitle(text: text, size: 30, color: Theme.goldHighlight)
                .shadow(color: Theme.emberHot.opacity(0.6), radius: 14)
            GoldRule().frame(width: 260)
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 14)
        .background(
            Capsule().fill(LinearGradient(colors: [.clear, Theme.obsidian.opacity(0.92), Theme.obsidian.opacity(0.92), .clear],
                                          startPoint: .leading, endPoint: .trailing))
        )
        .scaleEffect(0.94 + 0.06 * fade)
        .opacity(max(0, fade))
        .accessibilityElement(children: .combine)
    }
}

/// The Fortuinrad over the brazier (P2-4 §5): a six-spoked wheel of obsidian and gold with the faces 1–6, a gold pointer
/// at the top. It turns several times and slows to a stop on `face` (the engine's roll) over the first three quarters of
/// `progress`; then the outcome's line shows under it. With Reduce Motion it stands still on the face (`progress` 1).
private struct FortuneWheelView: View {
    let face: Int
    let line: String
    let progress: Double
    let diameter: CGFloat

    var body: some View {
        let spin = min(progress / 0.75, 1)
        let eased = 1 - pow(1 - spin, 3)
        // Face k sits at (k − 1) × 60° from the top; turn it under the pointer after four full turns.
        let target = -Double(face - 1) * 60 - 4 * 360
        let reveal = min(max((progress - 0.72) / 0.12, 0), 1)
        VStack(spacing: diameter * 0.08) {
            ZStack {
                Circle().fill(RadialGradient(colors: [Theme.emberHot.opacity(0.35), .clear], center: .center, startRadius: 0,
                                             endRadius: diameter * 0.75))
                    .frame(width: diameter * 1.5, height: diameter * 1.5)
                Canvas { context, size in
                    FortuneWheelRenderer(face: face, highlight: reveal).draw(in: &context, size: size)
                }
                .frame(width: diameter, height: diameter)
                .rotationEffect(.degrees(target * eased))
                // The pointer.
                Path { p in
                    p.move(to: CGPoint(x: diameter / 2 - diameter * 0.06, y: 0))
                    p.addLine(to: CGPoint(x: diameter / 2 + diameter * 0.06, y: 0))
                    p.addLine(to: CGPoint(x: diameter / 2, y: diameter * 0.13))
                    p.closeSubpath()
                }
                .fill(Theme.goldHighlight)
                .shadow(color: .black.opacity(0.8), radius: 2, y: 1)
                .frame(width: diameter, height: diameter)
                .offset(y: -diameter * 0.04)
            }
            .frame(width: diameter, height: diameter)
            Text(line)
                .font(.system(size: max(12, diameter * 0.09), weight: .semibold, design: .serif))
                .foregroundStyle(Theme.goldHighlight)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Capsule().fill(Theme.obsidian.opacity(0.92)).overlay(Capsule().strokeBorder(Theme.gold.opacity(0.6))))
                .frame(maxWidth: diameter * 2.6)
                .opacity(reveal)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(line))
    }
}

nonisolated struct FortuneWheelRenderer {
    let face: Int
    /// 0…1: how strongly the stopped face is lit.
    let highlight: Double

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let r = min(size.width, size.height) / 2
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                     with: .radialGradient(Gradient(colors: [Theme.stoneLight, Theme.obsidian]), center: c, startRadius: 0, endRadius: r))
        for k in 0..<6 {
            // Segment k holds face k + 1, centred at k × 60° from the top (clockwise).
            let mid = Double(k) * 60 - 90
            var wedge = Path()
            wedge.move(to: c)
            wedge.addArc(center: c, radius: r * 0.92, startAngle: .degrees(mid - 30), endAngle: .degrees(mid + 30), clockwise: false)
            wedge.closeSubpath()
            let lit = k + 1 == face ? highlight : 0
            context.fill(wedge, with: .color((k % 2 == 0 ? Theme.leather : Theme.anthracite).opacity(1)))
            if lit > 0 { context.fill(wedge, with: .color(Theme.goldHighlight.opacity(0.45 * lit))) }
            context.stroke(wedge, with: .color(Theme.gold.opacity(0.75)), lineWidth: 1)
            let a = mid * .pi / 180
            let at = CGPoint(x: c.x + cos(a) * r * 0.62, y: c.y + sin(a) * r * 0.62)
            var text = context
            text.translateBy(x: at.x, y: at.y)
            text.rotate(by: .degrees(mid + 90))
            text.draw(Text(verbatim: "\(k + 1)").font(.system(size: r * 0.26, weight: .bold, design: .serif))
                .foregroundColor(k + 1 == face && highlight > 0.5 ? Theme.obsidian : Theme.goldHighlight), at: .zero)
        }
        context.stroke(Path(ellipseIn: CGRect(x: c.x - r * 0.96, y: c.y - r * 0.96, width: r * 1.92, height: r * 1.92)),
                       with: .color(Theme.gold), lineWidth: r * 0.06)
        context.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.14, y: c.y - r * 0.14, width: r * 0.28, height: r * 0.28)),
                     with: .color(Theme.goldHighlight))
    }
}
