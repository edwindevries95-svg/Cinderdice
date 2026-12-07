import Foundation
import XCTest
@testable import CinderCore

/// Fase 3 stap 1: the dice schema (rules, counters, context faces, combinations) and validator rules CV-15/CV-16.
extension ContentValidatorRuleTests {
    /// A ready hero die with standard faces; `die` adds fields to the die object, `record` to the record.
    func die(_ id: String, die: String = "", record: String = "", faces: String = "1,2,3,4,5,6", contexts: String = "combat",
             slotCost: Int = 1) -> String {
        let fs = faces.split(separator: ",").map { "{\"value\":\($0)}" }.joined(separator: ",")
        return #"{"id":"\#(id)","pack":"core","status":"ready","origin":"X","name":"loc:\#(id).name","description":"loc:\#(id).desc","rarity":"common","tags":[],"balance":{"price":25\#(record)},"die":{"faces":[\#(fs)],"contexts":"\#(contexts)","rerollable":true,"slotCost":\#(slotCost),"identity":{"role":"loc:r","advantage":"loc:a","drawback":"loc:d"}\#(die)}}"#
    }

    func combo(_ id: String, pattern: String, rank: Int, minDice: Int, mult: String = #","balance":{"mult":1.5}"#,
               context: String = "combat", kind: String = "combo", pack: String = "core") -> String {
        #"{"id":"\#(id)","pack":"\#(pack)","status":"ready","origin":"X","name":"loc:\#(id).name","description":"loc:\#(id).desc","tags":[]\#(mult),"\#(kind)":{"context":"\#(context)","pattern":\#(pattern),"rank":\#(rank),"minDice":\#(minDice),"scoring":"matched"}}"#
    }

    static let loose = #"{"type":"none"}"#

