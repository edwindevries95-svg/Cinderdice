/// A finding of the loader or the ContentValidator. `rule` refers to TEST_STRATEGY (CV-xx) or a loader code.
public struct ContentDiagnostic: Sendable, Equatable, CustomStringConvertible {
    public enum Severity: String, Sendable, Comparable {
        case warning, error
        public static func < (a: Self, b: Self) -> Bool { a == .warning && b == .error }
    }

    public var severity: Severity
    public var rule: String
    public var id: ContentID?
    public var file: String?
    public var message: String

    public init(_ severity: Severity, _ rule: String, id: ContentID? = nil, file: String? = nil, _ message: String) {
        self.severity = severity; self.rule = rule; self.id = id; self.file = file; self.message = message
    }

    public var description: String {
        var s = "[\(severity.rawValue)] \(rule)"
        if let id { s += " \(id)" }
        if let file { s += " (\(file))" }
        return s + ": " + message
    }
}

public extension Array where Element == ContentDiagnostic {
    var errors: [ContentDiagnostic] { filter { $0.severity == .error } }
    var warnings: [ContentDiagnostic] { filter { $0.severity == .warning } }
    func with(rule: String) -> [ContentDiagnostic] { filter { $0.rule == rule } }
}
