import Foundation

/// Shared files at the root of the Packs directory.
public struct TagRegistry: Sendable, Equatable {
    public var tags: Set<String>
    public var resonanceTags: Set<String>
}

/// `deprecated.json`: removed IDs and the ID that replaces them (D36). Used by save loading (SV-07).
public struct DeprecatedEntry: Sendable, Equatable {
    public var old: ContentID
    public var replacement: ContentID
    public var since: String
}

/// All content of one profile, loaded from the packs. Immutable after loading.
public struct ContentDatabase: Sendable {
    public let profile: RulesetProfile
    public let packs: [PackID]
    public let definitions: [ContentID: ContentDefinition]
    public let localization: [Language: [String: String]]
    /// Which pack each loc key came from (for diagnostics).
    public let locOrigin: [String: PackID]
    public let tags: TagRegistry
    public let deprecated: [ContentID: DeprecatedEntry]
    /// SHA-256 over all loaded records, loc tables, tags and the deprecated map in canonical form. Stored in saves.
    public let contentHash: String

    public subscript(id: ContentID) -> ContentDefinition? { definitions[id] }

    public func all(_ kind: ContentKind) -> [ContentDefinition] {
        definitions.values.filter { $0.kind == kind }.sorted { $0.id < $1.id }
    }

    /// Records usable in gameplay pools: `ready` only. Stubs never enter a pool.
    public func ready(_ kind: ContentKind) -> [ContentDefinition] { all(kind).filter(\.isReady) }

    public func text(_ key: LocKey, _ language: Language) -> String? { localization[language]?[key.key] }

    /// Follows `deprecated.json` for an ID that no longer exists (chains are followed, cycles stop).
    public func resolve(_ id: ContentID) -> ContentID? {
        var current = id
        var seen: Set<ContentID> = []
        while definitions[current] == nil {
            guard let next = deprecated[current]?.replacement, seen.insert(current).inserted else { return nil }
            current = next
        }
        return current
    }

    /// Enemies of a stage, including expansion enemies that join it via `enemy.stages`.
    public func enemyPool(of stage: ContentID) -> [ContentDefinition] {
        all(.enemy).filter { $0.enemyData?.stages.contains(stage) == true }
    }

    public var counts: (ready: Int, stub: Int) {
        let ready = definitions.values.filter(\.isReady).count
        return (ready, definitions.count - ready)
    }
}

public struct ContentLoadResult: Sendable {
    public let database: ContentDatabase
    /// Loader diagnostics (unreadable files, schema errors, duplicates). Run `ContentValidator` for the rest.
    public let diagnostics: [ContentDiagnostic]
}

public enum ContentLoadError: Error, CustomStringConvertible {
    case packsDirectoryMissing(String)
    public var description: String {
        switch self { case .packsDirectoryMissing(let p): return "content packs not found at \(p)" }
    }
}

/// Reads packs from disk (TECH §4.1). Pure apart from file reading; everything else is reported as diagnostics.
public enum PackLoader {
    /// The packs bundled with CinderCore.
    public static var bundledPacksURL: URL {
        get throws {
            guard let url = Bundle.module.url(forResource: "Packs", withExtension: nil) else {
                throw ContentLoadError.packsDirectoryMissing("Bundle.module/Packs")
            }
            return url
        }
    }

    public static func load(profile: RulesetProfile, from root: URL? = nil) throws -> ContentLoadResult {
        try load(packs: profile.packs, profile: profile, from: root ?? bundledPacksURL)
    }

    public static func load(packs: [PackID], profile: RulesetProfile, from root: URL) throws -> ContentLoadResult {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: root.path, isDirectory: &isDir), isDir.boolValue else {
            throw ContentLoadError.packsDirectoryMissing(root.path)
        }
        var diags: [ContentDiagnostic] = []
        var defs: [ContentID: ContentDefinition] = [:]
        var loc: [Language: [String: String]] = [:]
        var locOrigin: [String: PackID] = [:]
        var hashParts: [String] = []

