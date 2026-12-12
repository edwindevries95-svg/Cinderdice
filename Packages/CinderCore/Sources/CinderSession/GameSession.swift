import Foundation
import Observation
import CinderCore

/// What went wrong in the last request of the UI. The run is never changed by a problem, except `saveFailed`, where the
/// step is committed in memory and waits for `retrySave()` (F4-75, F5-107 S-4).
public enum SessionProblem: Error, Equatable, Sendable {
    /// There is no run to play.
    case noRun
    /// The action is not in `legalActions`; nothing changed.
    case illegalAction(GameAction)
    /// The engine refused the step (`contractViolated`); nothing changed.
    case contractViolated(String)
    /// The last save failed; `retrySave()` must succeed before the next action (S-4).
    case saveRequired
    /// The step was applied in memory but could not be saved; `retrySave()` saves it without applying it again.
    case saveFailed(String)
    /// The saved run could not be loaded (quarantine, `.bak` and P-1 as in `SaveManager`).
    case loadFailed(SaveManager.Error)
    /// The saved run or a new run is not valid for this content and balance.
    case invalidRun(String)
    /// A run exists; starting a new one needs an explicit confirmation (S-3).
    case runExists
    /// The save was written by a newer version; it is never overwritten (S-3, SV-05).
    case newerSave
    /// A new run could not be made.
    case newRunFailed(String)
}

/// The app's one way to the engine (TECH §2, §10; P2-2). It passes actions to the `RunManager`, saves after every step
/// through the existing `SaveManager`, and hands the events to the `EventPlayer`. It holds no gameplay rules: every
/// rule, every draw and every state change is the engine's (F5-107). It never performs an action by itself (S-6).
@MainActor @Observable
public final class GameSession {
    /// The file of the run in progress (TECH §9).
    public nonisolated static let saveName = "active_run.json"
    /// P2 plays profile `core` on Stage 1 (F5-107 S-5).
    public nonisolated static let profile: RulesetProfile = .core
    public nonisolated static let stage: ContentID = "stage.gravefields"

    public let database: ContentDatabase
    public let balance: BalanceConfig
    public let saves: SaveManager
    public let texts: SessionTexts
    public let player: EventPlayer
    public var language: Language

    /// The engine's state after the last step; `nil` without a run.
    public private(set) var run: RunState?
    /// The actions the UI may offer: the engine's legal actions, none without a run, none while a save is missing (S-4).
    public private(set) var legalActions: [GameAction] = []
    /// The problem of the last request, if any.
    public private(set) var problem: SessionProblem?
    /// The notes of the last load (migration, changed content hash …).
    public private(set) var loadNotes: [SaveManager.Note] = []
    /// True after `SaveFailed` until `retrySave()` succeeds.
    public private(set) var needsSave = false
    /// Where the last steps began, for the combat screen while their events play (P2-5); presentation only, never saved.
    public private(set) var stepMarks: [StepMark] = []

    @ObservationIgnored private var manager: RunManager?

    public init(database: ContentDatabase, balance: BalanceConfig, saves: SaveManager, texts: SessionTexts,
                player: EventPlayer, language: Language = .nl) {
        self.database = database; self.balance = balance; self.saves = saves; self.texts = texts
        self.player = player; self.language = language
    }

    /// Loads the content and the balance of P2's profile. Heavy: the app calls it off the main actor.
    public nonisolated static func loadContent(profile: RulesetProfile = GameSession.profile) throws
        -> (database: ContentDatabase, balance: BalanceConfig, diagnostics: [ContentDiagnostic]) {
        let loaded = try PackLoader.load(profile: profile)
        return (loaded.database, try BalanceConfig.load(profile: profile), loaded.diagnostics)
    }

    // MARK: Starting and resuming

    /// Loads the saved run and resumes it where it was saved; executes and draws nothing (F5-10). Returns false when
    /// there is no saved run or it cannot be loaded (`problem` says why).
    @discardableResult
    public func resume() -> Bool {
        problem = nil
        loadNotes = []
        do {
            guard let (resumed, notes) = try RunManager.resume(from: saves, name: Self.saveName, database: database,
                                                               balance: balance) else {
                clear()
                return false
            }
            manager = resumed
            stepMarks = []
            loadNotes = notes
            needsSave = false
            refresh()
            return true
        } catch let error as SaveManager.Error {
            clear()
            if case .newerSchema = error { problem = .newerSave } else { problem = .loadFailed(error) }
        } catch {
            clear()
            problem = .invalidRun("\(error)")
        }
        return false
    }

    /// Starts a new run on P2's stage and saves it. Executes no action: the first legal action is `beginRun` (S-6).
    /// A run that exists (in memory or on disk) is only replaced with `replacing: true`; a save of a newer version is
    /// never replaced (S-3).
    public func startNewRun(seed: RunSeed, runID: UUID, replacing: Bool = false) throws {
        problem = nil
        do {
            var exists = manager != nil
            if !exists {
                do {
                    exists = try saves.load(RunState.self, from: Self.saveName, database: database, balance: balance) != nil
                } catch SaveManager.Error.newerSchema {
                    throw SessionProblem.newerSave
                } catch {
                    exists = true // something is there, even if it cannot be read
                }
            }
            guard !exists || replacing else { throw SessionProblem.runExists }
            let fresh: RunState
            do {
                fresh = try RunFactory.newRun(runID: runID, seed: seed, ruleset: Ruleset(profile: database.profile), stage: Self.stage,
                                              meta: .empty, database: database, balance: balance)
            } catch {
                throw SessionProblem.newRunFailed("\(error)")
            }
            var created: RunManager
            do { created = try RunManager(run: fresh, database: database, balance: balance) } catch {
                throw SessionProblem.invalidRun("\(error)")
            }
            manager = created
            stepMarks = []
            loadNotes = []
            do {
                try created.persist(to: saves, as: Self.saveName)
                manager = created
                needsSave = false
            } catch let failed as RunManager.SaveFailed {
                needsSave = true
                problem = .saveFailed(failed.reason)
            }
            refresh()
            if let problem { throw problem }
        } catch let problem as SessionProblem {
            self.problem = problem
            throw problem
        }
    }

