import Foundation
import XCTest
@testable import CinderCore
@testable import CinderSession

/// UT-SCR-16 (F5-148, user 2026-12-13: the attributes belong with the gear): each worn piece shows what it adds itself,
/// and those are exactly the contributions the engine counts for the hero's gear, so nothing is added beside the gear
/// and a replaced piece takes its stats with it.
final class EquipmentPieceTests: SessionTestCase, @unchecked Sendable {

    private func key(_ stat: StatKey, _ c: StatContribution) -> String {
        "\(stat.rawValue) \(c.layer.rawValue) \(c.source) \(c.kind.rawValue) \(c.amount)"
    }

    func test_UT_SCR_16_eachPieceShowsWhatItAddsAndTheHeroGetsNothingElseFromGear() throws {
        let w = try world()
        let stack = StatModifierStack(database: w.db, balance: w.balance)
        var checked = 0, pieces = 0, factors = 0, equipped = 0
        for policy in SessionPolicy.allCases {
            for seed: UInt64 in 1...12 {
                var manager = try reference(w, try factoryRun(w, seed: seed))
                for step in 0..<320 {
                    let legal = manager.legalActions()
                    let run = manager.run
                    if run.phase == .combat || run.phase == .reward {
                        let equipment = try XCTUnwrap(RunScreen(run: run, legal: legal, database: w.db, balance: w.balance).equipment)
                        // The hero's gear and archetype contributions are the worn pieces' own, nothing more or less.
                        let hero = stack.hero(run)
                        let fromGear = StatKey.allCases.flatMap { stat in
                            hero.line(stat).contributions.filter { $0.layer == .gear || $0.layer == .archetype }.map { key(stat, $0) }
                        }
                        let worn = GearSlot.allCases.compactMap { run.hero.gear[$0.rawValue] }
                        let fromPieces = worn.flatMap { piece in
                            stack.gearContributions(of: piece, ruleset: run.ruleset).map { key($0.stat, $0.contribution) }
                        }
                        XCTAssertEqual(fromGear.sorted(), fromPieces.sorted(), "seed \(seed) step \(step)")
                        // Each slot shows its piece's contributions, summed per stat and kind.
                        for slot in equipment.slots {
                            guard let piece = slot.gear else {
                                XCTAssertEqual(slot.stats, [])
                                continue
                            }
                            pieces += 1
                            let parts = stack.gearContributions(of: piece, ruleset: run.ruleset)
                            for shown in slot.stats {
                                let mine = parts.filter { $0.stat.rawValue == shown.stat.rawValue }.map(\.contribution)
                                let expected: Double
                                switch shown.kind {
                                case .flat: expected = mine.filter { $0.kind == .flat }.map(\.amount).reduce(0, +)
                                case .relative: expected = mine.filter { $0.kind == .pct }.map(\.amount).reduce(0, +)
                                case .factor: expected = mine.filter { $0.kind == .mul }.map(\.amount).reduce(1, *); factors += 1
                                }
                                XCTAssertEqual(shown.milli, Int((expected * 1000).rounded(.toNearestOrAwayFromZero)), "\(piece.defID) \(shown.id)")
                            }
                            // Every rolled line is shown with its stat.
                            for line in piece.lines {
                                XCTAssertTrue(slot.stats.contains { $0.stat.rawValue == line.stat && $0.kind == .flat }, "\(piece.defID) \(line.stat)")
                            }
                            XCTAssertEqual(slot.stats.map(\.id), slot.stats.sorted { a, b in
                                let ia = HeroStat.allCases.firstIndex(of: a.stat)!, ib = HeroStat.allCases.firstIndex(of: b.stat)!
                                return ia != ib ? ia < ib : EquipmentView.PieceStat.Kind.allCases.firstIndex(of: a.kind)!
                                    < EquipmentView.PieceStat.Kind.allCases.firstIndex(of: b.kind)!
                            }.map(\.id), "in the order of HeroStat, then flat, relative, factor")
                        }
                        checked += 1
                    }
                    guard let action = policy.pick(legal, step: step) else { break }
                    if action == .equipGear { equipped += 1 }
                    _ = try manager.apply(action)
                }
            }
        }
        XCTAssertGreaterThan(checked, 50)
        XCTAssertGreaterThan(pieces, 0, "some gear was worn")
        XCTAssertGreaterThan(factors, 0, "some archetype factors were shown")
        XCTAssertGreaterThan(equipped, 0, "some gear was equipped, also over a worn piece")
        // The texts of the three kinds.
        XCTAssertEqual(EquipmentView.PieceStat(stat: .atk, kind: .flat, milli: 3000).valueText, "+3")
        XCTAssertEqual(EquipmentView.PieceStat(stat: .evasion, kind: .flat, milli: 20).valueText, "+2%")
        XCTAssertEqual(EquipmentView.PieceStat(stat: .atk, kind: .relative, milli: 100).valueText, "+10%")
        XCTAssertEqual(EquipmentView.PieceStat(stat: .speed, kind: .factor, milli: 800).valueText, "×0.8")
        XCTAssertEqual(EquipmentView.PieceStat(stat: .atk, kind: .factor, milli: 1200).valueText, "×1.2")
    }
}
