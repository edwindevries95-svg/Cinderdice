import SwiftUI
import CinderCore
import CinderSession

/// The square board (P2-4, F5-114): 24 tiles on the ring of a 7 × 7 grid (`RunScreen`, `BoardLayout`), the panel of the
/// current phase in the empty middle. The board is drawn in code (the user's choice): a dark stone table in a bronze
/// frame with rivets, a carved track in which the tiles lie as raised stone slabs, an engraved seal with an ember glow
/// in the middle. Each kind of tile has an accent colour (gold, crimson, purple, blue; GAME_DESIGN §16). Holds no rules:
/// what a tile shows comes from `RunScreen`.
struct BoardView: View {
    let model: AppModel
    let session: GameSession
    let screen: RunScreen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the movement roll has played (0…1) while the EventPlayer plays it; nil otherwise or with Reduce Motion.
    private var rollProgress: Double? {
        let player = session.player
        guard !reduceMotion, let current = player.current, case .run(.movementRolled) = current.event else { return nil }
        let total = player.duration(of: current.event)
        guard total > .zero else { return nil }
        let remaining = max(.zero, player.currentEnd - player.now)
        return min(max(1 - remaining / total, 0), 1)
    }

    /// The centre of the knight: on the hero's tile, or between two tiles with a small hop while the walk plays.
    private func heroPlace(cell: CGFloat) -> CGPoint? {
        let size = screen.tiles.count
        guard size > 0 else { return nil }
        func centre(_ index: Int) -> CGPoint? {
            guard let place = BoardLayout.cell(of: index, boardSize: size) else { return nil }
            return CGPoint(x: (CGFloat(place.column) + 0.5) * cell, y: (CGFloat(place.row) + 0.5) * cell)
        }
        guard let step = session.player.heroStep(boardSize: size) else {
            return screen.tiles.first(where: \.isHero).flatMap { centre($0.index) }
        }
        guard let from = centre(step.from), let to = centre(step.to) else { return nil }
        let p = reduceMotion ? 1 : CGFloat(step.progress)
        let eased = p * p * (3 - 2 * p)
        let hop = step.from == step.to ? 0 : sin(p * .pi) * cell * 0.28
        return CGPoint(x: from.x + (to.x - from.x) * eased, y: from.y + (to.y - from.y) * eased - hop)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let side = max(screen.side, 3)
            let cell = size / CGFloat(side)
            let middle = max(cell * CGFloat(side - 2) - 28, 0)
            ZStack(alignment: .topLeading) {
                BoardSurface(side: side)
                    .frame(width: size, height: size)

                if screen.tiles.isEmpty {
                    // Before `beginRun` the board is not drawn yet: empty slabs mark where the tiles will lie.
                    ForEach(0..<(side - 1) * 4, id: \.self) { index in
                        if let place = BoardLayout.cell(of: index, boardSize: (side - 1) * 4) {
                            EmptyTileView()
                                .frame(width: cell - 6, height: cell - 6)
                                .position(x: (CGFloat(place.column) + 0.5) * cell, y: (CGFloat(place.row) + 0.5) * cell)
                        }
                    }
                }

                ForEach(screen.tiles) { tile in
                    TileView(tile: tile, name: session.contentName(tile.content))
                        .frame(width: cell - 6, height: cell - 6)
                        .position(x: (CGFloat(tile.column) + 0.5) * cell, y: (CGFloat(tile.row) + 0.5) * cell)
                }

                if let place = heroPlace(cell: cell) {
                    // The knight stands on its tile, or hops along the walk the EventPlayer plays (UT-SCR-08).
                    KnightToken(size: cell * 0.52)
                        .position(x: place.x, y: place.y)
                }

                let rolling = rollProgress
                let walking = !screen.tiles.isEmpty && session.player.heroStep(boardSize: screen.tiles.count) != nil
                let rolled = screen.panel.preview?.dice ?? []
                // Hidden while the dice roll, and while the knight walks: what the landing brings shows when it arrives.
                let hidden = (rolling != nil && !rolled.isEmpty) || walking
                RunPanelView(model: model, session: session, panel: screen.panel)
                    .frame(width: middle, height: middle)
                    .opacity(hidden ? 0 : 1)
                    .allowsHitTesting(!hidden)
                    .position(x: size / 2, y: size / 2)

                if let rolling, !rolled.isEmpty {
                    // The movement roll tumbles across the middle of the board; the panel returns when it has played.
                    RollingDiceView(values: rolled, progress: rolling)
                        .frame(width: middle, height: middle)
                        .position(x: size / 2, y: size / 2)
                }
            }
            .frame(width: size, height: size)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
    }
}

