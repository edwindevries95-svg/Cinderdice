import Foundation
import XCTest
@testable import CinderCore

/// F5-134 (issue #19): the Schaduwwacht, the Dief and the boss are built from the fixed Stage base `scaling.stageBase`
/// instead of the average of the Stage pool, so the HP change of the Asgeest (38 → 48) and the Rouwwolf (42 → 54) for
/// G3 leaves them as they were. UT-ENM-08 and CV-22. Expected values are written out here.
final class StageBaseTests: XCTestCase {
    static let profiles: [RulesetProfile] = [.core, .expanded, .lab]

    /// The base of every ready stage, per profile: the pool averages of step 5.10 (the Gravefields before F5-134).
    func test_UT_ENM_08_theStageBasesAreFixed() throws {
        let expected: [String: BalanceConfig.Scaling.StageBase] = [
            "stage.gravefields": .init(hp: 48.75, atk: 5.25, def: 1.25),
            "stage.drowned_abbey": .init(hp: 51.75, atk: 5.25, def: 0.75),
            "stage.star_crater": .init(hp: 64.0, atk: 5.75, def: 1.25),
        ]
        for profile in Self.profiles {
            let db = try PackLoader.load(profile: profile).database
            let balance = try BalanceConfig.load(profile: profile)
            XCTAssertEqual(balance.scaling.stageBase, expected, "\(profile)")
            for stage in db.ready(.stage) { XCTAssertNotNil(balance.scaling.stageBase[stage.id.rawValue], "\(profile) \(stage.id)") }
            XCTAssertEqual(ContentValidator(db, balance: balance).validate().filter { $0.rule == "CV-22" }.map(\.description), [],
                           "\(profile)")
        }
    }

    /// The new HP of the two Stage 1 enemies (G3, issue #19).
    func test_UT_ENM_08_theAsgeestAndRouwwolfHP() throws {
        for profile in Self.profiles {
            let db = try PackLoader.load(profile: profile).database
            XCTAssertEqual(db["enemy.ash_wraith"]?.enemyData?.stats.hp, 48, "\(profile)")
            XCTAssertEqual(db["enemy.mourning_wolf"]?.enemyData?.stats.hp, 54, "\(profile)")
        }
    }

    /// Changing a pool enemy changes that enemy, never the Schaduwwacht, the Dief or the boss.
    func test_UT_ENM_08_specialEncountersIgnoreThePool() throws {
        let db = try PackLoader.load(profile: .expanded).database
        let balance = try BalanceConfig.load(profile: .expanded)
        var definitions = db.definitions
        var wraith = try XCTUnwrap(definitions["enemy.ash_wraith"])
        var data = try XCTUnwrap(wraith.enemyData)
        data.stats.hp = 500
        data.stats.atk = 50
        wraith.data = .enemy(data)
        definitions["enemy.ash_wraith"] = wraith
        let changed = ContentDatabase(profile: db.profile, packs: db.packs, definitions: definitions, localization: db.localization,
                                      locOrigin: db.locOrigin, tags: db.tags, deprecated: db.deprecated, contentHash: db.contentHash)
        func make(_ database: ContentDatabase, _ id: ContentID?, _ encounter: CombatState.Encounter, floor: Int) throws -> CombatStats {
            try EnemyFactory(database: database, balance: balance).make(id, encounter: encounter, floor: floor, stage: "stage.gravefields",
                                                                        shadows: 0, ruleset: .expanded).stats
        }
        for floor in [1, 5, 9] {
            XCTAssertEqual(try make(changed, nil, .shadow, floor: floor), try make(db, nil, .shadow, floor: floor), "shadow \(floor)")
            XCTAssertEqual(try make(changed, nil, .thief, floor: floor), try make(db, nil, .thief, floor: floor), "thief \(floor)")
        }
        XCTAssertEqual(try make(changed, "boss.pale_toll", .boss, floor: 10), try make(db, "boss.pale_toll", .boss, floor: 10))
        XCTAssertEqual(try make(db, "boss.pale_toll", .boss, floor: 10).maxHP, 2044, "48,75 × 2,62 × 16 = 2043,6 → 2044 (O-16, F5-141)")
        XCTAssertEqual(try make(db, nil, .shadow, floor: 1).maxHP, 59, "48,75 × 1,2 = 58,5 → 59 (O-23, F5-144)")
        XCTAssertNotEqual(try make(changed, "enemy.ash_wraith", .normal, floor: 1), try make(db, "enemy.ash_wraith", .normal, floor: 1))
    }

    /// A ready stage without a base: CV-22 reports it, and the factory refuses the special encounters.
    func test_CV_22_aStageWithoutABaseIsRefused() throws {
        let db = try PackLoader.load(profile: .core).database
        let balance = try BalanceConfig.load(profile: .core).with { $0.scaling.stageBase["stage.drowned_abbey"] = nil }
        let cv22 = ContentValidator(db, balance: balance).validate().filter { $0.rule == "CV-22" }
        XCTAssertEqual(cv22.map(\.id), ["stage.drowned_abbey"])
        XCTAssertEqual(cv22.map(\.severity), [.error])
        let factory = EnemyFactory(database: db, balance: balance)
        for encounter in [CombatState.Encounter.shadow, .thief] {
            XCTAssertThrowsError(try factory.make(nil, encounter: encounter, floor: 1, stage: "stage.drowned_abbey", shadows: 0,
                                                  ruleset: .core)) {
                XCTAssertEqual($0 as? EnemyFactory.Error, .noStageBase("stage.drowned_abbey"))
            }
        }
        XCTAssertThrowsError(try factory.make("boss.mother_of_chains", encounter: .boss, floor: 10, stage: "stage.drowned_abbey",
                                              shadows: 0, ruleset: .core)) {
            XCTAssertEqual($0 as? EnemyFactory.Error, .noStageBase("stage.drowned_abbey"))
        }
        // A normal fight does not need the base.
        XCTAssertNoThrow(try factory.make("enemy.weir_ghost", encounter: .normal, floor: 1, stage: "stage.drowned_abbey", shadows: 0,
                                          ruleset: .core))
    }
}
