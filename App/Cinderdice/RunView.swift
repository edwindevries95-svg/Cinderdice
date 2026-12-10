import SwiftUI
import CinderCore
import CinderSession

/// Temporary run screen (P2-3, until the board and HUD of P2-4): the legal actions as buttons, the event log played by
/// the EventPlayer, speed and skip, and "save again" after a failed save (S-4). A button exists only for an action in
/// `legalActions` (UX-02); the screen holds no gameplay rules.
struct RunView: View {
    let model: AppModel
    let session: GameSession
    @State private var showSettings = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            actions
                .frame(width: 420)
                .padding(20)
            Divider()
            log
                .padding(20)
        }
        .task {
            // Moves the player's time forward every frame while this screen is shown; stops when it disappears.
            await EventPlayerDriver(player: session.player, clock: ContinuousClock()).run()
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let run = session.run {
                Text(model.text(UILine(.runStatus, UIMessages.runInfo(run))))
                    .font(.headline)
            }
            if let problem = session.problem {
                Text(model.message(problem))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if session.needsSave {
                Button(model.text(.runRetrySave)) { session.retrySave() }
            }
            Text(model.text(.runActions))
                .font(.title3)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if session.legalActions.isEmpty {
                        Text(model.text(.runNoActions))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(session.legalActions.enumerated()), id: \.offset) { _, action in
                        Button(session.text(session.line(for: action))) { session.perform(action) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
            HStack {
                Button(model.text(.runBackToStart)) { model.screen = .start }
                Spacer()
                Button(model.text(.settings)) { showSettings = true }
                    .popover(isPresented: $showSettings, arrowEdge: .top) { settings }
            }
        }
    }

    /// Settings (F5-110): for now only the language of the game; the start screen stays English.
    private var settings: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 12) {
            Text(model.text(.settings))
                .font(.headline)
            Picker(model.text(.language), selection: $model.languageChoice) {
                Text(model.text(.languageNL)).tag(Language.nl)
                Text(model.text(.languageEN)).tag(Language.en)
            }
            .pickerStyle(.segmented)
            .frame(width: 300)
        }
        .padding(20)
    }

    private var log: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(model.text(.runLog))
                    .font(.title3)
                Spacer()
                Picker(model.text(.runSpeed), selection: $model.speed) {
                    Text(verbatim: "1×").tag(EventPlayer.Speed.x1)
                    Text(verbatim: "2×").tag(EventPlayer.Speed.x2)
                    Text(verbatim: "4×").tag(EventPlayer.Speed.x4)
                    Text(model.text(.runSpeedInstant)).tag(EventPlayer.Speed.instant)
                }
                .pickerStyle(.segmented)
                .frame(width: 360)
                Button(model.text(.runSkip)) { session.player.skip() }
                    .disabled(session.player.isIdle)
            }
            ScrollViewReader { proxy in
                List {
                    ForEach(session.player.log.suffix(300), id: \.sequence) { item in
                        Text(lines(item.event))
                            .id(item.sequence)
                    }
                    if let current = session.player.current {
                        Text(lines(current.event))
                            .bold()
                            .id(current.sequence)
                    }
                }
                .onChange(of: session.player.log.count) {
                    if let last = session.player.current?.sequence ?? session.player.log.last?.sequence {
                        proxy.scrollTo(last, anchor: .bottom)
                    }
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
