import Foundation
import XCTest
@testable import CinderCore

/// Fase 4 step 1: combat content schema (CV-17, CV-18), with a deliberately broken fixture per rule.
final class CombatSchemaTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-combat-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try write("tags.json", #"{"tags":["atk","risk","combo"],"resonanceTags":["combo"]}"#)
        try write("deprecated.json", #"{"entries":[]}"#)
        for pack in PackID.allCases {
            try FileManager.default.createDirectory(at: root.appendingPathComponent("\(pack.rawValue)/loc"), withIntermediateDirectories: true)
        }
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    func write(_ path: String, _ text: String) throws { try Data(text.utf8).write(to: root.appendingPathComponent(path)) }

    /// Writes the files plus an enemy die, d6 hero die and a Pair rite, generates EN/NL loc and validates with the
    /// core BalanceConfig.
    func run(_ files: [String: String]) throws -> [ContentDiagnostic] {
        var all = files
        all["core/die.json"] = all["core/die.json"] ?? "[\(Self.enemyDie),\(Self.heroDie)]"
        all["core/combo.json"] = all["core/combo.json"] ?? "[\(Self.pair),\(Self.loose)]"
        var keys = Set<String>()
        for (path, text) in all {
            try write(path, text)
            for m in text.matches(of: /"loc:([a-zA-Z0-9_.]+)"/) { keys.insert(String(m.1)) }
        }
        let obj = "{" + keys.sorted().map { "\"\($0)\":\"t\"" }.joined(separator: ",") + "}"
        try write("core/loc/en.json", obj)
        try write("core/loc/nl.json", obj)
        let result = try PackLoader.load(packs: [.core], profile: .core, from: root)
        return result.diagnostics + ContentValidator(result.database, balance: try BalanceConfig.load(profile: .core)).validate()
    }

    static let enemyDie = #"{"id":"die.enemy.d6","pack":"core","status":"ready","origin":"X","name":"loc:a","description":"loc:b","tags":[],"die":{"faces":[{"value":1},{"value":2},{"value":3},{"value":4},{"value":5},{"value":6}],"contexts":"combat","rerollable":false,"slotCost":1}}"#
    static let heroDie = #"{"id":"die.bone","pack":"core","status":"ready","origin":"X","name":"loc:c","description":"loc:d","rarity":"common","tags":[],"balance":{"price":25},"die":{"faces":[{"value":1},{"value":2},{"value":3},{"value":4},{"value":5},{"value":6}],"contexts":"both","rerollable":true,"slotCost":1,"identity":{"role":"loc:r","advantage":"loc:a","drawback":"loc:d"}}}"#
    static let pair = #"{"id":"combo.pair","pack":"core","status":"ready","origin":"X","name":"loc:e","description":"loc:f","tags":[],"balance":{"mult":1.3},"combo":{"context":"combat","pattern":{"type":"ofAKind","n":2},"minDice":2,"rank":1,"scoring":"matched"}}"#

    static let loose = #"{"id":"combo.loose","pack":"core","status":"ready","origin":"X","name":"loc:g","description":"loc:h","tags":[],"balance":{"mult":1.0},"combo":{"context":"combat","pattern":{"type":"none"},"minDice":1,"rank":0,"scoring":"all"}}"#

    func ready(_ id: String, _ extra: String) -> String {
        #"{"id":"\#(id)","pack":"core","status":"ready","origin":"X","name":"loc:\#(id).name","description":"loc:\#(id).desc","tags":[]\#(extra)}"#
    }

    func errors(_ d: [ContentDiagnostic], _ rule: String) -> [ContentDiagnostic] { d.errors.filter { $0.rule == rule } }
    func ids(_ d: [ContentDiagnostic], _ rule: String) -> Set<ContentID> { Set(errors(d, rule).compactMap(\.id)) }
    func dump(_ d: [ContentDiagnostic]) -> String { d.map(\.description).joined(separator: "\n") }

    // MARK: Valid fixtures

    static let validBoss = #","boss":{"stats":{"def":3,"evasion":0.0,"speed":1.0},"dice":["die.enemy.d6","die.enemy.d6"],"phases":[{"effects":[{"trigger":"onPotionUsed","subject":"opponent","effect":{"custom":{"id":"boss.b","rule":"potionHeal","mult":0.5}}}]},{"atHPPct":"@scaling.boss.phase2AtHPPct","addDice":["die.enemy.d6"],"addStats":{"speed":0.5},"effects":[{"trigger":"onRoundStart","condition":{"roundEvery":{"n":3,"offset":0}},"effect":{"addShield":{"pctMaxHP":0.1}}}]},{"atHPPct":0.2}]}"#

    func test_CV_17_18_validCombatRecordsPass() throws {
        // The valid stage carries an ID with a `scaling.stageBase` in the core balance (CV-22, F5-134).
        let enemy = ready("enemy.e", #","enemy":{"stats":{"hp":40,"atk":5,"def":0,"evasion":0.05,"speed":1.3},"dice":["die.enemy.d6","die.enemy.d6"],"traits":["trait.t"],"stages":["stage.gravefields"]}"#)
        let trait = ready("trait.t", #","balance":{"m":2.0},"effects":[{"trigger":"onStrike","condition":{"roundEvery":{"n":3,"offset":0}},"effect":{"modifyStrike":{"mult":"{m}"}},"stacking":"multiplicative"}]"#)
        let stage = ready("stage.gravefields", #","stage":{"order":1,"boss":"boss.b"}"#)
        let base = ready("gearBase.g", #","gearBase":{"slot":"weapon","primary":"atk","archetype":{"strong":"atk","weak":"speed"}}"#)
        let gear = ready("gear.weapon.w", #","rarity":"legendary","gear":{"base":"gearBase.g"},"effects":[{"trigger":"onStrike","condition":{"strikeEvery":{"n":5}},"effect":{"modifyStrike":{"mult":2,"crit":"natural"}},"stacking":"multiplicative"}]"#)
        let pet = ready("pet.p", #","balance":{"cooldown":2},"pet":{"role":"damage","ability":{"trigger":"onCombatRoll","condition":{"comboAtLeast":"combo.pair"},"effect":{"dealDamage":{"atkMult":0.6}}}}"#)
        let relic = ready("relic.r", #","rarity":"legendary","effects":[{"trigger":"onDamageTaken","effect":{"surviveLethal":{"hp":1}},"budget":{"scope":"perRun","max":1}}]"#)
        let d = try run(["core/enemy.json": "[\(enemy)]", "core/trait.json": "[\(trait)]", "core/stage.json": "[\(stage)]",
                         "core/boss.json": "[\(ready("boss.b", Self.validBoss))]", "core/gearBase.json": "[\(base)]",
                         "core/gear.json": "[\(gear)]", "core/pet.json": "[\(pet)]", "core/relic.json": "[\(relic)]"])
        XCTAssertEqual(d.errorsBesidesCV19, [], dump(d))
        let db = try PackLoader.load(packs: [.core], profile: .core, from: root).database
        let boss = try XCTUnwrap(db["boss.b"]?.bossData)
        XCTAssertEqual(boss.phases.count, 3)
        XCTAssertEqual(boss.phases[1].atHPPct, .balance("scaling.boss.phase2AtHPPct"))
        XCTAssertEqual(boss.phases[0].effects.first?.subject, .opponent)
        XCTAssertEqual(db["boss.b"]?.allEffects.map(\.path), ["boss.phases[0].effects[0]", "boss.phases[1].effects[0]"])
        XCTAssertEqual(db["pet.p"]?.petData?.role, .damage)
        XCTAssertEqual(db["pet.p"]?.allEffects.map(\.path), ["pet.ability"])
        XCTAssertEqual(db["gear.weapon.w"]?.gearData?.base, "gearBase.g")
        XCTAssertEqual(db["gearBase.g"]?.gearBaseData?.archetype, GearArchetype(strong: "atk", weak: "speed"))
    }

    // MARK: CV-19 (step 5.4-2, F5-48)

    /// Every gear slot needs a ready base in the profile; a stub base does not count, and there is no fallback.
    func test_CV_19_everyGearSlotHasAReadyBase() throws {
        func base(_ name: String, _ slot: String, status: String = "ready") -> String {
            status == "ready" ? ready("gearBase.\(name)", #","gearBase":{"slot":"\#(slot)","primary":"atk"}"#)
                : #"{"id":"gearBase.\#(name)","pack":"core","status":"stub","name":"loc:gearBase.\#(name).name","tags":[]}"#
        }
        let some = try run(["core/gearBase.json": "[\(base("a", "weapon")),\(base("b", "gloves")),\(base("c", "boots", status: "stub"))]"])
        XCTAssertEqual(errors(some, "CV-19").map(\.message), ["profile core has no ready gearBase for slot 'shield'",
                                                             "profile core has no ready gearBase for slot 'boots'"])
        let none = try run(["core/gearBase.json": "[]"])
        XCTAssertEqual(errors(none, "CV-19").count, 4, "a profile without gear bases is rejected too")
        let all = try run(["core/gearBase.json": "[\(base("a", "weapon")),\(base("b", "shield")),\(base("c", "gloves")),\(base("d", "boots"))]"])
        XCTAssertEqual(errors(all, "CV-19"), [], dump(all))
        for profile in RulesetProfile.allCases {
            let db = try PackLoader.load(profile: profile).database
            XCTAssertEqual(ContentValidator(db).validateGearSlots(), [], "\(profile)")
        }
    }

    // MARK: CV-17

    func test_CV_17_brokenEnemies() throws {
        let noDice = ready("enemy.a", #","enemy":{"stats":{"hp":40,"atk":5,"def":0,"evasion":0.0,"speed":1.0},"dice":[],"traits":[],"stages":["stage.s"]}"#)
        let heroDie = ready("enemy.b", #","enemy":{"stats":{"hp":40,"atk":5,"def":0,"evasion":0.0,"speed":1.0},"dice":["die.bone"],"traits":[],"stages":["stage.s"]}"#)
        let badStats = ready("enemy.c", #","enemy":{"stats":{"hp":0,"atk":5,"def":-1,"evasion":0.9,"speed":3.0},"dice":["die.enemy.d6"],"traits":[],"stages":["stage.s"]}"#)
        let badRefs = ready("enemy.d", #","enemy":{"stats":{"hp":40,"atk":5,"def":0,"evasion":0.0,"speed":1.0},"dice":["die.enemy.d6"],"traits":["die.bone"],"stages":[]}"#)
        let stage = ready("stage.s", #","stage":{"order":1,"boss":"boss.b"}"#)
        let d = try run(["core/enemy.json": "[\(noDice),\(heroDie),\(badStats),\(badRefs)]", "core/stage.json": "[\(stage)]",
                         "core/boss.json": "[\(ready("boss.b", Self.validBoss))]"])
        XCTAssertEqual(ids(d, "CV-17"), ["enemy.a", "enemy.b", "enemy.c", "enemy.d"], dump(d))
        XCTAssertEqual(errors(d, "CV-17").filter { $0.id == "enemy.c" }.count, 4, "hp, def, evasion, speed")
    }

    func test_CV_17_brokenBosses() throws {
        func boss(_ id: String, _ phases: String) -> String {
            ready(id, #","boss":{"stats":{"def":3,"evasion":0.0,"speed":1.0},"dice":["die.enemy.d6"],"phases":"# + phases + "}")
        }
        let none = boss("boss.a", "[]")
        let thresholdOnPhase1 = boss("boss.b", #"[{"atHPPct":0.9}]"#)
        let rising = boss("boss.c", #"[{},{"atHPPct":0.2},{"atHPPct":0.5}]"#)
        let missing = boss("boss.d", #"[{},{"addStats":{"speed":0.5}}]"#)
        let badStat = boss("boss.e", #"[{},{"atHPPct":0.5,"addStats":{"maxHP":10}}]"#)
        let badBalance = boss("boss.f", #"[{},{"atHPPct":"@scaling.boss.nope"}]"#)
        let d = try run(["core/boss.json": "[\(none),\(thresholdOnPhase1),\(rising),\(missing),\(badStat),\(badBalance)]"])
        XCTAssertEqual(ids(d, "CV-17"), ["boss.a", "boss.b", "boss.c", "boss.d", "boss.e", "boss.f"], dump(d))
    }

    /// F4-77: a boss cannot flee. A `custom` boss rule must be a known boss rule (a flee rule is not one), and a boss
    /// has no traits (so no `trait.flee`): CV-03.
    func test_CV_17_aBossCannotFlee() throws {
        let fleeRule = ready("boss.a", #","boss":{"stats":{"def":3,"evasion":0.0,"speed":1.0},"dice":["die.enemy.d6"],"phases":[{"effects":[{"trigger":"onRoundEnd","effect":{"custom":{"id":"boss.a","rule":"flee","round":4}}}]}]}"#)
        let withTraits = ready("boss.b", #","boss":{"stats":{"def":3,"evasion":0.0,"speed":1.0},"dice":["die.enemy.d6"],"traits":["trait.flee"],"phases":[{}]}"#)
        let d = try run(["core/boss.json": "[\(fleeRule),\(withTraits)]"])
        XCTAssertEqual(ids(d, "CV-17"), ["boss.a"], dump(d))
        XCTAssertTrue(errors(d, "CV-17").contains { $0.message.contains("a boss cannot flee") }, dump(d))
        XCTAssertTrue(d.errors.contains { $0.rule == "CV-03" && $0.id == "boss.b" && $0.message.contains("boss.traits") }, dump(d))
        XCTAssertEqual(BossRules.rules, ["potionHeal", "rerollCost"])
    }

    func test_CV_17_brokenGearAndPets() throws {
        let badBase = ready("gearBase.a", #","gearBase":{"slot":"weapon","primary":"luck","archetype":{"strong":"atk","weak":"atk"}}"#)
        let noPrimaryNoEffect = ready("gearBase.b", #","gearBase":{"slot":"boots"}"#)
        let wrongBase = ready("gear.weapon.c", #","rarity":"rare","gear":{"base":"die.bone"},"effects":[{"trigger":"passive","effect":{"statAdd":{"stat":"atk","amount":1}}}]"#)
        let noEffect = ready("gear.weapon.d", #","rarity":"rare","gear":{"base":"gearBase.b"}"#)
        let noCooldown = ready("pet.e", #","pet":{"role":"heal","ability":{"trigger":"onRoundStart","effect":{"healPct":{"pct":0.08}}}}"#)
        let budgeted = ready("pet.f", #","balance":{"cooldown":0},"pet":{"role":"heal","ability":{"trigger":"onRoundStart","effect":{"healPct":{"pct":0.08}},"budget":{"scope":"perRound","max":1}}}"#)
        let d = try run(["core/gearBase.json": "[\(badBase),\(noPrimaryNoEffect)]", "core/gear.json": "[\(wrongBase),\(noEffect)]",
                         "core/pet.json": "[\(noCooldown),\(budgeted)]"])
        XCTAssertEqual(ids(d, "CV-17"), ["gearBase.a", "gearBase.b", "gear.weapon.c", "gear.weapon.d", "pet.e", "pet.f"], dump(d))
        XCTAssertEqual(errors(d, "CV-17").filter { $0.id == "pet.f" }.count, 2, "cooldown 0 and a budget on the ability")
    }

    func test_CV_17_schemaErrorsAreCV03() throws {
        let unknownField = ready("boss.a", #","boss":{"stats":{"def":3,"evasion":0.0,"speed":1.0},"dice":["die.enemy.d6"],"phases":[{"hp":5}]}"#)
        let badRole = ready("pet.b", #","balance":{"cooldown":2},"pet":{"role":"tank","ability":{"trigger":"onRoundStart","effect":{"heal":1}}}"#)
        let badSubject = ready("trait.c", #","effects":[{"trigger":"onHit","subject":"both","effect":{"heal":1}}]"#)
        let badSlot = ready("gearBase.d", #","gearBase":{"slot":"ring","primary":"atk"}"#)
        let d = try run(["core/boss.json": "[\(unknownField)]", "core/pet.json": "[\(badRole)]", "core/trait.json": "[\(badSubject)]",
                         "core/gearBase.json": "[\(badSlot)]"])
        XCTAssertEqual(ids(d, "CV-03"), ["boss.a", "pet.b", "trait.c", "gearBase.d"], dump(d))
    }

    // MARK: CV-18

    func test_CV_18_brokenEffectArguments() throws {
        func bless(_ id: String, _ effect: String, condition: String? = nil, extra: String = "") -> String {
            let cond = condition.map { #","condition":"# + $0 } ?? ""
            return ready(id, #","rarity":"common","effects":[{"trigger":"onStrike"\#(cond),"effect":\#(effect)\#(extra)}]"#)
        }
        let cases: [(String, String, String?)] = [
            ("bless.a", #"{"statMul":{"stat":"atk","amount":0.1,"pct":true}}"#, nil),              // unknown argument
            ("bless.b", #"{"modifyStrike":{"crit":"maybe"}}"#, nil),                               // crit mode
            ("bless.c", #"{"modifyStrike":{}}"#, nil),                                             // empty
            ("bless.d", #"{"addShield":{"amount":5,"pctMaxHP":0.1}}"#, nil),                       // two forms
            ("bless.e", #"{"selfDamage":{"pctMaxHP":0.05,"minHP":0}}"#, nil),                      // F4-12
            ("bless.g", #"{"custom":{"id":"bless.g"}}"#, nil),                                     // custom on a blessing
            ("bless.h", #"{"critRangeAdd":{"amount":1.5}}"#, nil),                                 // whole number
            ("bless.i", #"{"heal":1}"#, #"{"roundEvery":{"n":3,"offset":3}}"#),                    // offset ≥ n
            ("bless.j", #"{"heal":1}"#, #"{"strikeEvery":{"n":1}}"#),                              // n ≥ 2
            ("bless.k", #"{"heal":1}"#, #"{"hpBelowPct":1.5}"#),                                    // 0 < p < 1
            ("bless.l", #"{"heal":1}"#, #"{"and":[{"valueIs":12}]}"#),                              // nested
            ("bless.m", #"{"removeEnemyDie":{"count":1,"when":"later"}}"#, nil),
            ("bless.n", #"{"applyStatus":{"status":"scorch","stacks":0}}"#, nil),
            ("bless.o", #"{"addShield":{"valueMult":"@combat.nope"}}"#, nil),                      // BalanceConfig path
        ]
        let records = cases.map { bless($0.0, $0.1, condition: $0.2) }
        let subject = ready("trait.p", #","effects":[{"trigger":"onRoundStart","subject":"opponent","effect":{"heal":1}}]"#)
        let wrongCustomID = ready("trait.q", #","effects":[{"trigger":"onRoundEnd","effect":{"custom":{"id":"trait.other"}}}]"#)
        let fallback = ready("bless.r", #","rarity":"common","effects":[{"trigger":"onStrike","requires":["emberRerolls"],"effect":{"gainEmber":1},"fallback":{"gainGold":{"amount":0}}}]"#)
        let d = try run(["core/bless.json": "[\(records.joined(separator: ",")),\(fallback)]",
                         "core/trait.json": "[\(subject),\(wrongCustomID)]"])
        let expected = Set(cases.map { ContentID($0.0) }).union(["trait.p", "trait.q", "bless.r"])
        XCTAssertEqual(ids(d, "CV-18"), expected, dump(d))
        XCTAssertFalse(ids(d, "CV-18").contains("bless.f"))
    }

    func test_CV_05_placeholderInCombatArgument() throws {
        let missing = ready("bless.f", #","rarity":"common","effects":[{"trigger":"onStrike","effect":{"bonusDamage":{"atkMult":"{missing}"}}}]"#)
        let phase = ready("boss.g", #","boss":{"stats":{"def":3,"evasion":0.0,"speed":1.0},"dice":["die.enemy.d6"],"phases":[{},{"atHPPct":"{phase2}"}]}"#)
        let d = try run(["core/bless.json": "[\(missing)]", "core/boss.json": "[\(phase)]"])
        XCTAssertEqual(ids(d, "CV-05"), ["bless.f", "boss.g"], dump(d))
        XCTAssertEqual(ids(d, "CV-18"), [], "a missing placeholder is CV-05 only")
    }

    func test_CV_18_existingContentShapesStayValid() throws {
        // Shapes used by Fase 3 content (dice and faces) must keep passing.
        let shapes = [#"{"selfDamage":{"pctMaxHP":0.02,"minHP":1}}"#, #"{"modifyStrike":{"echoValueMult":"@combat.echoMultiplierEchoDie"}}"#,
                      #"{"modifyStrike":{"noStrike":true}}"#, #"{"gainGold":{"perLastValue":3}}"#, #"{"addShield":{"valueMult":"@combat.shieldFaceMultiplier"}}"#,
                      #"{"statAdd":{"stat":"counter","amount":0.05,"perPip":true}}"#, #"{"applyStatus":"scorch"}"#, #"{"heal":2}"#]
        let records = shapes.enumerated().map { ready("bless.s\($0)", #","rarity":"common","effects":[{"trigger":"onStrike","effect":\#($1)}]"#) }
        let d = try run(["core/bless.json": "[\(records.joined(separator: ","))]"])
        XCTAssertEqual(d.errorsBesidesCV19, [], dump(d))
    }

    // MARK: Real content (Fase 4 step 1)

    func test_referenceSetAndCombatContentReady() throws {
        let db = try PackLoader.load(profile: .core).database
        let referenceSet: [ContentID] = ["bless.sun", "bless.stone", "bless.anvil", "bless.pairs", "bless.ember", "relic.splinter_one",
                                         "relic.thorn_seal", "relic.cup_moss", "relic.last_stand", "relic.mourning_crown", "gearBase.axe",
                                         "gearBase.dagger", "gearBase.hammer", "gear.weapon.toll_crown_sword", "pet.ash_raven", "pet.grave_hound"]
        for id in referenceSet { XCTAssertEqual(db[id]?.isReady, true, "\(id) (F4-5)") }
        XCTAssertEqual(db["gearBase.sword"]?.isReady, true, "base of the Kroonzwaard")
        XCTAssertEqual(db.ready(.trait).count, 10, "all CORE traits")
        XCTAssertEqual(db.ready(.boss).map(\.id), ["boss.extinguished_star", "boss.mother_of_chains", "boss.pale_toll"], "F4-6")
        XCTAssertEqual(db.enemyPool(of: "stage.gravefields").filter(\.isReady).map(\.id),
                       ["enemy.ash_wraith", "enemy.chain_knight", "enemy.cleaver_knight", "enemy.grave_crawler", "enemy.mourning_wolf"],
                       "Kliefridder since F6-7")
        // The special encounters stay stubs (F4-6); the Stage 2–3 enemies are ready since step 5.10 (F5-127).
        for id: ContentID in ["enemy.shadow_warden", "enemy.champion", "enemy.thief"] {
            XCTAssertEqual(db[id]?.isReady, false, "\(id)")
        }
        for id: ContentID in ["enemy.bell_ringer", "enemy.cinder_witch"] { XCTAssertEqual(db[id]?.isReady, true, "\(id) (F5-127)") }
        let star = try XCTUnwrap(db["boss.extinguished_star"]?.bossData)
        XCTAssertEqual(star.dice.count, 4)
        XCTAssertEqual(star.phases.count, 2)
        XCTAssertEqual(star.phases[1].addDice, ["die.enemy.d6"])
        XCTAssertEqual(db["pet.grave_hound"]?.balance["cooldown"]?.intValue, 4, "3 → 4 since F6-11")
        XCTAssertEqual(db["trait.potion_leech"]?.effects.first?.subject, .opponent)
        XCTAssertEqual(db.counts.ready, 144, "33 from Fase 2–3 + 29 in Fase 4 step 1 + 5 tiles (Fase 5 step 5.3) + 8 gear bases (step 5.4-2, F5-39) + 2 shop tiles (step 5.5-5) + 12 events and 2 event tiles (step 5.6-4) + 3 minigame tiles (step 5.7, F5-99) + Schaduw Groeit (step 5.8, F5-126) + 8 enemies, 2 stages and 9 blessings (step 5.10, F5-127) + 5 blessings and 2 talismans (issue #54, F5-136) + Fase 6 (F6-1..F6-7): 9 relics, 7 uniques, Kaarsmot, Torenschild and Kliefschild, 4 enemies")
    }

    func test_UT_CFG_01_combatBalanceKeys() throws {
        let core = try BalanceConfig.load(profile: .core)
        XCTAssertEqual(core.enemy.critRate, 0, "D20, F4-25")
        XCTAssertEqual(core.enemy.critDmg, 1.5)
        XCTAssertEqual(core.suddenDeath.mode, .linear, "F4-11")
        var json = core.source
        json = BalanceConfig.merge(json, try JSONValue.parse(#"{"enemy":{"critRate":0.9}}"#))
        XCTAssertThrowsError(try BalanceConfig.decode(json), "enemy crit above caps.critRate")
        let badMode = BalanceConfig.merge(core.source, try JSONValue.parse(#"{"suddenDeath":{"mode":"exponential"}}"#))
        XCTAssertThrowsError(try BalanceConfig.decode(badMode), "only the linear mode exists (F4-11)")
    }
}

extension Array where Element == ContentDiagnostic {
    /// The errors besides CV-19. CV-19 (F5-48) is a rule on a whole profile; the synthetic packs of the record tests
    /// are not complete profiles and carry no gear bases, so those tests look at every other rule.
    var errorsBesidesCV19: [ContentDiagnostic] { errors.filter { $0.rule != "CV-19" } }
}