    func test_CV_15_validMechanicsPass() throws {
        let dice = [
            Self.bone,
            die("die.mirror", die: #","rule":"mirror""#),
            die("die.twin", die: #","rule":"twin""#, slotCost: 2),
            die("die.hourglass", die: #","rule":"hourglass""#, record: #","roundPivot":3"#),
            die("die.soul", die: #","counters":{"soul":{"scope":"allFaces","max":"@caps.soulMax"}}"#),
            die("die.ash", die: #","engravable":false,"counters":{"growth":{"scope":"perFace","max":"{growthMax}"}}"#, record: #","growthMax":3"#),
            die("die.blood", die: #","pathFaces":[{"value":1},{"value":2},{"value":3},{"value":4},{"value":5},{"value":6}]"#,
                faces: "0,4,5,6,7,8", contexts: "both"), // not dominating die.bone: no drawback effect needed here
        ]
        let d = try run(["core/die.json": "[\(dice.joined(separator: ","))]"])
        XCTAssertEqual(d.errorsBesidesCV19, [], d.map(\.description).joined(separator: "\n"))
        XCTAssertFalse(d.warnings.contains { $0.message.contains("growthMax") || $0.message.contains("roundPivot") }, "used balance keys are not 'unused'")
    }

    func test_CV_15_brokenMechanics() throws {
        let dice = [
            Self.bone,
            die("die.twin_one_slot", die: #","rule":"twin""#),                                   // twin needs slotCost ≥ 2
            die("die.path_mirror", die: #","rule":"mirror""#, contexts: "path"),                // rule needs combat
            die("die.no_pivot", die: #","rule":"hourglass""#),                                  // missing balance.roundPivot
            die("die.bad_counter", die: #","counters":{"soul":{"scope":"allFaces","max":"{nope}"}}"#),
            die("die.dotted", die: #","counters":{"a.b":{"scope":"none","max":1}}"#),
            die("die.short_path", die: #","pathFaces":[{"value":1}]"#, contexts: "both"),
            die("die.combat_path", die: #","pathFaces":[{"value":1},{"value":1},{"value":1},{"value":1},{"value":1},{"value":1}]"#),
        ]
        let d = try run(["core/die.json": "[\(dice.joined(separator: ","))]"])
        let ids = Set(d.errors.filter { $0.rule == "CV-15" }.compactMap(\.id))
        XCTAssertEqual(ids, ["die.twin_one_slot", "die.path_mirror", "die.no_pivot", "die.bad_counter", "die.dotted",
                             "die.short_path", "die.combat_path"], d.map(\.description).joined(separator: "\n"))
    }

    func test_CV_15_unknownRuleAndBadNumberRef() throws {
        let d = try run(["core/die.json": "[\(Self.bone),\(die("die.x", die: #","rule":"teleport""#)),\(die("die.y", die: #","counters":{"c":{"scope":"none","max":"lots"}}"#))]"])
        let ids = Set(d.errors.filter { $0.rule == "CV-03" }.compactMap(\.id))
        XCTAssertEqual(ids, ["die.x", "die.y"], "an unknown rule or number form is a schema error")
    }

    func test_CV_15_balanceReferenceCheckedWithConfig() throws {
        _ = try run(["core/die.json": "[\(Self.bone),\(die("die.soul", die: #","counters":{"soul":{"scope":"allFaces","max":"@caps.noSuchCap"}}"#))]"])
        let db = try PackLoader.load(packs: RulesetProfile.lab.packs, profile: .lab, from: root).database
        XCTAssertEqual(ContentValidator(db).validate().errors.filter { $0.rule == "CV-15" }, [], "without BalanceConfig @refs are not checked")
        let withConfig = ContentValidator(db, balance: try BalanceConfig.load(profile: .core)).validate()
        XCTAssertTrue(withConfig.errors.contains { $0.rule == "CV-15" && $0.message.contains("caps.noSuchCap") })
    }

    func test_CV_16_validTable() throws {
        let combos = [
            combo("combo.loose", pattern: Self.loose, rank: 0, minDice: 1, mult: #","balance":{"mult":1.0}"#),
            combo("combo.pair", pattern: #"{"type":"ofAKind","n":2}"#, rank: 1, minDice: 2),
            combo("combo.two_pair", pattern: #"{"type":"twoPair"}"#, rank: 3, minDice: 4),
            combo("combo.straight", pattern: #"{"type":"straight","n":3}"#, rank: 2, minDice: 3),
        ]
        let rites = [combo("rite.snake", pattern: #"{"type":"contains","values":[1,1]}"#, rank: 7, minDice: 2, mult: "",
                           context: "movement", kind: "rite", pack: "expansion")]
        let d = try run(["core/combo.json": "[\(combos.joined(separator: ","))]", "expansion/rite.json": "[\(rites.joined(separator: ","))]"])
        XCTAssertEqual(d.errorsBesidesCV19, [], d.map(\.description).joined(separator: "\n"))
    }

    func test_CV_16_brokenCombinations() throws {
        let combos = [
            combo("combo.loose", pattern: Self.loose, rank: 0, minDice: 1, mult: #","balance":{"mult":1.0}"#),
            combo("combo.second_loose", pattern: Self.loose, rank: 0, minDice: 1, mult: #","balance":{"mult":1.0}"#),  // table: two fallbacks, same rank+pattern
            combo("combo.no_mult", pattern: #"{"type":"ofAKind","n":2}"#, rank: 1, minDice: 2, mult: ""),
            combo("combo.lowers", pattern: #"{"type":"ofAKind","n":3}"#, rank: 4, minDice: 3, mult: #","balance":{"mult":0.5}"#),
            combo("combo.seven_kind", pattern: #"{"type":"ofAKind","n":7}"#, rank: 9, minDice: 7),
            combo("combo.too_few", pattern: #"{"type":"fullHouse"}"#, rank: 6, minDice: 3),
            combo("combo.wrong_context", pattern: #"{"type":"twoPair"}"#, rank: 3, minDice: 4, context: "movement"),
            combo("combo.extra_param", pattern: #"{"type":"twoPair","n":2}"#, rank: 3, minDice: 4),
        ]
        let d = try run(["core/combo.json": "[\(combos.joined(separator: ","))]"])
        let cv16 = d.errors.filter { $0.rule == "CV-16" }
        XCTAssertEqual(Set(cv16.compactMap(\.id)), ["combo.second_loose", "combo.no_mult", "combo.lowers", "combo.seven_kind",
                                                    "combo.too_few", "combo.wrong_context", "combo.extra_param"],
                       d.map(\.description).joined(separator: "\n"))
        XCTAssertTrue(cv16.contains { $0.id == nil && $0.message.contains("exactly one") }, "table-level check")
    }

    func test_CV_16_unknownPatternIsSchemaError() throws {
        let d = try run(["core/combo.json": "[\(combo("combo.loose", pattern: #"{"type":"rainbow"}"#, rank: 0, minDice: 1))]"])
        XCTAssertTrue(d.errors.contains { $0.rule == "CV-03" && $0.id == "combo.loose" })
    }

    func test_numberRefForms() throws {
        let refs = try JSONValue.parse(#"[2, 0.5, "{x}", "@caps.soulMax"]"#).decode([NumberRef].self)
        XCTAssertEqual(refs, [.literal(2), .literal(0.5), .placeholder("x"), .balance("caps.soulMax")])
        let balance = try BalanceConfig.load(profile: .core)
        XCTAssertEqual(refs.map { $0.resolve(record: ["x": 7], balance: balance) }, [2, 0.5, 7, Double(balance.caps.soulMax)])
        XCTAssertNil(NumberRef.placeholder("y").resolve(record: [:], balance: balance))
        XCTAssertEqual(try JSONValue.encode(refs).decode([NumberRef].self), refs, "round-trip")
    }
}
