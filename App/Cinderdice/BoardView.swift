import SwiftUI
import CinderCore
import CinderSession

/// The board on the table (P2-4, F5-114; user decisions 2026-12-10): a physical board game seen from slightly above
/// (tilted about 24°), a wooden frame with a bronze inlay, 24 parchment spaces on the ring of a 7 × 7 grid (`RunScreen`,
/// `BoardLayout`) and the board's own art in the middle. The dice roll in the tray in front of the board
/// (`DiceTrayView`), never on it. A choice of a tile (blessing, shop, reward, event, Eenentwintig, the fight until P2-5)
/// lies as a card on the middle of the board, upright so it reads and clicks well. Holds no rules: what a space shows
/// comes from `RunScreen`.
struct BoardView: View {
    let model: AppModel
    let session: GameSession
    let screen: RunScreen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The tilt of the board, as of a board lying on a table in front of the player.
    static let tilt = 24.0

    /// The centre of the knight: on the hero's tile, or between two tiles with a small hop while the walk plays.
    private func heroPlace(cell: CGFloat, inset: CGFloat) -> CGPoint? {
        let size = screen.tiles.count
        guard size > 0 else { return nil }
        func centre(_ index: Int) -> CGPoint? {
            guard let place = BoardLayout.cell(of: index, boardSize: size) else { return nil }
            return CGPoint(x: inset + (CGFloat(place.column) + 0.5) * cell, y: inset + (CGFloat(place.row) + 0.5) * cell)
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

    /// The panels that lie as a card on the board; roll, preview and begin are played at the dice tray.
    static func isCard(_ kind: RunPanel.Kind) -> Bool {
        switch kind {
        case .begin, .roll, .preview, .waiting: return false
        case .blessing, .crucible, .reward, .shop, .event, .twentyOne, .combat, .victory, .defeat: return true
        }
    }

    var body: some View {
        GeometryReader { proxy in
            // The tilted board looks lower than it is wide; it stands on the bottom edge of this area.
            let size = min(proxy.size.width * 0.96, proxy.size.height / 0.9)
            let bottom = proxy.size.height - 6
            let walking = !screen.tiles.isEmpty && session.player.heroStep(boardSize: screen.tiles.count) != nil
            ZStack {
                board(size: size)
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
                    // The card waits until the knight has arrived: what the landing brings shows when it is there.
                    RunPanelView(model: model, session: session, panel: screen.panel)
                        .frame(width: size * 0.64, height: size * 0.62)
                        .opacity(walking ? 0 : 1)
                        .allowsHitTesting(!walking)
                        .position(x: proxy.size.width / 2, y: bottom - size * 0.46)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: Self.isCard(screen.panel.kind))
            .animation(reduceMotion ? nil : .spring(duration: 0.45), value: !walking && session.run?.combat != nil)
        }
    }

    /// The flat board, before it is tilted: frame, surface, art, spaces and the knight.
    private func board(size: CGFloat) -> some View {
        let frame = size * 0.035
        let inner = size - 2 * frame
        let side = max(screen.side, 3)
        let cell = inner / CGFloat(side)
        return ZStack(alignment: .topLeading) {
            BoardFrame()
            BoardSurface(side: side, title: model.text(.appTitle))
                .frame(width: inner, height: inner)
                .offset(x: frame, y: frame)

            if screen.tiles.isEmpty {
                // Before `beginRun` the board is not drawn yet: empty spaces mark where the tiles will lie.
                ForEach(0..<(side - 1) * 4, id: \.self) { index in
                    if let place = BoardLayout.cell(of: index, boardSize: (side - 1) * 4) {
                        EmptyTileView()
                            .frame(width: cell - 6, height: cell - 6)
                            .position(x: frame + (CGFloat(place.column) + 0.5) * cell, y: frame + (CGFloat(place.row) + 0.5) * cell)
                    }
                }
            }

            ForEach(screen.tiles) { tile in
                TileView(tile: tile, name: session.contentName(tile.content))
                    .frame(width: cell - 6, height: cell - 6)
                    .position(x: frame + (CGFloat(tile.column) + 0.5) * cell, y: frame + (CGFloat(tile.row) + 0.5) * cell)
            }

            if let place = heroPlace(cell: cell, inset: frame) {
                // The knight stands on its space, or hops along the walk the EventPlayer plays (UT-SCR-08).
                KnightToken(size: cell * 0.6)
                    .position(x: place.x, y: place.y - cell * 0.12)
            }
        }
    }
}

/// The wooden frame of the board with its bronze inlay and the board's thickness under it.
private struct BoardFrame: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ZStack {
            // The edge of the board seen from the front: its thickness on the table.
            shape.fill(Color(red: 0x0C / 255, green: 0x07 / 255, blue: 0x04 / 255))
                .offset(y: 12)
                .shadow(color: .black.opacity(0.85), radius: 26, y: 18)
            shape.fill(LinearGradient(colors: [Self.woodLight, Self.wood, Self.woodLight.opacity(0.9)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.18), .clear, Color.black.opacity(0.6)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 2)
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Theme.bronze, lineWidth: 2)
                .padding(9)
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Self.gold.opacity(0.8), lineWidth: 1)
                .padding(11)
        }
        .accessibilityHidden(true)
    }

    private static let wood = Color(red: 0x2A / 255, green: 0x1A / 255, blue: 0x10 / 255)
    private static let woodLight = Color(red: 0x4A / 255, green: 0x2F / 255, blue: 0x1C / 255)
    private static let gold = Color(red: 0xD9 / 255, green: 0xA4 / 255, blue: 0x41 / 255)
}

