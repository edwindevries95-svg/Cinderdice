import SwiftUI
import CinderCore
import CinderSession

/// The run screen (P2-4, F5-114): the HUD bar at the top, the square board with the panel of the current phase in its
/// middle, and the event log on the right, played by the EventPlayer (speed, skip). The fight keeps its buttons in the
/// panel and its lines in the log until the combat screen of P2-5. Holds no gameplay rules: what it shows comes from
/// `RunScreen`, every button is one legal action (UX-02).
struct RunView: View {
    let model: AppModel
    let session: GameSession
    @State private var showSettings = false

    var body: some View {
        let screen = session.screen
        VStack(spacing: 0) {
            hudBar(screen?.hud)
            HStack(spacing: 0) {
                Group {
                    if let screen {
                        BoardView(model: model, session: session, screen: screen)
                    } else {
                        Text(model.text(.startNoRun))
                            .foregroundStyle(Theme.ash)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(20)
                log
                    .frame(width: 330)
            }
        }
        .background(EmberBackground())
        .environment(\.colorScheme, .dark)
        .task {
            // Moves the player's time forward every frame while this screen is shown; stops when it disappears.
            await EventPlayerDriver(player: session.player, clock: ContinuousClock()).run()
        }
    }

    // MARK: HUD

    private func hudBar(_ hud: RunHUD?) -> some View {
        HStack(spacing: 22) {
            if let hud {
                stat("heart.fill", model.text(.hudHP), "\(hud.hp) / \(hud.maxHP)")
                stat("circle.hexagongrid.fill", model.text(.hudGold), "\(hud.gold)")
                stat("flask.fill", model.text(.hudPotions), "\(hud.potions) / \(hud.potionCapacity)")
                stat("seal.fill", model.text(.hudEngravingTokens), "\(hud.engravingTokens) / \(hud.engravingTokensMax)")
                stat("die.face.5.fill", model.text(.hudRow), "\(hud.rowDice) / \(hud.combatSlots)")
                Text(model.text(UILine(.hudFloor, ["floor": "\(hud.floor)", "floors": "\(hud.floors)"])))
                    .font(.system(size: 15, weight: .semibold, design: .serif))
                    .foregroundStyle(Theme.ember)
            }
            Spacer()
            Button(model.text(.runBackToCamp)) { model.screen = .camp }
                .buttonStyle(EmberButtonStyle())
                .controlSize(.small)
            Button {
                showSettings = true
            } label: {
                Label(model.text(.settings), systemImage: "gearshape.fill")
            }
            .buttonStyle(EmberButtonStyle())
            .controlSize(.small)
            .keyboardShortcut(",", modifiers: .command)
            .popover(isPresented: $showSettings, arrowEdge: .bottom) { SettingsPanel(model: model) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(
            LinearGradient(colors: [Color.black.opacity(0.85), Theme.coal.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.bronze.opacity(0.5)).frame(height: 1) }
        )
    }

    private func stat(_ symbol: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.ember)
            Text(value)
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.ash)
        }
        .help(label)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(label): \(value)"))
    }

    // MARK: Log

    private var log: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 10) {
            Text(model.text(.runLog))
                .font(.system(size: 18, weight: .bold, design: .serif))
                .foregroundStyle(Theme.ember)
            Picker(model.text(.runSpeed), selection: $model.speed) {
                Text(verbatim: "1×").tag(EventPlayer.Speed.x1)
                Text(verbatim: "2×").tag(EventPlayer.Speed.x2)
                Text(verbatim: "4×").tag(EventPlayer.Speed.x4)
                Text(model.text(.runSpeedInstant)).tag(EventPlayer.Speed.instant)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Button(model.text(.runSkip)) { session.player.skip() }
                .disabled(session.player.isIdle)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(session.player.log.suffix(300), id: \.sequence) { item in
                            Text(lines(item.event))
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.ash.opacity(0.8))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(item.sequence)
                        }
                        if let current = session.player.current {
                            Text(lines(current.event))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.ember)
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
            }
        }
        .padding(16)
        .background(
            Color.black.opacity(0.45)
                .overlay(alignment: .leading) { Rectangle().fill(Theme.bronze.opacity(0.4)).frame(width: 1) }
        )
    }

    private func lines(_ event: PlayedEvent) -> String {
        switch event {
        case .run(let event): return session.lines(for: event).map { session.text($0) }.joined(separator: " ")
        case .combat(let event): return session.text(SessionLines.line(for: event))
        }
    }
}
