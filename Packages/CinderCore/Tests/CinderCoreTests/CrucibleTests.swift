import Foundation
import XCTest
@testable import CinderCore

/// Fase 3 stap 3: the die model (effective faces, natural maximum) and the Smeltkroes operations.
/// UT-DIE-04..07 (core edits), UT-DIE-11 (counters), UT-DIE-12 (EXP edits behind flags).
final class CrucibleTests: XCTestCase {
    struct Fixture {
        var run: RunState
        let db: ContentDatabase
        let balance: BalanceConfig
        var crucible: Crucible { Crucible(database: db, balance: balance) }
        var caps: BalanceConfig.Caps { balance.caps }

        /// Adds a die to the reserve and returns its iid.
        mutating func give(_ id: ContentID) -> DieIID {
            let iid = DieIID(run.nextDieIID)
            run.nextDieIID += 1
            let reserveIndex = run.hero.dice.filter { $0.location.area == .reserve }.count
            run.hero.dice.append(DieInstance(iid: iid, defID: id, origin: .run, location: .reserve(reserveIndex)))
            return iid
        }

        func die(_ iid: DieIID) throws -> ResolvedDie {
            try ResolvedDie(try XCTUnwrap(run.hero.dice.first { $0.iid == iid }), database: db)
        }
        func values(_ iid: DieIID, _ context: DieContexts = .combat) throws -> [Int] {
            try die(iid).faces(context: context, caps: caps).map(\.value)
        }
    }

