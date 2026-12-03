import Foundation
@testable import CinderCore

/// Step 9.5a: which saved fields a value really uses. Encodes the value with a recording `Encoder` and returns every
/// field path that is filled somewhere, and every path that is only ever `nil` (an optional left out) or empty (an
/// empty array, dictionary or string). Array elements share one path (`hero.dice[]`), dictionary entries too
/// (`hero.gear{}`), so a path counts as used when any element fills it.
///
/// The optionals are seen because the recording container implements every `encodeIfPresent` overload: the
/// synthesised `Codable` code calls them with `nil` as well.
enum FieldCoverage {
    struct Report {
        var used: Set<String> = []
        /// Path → "nil" or "empty", only for paths never used.
        var unused: [String: String] = [:]
        /// Path → the JSON kinds seen there (`object`, `map`, `array`, `string`, `int`, `double`, `bool`); step 9.5b.
        var kinds: [String: Set<String>] = [:]
    }

    static func report<T: Encodable>(_ value: T) throws -> Report {
        let recorder = Recorder()
        try value.encode(to: RecordingEncoder(recorder: recorder, path: ""))
        var r = Report(used: recorder.used, kinds: recorder.kinds)
        for (path, why) in recorder.absent where !recorder.used.contains(path) { r.unused[path] = why }
        return r
    }

    /// Step 9.5b (F4-80): the schema fingerprint of a value whose every field is filled: one line per field path with
    /// the JSON kinds seen there, sorted. A renamed, removed, added or retyped field changes it.
    /// Paths in `opaque` are free-form by design (e.g. `extensions`, any JSON): only the path itself counts, not what
    /// the sample holds below it.
    static func fingerprint<T: Encodable>(_ value: T, opaque: Set<String> = []) throws -> [String] {
        let r = try report(value)
        return r.used.union(r.unused.keys)
            .filter { path in !opaque.contains { path.hasPrefix($0) && path != $0 } }
            .sorted().map { "\($0): \((r.kinds[$0] ?? []).sorted().joined(separator: "|"))" }
    }

    /// The lines only in `expected` (removed or changed) and only in `actual` (added or changed).
    static func diff(expected: [String], actual: [String]) -> (removed: [String], added: [String]) {
        let e = Set(expected), a = Set(actual)
        return (e.subtracting(a).sorted(), a.subtracting(e).sorted())
    }

    final class Recorder {
        var used = Set<String>()
        var absent: [String: String] = [:]
        /// Containers opened per path and the entries they got: an array or dictionary without entries is empty.
        var opened = Set<String>()
        var entries: [String: Int] = [:]
        func open(_ path: String) { opened.insert(path) }
        func entry(_ path: String) { entries[path, default: 0] += 1 }
        func use(_ path: String) { used.insert(path) }
        func miss(_ path: String, _ why: String) { if absent[path] == nil { absent[path] = why } }
        var kinds: [String: Set<String>] = [:]
        func kind(_ path: String, _ k: String) { kinds[path, default: []].insert(k) }
    }

    static func join(_ path: String, _ key: String) -> String { path.isEmpty ? key : "\(path).\(key)" }

    static func isEmpty(_ value: Any) -> Bool {
        if let c = value as? any Collection { return c.isEmpty }
        if let j = value as? JSONValue {
            switch j {
            case .object(let o): return o.isEmpty
            case .array(let a): return a.isEmpty
            default: return false
            }
        }
        return false
    }

    static func kind(of value: Any) -> String? {
        if value is String { return "string" }
        if value is Bool { return "bool" }
        if value is any BinaryInteger { return "int" }
        if value is any BinaryFloatingPoint { return "double" }
        return nil
    }

    static func isPrimitive(_ value: Any) -> Bool {
        value is String || value is Bool || value is any BinaryInteger || value is any BinaryFloatingPoint
    }

    struct RecordingEncoder: Encoder {
        let recorder: Recorder
        let path: String
        var codingPath: [CodingKey] = []
        var userInfo: [CodingUserInfoKey: Any] = [:]