/// The stone table under the tiles; the seal in the middle glows slowly (still with Reduce Motion).
private struct BoardSurface: View {
    let side: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                BoardSurfaceRenderer(side: side, time: time).draw(in: &context, size: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Pure drawing code for `BoardSurface`, independent of the main actor.
nonisolated struct BoardSurfaceRenderer {
    let side: Int
    let time: Double

    private static let stone = Color(red: 0x1C / 255, green: 0x19 / 255, blue: 0x18 / 255)
    private static let stoneDark = Color(red: 0x0E / 255, green: 0x0C / 255, blue: 0x0B / 255)
    private static let gold = Color(red: 0xD9 / 255, green: 0xA4 / 255, blue: 0x41 / 255)

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width
        let cell = w / CGFloat(max(side, 1))
        let whole = CGRect(origin: .zero, size: size)
        let table = Path(roundedRect: whole, cornerRadius: 16)

        // The stone table with a faint speckle, as of old slate.
        context.fill(table, with: .linearGradient(Gradient(colors: [Self.stone, Self.stoneDark]), startPoint: .zero,
                                                  endPoint: CGPoint(x: w, y: w)))
        for index in 0..<900 {
            let i = Double(index)
            let x = CGFloat(Self.noise(i + 0.11)) * w, y = CGFloat(Self.noise(i + 0.57)) * w
            let r = 0.4 + 1.2 * CGFloat(Self.noise(i + 0.83))
            let light = Self.noise(i + 0.29) > 0.5
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                         with: .color((light ? Color.white : Color.black).opacity(light ? 0.035 : 0.25)))
        }

        // The carved track: a sunken band under the ring of tiles.
        var track = Path()
        track.addRoundedRect(in: whole.insetBy(dx: 4, dy: 4), cornerSize: CGSize(width: 12, height: 12))
        track.addRect(whole.insetBy(dx: cell - 2, dy: cell - 2))
        context.fill(track, with: .color(.black.opacity(0.38)), style: FillStyle(eoFill: true))
        context.stroke(Path(whole.insetBy(dx: cell - 2, dy: cell - 2)), with: .color(Self.gold.opacity(0.25)), lineWidth: 1)
        context.stroke(Path(whole.insetBy(dx: cell + 3, dy: cell + 3)), with: .color(.black.opacity(0.6)), lineWidth: 3)

        drawSeal(in: context, center: CGPoint(x: w / 2, y: w / 2), radius: cell * CGFloat(side - 2) / 2 - 6)

        // The bronze frame with rivets.
        context.stroke(table, with: .linearGradient(Gradient(colors: [Self.gold.opacity(0.8), Theme.bronze, Self.gold.opacity(0.5)]),
                                                    startPoint: .zero, endPoint: CGPoint(x: w, y: w)), lineWidth: 3)
        context.stroke(Path(roundedRect: whole.insetBy(dx: 5, dy: 5), cornerRadius: 12), with: .color(Theme.bronze.opacity(0.4)),
                       lineWidth: 1)
        let rivets = max(side * 2, 2)
        for k in 0...rivets {
            let t = CGFloat(k) / CGFloat(rivets) * (w - 24) + 12
            for p in [CGPoint(x: t, y: 2.5), CGPoint(x: t, y: w - 2.5), CGPoint(x: 2.5, y: t), CGPoint(x: w - 2.5, y: t)] {
                context.fill(Path(ellipseIn: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)),
                             with: .radialGradient(Gradient(colors: [Self.gold, Theme.bronze.opacity(0.6)]), center: p,
                                                   startRadius: 0, endRadius: 2))
            }
        }
    }

    /// The seal in the middle: an ember glow, three engraved rings with rune ticks and a six-pointed star (the die's six
    /// faces). Mostly under the panel; its edge shows around it.
    private func drawSeal(in context: GraphicsContext, center: CGPoint, radius: CGFloat) {
        let pulse = 0.75 + 0.25 * sin(time * 2 * .pi / 6)
        context.fill(Path(ellipseIn: CGRect(x: center.x - radius * 1.1, y: center.y - radius * 1.1, width: radius * 2.2,
                                            height: radius * 2.2)),
                     with: .radialGradient(Gradient(colors: [Theme.emberHot.opacity(0.22 * pulse), Theme.glow.opacity(0.25), .clear]),
                                           center: center, startRadius: 0, endRadius: radius * 1.1))
        for (factor, opacity) in [(1.0, 0.45), (0.93, 0.25), (0.62, 0.3)] as [(CGFloat, Double)] {
            let r = radius * factor
            context.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
                           with: .color(Self.gold.opacity(opacity)), lineWidth: 1.2)
        }
        var ticks = Path()
        for k in 0..<72 {
            let angle = Double(k) / 72 * 2 * .pi
            let inner = radius * (k % 6 == 0 ? 0.88 : 0.91), outer = radius * 0.97
            ticks.move(to: CGPoint(x: center.x + CGFloat(cos(angle)) * inner, y: center.y + CGFloat(sin(angle)) * inner))
            ticks.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * outer, y: center.y + CGFloat(sin(angle)) * outer))
        }
        context.stroke(ticks, with: .color(Self.gold.opacity(0.35)), lineWidth: 1)
        for offset in [0.0, Double.pi / 3] {
            var triangle = Path()
            for k in 0..<3 {
                let angle = offset - .pi / 2 + Double(k) * 2 * .pi / 3
                let p = CGPoint(x: center.x + CGFloat(cos(angle)) * radius * 0.86, y: center.y + CGFloat(sin(angle)) * radius * 0.86)
                if k == 0 { triangle.move(to: p) } else { triangle.addLine(to: p) }
            }
            triangle.closeSubpath()
            context.stroke(triangle, with: .color(Theme.ember.opacity(0.22 * pulse)), lineWidth: 1.2)
        }
    }

    private static func noise(_ value: Double) -> Double {
        let x = sin(value * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }
}

