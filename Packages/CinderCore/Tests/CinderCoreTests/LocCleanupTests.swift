import Foundation
import XCTest
@testable import CinderCore

/// Issue #44, first step (F5-94): six ready Dutch texts and two ready English texts lose their design notation (content
/// IDs, document references and a balance key in parentheses). The Dutch tables are pinned in `EventContentTests`; the
/// English table has no pin, so the two cleaned English texts are written out here. The Blessing Shrine texts carry the
/// choice count as a literal number (F5-92 T5); a test ties that number to the balance in every profile. Expected values
/// are written out here, independent of the content files.
final class LocCleanupTests: XCTestCase {
    static let profiles: [RulesetProfile] = [.core, .expanded, .lab]
    static let worlds: [(profile: RulesetProfile, db: ContentDatabase, balance: BalanceConfig)] = profiles.map {
        ($0, try! PackLoader.load(profile: $0).database, try! BalanceConfig.load(profile: $0))
    }

    func description(_ id: ContentID, _ language: Language, in db: ContentDatabase) throws -> String {
        let def = try XCTUnwrap(db[id], "\(id)")
        let key = try XCTUnwrap(def.description, "\(id) has no description")
        return try XCTUnwrap(db.text(key, language), "\(id) \(language)")
    }

    /// The two cleaned English tile texts, exactly, in every profile (there is no SHA pin on `en.json`). The Poort heals
    /// 20 % since O-23 (F5-144; was 10 %).
    func test_issue44_theCleanedEnglishTileTexts() throws {
        for world in Self.worlds {
            XCTAssertEqual(try description("tile.gate", .en, in: world.db),
                           "Pass: floor +1, +1 potion charge (up to capacity), heal 20% max HP. Land: the same + 15 gold. Floor 4/8: Strike Row +1.",
                           "\(world.profile)")
            XCTAssertEqual(try description("tile.blessing_shrine", .en, in: world.db), "Choose 1 of 3 blessings.", "\(world.profile)")
        }
    }

    /// The Blessing Shrine names the number of blessings offered in both languages; that number is the balance value
    /// `structure.blessingChoiceCount` of the profile, so the value cannot change without the two texts.
    func test_issue44_theShrineTextsFollowTheChoiceCount() throws {
        for world in Self.worlds {
            let count = world.balance.structure.blessingChoiceCount
            XCTAssertEqual(try description("tile.blessing_shrine", .nl, in: world.db), "Kies 1 uit \(count) zegeningen.", "\(world.profile)")
            XCTAssertEqual(try description("tile.blessing_shrine", .en, in: world.db), "Choose 1 of \(count) blessings.", "\(world.profile)")
        }
    }

    /// The Poort names its heal in both languages; that number is the balance value `combat.gateHealPct` of the profile
    /// (F5-144), so the value cannot change without the two texts.
    func test_issue59_theGateTextsFollowTheGateHeal() throws {
        for world in Self.worlds {
            let percent = Int((world.balance.combat.gateHealPct * 100).rounded(.toNearestOrAwayFromZero))
            XCTAssertTrue(try description("tile.gate", .nl, in: world.db).contains("heal \(percent)% max HP"), "\(world.profile)")
            XCTAssertTrue(try description("tile.gate", .en, in: world.db).contains("heal \(percent)% max HP"), "\(world.profile)")
        }
    }

    /// None of the eight cleaned texts holds design notation any more, in either language.
    func test_issue44_theCleanedTextsHoldNoDesignNotation() throws {
        let ids: [ContentID] = ["event.chain_curse", "event.thief", "tile.omen", "tile.doom", "tile.gate", "tile.blessing_shrine"]
        let notation = try NSRegularExpression(pattern: #"§|✚|✎|\(D\d+\)|\([a-z]+[A-Z][A-Za-z]*\)|\b(enemy|modifier|event|tile|trait)\.[a-z_]+"#)
        for world in Self.worlds {
            for id in ids {
                for language in [Language.nl, .en] {
                    let text = try description(id, language, in: world.db)
                    let range = NSRange(text.startIndex..., in: text)
                    XCTAssertNil(notation.firstMatch(in: text, range: range), "\(world.profile) \(id) \(language): \(text)")
                }
            }
        }
    }

    /// Issue #44, second step (F5-131): the stub Thief, Shadow Warden and Champion and the stub tiles Duelkring and
    /// Asvorst-schaduw get player texts without design notation, in both languages. The Dutch table is pinned in
    /// `EventContentTests`; the English texts are written out here. Expected values are independent of the content files.
    static let secondCleanup: [(key: String, nl: String, en: String)] = [
        ("enemy.thief.name", "Dief", "Thief"),
        ("enemy.thief.desc", "Een snelle dief. Versla hem binnen vier rondes, anders vlucht hij met je beloning.",
         "A quick thief. Defeat him within four rounds, or he flees with your reward."),
        ("enemy.shadow_warden.desc", "Een schaduw van de baas. Versla hem voordat de baas hem opneemt.",
         "A shadow of the boss. Defeat it before the boss absorbs it."),
        ("enemy.champion.name", "Kampioen", "Champion"),
        ("enemy.champion.desc", "Een sterkere vijand uit deze Stage, met een extra steen.", "A stronger enemy from this Stage, with an extra die."),
        ("tile.duel_ring.desc",
         "Duel tegen een Kampioen, zonder drankjes; het duel stopt op 1 HP. Een winstreeks geeft betere beloningen, verlies zet de reeks op 0.",
         "Duel against a Champion, without potions; the duel stops at 1 HP. A winning streak gives better rewards, a loss resets the streak to 0."),
        ("tile.boss_shadow.desc",
         "Gevecht met een Schaduwwacht. Winst: de schaduw verdwijnt en je krijgt 1 scherf. Elke schaduw die blijft staan, maakt de baas sterker.",
         "Fight a Shadow Warden. Win: the shadow disappears and you gain 1 shard. Every shadow left standing makes the boss stronger."),
    ]

    /// The seven texts of the second clean-up, exactly, in every profile, and none of them holds design notation.
    func test_issue44_theSecondCleanupTexts() throws {
        let notation = try NSRegularExpression(pattern: #"§|✚|✎|\(D\d+\)|\([a-z]+[A-Z][A-Za-z]*\)|\b(enemy|modifier|event|tile|trait)\.[a-z_]+"#)
        for world in Self.worlds {
            for row in Self.secondCleanup {
                for (language, expected) in [(Language.nl, row.nl), (.en, row.en)] {
                    let text = try XCTUnwrap(world.db.text(LocKey(row.key), language), "\(world.profile) \(row.key) \(language)")
                    XCTAssertEqual(text, expected, "\(world.profile) \(row.key) \(language)")
                    let range = NSRange(text.startIndex..., in: text)
                    XCTAssertNil(notation.firstMatch(in: text, range: range), "\(world.profile) \(row.key) \(language): \(text)")
                }
            }
        }
    }
}
