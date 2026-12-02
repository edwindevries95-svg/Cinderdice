import Foundation

/// A JSON value with a **canonical** serialization (sorted keys, no whitespace, stable number formatting).
/// Used for: content payloads that are not yet typed, save migrations (pure functions on JSON), checksums and
/// content hashes. Canonical output is identical on Linux and macOS.
public enum JSONValue: Hashable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    /// Integers above Int64.max (exact). Prefer strings for such values in schemas.
    case uint(UInt64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    // MARK: Accessors
    public subscript(key: String) -> JSONValue? {
        get { if case .object(let o) = self { return o[key] }; return nil }
        set {
            guard case .object(var o) = self else { return }
            o[key] = newValue
            self = .object(o)
        }
    }

    public var stringValue: String? { if case .string(let s) = self { return s }; return nil }
    public var boolValue: Bool? { if case .bool(let b) = self { return b }; return nil }
    public var intValue: Int? {
        switch self {
        case .int(let i): return Int(i)
        case .double(let d) where d.rounded() == d && abs(d) < 9e15: return Int(d)
        default: return nil
        }
    }
    public var doubleValue: Double? {
        switch self { case .int(let i): return Double(i); case .double(let d): return d; default: return nil }
    }
    public var arrayValue: [JSONValue]? { if case .array(let a) = self { return a }; return nil }
    public var objectValue: [String: JSONValue]? { if case .object(let o) = self { return o }; return nil }

    /// Every string anywhere inside this value (depth-first, keys sorted). Used to find references/placeholders.
    public var allStrings: [String] {
        switch self {
        case .string(let s): return [s]
        case .array(let a): return a.flatMap(\.allStrings)
        case .object(let o): return o.keys.sorted().flatMap { o[$0]!.allStrings }
        default: return []
        }
    }

    // MARK: Canonical serialization
    public func canonicalString() -> String {
        var out = ""
        write(into: &out)
        return out
    }

    public func canonicalData() -> Data { Data(canonicalString().utf8) }

    private func write(into out: inout String) {
        switch self {
        case .null: out += "null"
        case .bool(let b): out += b ? "true" : "false"
        case .int(let i): out += String(i)
        case .uint(let u): out += String(u)
        case .double(let d):
            precondition(d.isFinite, "JSON cannot represent NaN or infinity")
            if d.rounded() == d && abs(d) < 1e15 { out += String(Int64(d)) + ".0" } else { out += "\(d)" }
        case .string(let s): Self.writeString(s, into: &out)
        case .array(let a):
            out += "["
            for (i, v) in a.enumerated() { if i > 0 { out += "," }; v.write(into: &out) }
            out += "]"
        case .object(let o):
            out += "{"
            for (i, k) in o.keys.sorted().enumerated() {
                if i > 0 { out += "," }
                Self.writeString(k, into: &out)
                out += ":"
                o[k]!.write(into: &out)
            }
            out += "}"
        }
    }

    private static func writeString(_ s: String, into out: inout String) {
        out += "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case _ where scalar.value < 0x20:
                let hex = String(scalar.value, radix: 16)
                out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
            default: out.unicodeScalars.append(scalar)
            }
        }
        out += "\""
    }

    // MARK: Parsing
    public static func parse(_ data: Data) throws -> JSONValue {
        var p = JSONParser(bytes: Array(data))
        let v = try p.parseValue()
        p.skipWhitespace()
        guard p.index == p.bytes.count else { throw JSONParseError.trailingCharacters(at: p.index) }
        return v
    }

    public static func parse(_ string: String) throws -> JSONValue { try parse(Data(string.utf8)) }

    // MARK: Bridging to Codable types
    public static func encode<T: Encodable>(_ value: T) throws -> JSONValue {
        try parse(JSONEncoder().encode(value))
    }

    public func decode<T: Decodable>(_ type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: canonicalData())
    }
}

extension JSONValue: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        if let i = try? c.decode(Int64.self) { self = .int(i); return }
        if let u = try? c.decode(UInt64.self) { self = .uint(u); return }
        if let d = try? c.decode(Double.self) { self = .double(d); return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let a = try? c.decode([JSONValue].self) { self = .array(a); return }
        if let o = try? c.decode([String: JSONValue].self) { self = .object(o); return }
        throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unsupported JSON value")
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .int(let i): try c.encode(i)
        case .uint(let u): try c.encode(u)
        case .double(let d): try c.encode(d)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }
}

extension JSONValue: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral,
    ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral, ExpressibleByNilLiteral {
    public init(stringLiteral v: String) { self = .string(v) }
    public init(integerLiteral v: Int64) { self = .int(v) }
    public init(floatLiteral v: Double) { self = .double(v) }
    public init(booleanLiteral v: Bool) { self = .bool(v) }
    public init(arrayLiteral v: JSONValue...) { self = .array(v) }
    public init(dictionaryLiteral v: (String, JSONValue)...) { self = .object(Dictionary(uniqueKeysWithValues: v)) }
    public init(nilLiteral: ()) { self = .null }
}

