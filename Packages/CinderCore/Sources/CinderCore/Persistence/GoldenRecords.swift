import Foundation

// Golden records (Fase 4 step 9.5a, DT-12, DT-13): fights played with the real rules from a fixed start, recorded save
// point by save point as the SHA-256 of the saved bytes and of the events of each step, plus the finished run.
//
// - `run_v2_continuation.json`: the frozen `run_v2.json` played on from its potion decision, once with "drink" and
//   once with "skip" (both answers resume exactly).
// - `dt12_fights.json`: fights of Stage 1 (normal floor 1 and 5, champion floor 5, boss floor 10 at ascension 0 and 6)
//   and, since step 5.8 (F5-126, #13), the shadow fight on floor 5. Stage 2 and 3 and elite fights are added when they
//   are ready (user decision C, step 9.5).
//
// The records hold the content and balance hash they were made with: an identical continuation only holds at equal
// hashes (R-6). A changed hash is reported as such; the files are then regenerated deliberately with
// `cinder-tool make-golden --force` and a reasoned entry in DECISION_LOG (user decision A). Everything is written in a
// fresh temporary directory, never next to a fixture.

public enum GoldenRecords {
    /// Envelope fields of every recorded save: fixed, so the bytes depend only on the state.
    public static let appVersion = "golden"
    public static let fileNames = (continuation: "run_v2_continuation.json", fights: "dt12_fights.json")

    public struct SavePoint: Codable, Equatable, Sendable {
        public var cursor: String
        public var round: Int
        public var heroHP: Int
        public var enemyHP: Int
        public var bossPhase: Int?
        public var pendingPhase: Int?
        public var potionCharges: Int
        /// Events of the step that led here (0 at the start).
        public var events: Int
        public var eventsSHA256: String
        /// SHA-256 of the save file written at this save point.
        public var saveSHA256: String
    }

    public struct Line: Codable, Equatable, Sendable {
        public var name: String
        public var setup: String
        /// The answer to the decision pending at the start, if any.
        public var firstChoice: String?
        public var savePoints: [SavePoint]
        public var outcome: String
        /// After `finishCombat`: the run phase, the statistics and the SHA-256 of the saved finished run.
        public var finishedPhase: String
        public var finishedStats: RunStatistics
        public var finishedSHA256: String
    }

    public struct File: Codable, Equatable, Sendable {
        public var kind: String
        public var contentHash: String
        public var balanceHash: String
        /// SHA-256 of the fixture the lines start from (continuation only).
        public var fixtureSHA256: String?
        public var lines: [Line]
    }

    // MARK: Recording

    static func sha(_ data: Data) -> String { SHA256.hex(data) }

