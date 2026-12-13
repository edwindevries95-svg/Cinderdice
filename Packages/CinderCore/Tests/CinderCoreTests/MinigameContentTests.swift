import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.7, step 2: the content of the three minigame tiles (F5-99 M-1, T-1). CV-21 (records and rules in line),
/// the numbers in the records (CATALOG §2, D30), the English texts and the unchanged Dutch ones. Expected values are
/// written out here, independent of the content files.
final class MinigameContentTests: XCTestCase {
    static let profiles: [RulesetProfile] = [.core, .expanded, .lab]
    static let worlds: [(profile: RulesetProfile, db: ContentDatabase, balance: BalanceConfig)] = profiles.map {
        ($0, try! PackLoader.load(profile: $0).database, try! BalanceConfig.load(profile: $0))
    }

    static let numbers: [ContentID: [String: JSONValue]] = [
        "tile.builder_field": ["beaconsMin": .int(1), "beaconsMax": .int(5)],
        "tile.fortune_wheel": ["goldLow": .int(10), "goldHigh": .int(30), "potionCharges": .int(1), "blessings": .int(2)],
        "tile.gamblers_crypt": ["bets": .array([.int(0), .int(20), .int(40)]), "target": .int(21), "ghostStand": .int(17),
                                "winMult": .int(2), "exactMult": .int(3), "consolationGold": .int(15)],
    ]

    static let english: [ContentID: (String, String)] = [
        "tile.builder_field": ("The Builder's Field", "Land: roll your 2 path dice separately; place ⌊sum/2⌋ beacons (min 1, max 5) on the next tiles without a beacon. Beacons stay for the whole run; max 10."),
        "tile.fortune_wheel": ("Wheel of Fortune", "Roll a Fate Die: 1 = 10 gold · 2 = potion charge · 3 = common gear · 4 = blessing (1 of 2) · 5 = 30 gold · 6 = uncommon die or gear."),
        "tile.gamblers_crypt": ("Gambler's Crypt", "Twenty-One: bet 0/20/40. Each draw is a random Strike Die from your row (final value). Stop whenever you like; over 21 = bust (bet lost). The ghost draws Fate Dice until 17 or more. Beat the ghost = bet ×2; at bet 0 you choose a common gear or 15 gold instead. Exactly 21 = ×3. Tie = bet returned."),
    ]

    /// The Dutch names stay as they were (catalog style until the language round of #44, T-1).
    static let dutchNames: [ContentID: String] = [
        "tile.builder_field": "Het Bouwveld", "tile.fortune_wheel": "Fortuinrad", "tile.gamblers_crypt": "Gokkerskrocht",
    ]

    /// The three tiles are ready in every profile, without design notes, with exactly the numbers of CATALOG §2 and D30,
    /// and the English texts of T-1. The Lotsteen was already ready (d6, not rerollable). The stubs around them
    /// (Bouwmeestersoog, Zegen van Fortuin, Duelkring) stay stubs.
    func test_CV_21_theMinigameTilesAreReadyWithTheirNumbersAndTexts() throws {
        XCTAssertEqual(Set(Self.numbers.keys), Set(MinigameRules.numbers.keys))
        for world in Self.worlds {
            for (id, expected) in Self.numbers {
                let def = try XCTUnwrap(world.db[id], "\(world.profile) \(id)")
                XCTAssertTrue(def.isReady, "\(id)")
                XCTAssertNil(def.design, "\(id): no design notes once ready")
                XCTAssertEqual(def.balance, expected, "\(world.profile) \(id)")
                XCTAssertEqual(Set(expected.keys), Set(MinigameRules.numbers[id]!), "\(id): the rules read exactly these")
                XCTAssertEqual(def.name.flatMap { world.db.text($0, .en) }, Self.english[id]!.0)
                XCTAssertEqual(def.description.flatMap { world.db.text($0, .en) }, Self.english[id]!.1)
                XCTAssertEqual(def.name.flatMap { world.db.text($0, .nl) }, Self.dutchNames[id]!)
            }
            let fate = try XCTUnwrap(world.db[MinigameRules.fateDie])
            XCTAssertTrue(fate.isReady)
            XCTAssertEqual(fate.dieData?.faces.map(\.value), [1, 2, 3, 4, 5, 6])
            XCTAssertEqual(fate.dieData?.rerollable, false)
            for id: ContentID in ["bless.fortune", "tile.duel_ring"] {   // relic.builder_eye is ready since F6-2
                if let def = world.db[id] { XCTAssertFalse(def.isReady, "\(world.profile) \(id)") }
            }
        }
        XCTAssertEqual(try MinigameRules.list("bets", of: MinigameRules.gamblersCrypt, in: Self.worlds[0].db), [0, 20, 40])
        XCTAssertEqual(try MinigameRules.number("goldHigh", of: MinigameRules.fortuneWheel, in: Self.worlds[0].db), 30)
        XCTAssertThrowsError(try MinigameRules.number("nope", of: MinigameRules.fortuneWheel, in: Self.worlds[0].db)) {
            XCTAssertEqual($0 as? MinigameRules.Error, .missingNumber(MinigameRules.fortuneWheel, "nope"))
        }
    }

