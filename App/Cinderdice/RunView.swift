import SwiftUI
import CinderCore
import CinderSession

/// The run screen (P2-4, F5-114, F5-119): the HUD bar at the top, the table with the board and the dice tray in front
/// of it (`TableView`), the speed of the EventPlayer in the table's corner, and the side panel (effects, tile, log) on
/// the right: collapsed by default, available from 1 280 pt wide (⌘L), so the board keeps the leading role. Holds no
/// gameplay rules: what it shows comes from `RunScreen`, every button is one legal action (UX-02).
struct RunView: View {
    let model: AppModel
    let session: GameSession
    @State private var sidePanelOpen = false
    @State private var sideTab: SidePanel.Tab = .effects
    /// The tile under the pointer on the board, shared by the board and the panel's Tile tab.
    @State private var pointed: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The narrowest window that offers the side panel (F5-119).
    static let sidePanelMinWidth: CGFloat = 1280
    static let sidePanelWidth: CGFloat = 310

    var body: some View {
        let screen = session.screen
        GeometryReader { proxy in
            let available = proxy.size.width >= Self.sidePanelMinWidth
            let open = available && sidePanelOpen
            VStack(spacing: 0) {
                HUDBar(model: model, hud: screen?.hud, sidePanelAvailable: available, sidePanelOpen: $sidePanelOpen)
                    .zIndex(1)
                HStack(spacing: 0) {
                    Group {
                        if let screen {
                            TableView(model: model, session: session, screen: screen, pointed: $pointed)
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
                    if open {
                        SidePanel(model: model, session: session, screen: screen, pointed: pointed, tab: $sideTab)
                            .frame(width: Self.sidePanelWidth)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    } else if available {
                        rail
                    }
                }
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
