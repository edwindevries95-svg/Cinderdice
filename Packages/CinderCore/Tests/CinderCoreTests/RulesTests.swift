import Foundation
import XCTest
@testable import CinderCore

final class RulesTests: XCTestCase {
    /// UT-CFG-01: the bundled balance files load strictly for every profile and match BALANCING v1.0.
    func test_UT_CFG_01_loadsAllProfiles() throws {
        let core = try BalanceConfig.load(profile: .core)
        let expanded = try BalanceConfig.load(profile: .expanded)
        let lab = try BalanceConfig.load(profile: .lab)
        // Spot checks against BALANCING §2, §3, §7.4, §9, §12 (values, not behaviour).
        XCTAssertEqual(core.hero.maxHP, 120)
        XCTAssertEqual(core.hero.atk, 10)
        XCTAssertEqual(core.caps.critRate, 0.75)
        XCTAssertEqual(core.caps.critDmg, 3.0)
        XCTAssertEqual(core.caps.evasion, 0.5)
        XCTAssertEqual(core.caps.counter, 0.4)
        XCTAssertEqual(core.caps.lifesteal, 0.25)
        XCTAssertEqual(core.caps.healPerRoundPct, 0.15)
        XCTAssertEqual(core.combat.strikeDivisor, 3.5)
        XCTAssertEqual(core.scaling.boss.hpMultiplier, 8.0)
        XCTAssertEqual(core.scaling.stageFactor, [1.0, 1.9, 3.4, 4.6])
        XCTAssertEqual(core.meta.trainingGrowth, 1.22)
        XCTAssertEqual(core.budgets.recursionDepth, 1)
        XCTAssertTrue(core.suddenDeath.enabled)
        XCTAssertEqual(core.suddenDeath.startRound, 12)
        // UT-CFG-02: profile overlays.
        XCTAssertEqual(core.caps.multCap, 6)
        XCTAssertEqual(core.caps.combatSlotsMax, 5)
        XCTAssertEqual(expanded.caps.multCap, 8)
        XCTAssertEqual(expanded.caps.combatSlotsMax, 6)
        XCTAssertEqual(lab.caps.multCap, 8)
        XCTAssertNotEqual(core.hash, expanded.hash)
        XCTAssertEqual(expanded.hash, try BalanceConfig.load(profile: .expanded).hash)
        XCTAssertEqual(core.value(at: "caps.critRate"), .double(0.75))
    }

    /// UT-CFG-01: unknown or missing keys and broken invariants are rejected, never defaulted.
    func test_UT_CFG_01_strictLoading() throws {
        let base = try BalanceConfig.read(try BalanceConfig.bundledURL.appendingPathComponent("balance.json"))
        var typo = base
        typo["caps"]?["critRte"] = 0.5
        XCTAssertThrowsError(try BalanceConfig.decode(typo)) { XCTAssertEqual($0 as? BalanceConfigError, .unknownKeys(["caps.critRte"])) }
        var missing = base
        missing["combat"] = BalanceConfig.stripComments(base["combat"]!).objectValue.map { o in .object(o.filter { $0.key != "defFloorPct" }) }
        XCTAssertThrowsError(try BalanceConfig.decode(missing))
        var badSum = base
        badSum["drops"]?["rarityByFloor"] = [["fromFloor": 1, "common": 0.5, "uncommon": 0.1, "rare": 0.1, "legendary": 0.1]]
        XCTAssertThrowsError(try BalanceConfig.decode(badSum)) { XCTAssert("\($0)".contains("sums to")) }
        var comment = base
        comment["caps"]?["_why"] = "comments are ignored"
        XCTAssertNoThrow(try BalanceConfig.decode(comment))
        XCTAssertEqual(try BalanceConfig.decode(comment).hash, try BalanceConfig.decode(base).hash, "comments do not change the hash")
    }

    func test_merge() {
        let merged = BalanceConfig.merge(["a": ["x": 1, "y": 2], "b": [1, 2]], ["a": ["y": 3], "b": [9]])
        XCTAssertEqual(merged, ["a": ["x": 1, "y": 3], "b": [9]])
    }