public enum JSONParseError: Error, Equatable, CustomStringConvertible {
    case unexpectedEnd
    case unexpectedCharacter(UInt8, at: Int)
    case invalidNumber(at: Int)
    case invalidEscape(at: Int)
    case invalidUTF8(at: Int)
    case duplicateKey(String, at: Int)
    case trailingCharacters(at: Int)
    case tooDeep

    public var description: String {
        switch self {
        case .unexpectedEnd: return "unexpected end of JSON"
        case .unexpectedCharacter(let c, let i): return "unexpected character '\(UnicodeScalar(c))' at byte \(i)"
        case .invalidNumber(let i): return "invalid number at byte \(i)"
        case .invalidEscape(let i): return "invalid escape at byte \(i)"
        case .invalidUTF8(let i): return "invalid UTF-8 in string ending before byte \(i)"
        case .duplicateKey(let k, let i): return "duplicate key '\(k)' at byte \(i)"
        case .trailingCharacters(let i): return "trailing characters at byte \(i)"
        case .tooDeep: return "JSON nested too deeply"
        }
    }
}

/// Strict RFC 8259 parser. Unlike JSONSerialization it rejects duplicate keys (a duplicated content field
/// would otherwise be silently overwritten) and keeps integers and doubles apart.
struct JSONParser {
    let bytes: [UInt8]
    var index = 0
    var depth = 0

    init(bytes: [UInt8]) {
        // Skip a UTF-8 byte order mark.
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { self.bytes = Array(bytes.dropFirst(3)) } else { self.bytes = bytes }
    }

    mutating func skipWhitespace() {
        while index < bytes.count, [0x20, 0x0A, 0x0D, 0x09].contains(bytes[index]) { index += 1 }
    }

    mutating func parseValue() throws -> JSONValue {
        skipWhitespace()
        guard index < bytes.count else { throw JSONParseError.unexpectedEnd }
        switch bytes[index] {
        case UInt8(ascii: "{"): return try parseObject()
        case UInt8(ascii: "["): return try parseArray()
        case UInt8(ascii: "\""): return .string(try parseString())
        case UInt8(ascii: "t"): try expect("true"); return .bool(true)
        case UInt8(ascii: "f"): try expect("false"); return .bool(false)
        case UInt8(ascii: "n"): try expect("null"); return .null
        default: return try parseNumber()
        }
    }

    mutating func expect(_ word: String) throws {
        for b in word.utf8 {
            guard index < bytes.count else { throw JSONParseError.unexpectedEnd }
            guard bytes[index] == b else { throw JSONParseError.unexpectedCharacter(bytes[index], at: index) }
            index += 1
        }
    }

    mutating func parseObject() throws -> JSONValue {
        depth += 1; defer { depth -= 1 }
        guard depth < 128 else { throw JSONParseError.tooDeep }
        index += 1
        var o: [String: JSONValue] = [:]
        skipWhitespace()
        if index < bytes.count, bytes[index] == UInt8(ascii: "}") { index += 1; return .object(o) }
        while true {
            skipWhitespace()
            guard index < bytes.count else { throw JSONParseError.unexpectedEnd }
            guard bytes[index] == UInt8(ascii: "\"") else { throw JSONParseError.unexpectedCharacter(bytes[index], at: index) }
            let keyStart = index
            let key = try parseString()
            skipWhitespace()
            guard index < bytes.count else { throw JSONParseError.unexpectedEnd }
            guard bytes[index] == UInt8(ascii: ":") else { throw JSONParseError.unexpectedCharacter(bytes[index], at: index) }
            index += 1
            let value = try parseValue()
            if o[key] != nil { throw JSONParseError.duplicateKey(key, at: keyStart) }
            o[key] = value
            skipWhitespace()
            guard index < bytes.count else { throw JSONParseError.unexpectedEnd }
            if bytes[index] == UInt8(ascii: ",") { index += 1; continue }
            if bytes[index] == UInt8(ascii: "}") { index += 1; return .object(o) }
            throw JSONParseError.unexpectedCharacter(bytes[index], at: index)
        }
    }

    mutating func parseArray() throws -> JSONValue {
        depth += 1; defer { depth -= 1 }
        guard depth < 128 else { throw JSONParseError.tooDeep }
        index += 1
        var a: [JSONValue] = []
        skipWhitespace()
        if index < bytes.count, bytes[index] == UInt8(ascii: "]") { index += 1; return .array(a) }
        while true {
            a.append(try parseValue())
            skipWhitespace()
            guard index < bytes.count else { throw JSONParseError.unexpectedEnd }
            if bytes[index] == UInt8(ascii: ",") { index += 1; continue }
            if bytes[index] == UInt8(ascii: "]") { index += 1; return .array(a) }
            throw JSONParseError.unexpectedCharacter(bytes[index], at: index)
        }
    }

