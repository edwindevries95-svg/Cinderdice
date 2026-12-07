import Foundation
import XCTest

/// UT-LINT-01..02 (TR-7, TR-8, R-5): source rules for the combat and effect code. Heuristic, on the source text.
/// A line can opt out with a trailing `// lint: allow <reason>`; every opt-out is listed in the test output.
final class LintTests: XCTestCase {
    static let directories = ["Combat", "Effects", "Board", "Run", "Rewards", "Shop", "Events"]

    struct SourceLine { let file: String; let number: Int; let code: String; let allowed: Bool }

    /// The code of every line in the linted directories, without comments and string literals.
    func sourceLines() throws -> [SourceLine] {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CinderCore")
        var out: [SourceLine] = []
        for dir in Self.directories {
            let url = sources.appendingPathComponent(dir)
            let files = try FileManager.default.contentsOfDirectory(atPath: url.path).filter { $0.hasSuffix(".swift") }.sorted()
            XCTAssertFalse(files.isEmpty, dir)
            for file in files {
                let text = try String(contentsOf: url.appendingPathComponent(file), encoding: .utf8)
                var inBlockComment = false
                for (i, raw) in text.components(separatedBy: "\n").enumerated() {
                    let allowed = raw.contains("// lint: allow")
                    var code = ""
                    var inString = false
                    var chars = Array(raw)[...]
                    while let c = chars.first {
                        if inBlockComment {
                            if chars.starts(with: "*/") { inBlockComment = false; chars = chars.dropFirst(2) } else { chars = chars.dropFirst() }
                            continue
                        }
                        if inString {
                            if c == "\\" { chars = chars.dropFirst(2); continue }
                            if c == "\"" { inString = false; code.append("\"") }
                            chars = chars.dropFirst(); continue
                        }
                        if chars.starts(with: "//") { break }
                        if chars.starts(with: "/*") { inBlockComment = true; chars = chars.dropFirst(2); continue }
                        if c == "\"" { inString = true }
                        code.append(c); chars = chars.dropFirst()
                    }
                    out.append(SourceLine(file: "\(dir)/\(file)", number: i + 1, code: code, allowed: allowed))
                }
            }
        }
        return out
    }

    // MARK: UT-LINT-01

    /// No number literals other than 0 and 1 in Combat/ and Effects/: every number comes from BalanceConfig or content
    /// (TR-7). Unit conversions use named constants such as `Milli.scale`.
    func test_UT_LINT_01_noNumberLiterals() throws {
        let number = try NSRegularExpression(pattern: #"(?<![\w.])(\d[\d_]*(\.\d+)?([eE][+-]?\d+)?)(?![\w.])"#)
        var violations: [String] = []
        var optOuts: [String] = []
        for line in try sourceLines() {
            let range = NSRange(line.code.startIndex..., in: line.code)
            let literals = number.matches(in: line.code, range: range).compactMap { Range($0.range(at: 1), in: line.code).map { String(line.code[$0]) } }
            let bad = literals.filter { Double($0.replacingOccurrences(of: "_", with: "")).map { $0 != 0 && $0 != 1 } ?? true }
            guard !bad.isEmpty else { continue }
            let entry = "\(line.file):\(line.number): \(bad.joined(separator: ", "))"
            if line.allowed { optOuts.append(entry) } else { violations.append(entry) }
        }
        XCTAssertEqual(violations, [], "number literals outside BalanceConfig")
        print("UT-LINT-01 opt-outs:\n" + optOuts.joined(separator: "\n"))
    }

    // MARK: UT-LINT-02

    /// No iteration over a Dictionary or Set that draws, sums or emits, unless it is sorted first (TR-8, R-5):
    /// `for … in` / `.forEach` / `.reduce` on `.keys`, `.values`, a dictionary or set declared in the same file, or a
    /// known dictionary property of the model.
    func test_UT_LINT_02_noUnorderedIteration() throws {
        let lines = try sourceLines()
        let declaration = try NSRegularExpression(pattern: #"(?:var|let)\s+(\w+)\s*:\s*(?:\[[\w.<>? ]+:[^\]()]*\]|Set<|SortedSet<)"#)
        // Dictionaries and sets of the model that combat code may touch.
        var unordered: Set<String> = ["gear", "statGainsMilli", "training", "counts", "statStepsThisFloor", "flags", "extensions",
                                      "streams", "faceOverrides", "counters", "balance", "definitions"]
        for line in lines {
            for m in declaration.matches(in: line.code, range: NSRange(line.code.startIndex..., in: line.code)) {
                if let r = Range(m.range(at: 1), in: line.code) { unordered.insert(String(line.code[r])) }
            }
        }
        let names = unordered.sorted().joined(separator: "|")
        let loop = try NSRegularExpression(pattern: #"\bfor\s+.+?\s+in\s+(.+?)\s*(?:where\b.*)?\{"#)
        let call = try NSRegularExpression(pattern: #"(?:\b(?:\#(names))|\.keys|\.values)\s*(?:\??\.(?:forEach|reduce)\b)"#)
        let unorderedSource = try NSRegularExpression(pattern: #"(?:^|[.\s(])(?:\#(names))\s*$|\.keys\b|\.values\b"#)
        var violations: [String] = []
        for line in lines where !line.allowed {
            let range = NSRange(line.code.startIndex..., in: line.code)
            for m in loop.matches(in: line.code, range: range) {
                guard let r = Range(m.range(at: 1), in: line.code) else { continue }
                let expr = String(line.code[r])
                if expr.contains("sorted") { continue }
                if unorderedSource.firstMatch(in: expr, range: NSRange(expr.startIndex..., in: expr)) != nil {
                    violations.append("\(line.file):\(line.number): for … in \(expr)")
                }
            }
            if call.firstMatch(in: line.code, range: range) != nil, !line.code.contains("sorted") {
                violations.append("\(line.file):\(line.number): \(line.code.trimmingCharacters(in: .whitespaces))")
            }
        }
        XCTAssertEqual(violations, [], "unordered iteration in combat code")
    }

    /// The heuristics catch what they are meant to catch.
    func test_UT_LINT_heuristicsHaveTeeth() throws {
        let number = try NSRegularExpression(pattern: #"(?<![\w.])(\d[\d_]*(\.\d+)?([eE][+-]?\d+)?)(?![\w.])"#)
        func literals(_ s: String) -> [String] {
            number.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range(at: 1), in: s).map { String(s[$0]) } }
        }
        XCTAssertEqual(literals("let x = a * 1.2 + 10_000"), ["1.2", "10_000"])
        XCTAssertEqual(literals("let y = items[0] + 1"), ["0", "1"])
        XCTAssertEqual(literals("let z = value2 + x.0"), [])
        let declaration = try NSRegularExpression(pattern: #"(?:var|let)\s+(\w+)\s*:\s*(?:\[[\w.<>? ]+:[^\]()]*\]|Set<|SortedSet<)"#)
        func declares(_ s: String) -> Bool { declaration.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
        XCTAssertTrue(declares("var counts: [String: Int] = [:]"))
        XCTAssertTrue(declares("let seen: Set<ContentID> = []"))
        XCTAssertFalse(declares("let equipped: [(slot: GearSlot, piece: GearInstance)] = []"))
    }
}
