import SwiftUI
import SpriteKit
import CinderCore
import CinderSession

/// The board on the table (F5-122, replacing the Ember Circle of F5-119): the square board seen from above at an angle,
/// drawn by SpriteKit (`BoardScene`, geometry in `IsoBoard`) with the die under its glass dome in the middle and the
/// hooded figure behind it. The hero's pawn walks over the tiles as the EventPlayer plays the walk. A choice lies as a
/// card over the board and a fight as an arena; both are SwiftUI over the scene. Holds no rules: what a tile shows
/// comes from `RunScreen` (`BoardTile`, `BoardLayout`).
struct BoardView: View {
    let model: AppModel
    let session: GameSession
    let screen: RunScreen
    /// The tile under the pointer; the side panel's Tile tab shows it too (F5-119).
    @Binding var hovered: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene = BoardScene()

    /// The panels that lie as a card on the board; roll, preview and begin are played at the dice tray.
    static func isCard(_ kind: RunPanel.Kind) -> Bool {
        switch kind {
        case .begin, .roll, .preview, .waiting: return false
        case .blessing, .crucible, .reward, .shop, .event, .twentyOne, .combat, .victory, .defeat: return true
        }
    }

    private var count: Int { screen.tiles.isEmpty ? max(screen.side - 1, 2) * 4 : screen.tiles.count }
    private var side: Int { BoardLayout.side(boardSize: count) }

    /// The event the EventPlayer is playing and how far it has played (0…1); nil when idle.
    private var playing: (event: PlayedEvent, progress: Double)? {
        let player = session.player
        guard let current = player.current else { return nil }
        let total = player.duration(of: current.event)
        guard total > .zero else { return nil }
        let remaining = max(.zero, player.currentEnd - player.now)
        return (current.event, min(max(1 - remaining / total, 0), 1))
    }

    /// The pawn's place (a cell, or a point between two cells while the walk plays), its hop (0…1) and the tile it
    /// counts as standing on.
    private var heroPlace: (pawn: BoardSceneState.Pawn, tile: Int)? {
        guard !screen.tiles.isEmpty else { return nil }
        guard let step = session.player.heroStep(boardSize: count) else {
            guard let hero = screen.tiles.first(where: \.isHero) else { return nil }
            return (BoardSceneState.Pawn(row: Double(hero.row), column: Double(hero.column), hop: 0), hero.index)
        }
        guard let from = BoardLayout.cell(of: step.from, boardSize: count),
              let to = BoardLayout.cell(of: step.to, boardSize: count) else { return nil }
        let p = reduceMotion ? 1 : step.progress
        let eased = p * p * (3 - 2 * p)
        let row = Double(from.row) + (Double(to.row) - Double(from.row)) * eased
        let column = Double(from.column) + (Double(to.column) - Double(from.column)) * eased
        return (BoardSceneState.Pawn(row: row, column: column, hop: step.from == step.to ? 0 : sin(p * .pi)),
                p < 0.5 ? step.from : step.to)
    }

    /// Everything the scene shows, for `size`.
    private func sceneState(size: CGSize, walking: Bool) -> BoardSceneState {
        let place = heroPlace
        let playing = playing
        let shownHero = place?.tile ?? -1
        let tiles = screen.tiles.map { tile in
            BoardSceneState.Tile(index: tile.index, row: tile.row, column: tile.column, content: tile.content,
                                 isCorner: tile.isCorner, hasBeacon: tile.hasBeacon, hasShadow: tile.hasShadow,
                                 isLanding: tile.isLanding, isOnPath: tile.isOnPath,
                                 isPassed: walking ? BoardTile.isPassed(tile.index, hero: shownHero) : tile.isPassed,
                                 bounce: bounce(of: tile.index, playing: playing),
                                 beaconRise: beaconRise(of: tile.index, playing: playing))
        }
        let sockets = screen.tiles.isEmpty
            ? (0..<count).compactMap { BoardLayout.cell(of: $0, boardSize: count).map { BoardSceneSocket(row: $0.row, column: $0.column) } }
            : []
        // The figure behind the board wakes as shadows gather and when a fight begins.
        let shadows = Double(screen.tiles.filter(\.hasShadow).count)
        let menace = min(1, shadows * 0.25 + (session.run?.combat != nil ? 0.5 : 0))
        return BoardSceneState(size: size, side: side, tiles: tiles, sockets: sockets, hovered: hovered,
                               pawn: place?.pawn, menace: menace, still: reduceMotion)
    }

    /// The tile under a point of the board area.
    private func tile(at point: CGPoint, size: CGSize) -> Int? {
        guard let cell = IsoBoard(side: side, size: size).cell(at: point) else { return nil }
        return screen.tiles.first { $0.row == cell.row && $0.column == cell.column }?.index
    }