    mutating func parseString() throws -> String {
        index += 1 // opening quote
        var scalars = String.UnicodeScalarView()
        var raw: [UInt8] = []
        func flush() throws {
            guard !raw.isEmpty else { return }
            // Strict UTF-8 validation with the stdlib decoder (available on every OS version; String(validating:)
            // needs macOS 15 and the package targets macOS 14).
            var iterator = raw.makeIterator()
            var decoder = UTF8()
            decoding: while true {
                switch decoder.decode(&iterator) {
                case .scalarValue(let scalar): scalars.append(scalar)
                case .emptyInput: break decoding
                case .error: throw JSONParseError.invalidUTF8(at: index)
                }
            }
            raw.removeAll(keepingCapacity: true)
        }
        while true {
            guard index < bytes.count else { throw JSONParseError.unexpectedEnd }
            let b = bytes[index]
            if b == UInt8(ascii: "\"") { index += 1; try flush(); return String(scalars) }
            if b < 0x20 { throw JSONParseError.unexpectedCharacter(b, at: index) }
            if b != UInt8(ascii: "\\") { raw.append(b); index += 1; continue }
            try flush()
            index += 1
            guard index < bytes.count else { throw JSONParseError.unexpectedEnd }
            let e = bytes[index]; index += 1
            switch e {
            case UInt8(ascii: "\""): scalars.append("\"")
            case UInt8(ascii: "\\"): scalars.append("\\")
            case UInt8(ascii: "/"): scalars.append("/")
            case UInt8(ascii: "b"): scalars.append("\u{08}")
            case UInt8(ascii: "f"): scalars.append("\u{0C}")
            case UInt8(ascii: "n"): scalars.append("\n")
            case UInt8(ascii: "r"): scalars.append("\r")
            case UInt8(ascii: "t"): scalars.append("\t")
            case UInt8(ascii: "u"):
                var code = try hex4()
                if (0xD800...0xDBFF).contains(code) {
                    guard index + 1 < bytes.count, bytes[index] == UInt8(ascii: "\\"), bytes[index + 1] == UInt8(ascii: "u")
                    else { throw JSONParseError.invalidEscape(at: index) }
                    index += 2
                    let low = try hex4()
                    guard (0xDC00...0xDFFF).contains(low) else { throw JSONParseError.invalidEscape(at: index) }
                    code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                }
                guard let scalar = UnicodeScalar(code) else { throw JSONParseError.invalidEscape(at: index) }
                scalars.append(scalar)
            default: throw JSONParseError.invalidEscape(at: index - 1)
            }
        }
    }

    mutating func hex4() throws -> UInt32 {
        guard index + 4 <= bytes.count else { throw JSONParseError.unexpectedEnd }
        var v: UInt32 = 0
        for _ in 0..<4 {
            let b = bytes[index]
            let d: UInt32
            switch b {
            case 0x30...0x39: d = UInt32(b - 0x30)
            case 0x41...0x46: d = UInt32(b - 0x41 + 10)
            case 0x61...0x66: d = UInt32(b - 0x61 + 10)
            default: throw JSONParseError.invalidEscape(at: index)
            }
            v = v * 16 + d
            index += 1
        }
        return v
    }

    mutating func parseNumber() throws -> JSONValue {
        let start = index
        if index < bytes.count, bytes[index] == UInt8(ascii: "-") { index += 1 }
        guard index < bytes.count, (0x30...0x39).contains(bytes[index]) else {
            if index < bytes.count { throw JSONParseError.unexpectedCharacter(bytes[index], at: index) }
            throw JSONParseError.unexpectedEnd
        }
        if bytes[index] == 0x30, index + 1 < bytes.count, (0x30...0x39).contains(bytes[index + 1]) {
            throw JSONParseError.invalidNumber(at: start) // leading zeros
        }
        while index < bytes.count, (0x30...0x39).contains(bytes[index]) { index += 1 }
        var isInteger = true
        if index < bytes.count, bytes[index] == UInt8(ascii: ".") {
            isInteger = false; index += 1
            guard index < bytes.count, (0x30...0x39).contains(bytes[index]) else { throw JSONParseError.invalidNumber(at: start) }
            while index < bytes.count, (0x30...0x39).contains(bytes[index]) { index += 1 }
        }
        if index < bytes.count, bytes[index] == UInt8(ascii: "e") || bytes[index] == UInt8(ascii: "E") {
            isInteger = false; index += 1
            if index < bytes.count, bytes[index] == UInt8(ascii: "+") || bytes[index] == UInt8(ascii: "-") { index += 1 }
            guard index < bytes.count, (0x30...0x39).contains(bytes[index]) else { throw JSONParseError.invalidNumber(at: start) }
            while index < bytes.count, (0x30...0x39).contains(bytes[index]) { index += 1 }
        }
        let text = String(decoding: bytes[start..<index], as: UTF8.self)
        if isInteger, let i = Int64(text) { return .int(i) }
        if isInteger, let u = UInt64(text) { return .uint(u) }
        guard let d = Double(text), d.isFinite else { throw JSONParseError.invalidNumber(at: start) }
        return .double(d)
    }
}
