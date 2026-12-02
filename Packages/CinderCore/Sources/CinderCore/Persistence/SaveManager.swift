import Foundation

/// Reads and writes save files in one directory (TECH §9). The directory and the clock are injected, so tests run
/// in a temporary folder with a fixed time; the app passes Application Support and the system clock.
public struct SaveManager: Sendable {
    public let directory: URL
    public let appVersion: String
    public let migrations: MigrationRegistry
    let clock: @Sendable () -> Date
    /// Test hook for SV-04: called after each write step; throwing simulates a crash at that point.
    var faultInjection: (@Sendable (WriteStep) throws -> Void)?

    public enum WriteStep: Sendable, Equatable { case wroteTemporary, movedPreviousToBackup, movedTemporaryToPrimary }

    public init(directory: URL, appVersion: String, migrations: MigrationRegistry = .production,
                clock: @escaping @Sendable () -> Date = { Date() }) {
        self.directory = directory; self.appVersion = appVersion; self.migrations = migrations; self.clock = clock
    }

    // MARK: Errors and results

    public enum Error: Swift.Error, Equatable, CustomStringConvertible {
        /// SV-05: the file was written by a newer app. It is neither loaded nor overwritten.
        case newerSchema(file: String, found: Int, supported: Int)
        /// SV-03: primary and backup are unusable; both were moved to `corrupt/`.
        case unreadable(file: String, reasons: [String], quarantined: [String])
        case wrongKind(file: String, expected: SaveKind, found: SaveKind)

        public var description: String {
            switch self {
            case .newerSchema(let f, let found, let supported):
                return "\(f) has schema v\(found); this version supports up to v\(supported). Not loaded, not overwritten."
            case .unreadable(let f, let reasons, let q):
                return "\(f) could not be loaded (\(reasons.joined(separator: "; "))); quarantined: \(q.joined(separator: ", "))"
            case .wrongKind(let f, let e, let found): return "\(f) holds a \(found) save, expected \(e)"
            }
        }
    }

    /// Everything worth logging or showing about a load (SV-02, SV-07).
    public enum Note: Equatable, Sendable, CustomStringConvertible {
        case loadedFromBackup(reason: String)
        case quarantined(file: String, reason: String)
        case migrated(from: Int, to: Int)
        case contentHashChanged(saved: String, current: String)
        case remappedID(old: ContentID, new: ContentID)
        case unknownID(ContentID)

        public var description: String {
            switch self {
            case .loadedFromBackup(let r): return "loaded the backup because the primary file failed: \(r)"
            case .quarantined(let f, let r): return "moved \(f) to quarantine: \(r)"
            case .migrated(let a, let b): return "migrated schema v\(a) → v\(b)"
            case .contentHashChanged(let a, let b): return "content changed since saving (\(a.prefix(8)) → \(b.prefix(8)))"
            case .remappedID(let o, let n): return "deprecated ID \(o) → \(n)"
            case .unknownID(let id): return "unknown content ID \(id) (kept as is)"
            }
        }
    }

    public struct Loaded<D: SaveDocument>: Sendable where D: Sendable {
        public enum Source: Sendable, Equatable { case primary, backup }
        public let document: D
        public let source: Source
        public let envelope: SaveEnvelope
        public let notes: [Note]
    }

    // MARK: Paths

    public func url(_ name: String) -> URL { directory.appendingPathComponent(name) }
    func backupURL(_ name: String) -> URL { directory.appendingPathComponent(name + ".bak") }
    func temporaryURL(_ name: String) -> URL { directory.appendingPathComponent(name + ".tmp") }
    public var quarantineDirectory: URL { directory.appendingPathComponent("corrupt") }

