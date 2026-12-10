import Foundation
import CinderCore

/// What the app needs before it shows the start screen (P2-3, F5-109): the save folder, the language, the content and
/// a resumed session, and the seed and id of a new run. Kept here instead of in the app so it is tested on Linux and
/// macOS; the app only calls these functions.
public enum SessionSetup {
    /// The folder inside Application Support that holds `active_run.json` (TECH §9). In the sandboxed app Application
    /// Support lies in the app's container.
    public static let folderName = "Cinderdice"
    /// The app version written into every save envelope in P2 (T-7).
    public static let appVersion = "0.2.0"
    /// The `UserDefaults` key of the language the player chose (T-5).
    public static let languageKey = "cinderdice.language"

    public enum Failure: Error, Equatable, Sendable {
        /// The system has no Application Support folder for this user.
        case noApplicationSupport(String)
        /// The save folder could not be created, or a file is in its place.
        case folderUnavailable(String)
    }

    // MARK: Save folder

    /// The save folder below `base` (`<base>/Cinderdice`), created when it does not exist yet. Existing files in it are
    /// left alone.
    public static func saveDirectory(in base: URL, fileManager: FileManager = .default) throws -> URL {
        let folder = base.appendingPathComponent(folderName, isDirectory: true)
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: folder.path, isDirectory: &isDirectory) {
            guard isDirectory.boolValue else { throw Failure.folderUnavailable("\(folder.path) is a file") }
            return folder
        }
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw Failure.folderUnavailable("\(folder.path): \(error)")
        }
        return folder
    }

    /// The save folder in the user's Application Support (TECH §9), created when needed.
    public static func defaultSaveDirectory(fileManager: FileManager = .default) throws -> URL {
        let base: URL
        do {
            base = try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        } catch {
            throw Failure.noApplicationSupport("\(error)")
        }
        return try saveDirectory(in: base, fileManager: fileManager)
    }

    // MARK: Language

    /// The language of the system (T-6): Dutch when the first preferred language is Dutch (`nl`, `nl-NL`, `nl_BE` …),
    /// otherwise English.
    public static func systemLanguage(preferred: [String] = Locale.preferredLanguages) -> Language {
        guard let first = preferred.first else { return .en }
        let code = first.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init)
        return code == "nl" ? .nl : .en
    }

    /// The language the player chose earlier (T-5), or the system language when there is none or it is unknown.
    public static func language(defaults: UserDefaults, preferred: [String] = Locale.preferredLanguages) -> Language {
        if let stored = defaults.string(forKey: languageKey), let language = Language(rawValue: stored) {
            return language
        }
        return systemLanguage(preferred: preferred)
    }

    /// Remembers the player's language choice (T-5).
    public static func store(_ language: Language, in defaults: UserDefaults) {
        defaults.set(language.rawValue, forKey: languageKey)
    }

    // MARK: Content and session

    /// The content, the balance and the app texts of P2's profile. Heavy: the app loads them off the main actor.
    public struct Content: Sendable {
        public let database: ContentDatabase
        public let balance: BalanceConfig
        public let texts: SessionTexts
        public let diagnostics: [ContentDiagnostic]

        public static func load() throws -> Content {
            let loaded = try GameSession.loadContent()
            return Content(database: loaded.database, balance: loaded.balance, texts: try SessionTexts.bundled(),
                           diagnostics: loaded.diagnostics)
        }
    }

    /// A session on the save folder that has resumed the saved run if there is one. It never starts a run by itself
    /// (S-6); when the saved run cannot be loaded, `problem` says why and the file is left as it is (S-3).
    @MainActor
    public static func makeSession(content: Content, directory: URL, appVersion: String = SessionSetup.appVersion,
                                   language: Language, speed: EventPlayer.Speed = .x1) -> GameSession {
        let saves = SaveManager(directory: directory, appVersion: appVersion)
        let session = GameSession(database: content.database, balance: content.balance, saves: saves, texts: content.texts,
                                  player: EventPlayer(speed: speed), language: language)
        session.resume()
        return session
    }

    // MARK: New run

    /// The seed and id of a new run, from `generator`. The app passes the system generator (`newRun()`), tests a seeded
    /// one; the seed is the only entropy of a run and is saved in it (T2, D34).
    public static func newRun<G: RandomNumberGenerator>(using generator: inout G) -> (seed: RunSeed, runID: UUID) {
        let seed = RunSeed.random(using: &generator)
        var bytes = [UInt8](repeating: 0, count: 16)
        for half in 0..<2 {
            let word = generator.next()
            for i in 0..<8 { bytes[half * 8 + i] = UInt8(truncatingIfNeeded: word >> (UInt64(i) * 8)) }
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x40 // version 4 (random)
        bytes[8] = (bytes[8] & 0x3F) | 0x80 // RFC 4122 variant
        let id = UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                             bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
        return (seed, id)
    }

    /// The seed and id of a new run from the system's random source.
    public static func newRun() -> (seed: RunSeed, runID: UUID) {
        var generator = SystemRandomNumberGenerator()
        return newRun(using: &generator)
    }
}
