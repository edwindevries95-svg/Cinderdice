/// One schema step `from → from + 1` for one kind: a numbered, pure function on JSON (DECISION_LOG T5).
public struct SaveMigration: Sendable {
    public let kind: SaveKind
    public let from: Int
    public let migrate: @Sendable (JSONValue) throws -> JSONValue

    public init(kind: SaveKind, from: Int, _ migrate: @escaping @Sendable (JSONValue) throws -> JSONValue) {
        self.kind = kind; self.from = from; self.migrate = migrate
    }
}

/// The chain of all migrations. Production: run v1 → v2 (Fase 4 step 2); profile and settings are still v1.
public struct MigrationRegistry: Sendable {
    public static let production = MigrationRegistry(RunMigrations.all)

    private let steps: [SaveKind: [Int: SaveMigration]]

    public init(_ migrations: [SaveMigration]) {
        var steps: [SaveKind: [Int: SaveMigration]] = [:]
        for m in migrations {
            precondition(steps[m.kind]?[m.from] == nil, "duplicate migration \(m.kind) v\(m.from)")
            steps[m.kind, default: [:]][m.from] = m
        }
        self.steps = steps
    }

    public enum Error: Swift.Error, Equatable, CustomStringConvertible {
        case missingStep(kind: SaveKind, from: Int)
        case stepFailed(kind: SaveKind, from: Int, reason: String)
        public var description: String {
            switch self {
            case .missingStep(let k, let f): return "no migration for \(k) v\(f) → v\(f + 1)"
            case .stepFailed(let k, let f, let r): return "migration \(k) v\(f) → v\(f + 1) failed: \(r)"
            }
        }
    }

    /// Applies `from → … → to` in order. After each step the payload's `schemaVersion` is set to the new version.
    public func migrate(_ payload: JSONValue, kind: SaveKind, from: Int, to: Int) throws -> JSONValue {
        var current = payload
        for version in from..<max(from, to) {
            guard let step = steps[kind]?[version] else { throw Error.missingStep(kind: kind, from: version) }
            do { current = try step.migrate(current) } catch {
                throw Error.stepFailed(kind: kind, from: version, reason: "\(error)")
            }
            current["schemaVersion"] = .int(Int64(version + 1))
        }
        return current
    }
}
