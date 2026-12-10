import SwiftUI
import CinderCore
import CinderSession

/// The card on the board (P2-4, F5-114; parchment F5-116): a parchment card standing on the board, in the parchment of
/// the spaces with a wooden edge and gilt line, the icon of its tile large at the top and a candle glow beneath. It
/// shows the title of the phase, what it is about, the offers, the dice with their operations, Eenentwintig, the
/// options of an event (one that cannot be taken now is greyed out) and the remaining actions. Every button performs
/// one action of `legalActions()` (UX-02); an offer that cannot be taken shows no button. Holds no rules.
struct RunPanelView: View {
    let model: AppModel
    let session: GameSession
    let panel: RunPanel

    /// The card is as tall as its content, so everything can be read without scrolling: first in its full layout,
    /// then compact (smaller header, offers in two columns), and only when even that does not fit, scrolling.
    var body: some View {
        ViewThatFits(in: .vertical) {
            card(compact: false, scrolls: false)
            card(compact: true, scrolls: false)
            card(compact: true, scrolls: true)
        }
        .environment(\.colorScheme, .light)
    }

    private func card(compact: Bool, scrolls: Bool) -> some View {
        VStack(alignment: .center, spacing: compact ? 7 : 10) {
            header(compact: compact)
            problem
            if scrolls {
                ScrollView { content(compact: compact) }
            } else {
                content(compact: compact)
            }
            actionsSection
        }
        .padding(.horizontal, compact ? 20 : 26)
        .padding(.top, compact ? 14 : 20)
        .padding(.bottom, compact ? 16 : 22)
        .background(ParchmentCard(accent: accent))
    }