    /// Every tile in the balance tile weights exists in the content of that profile.
    func test_tileWeightsReferenceContent() throws {
        let config = try BalanceConfig.load(profile: .expanded)
        let core = try PackLoader.load(profile: .core).database
        let expanded = try PackLoader.load(profile: .expanded).database
        for id in config.tileWeights.core.keys { XCTAssertNotNil(core[ContentID(id)], id) }
        for id in config.tileWeights.expanded.keys { XCTAssertNotNil(expanded[ContentID(id)], id) }
        XCTAssertEqual(config.tileWeights.core.values.reduce(0, +), 100)
        XCTAssertEqual(config.tileWeights.expanded.values.reduce(0, +), 100)
    }

    /// UT-CFG-03: Ruleset presets and validation.
    func test_UT_CFG_03_ruleset() {
        XCTAssertEqual(Ruleset.core.validate(), [])
        XCTAssertEqual(Ruleset.expanded.validate(), [])
        XCTAssertEqual(Ruleset.lab([.ritualStrike]).validate(), [])
        XCTAssertEqual(Ruleset.expanded.flags, Set(RulesetFlag.allCases))
        XCTAssertTrue(Ruleset.core.flags.isEmpty)
        XCTAssertEqual(Ruleset(profile: .core, flags: [.elements]).validate(), [.flagsInCoreProfile([.elements])])
        XCTAssertEqual(Ruleset(profile: .expanded, flags: [.omenDie, .pathDice]).validate(), [.missingDependency(.omenDie, needs: .wayRites)])
        XCTAssertEqual(Ruleset(profile: .expanded, lab: [.endless]).validate(), [.labFeatureOutsideLab([.endless])])
        XCTAssertEqual(Ruleset(profile: .core, ascension: 3).validate(), [.ascensionWithoutFlag])
        XCTAssertEqual(Ruleset(profile: .expanded, ascension: 11).validate(), [.ascensionOutOfRange(11)])
        XCTAssertEqual(Ruleset(profile: .expanded, daily: true).validate(), [.dailyMustBePure])
        XCTAssertEqual(Ruleset(profile: .expanded, pureRun: true, daily: true).validate(), [])
    }

    func test_capPolicy() throws {
        let core = CapPolicy(try BalanceConfig.load(profile: .core))
        let expanded = CapPolicy(try BalanceConfig.load(profile: .expanded))
        XCTAssertEqual(core.clamp(.critRate, 0.9), 0.75)
        XCTAssertEqual(core.clamp(.critDmg, 4), 3)
        XCTAssertEqual(core.clamp(.critDmg, 0.5), 1)
        XCTAssertEqual(core.clamp(.evasion, 0.7), 0.5)
        XCTAssertEqual(core.clamp(.counter, 0.45), 0.4)
        XCTAssertEqual(core.clamp(.speed, 3), 2)
        XCTAssertEqual(core.clamp(.speed, 0.1), 0.5)
        XCTAssertEqual(core.capMult(9.5), 6)
        XCTAssertEqual(expanded.capMult(9.5), 8)
        XCTAssertEqual(core.capMult(2.2), 2.2)
        // 15% of 120 = 18 per round.
        XCTAssertEqual(core.allowedPassiveHeal(10, alreadyHealed: 0, maxHP: 120), 10)
        XCTAssertEqual(core.allowedPassiveHeal(10, alreadyHealed: 12, maxHP: 120), 6)
        XCTAssertEqual(core.allowedPassiveHeal(10, alreadyHealed: 18, maxHP: 120), 0)
        XCTAssertEqual(core.clampCombatSlots(6), 5)
        XCTAssertEqual(expanded.clampCombatSlots(6), 6)
        XCTAssertEqual(core.clampFaceValue(11), 9)
        XCTAssertEqual(core.clampFaceValue(-1), 0)
        XCTAssertEqual(core.clampPotionCapacity(0), 1)
    }
}