        for pack in packs.sorted() {
            let dir = root.appendingPathComponent(pack.rawValue)
            guard fm.fileExists(atPath: dir.path) else {
                diags.append(ContentDiagnostic(.error, "LOAD", file: pack.rawValue, "pack directory missing")); continue
            }
            let files = (try? fm.contentsOfDirectory(atPath: dir.path))?.filter { $0.hasSuffix(".json") }.sorted() ?? []
            for name in files {
                let rel = "\(pack.rawValue)/\(name)"
                guard let kind = ContentKind(rawValue: String(name.dropLast(5))) else {
                    diags.append(ContentDiagnostic(.error, "LOAD", file: rel, "file name is not a content kind")); continue
                }
                guard let value = readJSON(dir.appendingPathComponent(name), rel, &diags) else { continue }
                guard let records = value.arrayValue else {
                    diags.append(ContentDiagnostic(.error, "LOAD", file: rel, "a pack file must contain a JSON array")); continue
                }
                var parser = RecordParser(pack: pack, file: rel, fileKind: kind)
                for record in records {
                    guard let def = parser.parse(record) else { continue }
                    if let existing = defs[def.id] {
                        parser.diagnostics.append(ContentDiagnostic(.error, "CV-01", id: def.id, file: rel,
                            "duplicate ID (already defined in \(existing.file))"))
                        continue
                    }
                    defs[def.id] = def
                    hashParts.append(record.canonicalString())
                }
                diags += parser.diagnostics
            }
            for language in Language.allCases {
                let rel = "\(pack.rawValue)/loc/\(language.rawValue).json"
                let url = dir.appendingPathComponent("loc").appendingPathComponent("\(language.rawValue).json")
                guard fm.fileExists(atPath: url.path) else { continue }
                guard let value = readJSON(url, rel, &diags) else { continue }
                guard let table = value.objectValue else {
                    diags.append(ContentDiagnostic(.error, "LOAD", file: rel, "a loc file must be a JSON object")); continue
                }
                for (key, v) in table.sorted(by: { $0.key < $1.key }) {
                    guard let s = v.stringValue else {
                        diags.append(ContentDiagnostic(.error, "CV-11", file: rel, "loc value for '\(key)' is not a string")); continue
                    }
                    if loc[language]?[key] != nil {
                        diags.append(ContentDiagnostic(.error, "CV-11", file: rel, "loc key '\(key)' is defined in more than one pack")); continue
                    }
                    loc[language, default: [:]][key] = s
                    locOrigin[key] = locOrigin[key] ?? pack
                }
                hashParts.append("loc:\(language.rawValue):" + value.canonicalString())
            }
        }

        var tags = TagRegistry(tags: [], resonanceTags: [])
        if let v = readJSON(root.appendingPathComponent("tags.json"), "tags.json", &diags) {
            tags.tags = Set(v["tags"]?.arrayValue?.compactMap(\.stringValue) ?? [])
            tags.resonanceTags = Set(v["resonanceTags"]?.arrayValue?.compactMap(\.stringValue) ?? [])
            hashParts.append(v.canonicalString())
        }
        var deprecated: [ContentID: DeprecatedEntry] = [:]
        if let v = readJSON(root.appendingPathComponent("deprecated.json"), "deprecated.json", &diags) {
            for e in v["entries"]?.arrayValue ?? [] {
                guard let old = e["old"]?.stringValue, let new = e["replacement"]?.stringValue else {
                    diags.append(ContentDiagnostic(.error, "CV-12", file: "deprecated.json", "entry needs 'old' and 'replacement'")); continue
                }
                deprecated[ContentID(old)] = DeprecatedEntry(old: ContentID(old), replacement: ContentID(new), since: e["since"]?.stringValue ?? "")
            }
            hashParts.append(v.canonicalString())
        }

        let db = ContentDatabase(profile: profile, packs: packs.sorted(), definitions: defs, localization: loc,
                                 locOrigin: locOrigin, tags: tags, deprecated: deprecated,
                                 contentHash: SHA256.hex(hashParts.sorted().joined(separator: "\n")))
        return ContentLoadResult(database: db, diagnostics: diags)
    }

    private static func readJSON(_ url: URL, _ rel: String, _ diags: inout [ContentDiagnostic]) -> JSONValue? {
        guard let data = FileManager.default.contents(atPath: url.path) else {
            diags.append(ContentDiagnostic(.error, "LOAD", file: rel, "file missing or unreadable")); return nil
        }
        do { return try JSONValue.parse(data) } catch {
            diags.append(ContentDiagnostic(.error, "LOAD", file: rel, "invalid JSON: \(error)")); return nil
        }
    }
}