    // MARK: Playing

    /// Performs one action as one engine step and saves it (`apply(_:savingTo:)`). The events go to the player.
    public func perform(_ action: GameAction) {
        problem = nil
        guard var current = manager else { problem = .noRun; return }
        guard !needsSave else { problem = .saveRequired; return }
        guard legalActions.contains(action) else { problem = .illegalAction(action); return }
        let mark = StepMark(firstSequence: player.enqueuedCount, heroHP: current.run.hero.hp,
                            enemyHP: current.run.combat?.enemy.hp, round: current.run.combat?.round ?? 0)
        do {
            let events = try current.apply(action, savingTo: saves, as: Self.saveName)
            remember(mark)
            manager = current
            player.enqueue(events)
        } catch let failed as RunManager.SaveFailed {
            // The step is committed in memory (hasUnsavedState); it is shown once and saved by `retrySave()`.
            manager = current
            needsSave = true
            problem = .saveFailed(failed.reason)
            remember(mark)
            player.enqueue(failed.events)
        } catch RunManager.Error.illegalAction(let refused, _) {
            problem = .illegalAction(refused)
        } catch RunManager.Error.contractViolated(_, let reason) {
            problem = .contractViolated(reason)
        } catch {
            problem = .contractViolated("\(error)")
        }
        refresh()
    }

    /// Step 5.9 (F5-124 B-5): gives up the run (menu action, not a move): one step, saved, settled like a defeat.
    public func abandonRun() {
        problem = nil
        guard var current = manager else { problem = .noRun; return }
        guard !needsSave else { problem = .saveRequired; return }
        guard !current.run.isEnded else { return }
        let mark = StepMark(firstSequence: player.enqueuedCount, heroHP: current.run.hero.hp,
                            enemyHP: current.run.combat?.enemy.hp, round: current.run.combat?.round ?? 0)
        do {
            let events = try current.abandon(savingTo: saves, as: Self.saveName)
            remember(mark)
            manager = current
            player.skip()
            player.enqueue(events)
        } catch let failed as RunManager.SaveFailed {
            manager = current
            needsSave = true
            problem = .saveFailed(failed.reason)
            remember(mark)
            player.enqueue(failed.events)
        } catch {
            problem = .contractViolated("\(error)")
        }
        refresh()
    }

    /// Saves the committed run after `saveFailed`; never applies the step again.
    public func retrySave() {
        problem = nil
        guard var current = manager else { problem = .noRun; return }
        guard needsSave else { return }
        do {
            try current.persist(to: saves, as: Self.saveName)
            manager = current
            needsSave = false
        } catch let failed as RunManager.SaveFailed {
            problem = .saveFailed(failed.reason)
        } catch {
            problem = .saveFailed("\(error)")
        }
        refresh()
    }

    // MARK: Texts

    public func line(for action: GameAction) -> SessionLine { SessionLines.line(for: action) }

    /// One line per item the player plays for this event.
    public func lines(for event: RunEvent) -> [SessionLine] { [SessionLines.line(for: event)] }

    /// The text of a line in the session's language; a missing text shows its key.
    public func text(_ line: SessionLine) -> String { text(line, language) }

    public func text(_ line: SessionLine, _ language: Language) -> String {
        var result = texts.template(line.key, language) ?? line.key.rawValue
        for (name, value) in line.args {
            result = result.replacingOccurrences(of: "{\(name)}", with: render(value, language))
        }
        return result
    }

    func render(_ value: SessionValue, _ language: Language) -> String {
        switch value {
        case .int(let n): return "\(n)"
        case .ints(let values): return values.map { "\($0)" }.joined(separator: ", ")
        case .content(let id): return name(of: id, language)
        case .die(let iid):
            guard let die = run?.hero.dice.first(where: { $0.iid == iid }) else { return "#\(iid.rawValue)" }
            return name(of: die.defID, language)
        case .key(let key): return texts.template(key, language) ?? key.rawValue
        case .text(let s): return s
        }
    }

    func name(of id: ContentID, _ language: Language) -> String {
        guard let key = database[id]?.name, let text = database.text(key, language) else { return id.rawValue }
        return text
    }

    // MARK: State

    private func refresh() {
        run = manager?.run
        legalActions = needsSave ? [] : (manager?.legalActions() ?? [])
    }

    /// Keeps the marks of the last steps; older ones are never needed once their events have played.
    private func remember(_ mark: StepMark) {
        stepMarks.append(mark)
        if stepMarks.count > Self.keptMarks { stepMarks.removeFirst(stepMarks.count - Self.keptMarks) }
    }

    private static let keptMarks = 16

    private func clear() {
        stepMarks = []
        manager = nil
        needsSave = false
        refresh()
    }
}
