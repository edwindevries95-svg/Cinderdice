import Foundation
import XCTest
@testable import CinderCore

/// Fase 5 step 5.5-5 (F5-64 W16, F5-67, F5-75): `tile.shop` (Smous / Peddler) and `tile.night_market` (De Nachtmarkt /
/// The Night Market) are ready with the approved English texts; the Dutch texts are unchanged. CV-11 and UT-TILE-02.
/// Since step 5.5-6 landing on the active Smous or the Night Market opens the shop (`ShopRunTests`); the Smous on any
/// other floor still works as the Stille Weg (F5-02).
final class ShopContentTests: XCTestCase {
    static let profiles: [(RulesetProfile, ContentDatabase)] = [RulesetProfile.core, .expanded, .lab].map {
        ($0, try! PackLoader.load(profile: $0).database)
    }
    static let world: (db: ContentDatabase, balance: BalanceConfig) = (try! PackLoader.load(profile: .expanded).database,
                                                                        try! BalanceConfig.load(profile: .expanded))

    /// The approved texts (PHASE5_PLAN §5.5.5, F5-67), exactly.
    static let english: [String: String] = [
        "tile.shop.name": "Peddler",
        "tile.shop.desc": "Active every 3rd floor (otherwise Quiet Road). 2 dice, 3 gear, 1 potion charge, 1 service (engraving). Reroll 10 gold (+5 each time).",
        "tile.night_market.name": "The Night Market",
        "tile.night_market.desc": "Shop: 3 dice + 3 gear (uncommon+), 1 engraving service; prices ×1.5; no reroll.",
    ]
    /// The Dutch texts, unchanged since Fase 2.
    static let dutch: [String: String] = [
        "tile.shop.name": "Smous",
        "tile.shop.desc": "Elke 3e verdieping actief (anders Stille Weg). 2 stenen, 3 gear, 1 drankje, 1 dienst (gravure). Reroll 10 goud (+5 per keer).",
        "tile.night_market.name": "De Nachtmarkt",
        "tile.night_market.desc": "Winkel: 3 stenen + 3 gear (ongewoon+), 1 dienst; prijzen ×1,5; geen reroll.",
    ]

    func test_CV_11_theShopTilesAreReadyWithTheApprovedTexts() throws {
        for (profile, db) in Self.profiles {
            for kind in ShopKind.allCases {
                let def = try XCTUnwrap(db[kind.tile], "\(profile) \(kind)")
                XCTAssertEqual(def.kind, .tile, "\(profile) \(kind)")
                XCTAssertTrue(def.isReady, "\(profile) \(kind)")
                XCTAssertEqual(def.name?.key, "\(kind.tile.rawValue).name")
                XCTAssertEqual(def.description?.key, "\(kind.tile.rawValue).desc")
            }
            let en = db.localization[.en] ?? [:], nl = db.localization[.nl] ?? [:]
            for (key, text) in Self.english { XCTAssertEqual(en[key], text, "\(profile) en \(key)") }
            for (key, text) in Self.dutch { XCTAssertEqual(nl[key], text, "\(profile) nl \(key)") }
        }
    }

    /// Landing on the Smous on a floor where it is not active (not a multiple of `shopEveryNFloors`) changes nothing
    /// but the move itself, exactly like the Quiet Road; no stream is drawn from, no shop is opened (F5-02, step 5.5-6).
    func test_UT_TILE_02_theInactiveSmousIsAQuietRoad() throws {
        let (db, balance) = Self.world
        var checked = 0
        for kind in [ShopKind.peddler] {
            for floor in [1, 2, 4, 5] {
                var found = false
                for seed: UInt64 in 0x55_0501..<0x55_0541 {
                    var m = try RunManager(run: try RunFactory.newRun(runID: SaveSchemaTests.runID, seed: RunSeed(seed), ruleset: .expanded,
                                                                      stage: "stage.gravefields", meta: .empty, database: db, balance: balance),
                                           database: db, balance: balance)
                    _ = try m.apply(.beginRun)
                    _ = try m.apply(.rollMovement)
                    var r = m.run
                    r.floor = floor
                    let target = try XCTUnwrap(r.board.tiles.firstIndex(of: kind.tile))
                    let total = r.pendingMove!.roll.movementTotal
                    guard total <= target else { continue }   // a start before the target, without passing de Poort
                    r.board.position = target - total
                    m = try RunManager(run: r, database: db, balance: balance)
                    var before = m.run
                    let events = try m.apply(.confirmMovement)
                    XCTAssertEqual(events.last, .tileReached(index: target, tile: kind.tile), "\(kind) floor \(floor)")
                    before.board.position = target
                    before.pendingMove = nil
                    before.phase = .awaitingRoll
                    before.turn += 1
                    XCTAssertEqual(m.run, before, "\(kind) floor \(floor): only the move itself (no shop, no draw)")
                    XCTAssertNil(m.run.pendingShop)
                    XCTAssertEqual(m.legalActions(), [.rollMovement], "\(kind) floor \(floor)")
                    found = true; checked += 1
                    break
                }
                XCTAssertTrue(found, "\(kind) floor \(floor): no seed lands on the tile")
            }
        }
        XCTAssertEqual(checked, 4)
        XCTAssertFalse([1, 2, 4, 5, 7, 8, 10].contains { TileRules.peddlerIsActive(floor: $0, balance: balance) })
    }
}
