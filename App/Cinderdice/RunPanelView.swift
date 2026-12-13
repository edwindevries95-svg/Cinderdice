import SwiftUI
import CinderCore
import CinderSession

/// The card on the board (P2-4, F5-114; scenes F5-119): a scene of its own per kind of moment (`SceneKind`): the
/// Smous's awning, the Night Market's lanterns, the cracked or radiant tablet of Onheil and Voorteken, the candles of
/// the shrine, the open chest of a reward, anvil and crucible, the green table of Eenentwintig; obsidian and gold with
/// the scene's vignette at the top and its light on the board beneath. It
/// shows the title of the phase, what it is about, the offers, the dice with their operations, Eenentwintig, the
/// options of an event (one that cannot be taken now is greyed out) and the remaining actions. Every button performs
/// one action of `legalActions()` (UX-02); an offer that cannot be taken shows no button. Holds no rules.
struct RunPanelView: View {
    let model: AppModel
    let session: GameSession
    let panel: RunPanel
    /// Step 5.9: the overview of an ended run (GAME_DESIGN §9.2–§9.3); nil while the run goes on.
    var summary: RunSummary? = nil

    /// The card is as tall as its content, so everything can be read without scrolling: first in its full layout,
    /// then compact (smaller header, offers in two columns), and only when even that does not fit, scrolling.
    var body: some View {
        ViewThatFits(in: .vertical) {
            card(compact: false, scrolls: false)
            card(compact: true, scrolls: false)
            card(compact: true, scrolls: true)
        }
        .environment(\.colorScheme, .dark)
    }