    public static func timestamp(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: date)
    }

    // MARK: Save

    /// Atomic save (SV-04): write `.tmp`, move the previous valid file to `.bak`, move `.tmp` into place.
    /// After a crash at any step either the primary or the backup holds a complete, valid save.
    public func save<D: SaveDocument>(_ document: D, as name: String) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let primary = url(name), backup = backupURL(name), tmp = temporaryURL(name)

        var previousIsValid = false
        if let data = fm.contents(atPath: primary.path) {
            if let old = try? SaveEnvelope.parse(data) {
                if old.kind == D.saveKind && old.schemaVersion > D.currentSchemaVersion {
                    throw Error.newerSchema(file: name, found: old.schemaVersion, supported: D.currentSchemaVersion)
                }
                previousIsValid = true
            } else if !data.isEmpty {
                _ = try quarantine(primary, name: name)
            }
        }
        if !previousIsValid, let data = fm.contents(atPath: backup.path), let old = try? SaveEnvelope.parse(data),
           old.kind == D.saveKind, old.schemaVersion > D.currentSchemaVersion {
            throw Error.newerSchema(file: name + ".bak", found: old.schemaVersion, supported: D.currentSchemaVersion)
        }

        let envelope = SaveEnvelope(kind: D.saveKind, schemaVersion: D.currentSchemaVersion, appVersion: appVersion,
                                    contentHash: document.envelopeContentHash, savedAt: Self.timestamp(clock()),
                                    payload: try JSONValue.encode(document))
        try? fm.removeItem(at: tmp)
        try envelope.data.write(to: tmp)
        try faultInjection?(.wroteTemporary)
        if previousIsValid {
            try? fm.removeItem(at: backup)
            try fm.moveItem(at: primary, to: backup)
            try faultInjection?(.movedPreviousToBackup)
        } else {
            try? fm.removeItem(at: primary)
        }
        try fm.moveItem(at: tmp, to: primary)
        try faultInjection?(.movedTemporaryToPrimary)
    }

    // MARK: Load

    /// Loads `name`. Returns nil when neither the file nor its backup exists (SV-08: the caller starts fresh).
    /// A broken primary falls back to `.bak` (SV-02); if both are broken, both are quarantined (SV-03).
    public func load<D: SaveDocument>(_ type: D.Type, from name: String, database: ContentDatabase? = nil) throws -> Loaded<D>? {
        let fm = FileManager.default
        let primary = url(name), backup = backupURL(name)
        var notes: [Note] = []
        var reasons: [String] = []
        var quarantined: [String] = []

        for (fileURL, source) in [(primary, Loaded<D>.Source.primary), (backup, .backup)] {
            guard let data = fm.contents(atPath: fileURL.path) else { continue }
            do {
                let (document, envelope, loadNotes) = try decode(D.self, data: data, file: fileURL.lastPathComponent, database: database)
                if source == .backup {
                    notes.append(.loadedFromBackup(reason: reasons.last ?? "\(name) is missing"))
                }
                return Loaded(document: document, source: source, envelope: envelope, notes: notes + loadNotes)
            } catch let error as Error {
                if case .newerSchema = error { throw error } // never fall back past a newer save, never quarantine it
                reasons.append("\(fileURL.lastPathComponent): \(error)")
                let q = try quarantine(fileURL, name: fileURL.lastPathComponent)
                quarantined.append(q); notes.append(.quarantined(file: fileURL.lastPathComponent, reason: "\(error)"))
            } catch {
                reasons.append("\(fileURL.lastPathComponent): \(error)")
                let q = try quarantine(fileURL, name: fileURL.lastPathComponent)
                quarantined.append(q); notes.append(.quarantined(file: fileURL.lastPathComponent, reason: "\(error)"))
            }
        }
        if reasons.isEmpty { return nil }
        throw Error.unreadable(file: name, reasons: reasons, quarantined: quarantined)
    }

    /// The full load pipeline on bytes (also used for fixtures).
    public func decode<D: SaveDocument>(_ type: D.Type, data: Data, file: String = "<data>",
                                        database: ContentDatabase? = nil) throws -> (D, SaveEnvelope, [Note]) {
        let envelope = try SaveEnvelope.parse(data)
        guard envelope.kind == D.saveKind else { throw Error.wrongKind(file: file, expected: D.saveKind, found: envelope.kind) }
        if envelope.schemaVersion > D.currentSchemaVersion {
            throw Error.newerSchema(file: file, found: envelope.schemaVersion, supported: D.currentSchemaVersion)
        }
        var notes: [Note] = []
        var payload = envelope.payload
        if envelope.schemaVersion < D.currentSchemaVersion {
            payload = try migrations.migrate(payload, kind: D.saveKind, from: envelope.schemaVersion, to: D.currentSchemaVersion)
            notes.append(.migrated(from: envelope.schemaVersion, to: D.currentSchemaVersion))
        }
        D.normalize(&payload)
        if let database {
            let (mapped, idNotes) = IDRemapper(database: database).remap(payload)
            payload = mapped; notes += idNotes
            if let saved = envelope.contentHash, saved != database.contentHash {
                notes.append(.contentHashChanged(saved: saved, current: database.contentHash))
            }
        }
        let document = try payload.decode(D.self)
        let violations = document.invariantViolations()
        guard violations.isEmpty else { throw InvariantError(violations: violations) }
        return (document, envelope, notes)
    }

    public struct InvariantError: Swift.Error, CustomStringConvertible {
        public let violations: [String]
        public var description: String { "invariants violated: \(violations.joined(separator: "; "))" }
    }

    /// Moves a file to `corrupt/<timestamp>-<name>`; never overwrites an earlier quarantined file.
    func quarantine(_ file: URL, name: String) throws -> String {
        let fm = FileManager.default
        try fm.createDirectory(at: quarantineDirectory, withIntermediateDirectories: true)
        let stamp = Self.timestamp(clock()).replacingOccurrences(of: ":", with: "")
        var target = quarantineDirectory.appendingPathComponent("\(stamp)-\(name)")
        var n = 1
        while fm.fileExists(atPath: target.path) {
            n += 1
            target = quarantineDirectory.appendingPathComponent("\(stamp)-\(n)-\(name)")
        }
        try fm.moveItem(at: file, to: target)
        return "corrupt/" + target.lastPathComponent
    }

    // MARK: Profile convenience (SV-08)

    public enum ProfileLoad: Sendable {
        case loaded(Loaded<ProfileState>)
        /// No usable profile: a new one was created (not yet written). `notes` says why (e.g. quarantined files).
        case created(ProfileState, notes: [Note])
    }

    /// Loads the profile or creates a fresh one when the file is missing, empty or broken. A newer profile throws.
    public func loadOrCreateProfile(name: String = "profile.json", profileID: @autoclosure () -> UUID,
                                    database: ContentDatabase) throws -> ProfileLoad {
        do {
            if let loaded = try load(ProfileState.self, from: name, database: database) { return .loaded(loaded) }
            return .created(.new(profileID: profileID(), database: database), notes: [])
        } catch Error.unreadable(_, let reasons, let quarantined) {
            let notes = zip(quarantined, reasons).map { Note.quarantined(file: $0.0, reason: $0.1) }
            return .created(.new(profileID: profileID(), database: database), notes: notes)
        }
    }
}