        func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
            // A Dictionary encodes its entries with its own key type: they share one path.
            let dictionary = String(describing: Key.self).contains("DictionaryCodingKey") || String(describing: Key.self).contains("JSONKey")
            if dictionary { recorder.open(path) }
            recorder.kind(path, dictionary ? "map" : "object")
            return KeyedEncodingContainer(Keyed<Key>(recorder: recorder, path: path, dictionary: dictionary))
        }
        func unkeyedContainer() -> UnkeyedEncodingContainer { recorder.open(path); recorder.kind(path, "array"); return Unkeyed(recorder: recorder, path: path) }
        func singleValueContainer() -> SingleValueEncodingContainer { Single(recorder: recorder, path: path) }
    }

    static func descend<T: Encodable>(_ value: T, _ path: String, _ recorder: Recorder) throws {
        if let k = kind(of: value) { recorder.kind(path, k) }
        if isEmpty(value) { recorder.miss(path, "empty"); return }
        if isPrimitive(value) { recorder.use(path); return }
        recorder.opened.remove(path)
        let before = recorder.entries[path] ?? 0
        try value.encode(to: RecordingEncoder(recorder: recorder, path: path))
        // A collection type that is not a Swift Collection (e.g. SortedSet) but encoded no entries is empty too.
        if recorder.opened.contains(path) && (recorder.entries[path] ?? 0) == before { recorder.miss(path, "empty") } else { recorder.use(path) }
    }

    struct Keyed<Key: CodingKey>: KeyedEncodingContainerProtocol {
        let recorder: Recorder
        let path: String
        let dictionary: Bool
        var codingPath: [CodingKey] = []

        func p(_ key: Key) -> String {
            if dictionary { recorder.entry(path); return path + "{}" }
            return FieldCoverage.join(path, key.stringValue)
        }

        mutating func encodeNil(forKey key: Key) throws { recorder.miss(p(key), "nil") }
        mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws { try descend(value, p(key), recorder) }
        mutating func encode(_ value: Bool, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "bool") }
        mutating func encode(_ value: String, forKey key: Key) throws { try descend(value, p(key), recorder) }
        mutating func encode(_ value: Double, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "double") }
        mutating func encode(_ value: Float, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "double") }
        mutating func encode(_ value: Int, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "int") }
        mutating func encode(_ value: Int8, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "int") }
        mutating func encode(_ value: Int16, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "int") }
        mutating func encode(_ value: Int32, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "int") }
        mutating func encode(_ value: Int64, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "int") }
        mutating func encode(_ value: UInt, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "int") }
        mutating func encode(_ value: UInt8, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "int") }
        mutating func encode(_ value: UInt16, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "int") }
        mutating func encode(_ value: UInt32, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "int") }
        mutating func encode(_ value: UInt64, forKey key: Key) throws { let k = p(key); recorder.use(k); recorder.kind(k, "int") }

        // Every optional: nil is recorded as an unused field.
        mutating func opt<T: Encodable>(_ value: T?, _ key: Key) throws {
            if let value { try descend(value, p(key), recorder) } else { recorder.miss(p(key), "nil") }
        }
        mutating func encodeIfPresent<T: Encodable>(_ value: T?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: Bool?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: String?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: Double?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: Float?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: Int?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: Int8?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: Int16?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: Int32?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: Int64?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: UInt?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: UInt8?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: UInt16?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: UInt32?, forKey key: Key) throws { try opt(value, key) }
        mutating func encodeIfPresent(_ value: UInt64?, forKey key: Key) throws { try opt(value, key) }

        mutating func nestedContainer<N: CodingKey>(keyedBy keyType: N.Type, forKey key: Key) -> KeyedEncodingContainer<N> {
            recorder.use(p(key)); recorder.kind(p(key), "object")
            return KeyedEncodingContainer(Keyed<N>(recorder: recorder, path: p(key), dictionary: false))
        }
        mutating func nestedUnkeyedContainer(forKey key: Key) -> UnkeyedEncodingContainer {
            recorder.use(p(key)); recorder.kind(p(key), "array")
            return Unkeyed(recorder: recorder, path: p(key))
        }
        mutating func superEncoder() -> Encoder { RecordingEncoder(recorder: recorder, path: path) }
        mutating func superEncoder(forKey key: Key) -> Encoder { RecordingEncoder(recorder: recorder, path: p(key)) }
    }

    struct Unkeyed: UnkeyedEncodingContainer {
        let recorder: Recorder
        let path: String
        var codingPath: [CodingKey] = []
        var count = 0
        var element: String { recorder.entry(path); return path + "[]" }

        mutating func encodeNil() throws { count += 1; recorder.miss(element, "nil") }
        mutating func encode<T: Encodable>(_ value: T) throws { count += 1; try descend(value, element, recorder) }
        mutating func encode(_ value: Bool) throws { count += 1; let e = element; recorder.use(e); recorder.kind(e, "bool") }
        mutating func encode(_ value: String) throws { count += 1; try descend(value, element, recorder) }
        mutating func encode(_ value: Double) throws { count += 1; let e = element; recorder.use(e); recorder.kind(e, "double") }
        mutating func encode(_ value: Int) throws { count += 1; let e = element; recorder.use(e); recorder.kind(e, "int") }
        mutating func encode(_ value: UInt64) throws { count += 1; let e = element; recorder.use(e); recorder.kind(e, "int") }
        mutating func nestedContainer<N: CodingKey>(keyedBy keyType: N.Type) -> KeyedEncodingContainer<N> {
            count += 1
            let e = element; recorder.kind(e, "object")
            return KeyedEncodingContainer(Keyed<N>(recorder: recorder, path: e, dictionary: false))
        }
        mutating func nestedUnkeyedContainer() -> UnkeyedEncodingContainer { count += 1; let e = element; recorder.kind(e, "array"); return Unkeyed(recorder: recorder, path: e) }
        mutating func superEncoder() -> Encoder { RecordingEncoder(recorder: recorder, path: element) }
    }

    struct Single: SingleValueEncodingContainer {
        let recorder: Recorder
        let path: String
        var codingPath: [CodingKey] = []
        mutating func encodeNil() throws { recorder.miss(path, "nil") }
        mutating func encode<T: Encodable>(_ value: T) throws {
            if let k = kind(of: value) { recorder.kind(path, k) }
            if isPrimitive(value) { return }
            try value.encode(to: RecordingEncoder(recorder: recorder, path: path))
        }
        mutating func encode(_ value: Bool) throws { recorder.kind(path, "bool") }
        mutating func encode(_ value: String) throws { recorder.kind(path, "string") }
        mutating func encode(_ value: Double) throws { recorder.kind(path, "double") }
        mutating func encode(_ value: Int) throws { recorder.kind(path, "int") }
        mutating func encode(_ value: UInt64) throws { recorder.kind(path, "int") }
    }
}