/// The printed surface of the board: dark leather with a faint grain and, in the middle, the board's art (an engraved
/// seal with an ember glow and the game's name). The glow breathes slowly (still with Reduce Motion).
private struct BoardSurface: View {
    let side: Int
    let title: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                BoardSurfaceRenderer(side: side, time: time).draw(in: &context, size: size)
            }
        }
        .overlay {
            Text(title.uppercased())
                .font(.system(size: 30, weight: .semibold, design: .serif))
                .tracking(6)
                .foregroundStyle(LinearGradient(colors: [Color(red: 0xF0 / 255, green: 0xC8 / 255, blue: 0x70 / 255),
                                                         Color(red: 0xB0 / 255, green: 0x7A / 255, blue: 0x2E / 255)],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.9), radius: 1, y: 2)
                .shadow(color: Theme.emberHot.opacity(0.5), radius: 14)
                .minimumScaleFactor(0.4)
                .lineLimit(1)
                .padding(.horizontal, 120)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Pure drawing code for `BoardSurface`, independent of the main actor.
nonisolated struct BoardSurfaceRenderer {
    let side: Int
    let time: Double

    private static let leather = Color(red: 0x3B / 255, green: 0x2A / 255, blue: 0x1F / 255)
    private static let leatherDark = Color(red: 0x1A / 255, green: 0x12 / 255, blue: 0x0D / 255)
    private static let gold = Color(red: 0xD9 / 255, green: 0xA4 / 255, blue: 0x41 / 255)

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width
        let whole = CGRect(origin: .zero, size: size)
        let centre = CGPoint(x: w / 2, y: size.height / 2)
        context.fill(Path(whole), with: .radialGradient(Gradient(colors: [Self.leather, Self.leatherDark]), center: centre,
                                                         startRadius: 0, endRadius: w * 0.75))
        // A faint grain, as of printed leather.
        for index in 0..<700 {
            let i = Double(index)
            let x = CGFloat(Self.noise(i + 0.11)) * w, y = CGFloat(Self.noise(i + 0.57)) * size.height
            let r = 0.4 + 1.0 * CGFloat(Self.noise(i + 0.83))
            let light = Self.noise(i + 0.29) > 0.6
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                         with: .color((light ? Color.white : Color.black).opacity(light ? 0.03 : 0.18)))
        }
        let cell = w / CGFloat(max(side, 1))
        drawSeal(in: context, center: centre, radius: cell * CGFloat(side - 2) / 2 - 8)
        // A thin gold line along the inner edge of the ring of spaces.
        context.stroke(Path(roundedRect: whole.insetBy(dx: cell + 2, dy: cell + 2), cornerRadius: 4),
                       with: .color(Self.gold.opacity(0.35)), lineWidth: 1)
    }

    /// The board's art: an ember glow, engraved rings with rune ticks and a six-pointed star (the die's six faces).
    private func drawSeal(in context: GraphicsContext, center: CGPoint, radius: CGFloat) {
        guard radius > 0 else { return }
        let pulse = 0.75 + 0.25 * sin(time * 2 * .pi / 6)
        context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                     with: .radialGradient(Gradient(colors: [Theme.emberHot.opacity(0.3 * pulse), Theme.glow.opacity(0.35), .clear]),
                                           center: center, startRadius: 0, endRadius: radius))
        for (factor, opacity) in [(0.92, 0.5), (0.84, 0.25)] as [(CGFloat, Double)] {
            let r = radius * factor
            context.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
                           with: .color(Self.gold.opacity(opacity)), lineWidth: 1.2)
        }
        var ticks = Path()
        for k in 0..<72 {
            let angle = Double(k) / 72 * 2 * .pi
            let inner = radius * (k % 6 == 0 ? 0.86 : 0.88), outer = radius * 0.91
            ticks.move(to: CGPoint(x: center.x + CGFloat(cos(angle)) * inner, y: center.y + CGFloat(sin(angle)) * inner))
            ticks.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * outer, y: center.y + CGFloat(sin(angle)) * outer))
        }
        context.stroke(ticks, with: .color(Self.gold.opacity(0.35)), lineWidth: 1)
        for offset in [0.0, Double.pi / 3] {
            var triangle = Path()
            for k in 0..<3 {
                let angle = offset - .pi / 2 + Double(k) * 2 * .pi / 3
                let p = CGPoint(x: center.x + CGFloat(cos(angle)) * radius * 0.8, y: center.y + CGFloat(sin(angle)) * radius * 0.8)
                if k == 0 { triangle.move(to: p) } else { triangle.addLine(to: p) }
            }
            triangle.closeSubpath()
            context.stroke(triangle, with: .color(Theme.ember.opacity(0.2 * pulse)), lineWidth: 1.2)
        }
    }

    private static func noise(_ value: Double) -> Double {
        let x = sin(value * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }
}