/// The place of a tile before the board is drawn: a dim, empty slab in the track.
private struct EmptyTileView: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        shape.fill(Color(white: 0.11).opacity(0.8))
            .overlay {
                shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
            }
            .accessibilityHidden(true)
    }
}

/// One tile: a raised stone slab with an accent of its kind, an icon, the name and the markers (hero, landing, path,
/// beacon, shadow). Corner tiles carry a glowing rune circle.
private struct TileView: View {
    let tile: BoardTile
    let name: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let accent = Self.accent(tile.content)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(white: tile.isCorner ? 0.2 : 0.17), Color(white: 0.08)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.fill(RadialGradient(colors: [accent.opacity(tile.isCorner ? 0.3 : 0.16), .clear], center: .center,
                                      startRadius: 0, endRadius: 46))
            if tile.isLanding {
                shape.fill(Theme.emberHot.opacity(0.32))
            } else if tile.isOnPath {
                shape.fill(Theme.ember.opacity(0.12))
            }
            if tile.isCorner {
                Circle()
                    .strokeBorder(accent.opacity(0.55), lineWidth: 1)
                    .padding(7)
            }
            VStack(spacing: 3) {
                Image(systemName: Self.symbol(tile.content))
                    .font(.system(size: tile.isCorner ? 20 : 16, weight: .semibold))
                    .foregroundStyle(accent)
                    .shadow(color: accent.opacity(0.6), radius: 4)
                Text(name)
                    .font(.system(size: 9.5, weight: .semibold, design: .serif))
                    .foregroundStyle(Theme.ash)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            .padding(5)
            markers
        }
        .overlay {
            // A light top-left edge and a dark bottom-right edge: the slab stands up from the track.
            shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.16), Color.black.opacity(0.7)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
        }
        .overlay {
            if tile.isLanding {
                shape.strokeBorder(Theme.ember, lineWidth: 2)
            } else {
                Rectangle()
                    .fill(accent.opacity(0.7))
                    .frame(height: 2)
                    .padding(.horizontal, 10)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 3)
            }
        }
        .shadow(color: .black.opacity(0.7), radius: 3, x: 1, y: 2)
        .help(name)
        .accessibilityElement(children: .combine)
    }

    private var markers: some View {
        HStack(spacing: 2) {
            if tile.hasBeacon {
                Image(systemName: "flame.fill").foregroundStyle(Theme.ember)
            }
            if tile.hasShadow {
                Image(systemName: "moon.fill").foregroundStyle(Self.purple)
            }
        }
        .font(.system(size: 10))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(5)
    }

    private static let gold = Color(red: 0xD9 / 255, green: 0xA4 / 255, blue: 0x41 / 255)
    private static let crimson = Color(red: 0xC0 / 255, green: 0x3A / 255, blue: 0x3A / 255)
    private static let purple = Color(red: 0x9B / 255, green: 0x6B / 255, blue: 0xD0 / 255)
    private static let blue = Color(red: 0x5A / 255, green: 0x9B / 255, blue: 0xD5 / 255)

    /// The accent of a kind of tile: gold for blessings and good fortune, crimson for fights, purple for doom and
    /// shadow, blue for the games of chance, ember for trade and the forge; ash for a quiet tile.
    static func accent(_ id: ContentID) -> Color {
        switch id.rawValue {
        case "tile.gate", "tile.blessing_shrine", "tile.omen": return gold
        case "tile.duel_ring", "tile.blood_path", "tile.elite_camp": return crimson
        case "tile.doom", "tile.boss_shadow": return purple
        case "tile.gamblers_crypt", "tile.fortune_wheel", "tile.builder_field": return blue
        case "tile.shop", "tile.night_market", "tile.crucible": return Theme.ember
        default: return Theme.ash.opacity(0.8)
        }
    }

    /// An icon per kind of tile; a plain square for a tile without one.
    static func symbol(_ id: ContentID) -> String {
        switch id.rawValue {
        case "tile.gate": return "door.left.hand.closed"
        case "tile.builder_field": return "hammer.fill"
        case "tile.night_market": return "moon.stars.fill"
        case "tile.gamblers_crypt": return "suit.spade.fill"
        case "tile.shop": return "bag.fill"
        case "tile.quiet_road": return "leaf.fill"
        case "tile.blessing_shrine": return "sparkles"
        case "tile.blood_path": return "drop.fill"
        case "tile.crucible": return "flame"
        case "tile.omen": return "eye.fill"
        case "tile.doom": return "exclamationmark.triangle.fill"
        case "tile.fortune_wheel": return "circle.dashed"
        case "tile.duel_ring": return "figure.fencing"
        case "tile.boss_shadow": return "moon.fill"
        case "tile.elite_camp": return "shield.lefthalf.filled"
        default: return "square"
        }
    }
}

/// The hero's pawn: an ember with a slow pulsing glow (still with Reduce Motion).
/// The hero on the board: a bronze medallion with the knight of the user's own start art (F5-114). It breathes with
/// an ember glow (still with Reduce Motion); while walking it hops from tile to tile.
private struct KnightToken: View {
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glowing = false

    var body: some View {
        Image("KnightToken")
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay {
                Circle().strokeBorder(LinearGradient(colors: [Color(red: 0xD9 / 255, green: 0xA4 / 255, blue: 0x41 / 255), Theme.bronze,
                                                            Theme.emberDeep], startPoint: .top, endPoint: .bottom),
                                      lineWidth: max(2, size * 0.07))
            }
            .shadow(color: Theme.emberHot.opacity(glowing ? 0.95 : 0.45), radius: glowing ? 12 : 6)
            .shadow(color: .black.opacity(0.8), radius: 3, x: 1, y: 3)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { glowing = true }
            }
            .accessibilityHidden(true)
    }
}