    private func content(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            if let preview = panel.preview { previewSection(preview) }
            if let info = panel.twentyOne { twentyOneSection(info) }
            if !panel.offers.isEmpty { offersSection(columns: compact && panel.offers.count > 2 ? 2 : 1) }
            if !panel.eventOptions.isEmpty { eventOptionsSection }
            if !panel.dice.isEmpty { diceSection }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Parts

    /// The tile the card belongs to: the landing tile, the tile of the event or the shop; nil for none.
    private var tile: ContentID? {
        guard let run = session.run else { return nil }
        let index: Int? = run.pendingEvent?.tile ?? run.pendingShop?.tile ?? run.pendingMinigame?.tile
        if let index, run.board.tiles.indices.contains(index) { return run.board.tiles[index] }
        return run.board.tiles.indices.contains(run.board.position) ? run.board.tiles[run.board.position] : nil
    }

    private var accent: Color { tile.map(TileArt.color) ?? Ink.ember }

    private func header(compact: Bool) -> some View {
        VStack(spacing: compact ? 3 : 6) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Ink.parchmentLight, Ink.parchmentDark], center: .topLeading, startRadius: 2,
                                         endRadius: 60))
                Circle().strokeBorder(Ink.gilt, lineWidth: 2)
                Circle().strokeBorder(accent.opacity(0.6), lineWidth: 1).padding(5)
                GlyphView(glyph: tile.map(TileArt.glyph) ?? .seal, color: accent, weight: 2)
                    .frame(width: compact ? 22 : 30, height: compact ? 22 : 30)
            }
            .frame(width: compact ? 40 : 58, height: compact ? 40 : 58)
            .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            Text(title.uppercased())
                .font(.system(size: 12, weight: .bold, design: .serif))
                .tracking(2.5)
                .foregroundStyle(accent)
            if let subject = panel.subject, panel.kind != .preview {
                Text(session.contentName(subject))
                    .font(.system(size: compact ? 19 : 24, weight: .bold, design: .serif))
                    .foregroundStyle(Ink.ink)
                    .multilineTextAlignment(.center)
                // An event whose options carry their own labels needs no description above them.
                if panel.kind == .event, labels == nil, let description = session.contentDescription(subject) {
                    Text(description)
                        .font(.system(size: 13, design: .serif))
                        .italic()
                        .foregroundStyle(Ink.ink.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Flourish()
                .frame(height: 12)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
    }

    /// The labels of the event's options, one per option; nil when the description does not split.
    private var labels: [String]? {
        guard panel.kind == .event, !panel.eventOptions.isEmpty, let subject = panel.subject else { return nil }
        return session.eventOptionLabels(subject)
    }

    private var eventOptionsSection: some View {
        VStack(spacing: 10) {
            ForEach(panel.eventOptions) { option in
                let label = labels.flatMap { $0.indices.contains(option.index) ? $0[option.index] : nil }
                if let action = option.action {
                    Button(label ?? session.text(session.line(for: action))) { session.perform(action) }
                        .buttonStyle(CardButtonStyle(prominent: true))
                } else {
                    VStack(spacing: 2) {
                        Text(label ?? option.key.uppercased())
                            .font(.system(size: 15, weight: .semibold, design: .serif))
                            .strikethrough(true, color: Ink.ink.opacity(0.35))
                        Text(model.text(.panelNotPossible))
                            .font(.system(size: 11, weight: .medium))
                            .italic()
                    }
                    .foregroundStyle(Ink.ink.opacity(0.45))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Ink.ink.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var title: String {
        if panel.kind == .preview, let preview = panel.preview {
            return model.text(UILine(.panelPreview, ["total": "\(preview.total)"]))
        }
        return model.text(panel.kind.title)
    }

    @ViewBuilder
    private var problem: some View {
        if let problem = session.problem {
            Text(model.message(problem))
                .font(.system(size: 13))
                .foregroundStyle(Ink.crimson)
                .fixedSize(horizontal: false, vertical: true)
        }
        if session.needsSave {
            Button(model.text(.runRetrySave)) { session.retrySave() }
                .buttonStyle(CardButtonStyle(prominent: true))
        }
    }

    private func previewSection(_ preview: MovementPreview) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(Array(preview.dice.enumerated()), id: \.offset) { _, value in
                    DieChip(value: value, special: false)
                }
            }
            if let landing = panel.subject {
                Text(model.text(UILine(.panelLanding, ["tile": session.contentName(landing)])))
                    .font(.system(size: 15, weight: .medium, design: .serif))
                    .foregroundStyle(Ink.ink)
            }
            if preview.reachesFinalGate {
                note(model.text(.panelFinalGate))
            } else if preview.completesFloor {
                note(model.text(.panelPassesGate))
            }
        }
    }

    private func twentyOneSection(_ info: TwentyOneInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let bet = info.bet {
                Text(model.text(UILine(.twentyOneBet, ["gold": "\(bet)"])))
                    .foregroundStyle(Ink.ink)
            }
            if !info.draws.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(info.draws.enumerated()), id: \.offset) { _, value in DieChip(value: value, special: false) }
                }
            }
            if let target = info.target {
                Text(model.text(UILine(.twentyOneTotal, ["total": "\(info.total)", "target": "\(target)"])))
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .foregroundStyle(Ink.ember)
            }
        }
    }

    private func offersSection(columns: Int) -> some View {
        let rows = stride(from: 0, to: panel.offers.count, by: columns).map { Array(panel.offers[$0..<min($0 + columns, panel.offers.count)]) }
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 8) {
                    ForEach(row) { offer in offerRow(offer) }
                    if row.count < columns { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
        }
    }

    private func offerRow(_ offer: PanelOffer) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name(of: offer.item))
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(offer.sold ? Ink.ink.opacity(0.4) : Ink.ember)
                if let detail = detail(of: offer.item) {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(Ink.ink.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if offer.sold {
                Text(model.text(.panelSold))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Ink.ink.opacity(0.5))
            } else if let price = offer.price {
                Text(model.text(UILine(.panelPrice, ["gold": "\(price)"])))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(offer.action == nil ? Ink.ink.opacity(0.45) : Ink.ink)
            }
            if let action = offer.action {
                actionButton(action, prominent: true)
                    .fixedSize()
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Ink.parchmentDark.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.gilt.opacity(0.5), lineWidth: 1))
    }

    private var diceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.text(.panelDice))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Ink.ink.opacity(0.8))
            ForEach(panel.dice) { die in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.contentName(die.content))
                            .font(.system(size: 14, weight: .semibold, design: .serif))
                            .foregroundStyle(Ink.ember)
                        HStack(spacing: 4) {
                            ForEach(die.faces, id: \.index) { face in
                                DieChip(value: face.value, special: face.special != nil, small: true)
                            }
                        }
                        if let price = die.engravingPrice {
                            Text(model.text(UILine(.panelEngraving, ["gold": "\(price)"])))
                                .font(.system(size: 11))
                                .foregroundStyle(Ink.ink.opacity(0.75))
                        }
                    }
                    Spacer(minLength: 8)
                    Menu {
                        ForEach(Array(die.actions.enumerated()), id: \.offset) { _, action in
                            Button(session.text(session.line(for: action))) { session.perform(action) }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(Ink.ember)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Ink.parchmentDark.opacity(0.45)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.gilt.opacity(0.5), lineWidth: 1))
            }
        }
    }

    private var actionsSection: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 10)], alignment: .center, spacing: 10) {
            ForEach(Array(panel.actions.enumerated()), id: \.offset) { index, action in
                if index == 0 && Self.spaceKinds.contains(panel.kind) {
                    actionButton(action, prominent: true)
                        .keyboardShortcut(.space, modifiers: [])
                } else {
                    actionButton(action, prominent: index == 0)
                }
            }
        }
    }

    /// Panels whose first action is played with the space bar (GAME_DESIGN §15: roll, continue).
    private static let spaceKinds: Set<RunPanel.Kind> = [.begin, .roll, .preview, .combat]

    private func actionButton(_ action: GameAction, prominent: Bool) -> some View {
        Button(session.text(session.line(for: action))) { session.perform(action) }
            .buttonStyle(CardButtonStyle(prominent: prominent))
            .controlSize(.small)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Ink.ember.opacity(0.9))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Names

    private func name(of item: PanelOffer.Item) -> String {
        switch item {
        case .blessing(let id), .die(let id): return session.contentName(id)
        case .gear(let gear): return session.contentName(gear.defID)
        case .potion: return model.text(.panelPotion)
        case .reroll: return model.text(.panelReroll)
        }
    }

    private func detail(of item: PanelOffer.Item) -> String? {
        switch item {
        case .blessing(let id): return session.contentDescription(id)
        case .die(let id): return session.contentDescription(id)
        case .gear(let gear):
            let lines = gear.lines.map { line in
                let amount = Double(line.amountMilli) / 1000
                return "\(line.stat) \(amount >= 0 ? "+" : "")\(amount.formatted(.number.precision(.fractionLength(0...2))))"
            }
            return ([gear.rarity.rawValue] + lines).joined(separator: " · ")
        case .potion, .reroll: return nil
        }
    }
}