    /// The real profiles pass CV-21 and give no CV-03 or CV-05 diagnostic for the three tiles.
    func test_CV_21_theRealProfilesPass() throws {
        for world in Self.worlds {
            let diagnostics = ContentValidator(world.db, balance: world.balance).validate()
            XCTAssertEqual(diagnostics.filter { $0.rule == "CV-21" }.map(\.description), [], "\(world.profile)")
            XCTAssertEqual(diagnostics.filter { $0.id.map { Self.numbers[$0] != nil } ?? false }.map(\.description), [],
                           "\(world.profile): no diagnostic at all for the minigame tiles")
            XCTAssertEqual(diagnostics.filter { $0.severity == .error }.map(\.description), [], "\(world.profile)")
        }
    }

    func validate(_ def: ContentDefinition, in db: ContentDatabase) -> [String] {
        ContentValidator(db, balance: nil).validateMinigameTile(def).map(\.message)
    }

    func test_CV_21_brokenMinigameRecordsAreRejected() throws {
        let db = Self.worlds[0].db
        let wheel = try XCTUnwrap(db[MinigameRules.fortuneWheel])
        XCTAssertEqual(validate(wheel, in: db), [])

        var missing = wheel
        missing.balance["goldHigh"] = nil
        XCTAssertEqual(validate(missing, in: db), ["the minigame reads balance.goldHigh, which is missing"])
        var fraction = wheel
        fraction.balance["goldLow"] = .double(2.5)
        XCTAssertEqual(validate(fraction, in: db), ["balance.goldLow must be a whole number ≥ 0"])
        fraction.balance["goldLow"] = .int(-1)
        XCTAssertEqual(validate(fraction, in: db), ["balance.goldLow must be a whole number ≥ 0"])

        let crypt = try XCTUnwrap(db[MinigameRules.gamblersCrypt])
        XCTAssertEqual(validate(crypt, in: db), [])
        for bad: JSONValue in [.array([]), .int(20), .array([.int(0), .int(-20)]), .array([.int(0), .double(0.5)])] {
            var def = crypt
            def.balance["bets"] = bad
            XCTAssertEqual(validate(def, in: db), ["balance.bets must be a non-empty list of whole numbers ≥ 0"], "\(bad)")
        }

        // A stub is not checked; another tile is not a minigame.
        var stub = missing
        stub.status = .stub
        XCTAssertEqual(validate(stub, in: db), [])
        XCTAssertEqual(validate(try XCTUnwrap(db["tile.gate"]), in: db), [])

        // The full validation of a profile runs CV-21.
        var defs = db.definitions
        defs[wheel.id] = missing
        let brokenDB = ContentDatabase(profile: db.profile, packs: db.packs, definitions: defs, localization: db.localization,
                                       locOrigin: db.locOrigin, tags: db.tags, deprecated: db.deprecated, contentHash: db.contentHash)
        XCTAssertEqual(ContentValidator(brokenDB, balance: nil).validate().errors.with(rule: "CV-21").map(\.id), [wheel.id])
    }
}