    private var scene: SceneKind { SceneKind.of(panel.kind, tile: tile) }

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
        .background(SceneBackdrop(scene: scene, accent: accent))
    }

    private func content(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            if let preview = panel.preview { previewSection(preview) }
            if let info = panel.twentyOne { twentyOneSection(info) }
            if !compact && (2...3).contains(panel.offers.count) {
                // Two or three offers stand as upright cards side by side (F5-122); compact, they fall back to rows.
                offerCards
            } else if !panel.offers.isEmpty {
                offersSection(columns: compact && panel.offers.count > 2 ? 2 : 1)
            }
            if !panel.eventOptions.isEmpty { eventOptionsSection }
            if !panel.dice.isEmpty { diceSection }
            if let summary { summarySection(summary) }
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
            SceneVignette(scene: scene, glyph: tile.map(TileArt.glyph) ?? .seal, accent: accent, size: compact ? 44 : 66)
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
            GoldRule()
                .padding(.horizontal, 30)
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
                        .buttonStyle(CardButtonStyle(prominent: true, engraved: scene.light))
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
                ForEach(Array(preview.dice.enumerated()), id: \.offset) { index, value in
                    DieView(kind: preview.diceIDs.indices.contains(index) ? preview.diceIDs[index] : nil, value: value)
                        .frame(width: 38, height: 38)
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
                HStack(spacing: 8) {
                    // The bet as a small stack of chips.
                    ZStack {
                        ForEach(0..<3, id: \.self) { k in
                            Ellipse().fill(k % 2 == 0 ? Theme.crimson : Theme.goldHighlight)
                                .overlay(Ellipse().strokeBorder(Color.black.opacity(0.5), lineWidth: 0.6))
                                .frame(width: 22, height: 8)
                                .offset(y: CGFloat(-4 * k))
                        }
                    }
                    .frame(width: 24, height: 20)
                    Text(model.text(UILine(.twentyOneBet, ["gold": "\(bet)"])))
                        .foregroundStyle(Ink.ink)
                }
            }
            if !info.draws.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(info.draws.enumerated()), id: \.offset) { _, value in
                        DieView(kind: nil, value: value)
                            .frame(width: 38, height: 38)
                    }
                }
            }
            if let target = info.target {
                Text(model.text(UILine(.twentyOneTotal, ["total": "\(info.total)", "target": "\(target)"])))
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .foregroundStyle(Ink.ember)
            }
        }
    }

    /// The offers as rows; compact, side by side in as many columns as fit at 260 pt each, so a row is never squeezed
    /// so narrow that its text breaks word by word (F5-122, user 2026-12-10).
    private func offersSection(columns: Int) -> some View {
        let grid = columns > 1 ? [GridItem(.adaptive(minimum: 260), spacing: 8, alignment: .top)]
                               : [GridItem(.flexible(), alignment: .top)]
        return LazyVGrid(columns: grid, alignment: .leading, spacing: 8) {
            ForEach(panel.offers) { offer in offerRow(offer) }
        }
    }

    /// How an offered gear piece compares with what the hero wears in its slot; nil for anything else.
    private func comparison(of item: PanelOffer.Item) -> GearComparison? {
        guard case .gear(let gear) = item else { return nil }
        return GearComparison(offer: gear, run: session.run, database: session.database, balance: session.balance)
    }

    /// The offers as upright cards (F5-122, after the user's concept image): the item in a medallion at the top, its
    /// name and what it does, and at the foot its price and its button. Same texts and actions as the rows.
    private var offerCards: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(panel.offers) { offer in
                let tint = offerTint(offer.item)
                OfferCardFrame(tint: tint, sold: offer.sold) {
                    VStack(spacing: 8) {
                        offerIcon(offer.item, tint: tint)
                            .scaleEffect(1.35)
                            .frame(height: 50)
                            .opacity(offer.sold ? 0.4 : 1)
                        Text(name(of: offer.item))
                            .font(.system(size: 14, weight: .semibold, design: .serif))
                            .foregroundStyle(offer.sold ? Ink.ink.opacity(0.4) : tint)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        if let detail = detail(of: offer.item) {
                            Text(detail)
                                .font(.system(size: 11))
                                .foregroundStyle(Ink.ink.opacity(0.78))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !offer.sold, let comparison = comparison(of: offer.item) {
                            GearComparisonBadge(model: model, comparison: comparison)
                        }
                        Spacer(minLength: 4)
                        if offer.sold {
                            Text(model.text(.panelSold))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Ink.ink.opacity(0.5))
                        } else if let price = offer.price {
                            priceTag(price, affordable: offer.action != nil)
                        }
                        if let action = offer.action {
                            actionButton(action, prominent: true)
                        }
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// One offer in the scene's own form: a tag hanging from the Smous's awning or the Night Market's string, a candle
    /// in the shrine, loot from the chest (gear in its rarity's colour); the price on a brass tag.
    private func offerRow(_ offer: PanelOffer) -> some View {
        let tint = offerTint(offer.item)
        let hangs = scene == .shop || scene == .nightMarket
        // The name and what it does get the row's whole width; the price and the button stand on a line of their own
        // beneath them, so the text never breaks word by word beside a wide button (F5-122, user 2026-12-10).
        return HStack(alignment: .top, spacing: 10) {
            offerIcon(offer.item, tint: tint)
                .opacity(offer.sold ? 0.4 : 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(name(of: offer.item))
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(offer.sold ? Ink.ink.opacity(0.4) : tint)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = detail(of: offer.item) {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(Ink.ink.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !offer.sold, let comparison = comparison(of: offer.item) {
                    GearComparisonBadge(model: model, comparison: comparison)
                }
                HStack(spacing: 8) {
                    if offer.sold {
                        Text(model.text(.panelSold))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Ink.ink.opacity(0.5))
                    } else if let price = offer.price {
                        priceTag(price, affordable: offer.action != nil)
                    }
                    Spacer(minLength: 0)
                    if let action = offer.action {
                        actionButton(action, prominent: true)
                            .fixedSize()
                    }
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.38)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(tint.opacity(offer.sold ? 0.2 : 0.45), lineWidth: 1))
        .overlay(alignment: .top) {
            if hangs {
                // The hook and cord it hangs from.
                VStack(spacing: 0) {
                    Rectangle().fill(Theme.brass.opacity(0.7)).frame(width: 1, height: 6)
                    Circle().strokeBorder(Theme.brass, lineWidth: 1.2).frame(width: 7, height: 7)
                }
                .offset(y: -9)
            }
        }
        .padding(.top, hangs ? 4 : 0)
    }

    private func offerTint(_ item: PanelOffer.Item) -> Color {
        switch item {
        case .gear(let gear): return EquipmentBar.color(of: gear.rarity)
        case .blessing: return scene.light
        default: return Ink.ember
        }
    }

    @ViewBuilder
    private func offerIcon(_ item: PanelOffer.Item, tint: Color) -> some View {
        switch item {
        case .die(let id):
            DieView(kind: id, value: nil)
                .frame(width: 32, height: 32)
        case .blessing:
            GlyphView(glyph: .candle, color: tint, weight: 1.9)
                .frame(width: 22, height: 22)
                .padding(5)
                .background(Circle().fill(Theme.obsidian))
                .shadow(color: tint.opacity(0.8), radius: 6)
        case .gear(let gear):
            GlyphView(glyph: Self.slotGlyph(of: gear.defID), color: tint, weight: 1.9)
                .frame(width: 22, height: 22)
                .padding(5)
                .background(Circle().fill(Theme.obsidian).overlay(Circle().strokeBorder(tint.opacity(0.7), lineWidth: 1)))
        case .potion:
            GlyphView(glyph: .flask, color: Theme.heal, weight: 1.9)
                .frame(width: 22, height: 22)
                .padding(5)
        case .reroll:
            GlyphView(glyph: .wheel, color: Theme.gold, weight: 1.9)
                .frame(width: 22, height: 22)
                .padding(5)
        }
    }

    /// The slot glyph of a gear piece, read from its id ("gear.<slot>.<name>"); art only, never a rule.
    static func slotGlyph(of id: ContentID) -> Glyph {
        let parts = id.rawValue.split(separator: ".")
        switch parts.count > 1 ? String(parts[1]) : "" {
        case "weapon": return .weapon
        case "shield": return .shield
        case "gloves": return .glove
        case "boots": return .boot
        default: return .seal
        }
    }

    /// The price on a small brass tag with a coin.
    private func priceTag(_ price: Int, affordable: Bool) -> some View {
        HStack(spacing: 4) {
            GlyphView(glyph: .coin, color: affordable ? Theme.goldHighlight : Theme.ashDim, weight: 1.8)
                .frame(width: 13, height: 13)
            Text(model.text(UILine(.panelPrice, ["gold": "\(price)"])))
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(affordable ? Theme.goldHighlight : Theme.ashDim)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Theme.leatherDark))
        .overlay(Capsule().strokeBorder(Theme.brass.opacity(affordable ? 0.8 : 0.35), lineWidth: 1))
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
                                DieView(kind: die.content, value: face.value)
                                    .frame(width: 26, height: 26)
                                    .overlay {
                                        // A special face is ringed in gold.
                                        if face.special != nil {
                                            RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.goldHighlight, lineWidth: 1.5)
                                        }
                                    }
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

    /// The run overview: how far the hero came, what the run did, what it settled and its score.
    private func summarySection(_ summary: RunSummary) -> some View {
        VStack(spacing: 6) {
            Text(model.text(UILine(.summaryScore, ["score": "\(summary.score)"])))
                .font(.system(size: 26, weight: .bold, design: .serif))
                .foregroundStyle(summary.won ? Theme.goldGradient : LinearGradient(colors: [Ink.ink], startPoint: .top, endPoint: .bottom))
            Text(model.text(UILine(.summaryEmbers, ["embers": "\(summary.embers)", "shards": "\(summary.shards)"])))
                .font(.system(size: 14, weight: .semibold, design: .serif))
                .foregroundStyle(Ink.ember)
            Divider().overlay(Ink.gilt.opacity(0.4))
            ForEach([
                model.text(UILine(.summaryFloors, ["floor": "\(summary.floor)", "cleared": "\(summary.floorsCleared)"])),
                model.text(UILine(.summaryKills, ["count": "\(summary.combatsWon)"])),
                model.text(UILine(.summaryGold, ["gold": "\(summary.goldEarned)"])),
                model.text(UILine(.summaryStrike, ["value": "\(summary.highestStrike)"])),
            ], id: \.self) { line in
                Text(line)
                    .font(.system(size: 13, design: .serif))
                    .foregroundStyle(Ink.ink.opacity(0.9))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(Ink.parchmentDark.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.gilt.opacity(0.5), lineWidth: 1))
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
            if panel.allActions.isEmpty && (panel.kind == .defeat || panel.kind == .victory) {
                // The run is over and the engine offers nothing more: the way back to the camp (F5-122, user
                // 2026-12-10). Navigation only, no game action.
                Button(model.text(.runBackToCamp)) { model.screen = .camp }
                    .buttonStyle(CardButtonStyle(prominent: true))
                    .controlSize(.small)
                    .keyboardShortcut(.defaultAction)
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
            // Everything the piece adds itself (F5-148): its lines, its base's effects and its archetype.
            let stack = StatModifierStack(database: session.database, balance: session.balance)
            let ruleset = session.run?.ruleset ?? .core
            let stats = EquipmentView.PieceStat.of(gear, ruleset: ruleset, stack: stack).map { stat in
                "\(model.text(stat.stat.label)) \(stat.valueText)"
            }
            return ([gear.rarity.rawValue] + stats).joined(separator: " · ")
        case .potion, .reroll: return nil
        }
    }
}

/// The colours of the card's text and lines on its dark scene (F5-119; was ink on parchment): light parchment text,
/// ember accents and gold lines, readable on obsidian.
enum Ink {
    static let ink = Color(red: 0xE8 / 255, green: 0xDE / 255, blue: 0xCB / 255)
    static let ember = Theme.ember
    static let crimson = Theme.warning
    static let gilt = Theme.gold
    static let parchmentLight = Theme.stoneLight
    static let parchmentDark = Theme.stone
}

/// A button on the card: gold with dark text when prominent, otherwise obsidian with a gold edge. `engraved` (an
/// event's options on Onheil's or Voorteken's tablet) draws a prominent button as a line cut into stone, lit in that
/// colour.
/// An upright offer card (F5-122): obsidian with a light of the item's colour from the top, a rim in that colour and a
/// thin brass inner line; it lifts a little and glows violet under the pointer.
private struct OfferCardFrame<Content: View>: View {
    let tint: Color
    let sold: Bool
    @ViewBuilder var content: Content
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        content
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)
            .background {
                shape.fill(LinearGradient(colors: [Theme.anthracite, Theme.obsidian], startPoint: .top, endPoint: .bottom))
                    .overlay { shape.fill(RadialGradient(colors: [tint.opacity(sold ? 0.04 : 0.18), .clear], center: .top,
                                                         startRadius: 0, endRadius: 140)) }
            }
            .overlay { shape.strokeBorder(tint.opacity(sold ? 0.2 : (hovering ? 0.95 : 0.6)), lineWidth: 1.2) }
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Theme.brass.opacity(0.3), lineWidth: 0.7)
                    .padding(4)
            }
            .shadow(color: Theme.violet.opacity(hovering && !sold ? 0.7 : 0), radius: 12)
            .shadow(color: .black.opacity(0.6), radius: 6, y: 4)
            .offset(y: hovering && !sold && !reduceMotion ? -4 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: hovering)
            .onHover { hovering = $0 }
    }
}

