import SwiftUI
import RealityKit
import CinderCore
import CinderSession

/// The board on the table (F5-123, the user's RealityKit design, replacing the SpriteKit board of F5-122): the floating
/// stone tabletop in 3D (`RunTabletop`, `BoardScene`) with the engine's square ring of tiles in the middle of the 10 × 10
/// sanctum. The hero's pawn walks over the tiles as the EventPlayer plays the walk; a click on a tile shows what it is.
/// A choice lies as a card over the board (SwiftUI over the scene); a fight has its own screen (`CombatStage`). Holds no
/// rules: what a tile shows comes from `RunScreen` (`BoardTile`, `BoardLayout`).
struct BoardView: View {
    let model: AppModel
    let session: GameSession
    let screen: RunScreen
    /// The tile the player clicked; the side panel's Tile tab shows it too (F5-119; clicked instead of hovered, F5-123).
    @Binding var hovered: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Built once when the board first shows, not on every redraw: it builds a whole RealityKit scene.
    @State private var tabletop: RunTabletop?
    /// A clicked cell of the sanctum around the ring (decor): its type and lore.
    @State private var decor: TileData?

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

    /// The pawn's place (on a tile, or on its way from one tile to the next while the walk plays), its hop (0…1) and
    /// the tile it counts as standing on.
    private var heroPlace: (pawn: RunTabletopState.Pawn, tile: Int)? {
        guard !screen.tiles.isEmpty else { return nil }
        guard let step = session.player.heroStep(boardSize: count) else {
            guard let hero = screen.tiles.first(where: \.isHero) else { return nil }
            return (RunTabletopState.Pawn(from: hero.index, to: hero.index, progress: 0, hop: 0), hero.index)
        }
        let p = reduceMotion ? 1 : step.progress
        let eased = p * p * (3 - 2 * p)
        return (RunTabletopState.Pawn(from: step.from, to: step.to, progress: eased,
                                      hop: step.from == step.to ? 0 : sin(p * .pi)),
                p < 0.5 ? step.from : step.to)
    }

    /// How far the hero's sword stroke has played (0…1), from the EventPlayer: while the landing on a fight's tile plays
    /// (`tileReached` with `combatStarted` next) and while the last Poort before the boss plays (`finalGatePassed`); nil
    /// otherwise. The arena waits for it (`TableView`); not with Reduce Motion.
    static func heroStrike(_ player: EventPlayer, reduceMotion: Bool) -> Double? {
        guard !reduceMotion, let current = player.current else { return nil }
        switch current.event {
        case .run(.tileReached):
            guard case .run(.combatStarted)? = player.queue.first?.event else { return nil }
        case .run(.finalGatePassed):
            break
        default:
            return nil
        }
        let total = player.duration(of: current.event)
        guard total > .zero else { return nil }
        return min(max(1 - max(.zero, player.currentEnd - player.now) / total, 0), 1)
    }

    /// Everything the 3D board shows.
    private var tabletopState: RunTabletopState {
        let tiles = screen.tiles.map { tile in
            RunTabletopState.Tile(index: tile.index, content: tile.content,
                                  isCorner: tile.isCorner, isLanding: tile.isLanding, isOnPath: tile.isOnPath,
                                  hasShadow: tile.hasShadow, hasBeacon: tile.hasBeacon)
        }
        return RunTabletopState(count: count, tiles: tiles, selected: hovered, pawn: heroPlace?.pawn,
                                strike: Self.heroStrike(session.player, reduceMotion: reduceMotion),
                                dice: screen.panel.preview?.dice ?? [], particles: !reduceMotion)
    }

