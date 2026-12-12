import SwiftUI
import CinderCore
import CinderSession

/// The run screen (P2-4, F5-114, F5-119): the HUD bar at the top, the table with the board and the dice tray in front
/// of it (`TableView`), the speed of the EventPlayer in the table's corner, and the side panel (effects, tile, log) on
/// the right: collapsed by default (⌘L). From 1 280 pt wide it sits beside the table, with a rail of tab icons when
/// collapsed; narrower, it opens over the table's right edge, so the board keeps its room. On a wide table the hero
/// and the goals of the run stand as wings on either side of it (`RunWings`, F5-122). Holds no
/// gameplay rules: what it shows comes from `RunScreen`, every button is one legal action (UX-02).
struct RunView: View {
    let model: AppModel
    let session: GameSession
    @State private var sidePanelOpen = false
    @State private var sideTab: SidePanel.Tab = .effects
    /// The tile under the pointer on the board, shared by the board and the panel's Tile tab.
    @State private var pointed: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The narrowest window where the side panel sits beside the table (F5-119); narrower it lies over it.
    static let sidePanelMinWidth: CGFloat = 1280
    static let sidePanelWidth: CGFloat = 310

    var body: some View {
        let screen = session.screen
        GeometryReader { proxy in
            let wide = proxy.size.width >= Self.sidePanelMinWidth
            let open = sidePanelOpen
            // The table's room without the side panel or its rail; the wings only stand beside a wide table (F5-122).
            let tableWidth = proxy.size.width - (wide ? (open ? Self.sidePanelWidth : 36) : 0)
            let wings = tableWidth >= RunWings.minTableWidth
            // The hero wing (stats and gear, always on screen; F5-122) stands from a narrower table than the goals.
            let heroWing = tableWidth >= RunWings.minTableWidthHero
            VStack(spacing: 0) {
                HUDBar(model: model, hud: screen?.hud, sidePanelAvailable: true, sidePanelOpen: $sidePanelOpen,
                       onAbandon: session.run.map { !$0.isEnded } == true ? { session.abandonRun() } : nil)
                    .zIndex(1)
                HStack(spacing: 0) {
                    // The goals on the left, the hero with stats and gear on the right, as in the user's concept
                    // (F5-123, 2026-12-12).
                    if wings, let screen {
                        GoalsWing(model: model, screen: screen, run: session.run, balance: session.balance)
                            .padding(.leading, 12)
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }
                    Group {
                        if let screen {
                            TableView(model: model, session: session, screen: screen, pointed: $pointed, equipmentInWing: heroWing)
                        } else {
                            Text(model.text(.startNoRun))
                                .foregroundStyle(Theme.ash)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        SpeedControl(model: model, session: session)
                            .padding(12)
                    }
                    .overlay(alignment: .trailing) {
                        if open && !wide {
                            SidePanel(model: model, session: session, screen: screen, pointed: pointed, tab: $sideTab)
                                .frame(width: Self.sidePanelWidth)
                                .shadow(color: .black.opacity(0.8), radius: 18, x: -6)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    if heroWing, let screen {
                        HeroWing(model: model, session: session, hud: screen.hud, run: session.run,
                                 equipment: screen.equipment ?? session.run.map {
                                     EquipmentView(run: $0, database: session.database, balance: session.balance)
                                 },
                                 lastRoll: lastRoll)
                            .padding(.trailing, 12)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                    if open && wide {
                        SidePanel(model: model, session: session, screen: screen, pointed: pointed, tab: $sideTab)
                            .frame(width: Self.sidePanelWidth)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    } else if wide {
                        rail
                    }
                }
                .background(TableBackground())
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: open)
        }
        .background(EmberBackground())
        .environment(\.colorScheme, .dark)
        .task {
            // Moves the player's time forward every frame while this screen is shown; stops when it disappears.
            await EventPlayerDriver(player: session.player, clock: ContinuousClock()).run()
        }
    }

    /// The total of the last movement roll, from the played events (the die in the concept's corner); nil before the first.
    private var lastRoll: Int? {
        let played = (session.player.current.map { [$0] } ?? []) + session.player.log.reversed()
        for item in played {
            if case .run(.movementRolled(let total)) = item.event { return total }
        }
        return nil
    }

    /// The collapsed side panel: a thin obsidian edge with one icon per tab; a click opens that tab.
    private var rail: some View {
        VStack(spacing: 14) {
            ForEach(SidePanel.Tab.allCases, id: \.self) { tab in
                Button {
                    sideTab = tab
                    sidePanelOpen = true
                } label: {
                    GlyphView(glyph: SidePanel.glyph(tab), color: Theme.gold, weight: 1.6)
                        .frame(width: 18, height: 18)
                        .padding(6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(model.text(SidePanel.title(tab)))
                .accessibilityLabel(Text(model.text(SidePanel.title(tab))))
            }
            Spacer()
        }
        .padding(.top, 16)
        .frame(width: 36)
        .frame(maxHeight: .infinity)
        .background(
            LinearGradient(colors: [Theme.anthracite, Theme.obsidian], startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .leading) { Rectangle().fill(Theme.goldDeep.opacity(0.6)).frame(width: 1) }
        )
    }
}
