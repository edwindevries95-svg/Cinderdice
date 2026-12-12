import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Reads and writes save files in one directory (TECH §9). The directory and the clock are injected, so tests run
/// in a temporary folder with a fixed time; the app passes Application Support and the system clock.
public struct SaveManager: Sendable {
    public let directory: URL
    public let appVersion: String
    public let migrations: MigrationRegistry
    let clock: @Sendable () -> Date
    /// Test hook for SV-04: called after each write step; throwing simulates a crash at that point.
    var faultInjection: (@Sendable (WriteStep) throws -> Void)?
    /// Test hook for F5-08: called after each step of preserving a migrated original; throwing simulates a crash there.
    var preservationFault: (@Sendable (PreserveStep) throws -> Void)?

    /// F5-08: the steps of writing the one extra copy of a migrated original (`<name>.v<version>`).
    public enum PreserveStep: Sendable, Equatable, CaseIterable { case wroteTemporary, linked }

    /// P-2: `.tmp` is flushed to disk (fsync) before `wroteTemporary`; the directory after the last rename.
    public enum WriteStep: Sendable, Equatable, CaseIterable {
        case wroteTemporary, movedPreviousToBackup, movedTemporaryToPrimary, syncedDirectory
    }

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
        /// P-1: primary and backup are intact but this version cannot read them (migration, decoding, invariants).
        /// The files stay where they are; copies with the reason are in `corrupt/`.
        case incompatible(file: String, reasons: [String], copies: [String])
        /// F5-08: a run was migrated but the one extra copy of its original could not be written. Nothing was loaded and
        /// nothing on disk changed except a removed temporary file; loading again retries.
        case preservationFailed(file: String, reason: String)