struct CardButtonStyle: ButtonStyle {
    var prominent = false
    var engraved: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        CardButton(configuration: configuration, prominent: prominent, engraved: engraved)
    }

    private struct CardButton: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        let engraved: Color?
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            let carved = prominent ? engraved : nil
            configuration.label
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .multilineTextAlignment(.center)
                .foregroundStyle(carved ?? (prominent ? Color(red: 0x1A / 255, green: 0x10 / 255, blue: 0x06 / 255) : Ink.ink))
                .shadow(color: carved?.opacity(0.6) ?? .clear, radius: 4)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background {
                    if let carved {
                        shape.fill(Color.black.opacity(hovering ? 0.35 : 0.5))
                            .overlay { shape.strokeBorder(carved.opacity(hovering ? 0.9 : 0.55), lineWidth: 1) }
                    } else if prominent {
                        shape.fill(LinearGradient(colors: [Theme.goldHighlight, Theme.gold, Theme.goldDeep], startPoint: .top,
                                                  endPoint: .bottom))
                            .brightness(hovering ? 0.06 : 0)
                    } else {
                        shape.fill(Theme.obsidian.opacity(0.85))
                            .overlay { shape.strokeBorder(Theme.gold.opacity(hovering ? 0.9 : 0.55), lineWidth: 1) }
                    }
                }
                .overlay {
                    // A faint light along the top edge, as on a lacquered seal.
                    shape.inset(by: 1.5).trim(from: 0, to: 0.5).stroke(Color.white.opacity(prominent && carved == nil ? 0.3 : 0),
                                                                       lineWidth: 1)
                }
                .shadow(color: .black.opacity(isEnabled ? 0.45 : 0), radius: 3, y: 2)
                .shadow(color: Theme.violet.opacity(isEnabled && hovering ? 0.65 : 0), radius: 8)
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .contentShape(shape)
                .onHover { hovering = $0 }
        }
    }
}