/// SV-07: replaces deprecated content IDs in a payload (values and object keys) using `deprecated.json`.
/// Only strings that look like content references are considered; unknown IDs are reported and kept.
public struct IDRemapper: Sendable {
    public let database: ContentDatabase

    public func remap(_ payload: JSONValue) -> (JSONValue, [SaveManager.Note]) {
        var notes: [SaveManager.Note] = []
        var reported: Set<ContentID> = []
        func map(_ s: String) -> String {
            guard ContentID.looksLikeReference(s) else { return s }
            let id = ContentID(s)
            if database[id] != nil { return s }
            if let new = database.resolve(id) {
                if reported.insert(id).inserted { notes.append(.remappedID(old: id, new: new)) }
                return new.rawValue
            }
            if reported.insert(id).inserted { notes.append(.unknownID(id)) }
            return s
        }
        func walk(_ v: JSONValue) -> JSONValue {
            switch v {
            case .string(let s): return .string(map(s))
            case .array(let a): return .array(a.map(walk))
            case .object(let o):
                var out: [String: JSONValue] = [:]
                for key in o.keys.sorted() {
                    let k = map(key)
                    out[k] = out[k] ?? walk(o[key]!) // two keys mapping to one: the alphabetically first wins
                }
                return .object(out)
            default: return v
            }
        }
        return (walk(payload), notes)
    }
}