/// A small die face: its value, ringed in gold when it is a special face.
private struct DieChip: View {
    let value: Int
    let special: Bool
    var small = false

    var body: some View {
        let edge: CGFloat = small ? 22 : 34
        Text(verbatim: "\(value)")
            .font(.system(size: small ? 11 : 16, weight: .bold, design: .serif))
            .foregroundStyle(Theme.coal)
            .frame(width: edge, height: edge)
            .background(RoundedRectangle(cornerRadius: small ? 4 : 7)
                .fill(LinearGradient(colors: [Theme.ash, Theme.ember.opacity(0.8)], startPoint: .top, endPoint: .bottom)))
            .overlay {
                RoundedRectangle(cornerRadius: small ? 4 : 7)
                    .strokeBorder(special ? Theme.emberHot : Theme.bronze, lineWidth: special ? 2 : 1)
            }
    }
}

/// The printed colours of the card: ink and accents dark enough to read on parchment, as on the spaces.
enum Ink {
    static let ink = Color(red: 0x2A / 255, green: 0x1A / 255, blue: 0x10 / 255)
    static let ember = Color(red: 0xB0 / 255, green: 0x4A / 255, blue: 0x14 / 255)
    static let crimson = Color(red: 0xA8 / 255, green: 0x26 / 255, blue: 0x26 / 255)
    static let gilt = Color(red: 0xB8 / 255, green: 0x8A / 255, blue: 0x3A / 255)
    static let parchmentLight = Color(red: 0xF6 / 255, green: 0xEC / 255, blue: 0xD6 / 255)
    static let parchment = Color(red: 0xEF / 255, green: 0xE1 / 255, blue: 0xC6 / 255)
    static let parchmentDark = Color(red: 0xCD / 255, green: 0xB8 / 255, blue: 0x94 / 255)
    static let wood = Color(red: 0x3A / 255, green: 0x24 / 255, blue: 0x16 / 255)
}

