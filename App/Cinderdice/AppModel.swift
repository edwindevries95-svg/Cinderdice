import Foundation
import Observation
import CinderCore
import CinderSession

/// The app's state above the session (P2-3, F5-109): loading, the screen and the language. Everything about the run goes
/// through `GameSession` (CinderSession); this type holds no gameplay rules.
@MainActor
@Observable
final class AppModel {
    enum Stage {
        case loading
        case failed(String)
        case ready(GameSession)
    }

    /// Start (title, knight, Enter) → camp (buildings, Continue, New run, Settings) → run (F5-111).
    /// `tabletop`: the RealityKit sandbox beside the game (F5-123).
    enum Screen { case start, camp, run, tabletop }

    enum NewRunResult { case started, needsConfirmation, refused }

    private(set) var stage: Stage = .loading
    var screen: Screen = .start
    private(set) var language: Language
    private let ui: UITexts?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.language = SessionSetup.language(defaults: defaults)
        self.ui = try? UITexts.bundled()
    }

    var session: GameSession? {
        if case .ready(let session) = stage { return session }
        return nil
    }

    /// Loads the content off the main actor, then makes the save folder and a session that resumes the saved run.
    func load() async {
        guard case .loading = stage else { return }
        do {
            let content = try await Task.detached(priority: .userInitiated) { try SessionSetup.Content.load() }.value
            let folder = try SessionSetup.defaultSaveDirectory()
            stage = .ready(SessionSetup.makeSession(content: content, directory: folder, language: language))
        } catch {
            stage = .failed("\(error)")
        }
    }

    /// The player's language choice; remembered in UserDefaults (T-5).
    func setLanguage(_ newLanguage: Language) {
        language = newLanguage
        SessionSetup.store(newLanguage, in: defaults)
        session?.language = newLanguage
    }

    /// Starts a new run with a seed from the system (T2). An existing run is only replaced with `replacing: true` (S-3).
    func newRun(replacing: Bool) -> NewRunResult {
        guard let session else { return .refused }
        let (seed, runID) = SessionSetup.newRun()
        do {
            try session.startNewRun(seed: seed, runID: runID, replacing: replacing)
            screen = .run
            return .started
        } catch SessionProblem.runExists {
            return .needsConfirmation
        } catch SessionProblem.saveFailed {
            // The run exists in memory and waits for "save again" on the run screen (S-4).
            screen = .run
            return .started
        } catch {
            return .refused // session.problem says why
        }
    }

    /// Two-way values for the pickers (via `@Bindable`), so no view needs a `Binding(get:set:)` closure.
    var languageChoice: Language {
        get { language }
        set { setLanguage(newValue) }
    }

    var speed: EventPlayer.Speed {
        get { session?.player.speed ?? .x1 }
        set { session?.player.setSpeed(newValue) }
    }

    // MARK: Texts

    /// The start screen is always in English (F5-110); the chosen language applies from the run screen on.
    static let startLanguage: Language = .en

    func text(_ key: UIKey, in language: Language? = nil) -> String { text(UILine(key), in: language) }

    func text(_ line: UILine, in language: Language? = nil) -> String {
        ui?.text(line, language ?? self.language) ?? line.key.rawValue
    }

    func message(_ problem: SessionProblem, in language: Language? = nil) -> String {
        text(UIMessages.line(for: problem), in: language)
    }
}
