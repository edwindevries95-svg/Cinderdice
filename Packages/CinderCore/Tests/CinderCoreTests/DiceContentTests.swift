import Foundation
import XCTest
@testable import CinderCore

/// Fase 3 stap 2: validator rules added with the dice content (dieCounterAdd, isElite, CV-09 contexts,
/// structure dice). Fixture-based, like the other ContentValidatorRuleTests.
extension ContentValidatorRuleTests {
    func test_CV_04_dieCounterAddArguments() throws {
        let counters = #","counters":{"soul":{"scope":"allFaces","max":2}}"#
        func effect(_ args: String) -> String { #","effects":[{"trigger":"onCombatEnd","effect":{"dieCounterAdd":\#(args)}}]"# }
        func withEffect(_ id: String, _ args: String) -> String {
            die(id, die: counters).replacingOccurrences(of: #""tags":[],"#, with: #""tags":[]\#(effect(args)),"#)
        }
        let dice = [
            Self.bone,
            withEffect("die.ok", #"{"counter":"soul","amount":1}"#),
            withEffect("die.ok_face", #"{"counter":"soul","amount":2,"face":"random"}"#),
            withEffect("die.unknown_counter", #"{"counter":"growth","amount":1}"#),
            withEffect("die.zero", #"{"counter":"soul","amount":0}"#),
            withEffect("die.no_amount", #"{"counter":"soul"}"#),
            withEffect("die.bad_face", #"{"counter":"soul","amount":1,"face":6}"#),
            withEffect("die.no_counter", #"{"amount":1}"#),
        ]
        let d = try run(["core/die.json": "[\(dice.joined(separator: ","))]"])
        XCTAssertEqual(Set(d.errors.filter { $0.rule == "CV-04" }.compactMap(\.id)),
                       ["die.unknown_counter", "die.zero", "die.no_amount", "die.bad_face", "die.no_counter"],
                       d.map(\.description).joined(separator: "\n"))
    }

    func test_CV_06_isEliteNeedsChallenges() throws {
        let counters = #","counters":{"soul":{"scope":"allFaces","max":2}}"#
        func withEffect(_ id: String, _ extra: String) -> String {
            let e = #","effects":[{"trigger":"onKill","condition":{"isElite":true},"effect":{"dieCounterAdd":{"counter":"soul","amount":1}}\#(extra)}]"#
            return die(id, die: counters).replacingOccurrences(of: #""tags":[],"#, with: #""tags":[]\#(e),"#)
        }
        let dice = [
            Self.bone,
            withEffect("die.no_flag", ""),                                            // EXP condition without the flag
            withEffect("die.no_fallback", #","requires":["challenges"]"#),            // flag only on the effect: needs a fallback
            withEffect("die.skipped", #","requires":["challenges"],"fallback":null"#), // explicit: skip without the flag
        ]
        let d = try run(["core/die.json": "[\(dice.joined(separator: ","))]"])
        XCTAssertEqual(Set(d.errors.filter { $0.rule == "CV-06" }.compactMap(\.id)), ["die.no_flag", "die.no_fallback"],
                       d.map(\.description).joined(separator: "\n"))
    }

    /// CV-09 dominance is only checked against die.bone when the die can replace it in all of bone's contexts:
    /// a path-only or combat-only die with higher faces is a different role, not a strictly better bone die.
    func test_CV_09_dominanceOnlyInSharedContexts() throws {
        let dice = [
            Self.bone,
            die("die.windrunner", faces: "4,4,5,5,6,6", contexts: "path"),
            die("die.lead", faces: "4,4,5,5,6,6", contexts: "combat"),
            die("die.better_bone", faces: "4,4,5,5,6,6", contexts: "both"),
        ]
        let d = try run(["core/die.json": "[\(dice.joined(separator: ","))]"])
        XCTAssertEqual(Set(d.errors.filter { $0.rule == "CV-09" }.compactMap(\.id)), ["die.better_bone"],
                       d.map(\.description).joined(separator: "\n"))
    }
}

/// Fase 3 stap 2: the shipped dice content (CONTENT_CATALOG §5–§6) and the structure dice in BalanceConfig.
final class DiceContentTests: XCTestCase {
    func test_allDiceFacesAndRitesAreReady() throws {
        let db = try PackLoader.load(profile: .lab).database
        for kind in [ContentKind.die, .face, .combo, .rite] {
            XCTAssertEqual(db.all(kind).filter { !$0.isReady }.map(\.id), [], "\(kind) still has stubs")
        }
        XCTAssertEqual(db.all(.die).filter(\.isHeroDie).count, 25)
        XCTAssertEqual(db.all(.die).filter { !$0.isHeroDie }.count, 7, "enemy and system dice")
        XCTAssertEqual(db.all(.face).count, 9)
        XCTAssertEqual(db.all(.combo).count, 13)
        XCTAssertEqual(db.all(.rite).count, 11)
        XCTAssertEqual(ContentValidator(db, balance: try BalanceConfig.load(profile: .lab)).validate().errors, [])
    }

    func test_profilesKeepExpansionDiceSeparate() throws {
        let core = try PackLoader.load(profile: .core).database
        XCTAssertTrue(core.all(.die).allSatisfy { $0.pack == .core })
        XCTAssertNil(core["die.soul"]); XCTAssertNil(core["face.wild"]); XCTAssertNil(core["combo.ashflood"])
        XCTAssertEqual(core.all(.rite), [], "Wegrites are expansion content (X3)")
        XCTAssertEqual(core.ready(.combo).compactMap(\.comboData).map(\.rank).sorted(), Array(0...9), "core Slagrites rank 0–9")

        let expanded = try PackLoader.load(profile: .expanded).database
        XCTAssertTrue(expanded.ready(.rite).allSatisfy { $0.comboData?.context == .movement && $0.requires.contains(.wayRites) })
        XCTAssertTrue(expanded.ready(.combo).allSatisfy { $0.comboData?.context == .combat })
        for id: ContentID in ["face.fire", "face.frost", "face.storm", "die.ember", "die.frost", "die.storm"] {
            XCTAssertTrue(expanded[id]?.requires.contains(.elements) == true, "\(id) needs the elements flag")
        }
    }

    func test_specialDiceDeclareTheirMechanics() throws {
        let db = try PackLoader.load(profile: .lab).database
        let balance = try BalanceConfig.load(profile: .lab)
        func die(_ id: ContentID) throws -> DieData { try XCTUnwrap(db[id]?.dieData, "\(id)") }

        XCTAssertEqual(try die("die.iron").faces.map(\.value), [2, 2, 3, 4, 5, 5])
        XCTAssertEqual(try die("die.mirror").rule, .mirror)
        XCTAssertEqual(try die("die.twin").rule, .twin)
        XCTAssertEqual(try die("die.twin").slotCost, 2)
        XCTAssertEqual(try die("die.prism").rule, .prism)
        XCTAssertEqual(try die("die.hourglass").rule, .hourglass)
        XCTAssertEqual(db["die.hourglass"]?.balance["roundPivot"]?.doubleValue, 3)
        XCTAssertFalse(try die("die.cursed").rerollable)
        XCTAssertFalse(try die("die.ash").isEngravable)
        XCTAssertTrue(try die("die.iron").isEngravable)

        let blood = try die("die.blood")
        XCTAssertEqual(blood.faces(for: .combat).map(\.value), [3, 4, 5, 6, 7, 8])
        XCTAssertEqual(blood.faces(for: .path).map(\.value), [1, 2, 3, 4, 5, 6])

        let soul = try XCTUnwrap(try die("die.soul").counters?["soul"])
        XCTAssertEqual(soul.scope, .allFaces)
        XCTAssertEqual(soul.max.resolve(record: db["die.soul"]!.balance, balance: balance), Double(balance.caps.soulMax))
        let growth = try XCTUnwrap(try die("die.ash").counters?["growth"])
        XCTAssertEqual(growth.scope, .perFace)
        XCTAssertEqual(growth.max.resolve(record: db["die.ash"]!.balance, balance: balance), 3)

        XCTAssertEqual(try die("die.star").faces.compactMap(\.special), ["face.wild"])
        XCTAssertEqual(db["face.wild"]?.faceData?.role, .wild)
        XCTAssertEqual(try die("die.blessed").faces.filter { $0.special == "face.shield" }.count, 4)
        XCTAssertEqual(try die("die.crown").faces.last?.special, "face.crown")
    }

    func test_CV_15_structureDice() throws {
        let db = try PackLoader.load(profile: .core).database
        let balance = try BalanceConfig.load(profile: .core)
        XCTAssertEqual(ContentValidator(db, balance: balance).validateStructureDice(), [])
        XCTAssertEqual(balance.structure.defaultPathDice, ["die.bone", "die.bone"], "F3-4")

        let variant = try balance.with {
            $0.structure.defaultPathDice = ["die.iron", "die.nope"]   // combat-only, unknown
            $0.structure.startingDice = ["die.enemy.d6", "die.soul"]  // not a hero die, not in core
        }
        let d = ContentValidator(db, balance: variant).validateStructureDice()
        XCTAssertEqual(d.count, 4, d.map(\.description).joined(separator: "\n"))
        XCTAssertTrue(d.allSatisfy { $0.rule == "CV-15" && $0.severity == .error })
    }

    /// The exact Slagrite distribution from Tools/combo_odds.py (fixture) only names ready core Slagrites and
    /// covers all 6ⁿ rolls. Step 6 compares the ComboDetector against these counts.
    func test_comboOddsFixtureMatchesContent() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/combo_odds", withExtension: "json"))
        let fixture = try JSONValue.parse(String(decoding: try Data(contentsOf: url), as: UTF8.self))
        let core = try PackLoader.load(profile: .core).database
        let tables = try XCTUnwrap(fixture.objectValue)
        XCTAssertEqual(tables.keys.sorted(), ["1", "2", "3", "4", "5"])
        for (n, table) in tables {
            let counts = try XCTUnwrap(table["counts"]?.objectValue)
            XCTAssertEqual(counts.values.compactMap(\.intValue).reduce(0, +), table["rolls"]?.intValue)
            XCTAssertEqual(table["rolls"]?.intValue, Int(pow(6.0, Double(Int(n)!))))
            for id in counts.keys { XCTAssertEqual(core[ContentID(id)]?.isReady, true, id) }
            for (id, mult) in [("combo.pair", 1.3), ("combo.five", 3.5)] {
                XCTAssertEqual(core[ContentID(id)]?.balance["mult"]?.doubleValue, mult, "combo_odds.py uses the content mults")
            }
        }
    }

    /// Special die behaviour lives in content (`die.rule`, `counters`, faces), never as `if id == …` in the dice
    /// code (PHASE3_PLAN, risks). The only allowed ID is `face.plain`, the explicit "no special face" marker.
    func test_diceCodeContainsNoContentIDs() throws {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/CinderCore/Dice").standardized
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThanOrEqual(files.count, 7, "found the dice sources")
        let kinds = ContentKind.allCases.map(\.rawValue).joined(separator: "|")
        let pattern = try NSRegularExpression(pattern: "\"(\(kinds))\\.[a-z0-9_.]+\"")
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            let ids = pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { (text as NSString).substring(with: $0.range) }
            XCTAssertEqual(ids.filter { $0 != "\"face.plain\"" }, [], file.lastPathComponent)
        }
    }
}
