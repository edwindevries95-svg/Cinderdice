import SwiftUI
import CinderCore
import CinderSession

/// The side panel of the run (P2-4 §3, F5-119): a leather-and-obsidian column with three tabs. *Effects* lists the
/// blessings, the curses with the floors they still last and the hero's statuses; *Tile* explains the tile under the
/// pointer (else the landing of the previewed roll, else the hero's tile); *Log* is the event log. Collapsed by
/// default; it can be opened from 1 280 pt wide (⌘L). Read-only: names and descriptions come from the content.
struct SidePanel: View {
    enum Tab: Hashable, CaseIterable {
        case effects, tile, log
    }

    let model: AppModel
    let session: GameSession
    let screen: RunScreen?
    /// The tile under the pointer on the board, if any.
    let pointed: Int?
    @Binding var tab: Tab

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            tabs
            GoldRule()
            Group {
                switch tab {
                case .effects: effects
                case .tile: tile
                case .log: SideLog(session: session)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(16)
        .background(background)
    }

    // MARK: Tabs

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(Tab.allCases, id: \.self) { item in
                let selected = item == tab
                Button {
                    tab = item
                } label: {
                    HStack(spacing: 5) {
                        GlyphView(glyph: Self.glyph(item), color: selected ? Theme.goldHighlight : Theme.ashDim, weight: 1.6)
                            .frame(width: 14, height: 14)
                        Text(model.text(Self.title(item)))
                            .font(.system(size: 12, weight: .semibold, design: .serif).smallCaps())
                            .tracking(0.8)
                            .foregroundStyle(selected ? Theme.goldHighlight : Theme.ashDim)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Theme.anthracite)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Theme.gold.opacity(0.6), lineWidth: 0.8)
                                }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    static func glyph(_ tab: Tab) -> Glyph {
        switch tab {
        case .effects: return .candle
        case .tile: return .eye
        case .log: return .rune
        }
    }

    static func title(_ tab: Tab) -> UIKey {
        switch tab {
        case .effects: return .sideEffects
        case .tile: return .sideTile
        case .log: return .sideLog
        }
    }

    // MARK: Effects

    @ViewBuilder
    private var effects: some View {
        if let effects = screen?.effects, !effects.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !effects.blessings.isEmpty {
                        section(.sideBlessings) {
                            ForEach(Array(effects.blessings.enumerated()), id: \.offset) { _, id in
                                entry(glyph: .candle, color: Theme.goldHighlight, name: session.contentName(id),
                                      detail: session.contentDescription(id), badge: nil)
                            }
                        }
                    }
                    if !effects.curses.isEmpty {
                        section(.sideCurses) {
                            ForEach(Array(effects.curses.enumerated()), id: \.offset) { _, curse in
                                entry(glyph: .chain, color: Theme.violet, name: session.contentName(curse.modifier),
                                      detail: session.contentDescription(curse.modifier),
                                      badge: model.text(UILine(.sideFloorsLeft, ["floors": "\(curse.floorsLeft)"])))
                            }
                        }
                    }
                    if !effects.statuses.isEmpty {
                        section(.sideStatuses) {
                            ForEach(Array(effects.statuses.enumerated()), id: \.offset) { _, status in
                                let style = StatusStyle(status.status)
                                entry(glyph: style.glyph, color: style.color, name: style.name(model),
                                      detail: nil, badge: model.text(UILine(.sideStacks, ["stacks": "\(status.stacks)"])))
                            }
                        }
                    }
                }
            }
        } else {
            Text(model.text(.sideNoEffects))
                .font(.system(size: 12, design: .serif))
                .foregroundStyle(Theme.ashDim)
        }
    }

    private func section<Content: View>(_ title: UIKey, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            EngravedTitle(text: model.text(title), size: 13)
            content()
        }
    }

    private func entry(glyph: Glyph, color: Color, name: String, detail: String?, badge: String?) -> some View {
        HStack(alignment: .top, spacing: 9) {
            GlyphView(glyph: glyph, color: color)
                .frame(width: 18, height: 18)
                .padding(5)
                .background(Circle().fill(Theme.obsidian).overlay(Circle().strokeBorder(color.opacity(0.5), lineWidth: 0.8)))
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name)
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .foregroundStyle(Theme.ash)
                    Spacer(minLength: 4)
                    if let badge {
                        Text(badge)
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(color)
                    }
                }
                if let detail {
                    Text(detail)
                        .font(.system(size: 11, design: .serif))
                        .foregroundStyle(Theme.ashDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Tile

    @ViewBuilder
    private var tile: some View {
        let tiles = screen?.tiles ?? []
        let index = pointed ?? screen?.panel.preview?.landing ?? tiles.first(where: \.isHero)?.index
        if let index, let tile = tiles.first(where: { $0.index == index }) {
            let family = TileArt.family(tile.content)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    GlyphView(glyph: TileArt.glyph(tile.content), color: family.color, weight: 1.9)
                        .frame(width: 30, height: 30)
                        .padding(8)
                        .background(Circle().fill(Theme.stone)
                            .overlay(Circle().strokeBorder(family.color.opacity(0.7), lineWidth: 1)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.contentName(tile.content))
                            .font(.system(size: 16, weight: .semibold, design: .serif).smallCaps())
                            .foregroundStyle(family.color)
                        Text(verbatim: "\(tile.index + 1) / \(tiles.count)")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(Theme.ashDim)
                    }
                }
                if let description = session.contentDescription(tile.content) {
                    Text(description)
                        .font(.system(size: 12, design: .serif))
                        .foregroundStyle(Theme.ash)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            Text(model.text(.sideNoTile))
                .font(.system(size: 12, design: .serif))
                .foregroundStyle(Theme.ashDim)
        }
    }

    // MARK: Look

    private var background: some View {
        ZStack {
            LinearGradient(colors: [Theme.anthracite, Theme.obsidian], startPoint: .top, endPoint: .bottom)
            StoneGrain(opacity: 0.04)
        }
        .overlay(alignment: .leading) {
            // The leather edge with its stitches, towards the table.
            ZStack {
                Rectangle().fill(LinearGradient(colors: [Theme.leatherDark, Theme.leather], startPoint: .leading,
                                                endPoint: .trailing))
                Rectangle()
                    .stroke(Theme.brass.opacity(0.55), style: StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
                    .padding(.vertical, -1)
                    .frame(width: 1)
            }
            .frame(width: 6)
        }
    }
}

/// The log of the run inside the side panel: the played events, the current one in ember.
private struct SideLog: View {
    let session: GameSession

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(session.player.log.suffix(300), id: \.sequence) { item in
                        Text(lines(item.event))
                            .font(.system(size: 12, design: .serif))
                            .foregroundStyle(Theme.ash.opacity(0.8))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(item.sequence)
                    }
                    if let current = session.player.current {
                        Text(lines(current.event))
                            .font(.system(size: 12, weight: .semibold, design: .serif))
                            .foregroundStyle(Theme.goldHighlight)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(current.sequence)
                    }
                }
            }
            .onChange(of: session.player.log.count) {
                if let last = session.player.current?.sequence ?? session.player.log.last?.sequence {
                    proxy.scrollTo(last, anchor: .bottom)
                }
            }
            .onAppear {
                if let last = session.player.current?.sequence ?? session.player.log.last?.sequence {
                    proxy.scrollTo(last, anchor: .bottom)
                }
            }
        }
    }

    private func lines(_ event: PlayedEvent) -> String {
        switch event {
        case .run(let event): return session.lines(for: event).map { session.text($0) }.joined(separator: " ")
        case .combat(let event): return session.text(SessionLines.line(for: event))
        }
    }
}

