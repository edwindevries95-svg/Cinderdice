import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.6-2 (F5-80 E8, F5-89): `TileRules.blessingOptions` gets the parameters `count` and `stream`, and
/// `DieDropFactory.options` the parameter `rarity`. With the defaults they behave exactly as before: the Zegenschrijn
/// and the die drops through the stream `rewards` give the same results, the same draws and the same stream states
/// (pinned fingerprint, taken on the code before the change). With `events` only the stream `events` moves.
final class EventStreamTests: XCTestCase {
    typealias Profile = (profile: RulesetProfile, ruleset: Ruleset, db: ContentDatabase, balance: BalanceConfig)
    static let profiles: [Profile] = RewardStreamTests.profiles
    static let seeds: [UInt64] = RewardStreamTests.seeds + [0x56_0002, 0x56_0003]

    func newRun(_ p: Profile, seed: UInt64) throws -> RunState {
        try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: p.ruleset, stage: "stage.gravefields",
                              meta: .empty, database: p.db, balance: p.balance)
    }

    /// The blessings that became ready after the fingerprint was pinned: step 5.10 (F5-127) and issue #54 (F5-136).
    static let laterBlessings: Set<ContentID> = ["bless.hare", "bless.harvest", "bless.ladder", "bless.leech", "bless.mirror",
                                                 "bless.mist", "bless.moss", "bless.owl", "bless.wolf",
                                                 "bless.gate", "bless.pilgrim", "bless.raven", "bless.seven", "bless.twins"]

    /// The profile with the blessing pool of the pinned code: the later blessings are stubs in this copy, the rest of the
    /// content is the same. The pin is about the call sites and the streams, not about the size of the pool.
    static func withPinnedBlessings(_ p: Profile) -> Profile {
        var definitions = p.db.definitions
        for id in laterBlessings { definitions[id]?.status = .stub }
        let db = ContentDatabase(profile: p.db.profile, packs: p.db.packs, definitions: definitions, localization: p.db.localization,
                                 locOrigin: p.db.locOrigin, tags: p.db.tags, deprecated: p.db.deprecated, contentHash: p.db.contentHash)
        return (p.profile, p.ruleset, db, p.balance)
    }

    /// A transcript of the Zegenschrijn and the die drops through the default call sites, with all seven stream states
    /// after every call: `blessingOptions` with 0, 1 and 3 blessings owned, `DieDropFactory.options` (default pool, a
    /// given pool, `count` 1 and 3, `exclude`).
    func defaultTranscript() throws -> String {
        var out = ""
        for p in Self.profiles.map(Self.withPinnedBlessings) {
            let dice = DieDropFactory(database: p.db, balance: p.balance)
            let blessings = p.db.ready(.bless).map(\.id)
            for seed in Self.seeds {
                var run = try newRun(p, seed: seed)
                func log(_ label: String, _ value: String) { out += "\(p.profile) \(seed) \(label) \(value) \(RewardStreamTests.json(run.rng))\n" }
                for i in 0..<30 {
                    let floor = i % 10 + 1
                    run.hero.blessings = Array(blessings.prefix([0, 1, 3][i % 3]))
                    log("shrine", RewardStreamTests.json(TileRules.blessingOptions(&run, database: p.db, balance: p.balance)))
                    log("dice", RewardStreamTests.json(try dice.options(floor: floor, &run)))
                    let pool = dice.pool(run.ruleset)
                    log("dicePool", RewardStreamTests.json(try dice.options(floor: floor, pool: pool, &run)))
                    log("diceCount", RewardStreamTests.json(try dice.options(floor: floor, pool: pool, &run, count: 1 + 2 * (i % 2))))
                    log("diceExclude", RewardStreamTests.json(try dice.options(floor: floor, pool: pool, &run,
                                                                               exclude: Set(pool.prefix(2).map(\.id)))))
                }
            }
        }
        return out
    }

    /// The fingerprint of `defaultTranscript()`, taken on the code before the change (`eb1a158`), with the blessing pool
    /// of that code (`withPinnedBlessings`, step 5.10).
    static let pinnedFingerprint = "920178403a94f8e06591044ca701cdd8213cd8749133be18dfbfad28202cb015"

    func test_UT_EVT_15_theRewardsStreamIsBitIdentical() throws {
        let fingerprint = SHA256.hex(try defaultTranscript())
        print("UT-EVT-15 fingerprint \(fingerprint)")
        XCTAssertEqual(fingerprint, Self.pinnedFingerprint)
    }
}