/// A button on the card: ember with dark ink when prominent, otherwise parchment with an ink edge.
struct CardButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        CardButton(configuration: configuration, prominent: prominent)
    }

    private struct CardButton: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            configuration.label
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .multilineTextAlignment(.center)
                .foregroundStyle(prominent ? Color(red: 0x1A / 255, green: 0x0C / 255, blue: 0x06 / 255) : Ink.ink)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background {
                    if prominent {
                        shape.fill(LinearGradient(colors: [Theme.emberHot, Theme.emberDeep], startPoint: .top, endPoint: .bottom))
                    } else {
                        shape.fill(Ink.parchmentLight.opacity(0.6))
                    }
                }
                .overlay {
                    shape.strokeBorder(prominent ? Color.black.opacity(0.35) : Ink.ink.opacity(0.45), lineWidth: 1)
                }
                .overlay {
                    // A faint light along the top edge, as on a lacquered seal.
                    shape.inset(by: 1.5).trim(from: 0, to: 0.5).stroke(Color.white.opacity(prominent ? 0.25 : 0), lineWidth: 1)
                }
                .shadow(color: .black.opacity(isEnabled ? 0.35 : 0), radius: 3, y: 2)
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .contentShape(shape)
        }
    }
}

/// A gilt divider with a small diamond in the middle.
private struct Flourish: View {
    var body: some View {
        HStack(spacing: 8) {
            Rectangle().fill(LinearGradient(colors: [.clear, Ink.gilt], startPoint: .leading, endPoint: .trailing))
                .frame(height: 1)
            Image(systemName: "diamond.fill")
                .font(.system(size: 7))
                .foregroundStyle(Ink.gilt)
            Rectangle().fill(LinearGradient(colors: [Ink.gilt, .clear], startPoint: .leading, endPoint: .trailing))
                .frame(height: 1)
        }
        .padding(.horizontal, 30)
    }
}

/// The parchment card: aged paper with darker edges and fibres, a wooden edge with a gilt line, gilt corners, a band in
/// the colour of its tile at the top, and a candle glow on the board beneath it.
private struct ParchmentCard: View {
    let accent: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ZStack {
            // The candle glow beneath the card.
            Ellipse()
                .fill(RadialGradient(colors: [Theme.emberHot.opacity(0.45), .clear], center: .center, startRadius: 0,
                                     endRadius: 260))
                .scaleEffect(x: 1.25, y: 0.5)
                .offset(y: 150)
                .blur(radius: 18)
                .allowsHitTesting(false)
            shape.fill(Ink.wood)
                .shadow(color: .black.opacity(0.8), radius: 18, y: 10)
            Canvas { context, size in
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: 7, dy: 7)
                let paper = Path(roundedRect: rect, cornerRadius: 9)
                context.fill(paper, with: .linearGradient(Gradient(colors: [Ink.parchmentLight, Ink.parchment, Ink.parchmentDark]),
                                                          startPoint: CGPoint(x: rect.midX, y: rect.minY),
                                                          endPoint: CGPoint(x: rect.midX, y: rect.maxY)))
                context.clip(to: paper)
                // Fibres and spots of old paper, always the same.
                var seed: UInt64 = 0x5EED_CA2D
                func next() -> CGFloat {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
                }
                for _ in 0..<260 {
                    let x = rect.minX + next() * rect.width, y = rect.minY + next() * rect.height
                    let length = 4 + next() * 14, angle = next() * .pi
                    var fibre = Path()
                    fibre.move(to: CGPoint(x: x, y: y))
                    fibre.addLine(to: CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length))
                    context.stroke(fibre, with: .color(Ink.ink.opacity(0.04 + next() * 0.04)), lineWidth: 0.6)
                }
                for _ in 0..<26 {
                    let r = 2 + next() * 10
                    let spot = CGRect(x: rect.minX + next() * rect.width, y: rect.minY + next() * rect.height, width: r, height: r)
                    context.fill(Path(ellipseIn: spot), with: .color(Color(red: 0.55, green: 0.38, blue: 0.2).opacity(0.05)))
                }
                // Darker, burnt edges.
                context.fill(paper, with: .radialGradient(Gradient(colors: [.clear, .clear, Color(red: 0.45, green: 0.28, blue: 0.12).opacity(0.35)]),
                                                          center: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0,
                                                          endRadius: max(rect.width, rect.height) * 0.72))
                // The band in the colour of the tile.
                context.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 6)), with: .color(accent))
            }
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Ink.gilt, lineWidth: 1.2)
                .padding(11)
            GeometryReader { proxy in
                ForEach(0..<4, id: \.self) { corner in
                    Image(systemName: "seal.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Ink.gilt)
                        .position(x: corner % 2 == 0 ? 11 : proxy.size.width - 11, y: corner < 2 ? 11 : proxy.size.height - 11)
                }
            }
        }
    }
}