    /// Plays `run` to the end with automatic choices (`first` answers a decision pending at the start), saving at every
    /// save point in a fresh temporary directory (a `cinder-golden-<UUID>` directory inside `workDirectory`, removed
    /// afterwards), and finishes the fight. `workDirectory` only isolates where the temporary saves go (F5-30).
    public static func record(_ run: RunState, name: String, setup: String, first: String? = nil,
                              database: ContentDatabase, balance: BalanceConfig,
                              workDirectory: URL = FileManager.default.temporaryDirectory) throws -> Line {
        let dir = workDirectory.appendingPathComponent("cinder-golden-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let manager = SaveManager(directory: dir, appVersion: appVersion, clock: { SaveFixtures.savedAt })
        func saved(_ run: RunState) throws -> String {
            try manager.save(run, as: "golden.json")
            return sha(try Data(contentsOf: manager.url("golden.json")))
        }
        func point(_ run: RunState, _ events: [CombatEvent]) throws -> SavePoint {
            let c = run.combat!
            return SavePoint(cursor: c.cursor.description, round: c.round, heroHP: run.hero.hp, enemyHP: c.enemy.hp,
                             bossPhase: c.encounter == .boss ? c.enemy.phase : nil, pendingPhase: c.enemy.pendingPhase,
                             potionCharges: run.hero.potionCharges, events: events.count,
                             eventsSHA256: sha(JSONValue.array(try events.map { try JSONValue.encode($0) }).canonicalData()),
                             saveSHA256: try saved(run))
        }
        var s = try CombatSession(run: run, rules: CombatEngine(audit: true),
                                  context: CombatContext(database: database, balance: balance, ruleset: run.ruleset))
        var points = [try point(s.run, [])]
        var option = first
        while !s.isEnded {
            let events: [CombatEvent]
            if s.pendingDecision != nil {
                events = try s.decide(option ?? s.automaticChoice(threshold: balance.combat.decisionHPThreshold) ?? "")
            } else {
                events = try s.step()
            }
            option = nil
            points.append(try point(s.run, events))
        }
        guard case .ended(let outcome) = s.cursor else { throw RecordError.notEnded }
        var finished = s.run
        try finished.finishCombat()
        return Line(name: name, setup: setup, firstChoice: first, savePoints: points, outcome: outcome.rawValue,
                    finishedPhase: finished.phase.rawValue, finishedStats: finished.stats, finishedSHA256: try saved(finished))
    }

    public enum RecordError: Error { case notEnded, noSeed(String) }

    /// The continuation of the v2 fixture: both answers to its potion decision.
    public static func continuation(of fixture: RunState, fixtureData: Data, database: ContentDatabase,
                                    balance: BalanceConfig,
                                    workDirectory: URL = FileManager.default.temporaryDirectory) throws -> File {
        let options = fixture.combat?.pendingDecision?.options ?? []
        let lines = try options.map {
            try record(fixture, name: "run_v2 \($0)", setup: "run_v2.json, answer '\($0)' to the potion decision, then automatic",
                       first: $0, database: database, balance: balance, workDirectory: workDirectory)
        }
        return File(kind: "run_v2_continuation", contentHash: database.contentHash, balanceHash: balance.hash,
                    fixtureSHA256: sha(fixtureData), lines: lines)
    }

    /// The DT-12 fights (twelve): five of Stage 1, since step 5.8 the shadow fight (F5-126, #13), since step 5.10 one
    /// normal fight in Stage 2 and one in Stage 3 (F5-127, #13) and a champion and a boss fight in each of them (F5-129,
    /// #13). Elite fights follow in Fase 8.
    public static func fights(database db: ContentDatabase, balance: BalanceConfig) throws -> File {
        let factory = EnemyFactory(database: db, balance: balance)
        func fresh(_ seed: UInt64, floor: Int, stage: ContentID = "stage.gravefields") throws -> RunState {
            var run = try RunFactory.newRun(runID: SaveFixtures.runID, seed: RunSeed(seed), ruleset: .expanded,
                                            stage: stage, meta: .empty, database: db, balance: balance)
            run.floor = floor
            return run
        }
        /// The first seed from `base` (in a fixed order) whose fight meets `goal`, recorded with its seed.
        func pick(_ name: String, _ setup: String, base: UInt64, goal: (Line) -> Bool, _ make: (RunSeed) throws -> RunState) throws -> Line {
            for k in 0..<UInt64(64) {
                let seed = RunSeed(base &+ k)
                let line = try record(try make(seed), name: name, setup: "\(setup), seed \(seed.code)", database: db, balance: balance)
                if goal(line) { return line }
            }
            throw RecordError.noSeed(name)
        }
        let rounds = { (n: Int) in { (l: Line) in (l.savePoints.last?.round ?? 0) >= n } }
        let phase = { (p: Int) in { (l: Line) in l.savePoints.contains { ($0.bossPhase ?? 0) >= p } && l.savePoints.contains { $0.pendingPhase != nil } } }
        var lines: [Line] = []
        lines.append(try pick("normal floor 1", "new run, floor 1, enemy.chain_knight", base: 0xD712_0100, goal: rounds(3)) {
            var r = try fresh($0.value, floor: 1)
            try factory.start(&r, enemy: "enemy.chain_knight", encounter: .normal)
            return r
        })
        lines.append(try pick("normal floor 5", "new run, floor 5, enemy.ash_wraith", base: 0xD712_0200, goal: rounds(3)) {
            var r = try fresh($0.value, floor: 5)
            try factory.start(&r, enemy: "enemy.ash_wraith", encounter: .normal)
            return r
        })
        lines.append(try pick("champion floor 5", "new run, floor 5, champion enemy.mourning_wolf", base: 0xD712_0300, goal: rounds(3)) {
            var r = try fresh($0.value, floor: 5)
            try factory.start(&r, enemy: "enemy.mourning_wolf", encounter: .champion)
            return r
        })
        let phase3 = balance.scaling.boss.phase3FromAscension
        for (ascension, boss, base, goal) in [(0, "boss.mother_of_chains", UInt64(0xD712_0500), phase(2)),
                                              (phase3, "boss.extinguished_star", UInt64(0xD712_0600), phase(3))] {
            lines.append(try pick("boss floor 10 ascension \(ascension)",
                                  "mid-run hero (SaveFixtures.midRunHero), floor 10, \(boss), ascension \(ascension)", base: base, goal: goal) {
                var b = try SaveFixtures.midRunHero(seed: $0, ascension: ascension, database: db, balance: balance)
                try factory.start(&b, enemy: ContentID(boss), encounter: .boss, shadows: b.board.shadows.count)
                return b
            })
        }
        // Step 5.8 (F5-126, #13; O-15 option a): the shadow fight, last so the earlier lines keep their place, against
        // the stub `enemy.shadow_warden` built from `scaling.shadow` (F5-121 S-1: the load check allows exactly this stub
        // in a shadow fight).
        lines.append(try pick("shadow floor 5", "new run, floor 5, shadow fight (enemy.shadow_warden)", base: 0xD712_0400, goal: rounds(3)) {
            var r = try fresh($0.value, floor: 5)
            try factory.start(&r, enemy: nil, encounter: .shadow)
            return r
        })
        // Step 5.10 (F5-127, #13): Stage 2 and 3, after the earlier lines. A fresh hero in a later Stage (the stage
        // scaling of the EnemyFactory) against an enemy with its own die: the Klokkenluider (die.enemy.bell) and the
        // Kraterkolos (die.enemy.colossus).
        lines.append(try pick("stage 2 floor 3", "new run in stage.drowned_abbey, floor 3, enemy.bell_ringer", base: 0xD712_0700, goal: rounds(3)) {
            var r = try fresh($0.value, floor: 3, stage: "stage.drowned_abbey")
            try factory.start(&r, enemy: "enemy.bell_ringer", encounter: .normal)
            return r
        })
        lines.append(try pick("stage 3 floor 6", "new run in stage.star_crater, floor 6, enemy.crater_colossus", base: 0xD712_0800, goal: rounds(3)) {
            var r = try fresh($0.value, floor: 6, stage: "stage.star_crater")
            try factory.start(&r, enemy: "enemy.crater_colossus", encounter: .normal)
            return r
        })
        // F5-129 (#13): a champion in Stage 2 and 3 (a fresh hero, the champion die and multiplier) and the boss of each
        // Stage with its own stage scaling: the mid-run hero of the earlier boss lines, moved to that Stage.
        for (stage, champion, base) in [(ContentID("stage.drowned_abbey"), ContentID("enemy.weir_ghost"), UInt64(0xD712_0900)),
                                        ("stage.star_crater", "enemy.extinguished_knight", 0xD712_0A00)] {
            let order = db[stage]?.stageData?.order ?? 0
            lines.append(try pick("champion stage \(order) floor 5", "new run in \(stage), floor 5, champion \(champion)", base: base, goal: rounds(3)) {
                var r = try fresh($0.value, floor: 5, stage: stage)
                try factory.start(&r, enemy: champion, encounter: .champion)
                return r
            })
        }
        for (stage, base) in [(ContentID("stage.drowned_abbey"), UInt64(0xD712_0B00)), ("stage.star_crater", 0xD712_0C00)] {
            guard let data = db[stage]?.stageData else { throw RecordError.noSeed("\(stage) is not a stage") }
            let boss = data.boss
            lines.append(try pick("boss stage \(data.order) floor 10",
                                  "mid-run hero (SaveFixtures.midRunHero) moved to \(stage), floor 10, \(boss), ascension 0", base: base, goal: rounds(3)) {
                var b = try SaveFixtures.midRunHero(seed: $0, ascension: 0, database: db, balance: balance)
                b.stageID = stage
                try factory.start(&b, enemy: boss, encounter: .boss, shadows: b.board.shadows.count)
                return b
            })
        }
        return File(kind: "dt12_fights", contentHash: db.contentHash, balanceHash: balance.hash, fixtureSHA256: nil, lines: lines)
    }

    // MARK: Comparing

    /// The differences between a committed record and a fresh one. A changed content or balance hash is reported
    /// first and on its own (R-6: the continuation is only identical at equal hashes); otherwise the first diverging
    /// save point of every line, with both values.
    public static func compare(committed: File, fresh: File) -> [String] {
        var out: [String] = []
        if committed.contentHash != fresh.contentHash || committed.balanceHash != fresh.balanceHash {
            out.append("\(committed.kind): content or balance changed since the golden file was made (content \(committed.contentHash.prefix(12)) → \(fresh.contentHash.prefix(12)), balance \(committed.balanceHash.prefix(12)) → \(fresh.balanceHash.prefix(12))); regenerate deliberately with `cinder-tool make-golden --force` and register the reason in DECISION_LOG")
            return out
        }
        if committed.fixtureSHA256 != fresh.fixtureSHA256 {
            out.append("\(committed.kind): the fixture changed (\(committed.fixtureSHA256 ?? "-") → \(fresh.fixtureSHA256 ?? "-"))")
        }
        if committed.lines.map(\.name) != fresh.lines.map(\.name) {
            out.append("\(committed.kind): lines \(committed.lines.map(\.name)) ≠ \(fresh.lines.map(\.name))")
            return out
        }
        for (a, b) in zip(committed.lines, fresh.lines) where a != b {
            if let i = zip(a.savePoints, b.savePoints).enumerated().first(where: { $0.element.0 != $0.element.1 })?.offset {
                out.append("\(a.name): save point \(i) differs: \(a.savePoints[i]) ≠ \(b.savePoints[i])")
            } else if a.savePoints.count != b.savePoints.count {
                out.append("\(a.name): \(a.savePoints.count) save points ≠ \(b.savePoints.count)")
            } else {
                out.append("\(a.name): end differs: \(a.outcome)/\(a.finishedPhase)/\(a.finishedSHA256.prefix(12)) ≠ \(b.outcome)/\(b.finishedPhase)/\(b.finishedSHA256.prefix(12))")
            }
        }
        return out
    }

    /// Canonical, readable JSON of a record (sorted keys, one line per save point is not needed: canonical is enough).
    public static func data(_ file: File) throws -> Data { try JSONValue.encode(file).canonicalData() }
    public static func parse(_ data: Data) throws -> File { try JSONValue.parse(data).decode(File.self) }
}