/// The look of a status (P2-5 §4): its glyph, colour and name. Unknown statuses (an expansion's) keep their id.
struct StatusStyle {
    let id: String

    init(_ id: String) { self.id = id }

    var glyph: Glyph {
        switch id {
        case "scorch": return .flame
        case "curse_slow": return .chain
        default: return .rune
        }
    }

    var color: Color {
        switch id {
        case "scorch": return Theme.emberHot
        case "curse_slow": return Theme.violet
        default: return Theme.ash
        }
    }

    @MainActor
    func name(_ model: AppModel) -> String {
        switch id {
        case "scorch": return model.text(.statusScorch)
        case "curse_slow": return model.text(.statusCurseSlow)
        default: return id
        }
    }
}

/// The speed of the event player and Skip, small in the corner of the table (P2-4 §3).
struct SpeedControl: View {
    let model: AppModel
    let session: GameSession

    var body: some View {
        HStack(spacing: 8) {
            // One button cycles 1× → 2× → 4× → Instant → 1× (user 2026-12-14).
            Button { model.speed = Self.next(after: model.speed) } label: {
                Text(label(model.speed))
                    .monospacedDigit()
                    .frame(minWidth: 52)
            }
            .buttonStyle(EmberButtonStyle())
            .controlSize(.small)
            .help(model.text(.runSpeed))
            .accessibilityLabel(model.text(.runSpeed))
            .accessibilityValue(label(model.speed))
            Button(model.text(.runSkip)) { session.player.skip() }
                .buttonStyle(EmberButtonStyle())
                .controlSize(.small)
                .disabled(session.player.isIdle)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(ObsidianPanel(cornerRadius: 9, inset: false).opacity(0.92))
    }

    /// The speed after `speed` in the cycle 1× → 2× → 4× → Instant, and back to 1× after Instant.
    static func next(after speed: EventPlayer.Speed) -> EventPlayer.Speed {
        let all = EventPlayer.Speed.allCases
        let i = all.firstIndex(of: speed) ?? 0
        return all[(i + 1) % all.count]
    }

    private func label(_ speed: EventPlayer.Speed) -> String {
        switch speed {
        case .x1: return "1×"
        case .x2: return "2×"
        case .x4: return "4×"
        case .instant: return model.text(.runSpeedInstant)
        }
    }
}