        public var description: String {
            switch self {
            case .newerSchema(let f, let found, let supported):
                return "\(f) has schema v\(found); this version supports up to v\(supported). Not loaded, not overwritten."
            case .unreadable(let f, let reasons, let q):
                return "\(f) could not be loaded (\(reasons.joined(separator: "; "))); quarantined: \(q.joined(separator: ", "))"
            case .wrongKind(let f, let e, let found): return "\(f) holds a \(found) save, expected \(e)"
            case .incompatible(let f, let reasons, let c):
                return "\(f) is intact but cannot be read by this version (\(reasons.joined(separator: "; "))); copies: \(c.joined(separator: ", "))"
            case .preservationFailed(let f, let r): return "\(f) was not loaded: the copy of its original before migration could not be written (\(r))"
            }
        }
    }

    /// Everything worth logging or showing about a load (SV-02, SV-07).
    public enum Note: Equatable, Sendable, CustomStringConvertible {
        case loadedFromBackup(reason: String)
        case quarantined(file: String, reason: String)
        /// P-1: an intact file this version cannot read; it stays in place and a copy went to `corrupt/`.
        case incompatible(file: String, reason: String, copy: String)
        /// P-3: the newest save was still in `.tmp` (crash during saving); it was loaded and moved into place.
        case recoveredTemporary
        /// P-3: an unusable `.tmp` was deleted.
        case discardedTemporary(reason: String)
        case migrated(from: Int, to: Int)
        case contentHashChanged(saved: String, current: String)
        /// R-6: the balance changed since saving; an identical continuation is no longer guaranteed.
        case balanceHashChanged(saved: String, current: String)
        case remappedID(old: ContentID, new: ContentID)
        case unknownID(ContentID)
        /// F5-08: the original bytes of a migrated run were copied to `file` (kept until the run ends for good).
        case preservedOriginal(file: String)
        /// F5-08: a copy of an original already existed; it was left exactly as it was.
        case originalAlreadyPreserved(file: String)

        public var description: String {
            switch self {
            case .loadedFromBackup(let r): return "loaded the backup because the primary file failed: \(r)"
            case .quarantined(let f, let r): return "moved \(f) to quarantine: \(r)"
            case .incompatible(let f, let r, let c): return "\(f) cannot be read by this version (kept; copy \(c)): \(r)"
            case .recoveredTemporary: return "recovered the newest save from the temporary file"
            case .discardedTemporary(let r): return "deleted an unusable temporary file: \(r)"
            case .migrated(let a, let b): return "migrated schema v\(a) → v\(b)"
            case .contentHashChanged(let a, let b): return "content changed since saving (\(a.prefix(8)) → \(b.prefix(8)))"
            case .balanceHashChanged(let a, let b): return "balance changed since saving (\(a.prefix(8)) → \(b.prefix(8)))"
            case .remappedID(let o, let n): return "deprecated ID \(o) → \(n)"
            case .unknownID(let id): return "unknown content ID \(id) (kept as is)"
            case .preservedOriginal(let f): return "kept the original before migration as \(f)"
            case .originalAlreadyPreserved(let f): return "the original before migration is already kept as \(f)"
            }
        }
    }

    public struct Loaded<D: SaveDocument>: Sendable where D: Sendable {
        public enum Source: Sendable, Equatable { case primary, backup, temporary }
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
        // Step 9.3: one serial writer per save file. Saves of the same file in this process run one after the other,
        // never interleaved (they share `.tmp` and `.bak`); different files do not wait for each other.
        try SaveWriterLocks.shared.withLock(for: url(name).standardizedFileURL.path) { try write(document, as: name) }
    }

    private func write<D: SaveDocument>(_ document: D, as name: String) throws {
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
        try Self.writeDurably(envelope.data, to: tmp)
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
        Self.syncDirectory(directory)
        try faultInjection?(.syncedDirectory)
    }

    /// P-2: writes the bytes and flushes them to disk (fsync) before returning.
    static func writeDurably(_ data: Data, to url: URL) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.write(contentsOf: data)
        try handle.synchronize()
    }

    /// P-2: flushes the directory entry (the renames) to disk. Best effort: not every file system supports it.
    static func syncDirectory(_ url: URL) {
        let fd = open(url.path, O_RDONLY)
        guard fd >= 0 else { return }
        _ = fsync(fd)
        _ = close(fd)
    }

    // MARK: Load

    /// Loads `name`. Returns nil when no file, backup or temporary file exists (SV-08: the caller starts fresh).
    ///
    /// Order: primary → `.tmp` (P-3, only when the primary is missing or broken) → `.bak`. Per file:
    /// - integrity failure (no JSON, envelope, checksum, kind): the file is moved to `corrupt/` (SV-03);
    /// - compatibility failure of an intact file (migration, decoding, invariants): the file stays and a copy with the
    ///   reason goes to `corrupt/` (P-1), so a later version can still read it;
    /// - a newer schema is never loaded, never moved and stops the search (SV-05).
    public func load<D: SaveDocument>(_ type: D.Type, from name: String, database: ContentDatabase? = nil,
                                      balance: BalanceConfig? = nil) throws -> Loaded<D>? {
        let fm = FileManager.default
        let primary = url(name), backup = backupURL(name), tmp = temporaryURL(name)
        var notes: [Note] = []
        var reasons: [String] = []
        var quarantined: [String] = []
        var copies: [String] = []

        func attempt(_ fileURL: URL, _ data: Data) throws -> (D, SaveEnvelope, [Note])? {
            let file = fileURL.lastPathComponent
            do {
                return try decode(D.self, data: data, file: file, database: database, balance: balance)
            } catch let error as Error {
                if case .newerSchema = error { throw error } // never fall back past a newer save, never quarantine it
                reasons.append("\(file): \(error)")
                quarantined.append(try quarantine(fileURL, name: file))
                notes.append(.quarantined(file: file, reason: "\(error)"))
            } catch let error as SaveEnvelope.ParseError {
                reasons.append("\(file): \(error)")
                quarantined.append(try quarantine(fileURL, name: file))
                notes.append(.quarantined(file: file, reason: "\(error)"))
            } catch {
                // P-1: the bytes are intact (the envelope parsed), this version just cannot read them.
                reasons.append("\(file): \(error)")
                let copy = try copyToQuarantine(fileURL, name: file, reason: "\(error)")
                copies.append(copy)
                notes.append(.incompatible(file: file, reason: "\(error)", copy: copy))
            }
            return nil
        }

        // F5-08: a migrated run keeps one extra copy of its original bytes before anything else happens.
        func preserved(_ e: SaveEnvelope, _ data: Data) throws -> [Note] {
            guard D.saveKind == .run, e.schemaVersion < D.currentSchemaVersion else { return [] }
            return [try preserveOriginal(data, of: name, version: e.schemaVersion)]
        }

        // 1. Primary.
        if let data = fm.contents(atPath: primary.path) {
            if let (d, e, n) = try attempt(primary, data) {
                let p = try preserved(e, data)
                return Loaded(document: d, source: .primary, envelope: e, notes: notes + n + p)
            }
        }
        let primaryGone = !fm.fileExists(atPath: primary.path)

        // 2. P-3: the newest save may still be in `.tmp` (a crash between the two renames).
        if let tmpData = fm.contents(atPath: tmp.path) {
            if !primaryGone {
                // The primary is intact but unreadable by this version: leave everything as it is.
            } else if let tmpEnvelope = try? SaveEnvelope.parse(tmpData), tmpEnvelope.kind == D.saveKind {
                let backupEnvelope = fm.contents(atPath: backup.path).flatMap { try? SaveEnvelope.parse($0) }
                // Ties count as newer: `.tmp` is always written after the save that is now `.bak`.
                if backupEnvelope.map({ tmpEnvelope.savedAt >= $0.savedAt }) ?? true {
                    if let (d, e, n) = try attempt(tmp, tmpData) {
                        let p = try preserved(e, tmpData)
                        try fm.moveItem(at: tmp, to: primary)
                        return Loaded(document: d, source: .temporary, envelope: e, notes: notes + [.recoveredTemporary] + n + p)
                    }
                }
            } else {
                try? fm.removeItem(at: tmp)
                notes.append(.discardedTemporary(reason: "not a complete \(D.saveKind) save"))
            }
        }

        // 3. Backup.
        if let data = fm.contents(atPath: backup.path) {
            if let (d, e, n) = try attempt(backup, data) {
                let p = try preserved(e, data)
                notes.append(.loadedFromBackup(reason: reasons.last ?? "\(name) is missing"))
                return Loaded(document: d, source: .backup, envelope: e, notes: notes + n + p)
            }
        }
        if reasons.isEmpty { return nil }
        // An intact file that this version cannot read was kept: say so, a later version may load it.
        if !copies.isEmpty { throw Error.incompatible(file: name, reasons: reasons, copies: copies) }
        throw Error.unreadable(file: name, reasons: reasons, quarantined: quarantined)
    }

    /// The full load pipeline on bytes (also used for fixtures).
    public func decode<D: SaveDocument>(_ type: D.Type, data: Data, file: String = "<data>",
                                        database: ContentDatabase? = nil, balance: BalanceConfig? = nil) throws -> (D, SaveEnvelope, [Note]) {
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
        if let database {
            let content = document.contentViolations(database: database, balance: balance)
            guard content.isEmpty else { throw ContentError(violations: content) }
        }
        if let balance, let saved = document.envelopeBalanceHash, saved != balance.hash {
            notes.append(.balanceHashChanged(saved: saved, current: balance.hash))
        }
        return (document, envelope, notes)
    }

    public struct InvariantError: Swift.Error, CustomStringConvertible {
        public let violations: [String]
        public var description: String { "invariants violated: \(violations.joined(separator: "; "))" }
    }

    /// Step 9.2: an intact save that does not fit the content and balance it is loaded with (P-1: incompatible).
    public struct ContentError: Swift.Error, CustomStringConvertible {
        public let violations: [String]
        public var description: String { "does not fit the loaded content: \(violations.joined(separator: "; "))" }
    }

    // MARK: The original of a migrated run (F5-08)

    /// The one extra copy of the original of `name` before migration from `version`.
    public func preservedOriginalURL(_ name: String, version: Int) -> URL { url("\(name).v\(version)") }

    /// F5-08: writes `data` (exactly the bytes that were loaded) to `<name>.v<version>`, unless that copy exists.
    /// Durable (`.tmp` with fsync) and never overwriting: the final name is created with `link(2)`, which fails when it
    /// exists. Saving never touches the copy (it is not in the save order and not in the load order), so a failed or a
    /// repeated save cannot change or remove it. Throws `preservationFailed` and leaves no partial copy behind.
    func preserveOriginal(_ data: Data, of name: String, version: Int) throws -> Note {
        let fm = FileManager.default
        let target = preservedOriginalURL(name, version: version)
        let file = target.lastPathComponent
        if fm.fileExists(atPath: target.path) { return .originalAlreadyPreserved(file: file) }
        let tmp = target.appendingPathExtension("tmp")
        do {
            try? fm.removeItem(at: tmp)   // left by a crash during an earlier attempt
            try Self.writeDurably(data, to: tmp)
            try preservationFault?(.wroteTemporary)
            guard link(tmp.path, target.path) == 0 else {
                let code = errno
                if code == EEXIST { try? fm.removeItem(at: tmp); return .originalAlreadyPreserved(file: file) }
                throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "link failed: errno \(code)"])
            }
            try preservationFault?(.linked)
            try fm.removeItem(at: tmp)
            Self.syncDirectory(directory)
            return .preservedOriginal(file: file)
        } catch {
            try? fm.removeItem(at: tmp)
            throw Error.preservationFailed(file: name, reason: "\(error)")
        }
    }

    /// What `removePreservedOriginal` did with `<name>.v<version>` (F5-08).
    public enum PreservedOriginalRemoval: Equatable, Sendable {
        /// There was no copy.
        case none
        /// The copy belonged to the ended run and is gone.
        case removed(file: String)
        /// The copy stays: another `runID`, unreadable, or the delete failed (only a note: the run has ended anyway).
        case kept(file: String, reason: String)
    }

    /// Step 5.9 (F5-08): the only way the copy of a migrated original goes away. Called by the RunManager only after the
    /// end state of the run `runID` was saved without error. The copy is removed only when the `runID` in its payload is
    /// the same; anything else keeps it. Never throws.
    public func removePreservedOriginal(of name: String, version: Int = 2, runID: UUID) -> PreservedOriginalRemoval {
        let target = preservedOriginalURL(name, version: version)
        let file = target.lastPathComponent
        guard FileManager.default.fileExists(atPath: target.path) else { return .none }
        guard let data = try? Data(contentsOf: target), let json = try? JSONValue.parse(data) else {
            return .kept(file: file, reason: "the copy cannot be read")
        }
        let saved = json["payload"]?["runID"]?.stringValue ?? json["runID"]?.stringValue
        guard let saved, UUID(uuidString: saved) == runID else {
            return .kept(file: file, reason: "the copy belongs to another run")
        }
        do {
            try FileManager.default.removeItem(at: target)
            Self.syncDirectory(directory)
            return .removed(file: file)
        } catch {
            return .kept(file: file, reason: "\(error)")
        }
    }

    /// Moves a file to `corrupt/<timestamp>-<name>`; never overwrites an earlier quarantined file.
    func quarantine(_ file: URL, name: String) throws -> String {
        let target = try quarantineTarget(name)
        try FileManager.default.moveItem(at: file, to: target)
        return "corrupt/" + target.lastPathComponent
    }

    /// P-1: copies an intact but unreadable file to `corrupt/` and writes the reason next to it (`….reason.txt`).
    func copyToQuarantine(_ file: URL, name: String, reason: String) throws -> String {
        let target = try quarantineTarget(name)
        try FileManager.default.copyItem(at: file, to: target)
        try Data("incompatible with app \(appVersion): \(reason)\n".utf8).write(to: target.appendingPathExtension("reason.txt"))
        return "corrupt/" + target.lastPathComponent
    }

    private func quarantineTarget(_ name: String) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: quarantineDirectory, withIntermediateDirectories: true)
        let stamp = Self.timestamp(clock()).replacingOccurrences(of: ":", with: "")
        var target = quarantineDirectory.appendingPathComponent("\(stamp)-\(name)")
        var n = 1
        while fm.fileExists(atPath: target.path) {
            n += 1
            target = quarantineDirectory.appendingPathComponent("\(stamp)-\(n)-\(name)")
        }
        return target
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
        } catch Error.incompatible(_, let reasons, let copies) {
            let notes = zip(copies, reasons).map { Note.incompatible(file: name, reason: $0.1, copy: $0.0) }
            return .created(.new(profileID: profileID(), database: database), notes: notes)
        }
    }
}

/// SV-07: replaces deprecated content IDs in a payload (values and object keys) using `deprecated.json`.
/// Only strings that look like content references are considered; unknown IDs are reported and kept.
public struct IDRemapper: Sendable {
    public let database: ContentDatabase
    /// Keys whose value is an effect path, not a content reference.
    static let pathKey = "path"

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
                    // `path` (ScheduledEffect) is a location inside a record such as `pet.ability`, never an ID.
                    if key == Self.pathKey { out[key] = o[key]; continue }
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

/// Step 9.3: a lock per save file path, so that every save of one file is a single serial writer within the process
/// (TECH §9). Only persistence uses it; no game rule reads it.
final class SaveWriterLocks: @unchecked Sendable {
    static let shared = SaveWriterLocks()
    private let guardLock = NSLock()
    private var locks: [String: NSLock] = [:]

    func withLock<T>(for path: String, _ body: () throws -> T) rethrows -> T {
        guardLock.lock()
        let lock: NSLock
        if let existing = locks[path] { lock = existing } else { lock = NSLock(); locks[path] = lock }
        guardLock.unlock()
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}