/// The place of a space before the board is drawn: a faint, empty outline printed on the board.
private struct EmptyTileView: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        shape.fill(Color(red: 0xEF / 255, green: 0xE1 / 255, blue: 0xC6 / 255).opacity(0.12))
            .overlay {
                shape.strokeBorder(Color(red: 0xD9 / 255, green: 0xA4 / 255, blue: 0x41 / 255).opacity(0.3), lineWidth: 1)
            }
            .accessibilityHidden(true)
    }
}

/// One space of the board: a parchment card printed on the board, with a band and an icon in the colour of its kind
/// and its name; the corners are gilded. The landing space glows, the path is tinted; beacon and shadow markers sit in
/// the top-left corner.
private struct TileView: View {
    let tile: BoardTile
    let name: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let accent = Self.accent(tile.content)
        ZStack {
            shape.fill(LinearGradient(colors: tile.isCorner ? [Self.gilt, Self.giltDark] : [Self.parchment, Self.parchmentDark],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            if tile.isLanding {
                shape.fill(Theme.emberHot.opacity(0.28))
            } else if tile.isOnPath {
                shape.fill(Theme.ember.opacity(0.16))
            }
            VStack(spacing: 2) {
                Image(systemName: Self.symbol(tile.content))
                    .font(.system(size: tile.isCorner ? 24 : 19, weight: .bold))
                    .foregroundStyle(accent)
                    .shadow(color: .white.opacity(0.35), radius: 0, y: 1)
                    .frame(maxHeight: .infinity)
                Text(name)
                    .font(.system(size: 9.5, weight: .bold, design: .serif))
                    .foregroundStyle(Self.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
            }
            .padding(.top, 10)
            .padding([.horizontal, .bottom], 4)
            markers
        }
        .overlay(alignment: .top) {
            // The coloured band of the kind of space.
            UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6, style: .continuous)
                .fill(accent)
                .frame(height: 6)
        }
        .overlay {
            if tile.isLanding {
                shape.strokeBorder(Theme.emberHot, lineWidth: 3)
                    .shadow(color: Theme.emberHot, radius: 8)
            } else {
                shape.strokeBorder(Color.black.opacity(0.35), lineWidth: 1)
            }
        }
        .shadow(color: .black.opacity(0.55), radius: 2, x: 0, y: 2)
        .help(name)
        .accessibilityElement(children: .combine)
    }

    private var markers: some View {
        HStack(spacing: 2) {
            if tile.hasBeacon {
                Image(systemName: "flame.fill").foregroundStyle(Self.ember)
            }
            if tile.hasShadow {
                Image(systemName: "moon.fill").foregroundStyle(Self.purple)
            }
        }
        .font(.system(size: 10))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(5)
    }

    // Printed colours, dark enough to read on parchment.
    private static let gold = Color(red: 0xB0 / 255, green: 0x7A / 255, blue: 0x1E / 255)
    private static let crimson = Color(red: 0xA8 / 255, green: 0x26 / 255, blue: 0x26 / 255)
    private static let purple = Color(red: 0x6E / 255, green: 0x3F / 255, blue: 0xA8 / 255)
    private static let blue = Color(red: 0x2E / 255, green: 0x66 / 255, blue: 0xA8 / 255)
    private static let ember = Color(red: 0xC2 / 255, green: 0x55 / 255, blue: 0x1A / 255)
    private static let ash = Color(red: 0x6B / 255, green: 0x5E / 255, blue: 0x4E / 255)
    private static let parchment = Color(red: 0xEF / 255, green: 0xE1 / 255, blue: 0xC6 / 255)
    private static let parchmentDark = Color(red: 0xCD / 255, green: 0xB8 / 255, blue: 0x94 / 255)
    private static let gilt = Color(red: 0xF3 / 255, green: 0xD9 / 255, blue: 0xA2 / 255)
    private static let giltDark = Color(red: 0xC9 / 255, green: 0x9A / 255, blue: 0x55 / 255)
    private static let ink = Color(red: 0x2A / 255, green: 0x1A / 255, blue: 0x10 / 255)

    /// The accent of a kind of tile: gold for blessings and good fortune, crimson for fights, purple for doom and
    /// shadow, blue for the games of chance, ember for trade and the forge; ash for a quiet tile.
    static func accent(_ id: ContentID) -> Color {
        switch id.rawValue {
        case "tile.gate", "tile.blessing_shrine", "tile.omen": return gold
        case "tile.duel_ring", "tile.blood_path", "tile.elite_camp": return crimson
        case "tile.doom", "tile.boss_shadow": return purple
        case "tile.gamblers_crypt", "tile.fortune_wheel", "tile.builder_field": return blue
        case "tile.shop", "tile.night_market", "tile.crucible": return ember
        default: return ash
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
