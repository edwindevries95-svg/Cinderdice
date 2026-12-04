import Foundation
import XCTest
@testable import CinderCore

/// INT-05 (Fase 4 step 9.5, F4-79): the combination matrix of PHASE4_PLAN §6.2 — 5 Slagrijen × 6 build layers ×
/// 7 opponents × 2 profiles = 420 fights. Every cell is played twice in audit mode (PT-08 after every event) and the
/// full event sequences must be equal (DT-02 per cell). Cells that touch the open question O-6(e) (O-6(g): F4-88) are
/// checked on their invariants only and never get a golden outcome (user decision 3); all other cells must equal
/// `golden/int05_matrix.json`. A sample is resumed on every save point (DT-09 through real save bytes).
final class CombinationMatrixTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cinder-matrix-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func committed() throws -> GoldenMatrix.File {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/golden/\(GoldenMatrix.fileName)", withExtension: nil))
        return try GoldenMatrix.parse(try Data(contentsOf: url))
    }

    struct World { let db: ContentDatabase; let balance: BalanceConfig; let cells: [GoldenMatrix.Cell] }

    func world(_ profile: RulesetProfile) throws -> World {
        let db = try PackLoader.load(profile: profile).database
        let balance = try BalanceConfig.load(profile: profile)
        return World(db: db, balance: balance, cells: try GoldenMatrix.cells(profile: profile, database: db, balance: balance))
    }

    static func traces(_ events: [CombatEvent]) -> [StrikeTrace] {
        events.compactMap { if case .strike(let t) = $0 { return t }; return nil }
    }

    func test_INT_05_theMatrixHasEveryCellOnce() throws {
        var names = Set<String>(), numbers: [Int] = []
        for profile in GoldenMatrix.profiles {
            let w = try world(profile)
            XCTAssertEqual(w.cells.count, 5 * 6 * 7)
            for cell in w.cells {
                names.insert(cell.name); numbers.append(cell.number)
                XCTAssertEqual(cell.start.ruleset.profile, profile)
                XCTAssertNotNil(cell.start.combat, cell.name)
            }
            // The layers are really there: the "all" layer carries everything at once.
            let all = try XCTUnwrap(w.cells.first { $0.name.contains(" all ") })
            XCTAssertEqual(all.start.metaSnapshot.relics.map(\.defID), GoldenMatrix.relics)
            XCTAssertEqual(all.start.hero.blessings, GoldenMatrix.blessings)
            XCTAssertNotNil(all.start.hero.gear["weapon"])
            XCTAssertNotNil(all.start.metaSnapshot.pet)
            let vuist = try XCTUnwrap(w.cells.first { $0.name.contains(" vuist ") })
            XCTAssertFalse(vuist.start.hero.dice.contains { $0.location.area == .row }, "the Vuist row has no dice")
        }
        XCTAssertEqual(names.count, 420)
        XCTAssertEqual(numbers, Array(0..<420))
    }

    /// All 420 fights, each played twice: identical events and end state, the audit holds, the golden outcomes are
    /// equal, and the split golden/excluded is exactly the one the open-question check gives now.
    func test_INT_05_everyCellTwiceUnderAuditAndGolden() throws {
        let committed = try committed()
        let start = Date()
        var hashes: [GoldenMatrix.Hashes] = [], golden: [GoldenMatrix.Outcome] = [], excluded: [GoldenMatrix.Excluded] = []
        var outcomes = Set<String>(), kinds = Set<String>(), phases = Set<Int>()
        var wakes = 0, multAtCap = 0, played = 0
        for profile in GoldenMatrix.profiles {
            let w = try world(profile)
            hashes.append(.init(profile: profile.rawValue, contentHash: w.db.contentHash, balanceHash: w.balance.hash))
            for cell in w.cells {
                // `play` runs the engine in audit mode: a broken PT-08 invariant throws here.
                let a = try GoldenMatrix.play(cell.start, database: w.db, balance: w.balance)
                let b = try GoldenMatrix.play(cell.start, database: w.db, balance: w.balance)
                played += 2
                XCTAssertEqual(a.events, b.events, "\(cell.name): the event sequences differ")
                XCTAssertEqual(a.final, b.final, "\(cell.name): the end states differ")
                let reasons = GoldenMatrix.openQuestions(start: cell.start, events: a.events, final: a.final, database: w.db)
                if reasons.isEmpty {
                    golden.append(try GoldenMatrix.outcome(cell, events: a.events, final: a.final))
                } else {
                    excluded.append(.init(cell: cell.number, name: cell.name, reasons: reasons))
                }
                // What the matrix covers.
                if case .ended(let o) = a.final.combat!.cursor { outcomes.insert(o.rawValue) }
                let t = Self.traces(a.events)
                kinds.formUnion(t.map(\.kind.rawValue))
                multAtCap += t.filter { $0.multRaw > w.balance.caps.multCap && $0.mult == w.balance.caps.multCap }.count
                phases.insert(a.final.combat!.enemy.phase)
                wakes += a.final.counters.resources.lastWakeUsed
                for (x, y) in zip(t, t.dropFirst()) where y.kind == .counter { XCTAssertNotEqual(x.kind, .counter, cell.name) }
            }
        }
        let fresh = GoldenMatrix.File(kind: "int05_matrix", cells: 420, hashes: hashes, golden: golden, excluded: excluded)
        XCTAssertEqual(played, 840)
        XCTAssertEqual(GoldenMatrix.compare(committed: committed, fresh: fresh), [])
        XCTAssertEqual(committed, fresh)
        // Excluded cells never reach the golden records, and together they cover every cell exactly once.
        let goldenCells = Set(committed.golden.map(\.cell)), excludedCells = Set(committed.excluded.map(\.cell))
        XCTAssertTrue(goldenCells.isDisjoint(with: excludedCells))
        XCTAssertEqual(goldenCells.union(excludedCells), Set(0..<420))
        XCTAssertEqual(committed.golden.count + committed.excluded.count, 420)
        for e in committed.excluded {
            XCTAssertFalse(e.reasons.isEmpty, e.name)
            XCTAssertTrue(e.reasons.allSatisfy { $0.hasPrefix("O-6(e)") }, e.name)
        }
        XCTAssertEqual(outcomes, ["victory", "defeat"])
        XCTAssertEqual(kinds, ["normal", "echo", "counter", "direct"])
        XCTAssertTrue(phases.contains(2), "a boss reaches phase 2")
        XCTAssertGreaterThan(wakes, 0, "Laatste Wake saves somewhere")
        // The mult cap is not reached by these rows (multAtCap is printed); EX-01 proves the cap with a build made for it.
        print("INT-05: \(played) fights in \(String(format: "%.1f", Date().timeIntervalSince(start))) s; golden \(golden.count), excluded \(excluded.count) \(excluded.map(\.name)); phases \(phases.sorted()), Laatste Wake \(wakes)×, mult at cap \(multAtCap)×")
    }

    /// A sample of the golden cells (every 35th cell, both profiles) resumed on every save point through real save
    /// bytes with a fresh ContentDatabase and BalanceConfig (DT-09, INT-06).
    func test_INT_05_aSampleResumesExactly() throws {
        let committed = try committed()
        let golden = Set(committed.golden.map(\.cell))
        var checked = 0
        for profile in GoldenMatrix.profiles {
            let w = try world(profile)
            let harness = ResumeHarness(database: w.db, balance: w.balance)
            for cell in w.cells where cell.number % 35 == 0 && golden.contains(cell.number) {
                XCTAssertEqual(try harness.verify(cell.start, directory: dir.appendingPathComponent("\(cell.number)"), profile: profile), [], cell.name)
                checked += 1
            }
        }
        XCTAssertEqual(checked, 12)
    }

    /// The open-question check finds the O-6(e) path (a lethal status tick with Laatste Wake unused, built from a played
    /// defeat). O-6(g) is decided (F4-88): the former O-6(g) cell 324 (a companion kill with a Gouden Steen) is golden.
    func test_INT_05_theOpenQuestionCheckFindsBothPaths() throws {
        let committed = try committed()
        XCTAssertFalse(committed.excluded.contains { $0.reasons.contains { $0.hasPrefix("O-6(g)") } }, "O-6(g) is decided")
        XCTAssertTrue(committed.golden.contains { $0.cell == 324 }, "the former O-6(g) cell is golden")
        let w = try world(.expanded)
        let defeat = try XCTUnwrap(committed.golden.first { $0.outcome == "defeat" && $0.name.hasPrefix("expanded ") && $0.name.contains(" none ") })
        let cell = try XCTUnwrap(w.cells.first { $0.number == defeat.cell })
        let played = try GoldenMatrix.play(cell.start, database: w.db, balance: w.balance)
        XCTAssertEqual(GoldenMatrix.openQuestions(start: cell.start, events: played.events, final: played.final, database: w.db), [])
        var start = cell.start
        start.metaSnapshot.relics = [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1)]
        let tick = CombatEvent.statusTick(tick: StatusTick(side: .hero, status: "burn", stacks: 1, damage: 5, absorbed: 0, hpLeft: 0))
        XCTAssertEqual(GoldenMatrix.openQuestions(start: start, events: played.events + [tick], final: played.final, database: w.db),
                       ["O-6(e): hero lost to status burn with Laatste Wake unused"])
        // A defeat by a strike of the enemy is not an open question (Laatste Wake answers strikes).
        let struck = played.events.filter { if case .strike(let t) = $0 { return t.attacker == .enemy && t.hpDamage > 0 }; return true }
        XCTAssertEqual(GoldenMatrix.openQuestions(start: start, events: struck, final: played.final, database: w.db), [])
    }

    /// A changed hash, a changed outcome and a moved exclusion are each reported explicitly.
    func test_INT_05_changesAreReportedExplicitly() throws {
        let committed = try committed()
        var hash = committed
        hash.hashes[0].balanceHash = "0000"
        let h = GoldenMatrix.compare(committed: hash, fresh: committed)
        XCTAssertEqual(h.count, 1)
        XCTAssertTrue(h[0].contains("content or balance changed") && h[0].contains("make-golden --force") && h[0].contains("DECISION_LOG"), h[0])
        var outcome = committed
        outcome.golden[7].rounds += 1
        XCTAssertEqual(GoldenMatrix.compare(committed: outcome, fresh: committed).count, 1)
        var moved = committed   // no cell is excluded since F4-88: a moved exclusion is one that appears
        moved.excluded.append(GoldenMatrix.Excluded(cell: 7, name: committed.golden[7].name, reasons: ["O-6(e): test"]))
        XCTAssertTrue(GoldenMatrix.compare(committed: moved, fresh: committed).contains { $0.contains("excluded cells changed") })
    }
}