    func fixture(_ ruleset: Ruleset) throws -> Fixture {
        let db = try PackLoader.load(profile: ruleset.profile).database
        let balance = try BalanceConfig.load(profile: ruleset.profile)
        let run = try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: SaveSchemaTests.seed, ruleset: ruleset,
                                        stage: "stage.gravefields", meta: .empty, database: db, balance: balance)
        XCTAssertEqual(run.phase, .awaitingRoll)
        return Fixture(run: run, db: db, balance: balance)
    }

    /// A failing operation throws `expected` and leaves the run exactly as it was.
    func assertRejected(_ run: inout RunState, _ expected: CrucibleError, file: StaticString = #filePath, line: UInt = #line,
                        _ op: (inout RunState) throws -> Void) {
        let before = run
        XCTAssertThrowsError(try op(&run), file: file, line: line) {
            XCTAssertEqual($0 as? CrucibleError, expected, file: file, line: line)
        }
        XCTAssertEqual(run, before, "a rejected operation changes nothing", file: file, line: line)
    }

    // MARK: Model

    func test_effectiveFacesFromDefinition() throws {
        var f = try fixture(.core)
        let c = f.crucible
        let blessed = f.give("die.blessed"), crown = f.give("die.crown")
        let faces = try f.die(blessed).faces(caps: f.caps)
        XCTAssertEqual(faces.map(\.value), [1, 1, 2, 3, 4, 5])
        XCTAssertEqual(faces.map(\.special), ["face.shield", "face.shield", "face.shield", "face.shield", nil, nil])
        XCTAssertEqual(try f.die(blessed).naturalMax(caps: f.caps), 5)
        XCTAssertEqual(try f.die(crown).naturalMax(caps: f.caps), 6)
        XCTAssertEqual(try f.die(DieIID(1)).faces(caps: f.caps).compactMap(\.special), [], "face.plain counts as no special face")
    }

    /// F3-8: overrides change `die.faces` only; the Bloedsteen's path faces stay 1–6, engravings apply to both.
    func test_pathFacesAndModifications() throws {
        var f = try fixture(.core)
        let c = f.crucible
        let blood = f.give("die.blood")
        XCTAssertEqual(try f.values(blood), [3, 4, 5, 6, 7, 8])
        XCTAssertEqual(try f.values(blood, .path), [1, 2, 3, 4, 5, 6])
        try c.rearrange(blood, 0, 5, in: &f.run)
        try c.engrave(blood, face: 1, source: .free, in: &f.run)
        XCTAssertEqual(try f.values(blood), [8, 5, 5, 6, 7, 3])
        XCTAssertEqual(try f.values(blood, .path), [1, 3, 3, 4, 5, 6])
    }

    // MARK: UT-DIE-04 engraving

    func test_UT_DIE_04_engravingLimits() throws {
        var f = try fixture(.core)
        let c = f.crucible
        let broken = f.give("die.broken")        // 0 0 1 6 6 6
        for _ in 0..<3 { try c.engrave(broken, face: 3, source: .free, in: &f.run) }
        XCTAssertEqual(try f.values(broken), [0, 0, 1, 9, 6, 6])
        XCTAssertEqual(try f.die(broken).naturalMax(caps: f.caps), 9, "natural max includes engravings")
        assertRejected(&f.run, .engravingLimit(broken, max: f.caps.engravingsPerDie)) {
            try c.engrave(broken, face: 0, source: .free, in: &$0)
        }

        let blood = f.give("die.blood")          // 3 4 5 6 7 8
        try c.engrave(blood, face: 5, source: .free, in: &f.run)
        assertRejected(&f.run, .faceValueLimit(blood, face: 5, max: f.caps.faceValueMax)) {
            try c.engrave(blood, face: 5, source: .free, in: &$0)
        }
        assertRejected(&f.run, .invalidFace(6)) { try c.engrave(blood, face: 6, source: .free, in: &$0) }
        assertRejected(&f.run, .dieNotFound(DieIID(99))) { try c.engrave(DieIID(99), face: 0, source: .free, in: &$0) }

        f.run.phase = .combat
        assertRejected(&f.run, .notOnBoard(.combat)) { try c.engrave(blood, face: 0, source: .free, in: &$0) }
    }

    func test_UT_DIE_04_tokensAndNotEngravable() throws {
        var f = try fixture(.expanded)
        let c = f.crucible
        let iron = f.give("die.iron")
        f.run.hero.engravingTokens = 1
        try c.engrave(iron, face: 0, source: .token, in: &f.run)
        XCTAssertEqual(f.run.hero.engravingTokens, 0)
        assertRejected(&f.run, .noEngravingTokens) { try c.engrave(iron, face: 0, source: .token, in: &$0) }
        let ash = f.give("die.ash")
        assertRejected(&f.run, .notEngravable("die.ash")) { try c.engrave(ash, face: 0, source: .free, in: &$0) }
    }

    // MARK: UT-DIE-05 rearranging

    func test_UT_DIE_05_rearrangeMovesEverythingOnTheFace() throws {
        var f = try fixture(.core)
        let c = f.crucible
        let blessed = f.give("die.blessed")      // 1🛡 1🛡 2🛡 3🛡 4 5
        try c.engrave(blessed, face: 0, source: .free, in: &f.run)
        try c.rearrange(blessed, 0, 5, in: &f.run)
        let faces = try f.die(blessed).faces(caps: f.caps)
        XCTAssertEqual(faces.map(\.value), [5, 1, 2, 3, 4, 2])
        XCTAssertEqual(faces[5].special, "face.shield")
        XCTAssertEqual(faces[5].engraving, 1, "F3-2: the engraving moves with its face")
        XCTAssertNil(faces[0].special)

        try c.rearrange(blessed, 5, 0, in: &f.run)
        let inst = try f.die(blessed).instance
        XCTAssertEqual(inst.faceOverrides, [:], "swapping back stores no deviations")
        XCTAssertEqual(inst.engravings, [1, 0, 0, 0, 0, 0])

        assertRejected(&f.run, .sameFace(2)) { try c.rearrange(blessed, 2, 2, in: &$0) }
        assertRejected(&f.run, .invalidFace(-1)) { try c.rearrange(blessed, -1, 2, in: &$0) }
    }

    // MARK: UT-DIE-06 melting

    func test_UT_DIE_06_meltGivesBalanceGold() throws {
        var f = try fixture(.core)
        let c = f.crucible
        let gold = f.run.hero.gold, count = f.run.hero.dice.count
        XCTAssertEqual(try c.melt(DieIID(1), in: &f.run), f.balance.economy.meltGold)
        XCTAssertEqual(f.run.hero.gold, gold + f.balance.economy.meltGold)
        XCTAssertEqual(f.run.hero.dice.count, count - 1)
        XCTAssertFalse(f.run.hero.dice.contains { $0.iid == DieIID(1) })
        assertRejected(&f.run, .dieNotFound(DieIID(1))) { _ = try c.melt(DieIID(1), in: &$0) }
        XCTAssertEqual(f.run.invariantViolations(), [])
    }

    // MARK: UT-DIE-07 Graveertekens and curses

    func test_UT_DIE_07_tokensCapAndCurse() throws {
        var f = try fixture(.core)
        let c = f.crucible
        f.run.hero.engravingTokens = 0
        XCTAssertEqual(try c.gainEngravingTokens(2, in: &f.run), 0)
        XCTAssertEqual(try c.gainEngravingTokens(2, in: &f.run), 4 - f.caps.engravingTokensMax, "the rest is lost")
        XCTAssertEqual(f.run.hero.engravingTokens, f.caps.engravingTokensMax)
        assertRejected(&f.run, .invalidAmount(0)) { _ = try c.gainEngravingTokens(0, in: &$0) }

        let iron = f.give("die.iron")            // 2 2 3 4 5 5
        try c.engrave(iron, face: 0, source: .free, in: &f.run)
        XCTAssertTrue(try c.curse(iron, face: 0, in: &f.run))
        XCTAssertTrue(try c.curse(iron, face: 0, in: &f.run))
        XCTAssertEqual(try f.values(iron)[0], 1, "base 2 → 0, engraving +1 stays")
        XCTAssertTrue(try c.curse(iron, face: 0, in: &f.run))
        XCTAssertEqual(try f.values(iron)[0], 0, "then the engraving goes")
        let before = f.run
        XCTAssertFalse(try c.curse(iron, face: 0, in: &f.run), "never below caps.faceValueMin")
        XCTAssertEqual(f.run, before)
    }

    // MARK: UT-DIE-11 counters

    func test_UT_DIE_11_counters() throws {
        var f = try fixture(.expanded)
        let c = f.crucible
        let soul = f.give("die.soul")            // 0 1 2 3 4 5, +1 all faces per counter, cap caps.soulMax
        for _ in 0..<3 { try c.engrave(soul, face: 5, source: .free, in: &f.run) }
        XCTAssertEqual(try c.addCounter(soul, "soul", amount: 1, in: &f.run), 1)
        XCTAssertEqual(try c.addCounter(soul, "soul", amount: 5, in: &f.run), f.caps.soulMax - 1, "capped")
        XCTAssertEqual(try c.addCounter(soul, "soul", amount: 1, in: &f.run), 0)
        XCTAssertEqual(try f.die(soul).rawValue(5), 10, "5 + 3 engravings + 2 soul")
        XCTAssertEqual(try f.values(soul), [2, 3, 4, 5, 6, 9])
        XCTAssertEqual(try f.values(soul)[5], f.caps.faceValueMax, "clamped to caps.faceValueMax")
        XCTAssertEqual(try f.die(soul).naturalMax(caps: f.caps), f.caps.faceValueMax)

        let ash = f.give("die.ash")              // growth per face, total cap {growthMax} = 3
        XCTAssertEqual(try c.addCounter(ash, "growth", amount: 2, face: 4, in: &f.run), 2)
        XCTAssertEqual(try c.addCounter(ash, "growth", amount: 2, face: 1, in: &f.run), 1, "total over faces is capped")
        XCTAssertEqual(try f.values(ash), [1, 3, 3, 4, 7, 6])
        try c.rearrange(ash, 4, 0, in: &f.run)
        XCTAssertEqual(try f.values(ash), [7, 3, 3, 4, 1, 6], "per-face counters move with their face (F3-2)")
        XCTAssertEqual(try f.die(ash).instance.counters, ["growth.0": 2, "growth.1": 1])

        assertRejected(&f.run, .counterNeedsFace("growth")) { _ = try c.addCounter(ash, "growth", amount: 1, in: &$0) }
        assertRejected(&f.run, .unknownCounter("die.ash", "soul")) { _ = try c.addCounter(ash, "soul", amount: 1, in: &$0) }
        assertRejected(&f.run, .invalidAmount(0)) { _ = try c.addCounter(soul, "soul", amount: 0, in: &$0) }
    }

    // MARK: UT-DIE-12 EXP edits

    func test_UT_DIE_12_expEditsNeedFlags() throws {
        var core = try fixture(.core)
        let cc = core.crucible
        assertRejected(&core.run, .flagMissing(.upgrades)) { try cc.chisel(DieIID(1), face: 0, to: "face.shield", in: &$0) }
        assertRejected(&core.run, .flagMissing(.upgrades)) { _ = try cc.prune(DieIID(1), in: &$0) }

        var noElements = try fixture(Ruleset(profile: .expanded, flags: Set(RulesetFlag.allCases).subtracting([.elements])))
        let ce = noElements.crucible
        assertRejected(&noElements.run, .flagMissing(.elements)) {
            try ce.inlay(DieIID(1), face: 0, element: "face.fire", in: &$0)
        }
    }

    func test_UT_DIE_12_chiselInlayPrune() throws {
        var f = try fixture(.expanded)
        let c = f.crucible
        let iron = f.give("die.iron")
        try c.chisel(iron, face: 0, to: "face.shield", in: &f.run)
        XCTAssertEqual(try f.die(iron).faces(caps: f.caps)[0], EffectiveFace(index: 0, base: 2, engraving: 0, counterBonus: 0, value: 2, special: "face.shield"))
        assertRejected(&f.run, .specialFaceLimit(iron)) { try c.chisel(iron, face: 1, to: "face.crown", in: &$0) }
        assertRejected(&f.run, .notAllowedFace("face.wild")) { try c.chisel(iron, face: 1, to: "face.wild", in: &$0) }

        let blessed = f.give("die.blessed")      // four shields in the definition: one more is allowed
        assertRejected(&f.run, .faceHasSpecial(blessed, face: 0)) { try c.chisel(blessed, face: 0, to: "face.crown", in: &$0) }
        try c.chisel(blessed, face: 5, to: "face.crown", in: &f.run)
        assertRejected(&f.run, .specialFaceLimit(blessed)) { try c.chisel(blessed, face: 4, to: "face.crown", in: &$0) }

        let bone = f.give("die.bone")
        assertRejected(&f.run, .notAllowedFace("face.shield")) { try c.inlay(bone, face: 2, element: "face.shield", in: &$0) }
        try c.inlay(bone, face: 2, element: "face.fire", in: &f.run)
        assertRejected(&f.run, .elementLimit(bone)) { try c.inlay(bone, face: 3, element: "face.frost", in: &$0) }
        try c.rearrange(bone, 2, 4, in: &f.run)
        XCTAssertEqual(try f.die(bone).faces(caps: f.caps).map(\.special), [nil, nil, nil, nil, "face.fire", nil])
        XCTAssertEqual(try f.values(bone), [1, 2, 5, 4, 3, 6])

        f.run.hero.engravingTokens = f.caps.engravingTokensMax - 1
        XCTAssertEqual(try c.prune(bone, in: &f.run), 1)
        XCTAssertEqual(try c.prune(iron, in: &f.run), 0, "token lost at the cap; the die is still destroyed")
        XCTAssertFalse(f.run.hero.dice.contains { $0.iid == iron || $0.iid == bone })
        XCTAssertEqual(f.run.hero.engravingTokens, f.caps.engravingTokensMax)
    }

    /// Modified dice survive a save round-trip unchanged (the full SV-17 with SaveManager follows in step 8).
    func test_modifiedDiceRoundTrip() throws {
        var f = try fixture(.expanded)
        let c = f.crucible
        let ash = f.give("die.ash"), bone = f.give("die.bone")
        _ = try c.addCounter(ash, "growth", amount: 2, face: 3, in: &f.run)
        try c.rearrange(ash, 0, 5, in: &f.run)
        try c.inlay(bone, face: 1, element: "face.storm", in: &f.run)
        try c.chisel(bone, face: 2, to: "face.crown", in: &f.run)
        try c.engrave(bone, face: 2, source: .free, in: &f.run)
        let decoded = try JSONValue.encode(f.run).decode(RunState.self)
        XCTAssertEqual(decoded, f.run)
        for iid in [ash, bone] {
            XCTAssertEqual(try ResolvedDie(try XCTUnwrap(decoded.hero.dice.first { $0.iid == iid }), database: f.db).faces(caps: f.caps),
                           try f.die(iid).faces(caps: f.caps))
        }
    }

    func test_resolvedDieRejectsBrokenInstances() throws {
        let db = try PackLoader.load(profile: .core).database
        XCTAssertThrowsError(try ResolvedDie(DieInstance(iid: DieIID(1), defID: "die.soul", origin: .run, location: .row(0)), database: db)) {
            XCTAssertEqual($0 as? DieModelError, .unknownDefinition("die.soul"))
        }
        let bad = DieInstance(iid: DieIID(2), defID: "die.bone", origin: .run, location: .row(0), faceOverrides: ["7": FaceSpec(value: 1)])
        XCTAssertThrowsError(try ResolvedDie(bad, database: db))
        XCTAssertThrowsError(try ResolvedDie(DieInstance(iid: DieIID(3), defID: "die.bone", origin: .run, location: .row(0), engravings: [0]), database: db))
    }
}