    var body: some View {
        GeometryReader { proxy in
            let iso = IsoBoard(side: side, size: proxy.size)
            // The board's width on screen, from its left to its right corner.
            let span = iso.halfWidth * 2 * CGFloat(side)
            let walking = !screen.tiles.isEmpty && session.player.heroStep(boardSize: count) != nil
            let state = sceneState(size: proxy.size, walking: walking)
            ZStack {
                SpriteView(scene: scene, options: [.allowsTransparency])
                    .onAppear { scene.apply(state) }
                    .onChange(of: state) { _, new in scene.apply(new) }
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let point): hovered = tile(at: point, size: proxy.size)
                        case .ended: hovered = nil
                        }
                    }
                    .accessibilityHidden(true)

                centreText(width: min(280, proxy.size.width * 0.28))
                    .position(x: min(160, proxy.size.width * 0.16) + 8, y: max(50, proxy.size.height * 0.12))

                if !walking, let arena = session.combatScreen {
                    // A fight slides over the board as an arena (P2-5, F5-115); the combat card is not shown then.
                    // It takes the whole board area, as it was designed for (the arena's own layout needs the room).
                    let arenaSize = min(proxy.size.width * 0.96, proxy.size.height / 0.9)
                    ArenaView(model: model, session: session, screen: arena)
                        .frame(width: arenaSize * 0.98, height: arenaSize * 0.86)
                        .position(x: proxy.size.width / 2, y: proxy.size.height - 6 - arenaSize * 0.45)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if Self.isCard(screen.panel.kind) && screen.panel.kind != .combat {
                    // The card waits until the pawn has arrived: what the landing brings shows when it is there.
                    // As tall as its content (up to the whole area), so it reads without scrolling.
                    RunPanelView(model: model, session: session, panel: screen.panel)
                        .frame(width: min(proxy.size.width - 24, max(span * 0.6, 460)))
                        .frame(maxHeight: proxy.size.height - 12)
                        .opacity(walking ? 0 : 1)
                        .allowsHitTesting(!walking)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        // #51: the card rises out of the board's stone, from lying flat to upright.
                        .transition(.asymmetric(insertion: .modifier(active: RiseFromStone(lift: 0), identity: RiseFromStone(lift: 1)),
                                                removal: .opacity))
                }

                if let fortune {
                    // The Fortuinrad turns over the dome and stops on the face the engine rolled.
                    FortuneWheelView(face: fortune.face, line: fortune.line, progress: reduceMotion ? 1 : fortune.progress,
                                     diameter: span * 0.3)
                        .position(x: iso.centre.x, y: iso.centre.y - iso.halfWidth * 0.8)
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
                        .position(x: proxy.size.width / 2, y: max(60, iso.centre.y - iso.halfHeight * CGFloat(side) * 0.55))
                        .allowsHitTesting(false)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: Self.isCard(screen.panel.kind))
            .animation(reduceMotion ? nil : .spring(duration: 0.45), value: !walking && session.run?.combat != nil)
        }
    }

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

    /// How far a tile springs up as the pawn lands on it (0…1): while `tileReached` of that tile plays.
    private func bounce(of index: Int, playing: (event: PlayedEvent, progress: Double)?) -> Double {
        guard !reduceMotion, let playing, case .run(.tileReached(let reached, _)) = playing.event, reached == index else { return 0 }
        return sin(playing.progress * .pi)
    }

    /// The text in the board area's empty top-left corner: the tile under the pointer, else the landing of the
    /// previewed roll, else the game's title and the floor.
    @ViewBuilder
    private func centreText(width: CGFloat) -> some View {
        let tile = hovered.flatMap { index in screen.tiles.first { $0.index == index } }
            ?? screen.panel.preview.flatMap { preview in screen.tiles.first { $0.index == preview.landing } }
        VStack(alignment: .leading, spacing: 4) {
            if let tile {
                let family = TileArt.family(tile.content)
                Text(session.contentName(tile.content))
                    .font(.system(size: 17, weight: .semibold, design: .serif).smallCaps())
                    .tracking(1.5)
                    .foregroundStyle(family.color)
                if let description = session.contentDescription(tile.content) {
                    Text(description)
                        .font(.system(size: 12, design: .serif))
                        .foregroundStyle(Theme.ash.opacity(0.85))
                        .lineLimit(4)
                        .minimumScaleFactor(0.8)
                }
            } else {
                Text(model.text(.appTitle).uppercased())
                    .font(.system(size: 18, weight: .semibold, design: .serif))
                    .tracking(4)
                    .foregroundStyle(Theme.goldGradient)
                    .shadow(color: Theme.violet.opacity(0.5), radius: 10)
                if !screen.tiles.isEmpty {
                    Text(model.text(UILine(.hudFloor, ["floor": "\(screen.hud.floor)", "floors": "\(screen.hud.floors)"])))
                        .font(.system(size: 12, design: .serif).smallCaps())
                        .tracking(1.2)
                        .foregroundStyle(Theme.ashDim)
                }
            }
        }
        .frame(width: width, alignment: .leading)
        .shadow(color: .black.opacity(0.9), radius: 2, y: 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: tile?.index)
        .allowsHitTesting(false)
    }
}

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

/// The banner of a new floor (P2-4 §2.5): an obsidian ribbon with gold rules and the floor in engraved gold. Fades in,
/// holds and fades out over the event's `progress` (0…1); 0.5 shows it fully (Reduce Motion).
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
