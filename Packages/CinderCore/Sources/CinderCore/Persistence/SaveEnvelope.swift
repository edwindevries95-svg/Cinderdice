import Foundation

/// The on-disk wrapper (TECH §9): `{ format, kind, schemaVersion, appVersion, contentHash, savedAt, sha256, payload }`.
/// `sha256` covers the canonical JSON of `payload`, so formatting changes by other tools do not break it.
public struct SaveEnvelope: Equatable, Sendable {
    public static let format = "cinderdice"

    public var kind: SaveKind
    public var schemaVersion: Int
    public var appVersion: String
    public var contentHash: String?
    /// ISO 8601, UTC.
    public var savedAt: String
    public var sha256: String
    public var payload: JSONValue

    public init(kind: SaveKind, schemaVersion: Int, appVersion: String, contentHash: String?, savedAt: String, payload: JSONValue) {
        self.kind = kind; self.schemaVersion = schemaVersion; self.appVersion = appVersion
        self.contentHash = contentHash; self.savedAt = savedAt; self.payload = payload
        sha256 = Self.checksum(payload)
    }

    public static func checksum(_ payload: JSONValue) -> String { SHA256.hex(payload.canonicalString()) }

    public var isChecksumValid: Bool { sha256 == Self.checksum(payload) }

    public var json: JSONValue {
        .object(["format": .string(Self.format), "kind": .string(kind.rawValue), "schemaVersion": .int(Int64(schemaVersion)),
                 "appVersion": .string(appVersion), "contentHash": contentHash.map(JSONValue.string) ?? .null,
                 "savedAt": .string(savedAt), "sha256": .string(sha256), "payload": payload])
    }

    /// Canonical bytes plus a trailing newline.
    public var data: Data { Data((json.canonicalString() + "\n").utf8) }

    public enum ParseError: Error, Equatable, CustomStringConvertible {
        case notJSON(String)
        case notACinderdiceSave
        case missingField(String)
        case checksumMismatch

        public var description: String {
            switch self {
            case .notJSON(let e): return "not valid JSON: \(e)"
            case .notACinderdiceSave: return "not a Cinderdice save (format field)"
            case .missingField(let f): return "missing or invalid envelope field '\(f)'"
            case .checksumMismatch: return "checksum mismatch"
            }
        }
    }

    /// Parses an envelope. The checksum is verified here; the schema version is checked by the caller.
    public static func parse(_ data: Data) throws -> SaveEnvelope {
        let json: JSONValue
        do { json = try JSONValue.parse(data) } catch { throw ParseError.notJSON("\(error)") }
        guard json["format"]?.stringValue == format else { throw ParseError.notACinderdiceSave }
        func string(_ k: String) throws -> String {
            guard let s = json[k]?.stringValue else { throw ParseError.missingField(k) }
            return s
        }
        guard let version = json["schemaVersion"]?.intValue, version >= 1 else { throw ParseError.missingField("schemaVersion") }
        guard let payload = json["payload"], payload.objectValue != nil else { throw ParseError.missingField("payload") }
        let contentHash: String?
        switch json["contentHash"] {
        case .string(let s)?: contentHash = s
        case .null?, nil: contentHash = nil
        default: throw ParseError.missingField("contentHash")
        }
        var envelope = SaveEnvelope(kind: SaveKind(rawValue: try string("kind")), schemaVersion: version,
                                    appVersion: try string("appVersion"), contentHash: contentHash,
                                    savedAt: try string("savedAt"), payload: payload)
        envelope.sha256 = try string("sha256")
        guard envelope.isChecksumValid else { throw ParseError.checksumMismatch }
        return envelope
    }
}