    /// A click on the board: an engine tile shows in the corner and the side panel, a cell of the sanctum its lore; a
    /// second click on the same tile clears it.
    private func tap(_ coordinate: GridCoordinate) {
        guard let tabletop else { return }
        if let index = tabletop.tileIndex(at: coordinate) {
            decor = nil
            hovered = hovered == index ? nil : index
        } else {
            hovered = nil
            let tile = tabletop.decorTile(at: coordinate)
            decor = decor?.coordinate == tile?.coordinate ? nil : tile
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let iso = IsoBoard(side: side, size: proxy.size)
            // The board's width on screen, from its left to its right corner.
            let span = iso.halfWidth * 2 * CGFloat(side)
            let walking = !screen.tiles.isEmpty && session.player.heroStep(boardSize: count) != nil
            ZStack {
                if let tabletop {
                    RunTabletopView(tabletop: tabletop, state: tabletopState, onTap: tap)
                        .accessibilityHidden(true)
                }

                // The user's concept (F5-123): the title over the board, the blessings as relics top left with the
                // clicked tile under them, the last events bottom left.
                boardTitle
                    .padding(.top, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)

                VStack(alignment: .leading, spacing: 10) {
                    relics
                    centreText(width: min(280, proxy.size.width * 0.28))
                }
                .padding(.leading, 14)
                .padding(.top, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                eventLog
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .allowsHitTesting(false)

                if Self.isCard(screen.panel.kind) && screen.panel.kind != .combat && session.combatScreen == nil {
                    // The card waits until the pawn has arrived: what the landing brings shows when it is there.
                    // As tall as its content (up to the whole area), so it reads without scrolling.
                    RunPanelView(model: model, session: session, panel: screen.panel, summary: screen.summary)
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
        // The board is as large as the engine's square; built again only if that ever changes.
        .task(id: side) { if tabletop?.side != side { tabletop = RunTabletop(side: side) } }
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

    /// The game's title over the board in engraved gold, the floor under it (the user's concept).
    private var boardTitle: some View {
        VStack(spacing: 2) {
            Text(model.text(.appTitle).uppercased())
                .font(.system(size: 30, weight: .bold, design: .serif))
                .tracking(5)
                .foregroundStyle(Theme.goldGradient)
                .shadow(color: .black.opacity(0.9), radius: 4, y: 2)
                .shadow(color: Theme.violet.opacity(0.45), radius: 12)
            if !screen.tiles.isEmpty {
                Text(model.text(UILine(.hudFloor, ["floor": "\(screen.hud.floor)", "floors": "\(screen.hud.floors)"])))
                    .font(.system(size: 12, design: .serif).smallCaps())
                    .tracking(1.2)
                    .foregroundStyle(Theme.ashDim)
            }
        }
    }

    /// The run's blessings as relic tiles (the concept's top-left strip); the name and what it does on hover.
    @ViewBuilder
    private var relics: some View {
        let blessings = session.run?.hero.blessings ?? []
        if !blessings.isEmpty {
            HStack(spacing: 6) {
                ForEach(Array(blessings.prefix(8).enumerated()), id: \.offset) { _, id in
                    GlyphView(glyph: .candle, color: Theme.goldHighlight, weight: 1.8)
                        .frame(width: 18, height: 18)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Theme.anthracite))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1.5))
                        .help(relicHelp(id))
                        .accessibilityLabel(Text(session.contentName(id)))
                }
            }
        }
    }

    /// The last events of the run (the concept's bottom-left feed): the five most recent lines, the one playing now
    /// in ember. The whole log stays in the side panel.
    @ViewBuilder
    private var eventLog: some View {
        let recent = recentLog
        let now = currentLogLine
        if !recent.isEmpty || !now.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(recent) { entry in
                    Text(entry.text)
                        .font(.system(size: 11, design: .serif))
                        .foregroundStyle(Theme.ash.opacity(0.8))
                        .lineLimit(1)
                }
                if !now.isEmpty {
                    Text(now)
                        .font(.system(size: 11, weight: .semibold, design: .serif))
                        .foregroundStyle(Theme.emberHot)
                        .lineLimit(1)
                }
            }
            .padding(10)
            .frame(width: 330, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.62)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.goldDeep.opacity(0.4), lineWidth: 0.8))
        }
    }

    private struct LogEntry: Identifiable {
        let id: Int
        let text: String
    }

    /// The five most recent non-empty lines of the played log.
    private var recentLog: [LogEntry] {
        var entries: [LogEntry] = []
        for item in session.player.log.suffix(12) {
            let text = logLine(item.event)
            if !text.isEmpty { entries.append(LogEntry(id: item.sequence, text: text)) }
        }
        return Array(entries.suffix(5))
    }

    private var currentLogLine: String {
        guard let item = session.player.current else { return "" }
        return logLine(item.event)
    }

    private func relicHelp(_ id: ContentID) -> String {
        let name = session.contentName(id)
        guard let description = session.contentDescription(id) else { return name }
        return name + "\n" + description
    }

    private func logLine(_ event: PlayedEvent) -> String {
        switch event {
        case .run(let event): return session.lines(for: event).map { session.text($0) }.joined(separator: " ")
        case .combat(let event): return session.text(SessionLines.line(for: event))
        }
    }

    /// The text in the board area's top-left corner, under the relics: the clicked tile, else the landing of the
    /// previewed roll, else a clicked cell of the decor.
    @ViewBuilder
    private func centreText(width: CGFloat) -> some View {
        let tile = hovered.flatMap { index in screen.tiles.first { $0.index == index } }
            ?? screen.panel.preview.flatMap { preview in screen.tiles.first { $0.index == preview.landing } }
        VStack(alignment: .leading, spacing: 4) {
            if tile == nil, let decor {
                Text("\(decor.coordinate.label) · \(decor.zone.rawValue)")
                    .font(.system(size: 17, weight: .semibold, design: .serif).smallCaps())
                    .tracking(1.5)
                    .foregroundStyle(decor.type.accentColor)
                Text(decor.loreNote)
                    .font(.system(size: 12, design: .serif))
                    .foregroundStyle(Theme.ash.opacity(0.85))
                    .lineLimit(4)
                    .minimumScaleFactor(0.8)
            } else if let tile {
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
