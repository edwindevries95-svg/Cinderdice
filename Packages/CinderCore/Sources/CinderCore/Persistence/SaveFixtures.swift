import Foundation

/// Builds the reference save of each schema version (TECH §9 "Fixtures", SV-06). `cinder-tool make-fixtures` writes them
/// to `Tests/CinderCoreTests/Fixtures/saves/`; a committed fixture is never regenerated once a newer schema exists,
/// because it stands for files that players already have.
public enum SaveFixtures {
    public static let runID = UUID(uuidString: "00000000-0000-4000-8000-0000000000a1")!
    public static let profileID = UUID(uuidString: "00000000-0000-4000-8000-0000000000b1")!
    public static let seed = RunSeed(0x00C1_DE20_F1F7_0001)
    /// 2026-12-01T12:00:00Z
    public static let savedAt = Date(timeIntervalSince1970: 1_796_126_400)

    // MARK: run_v2: a boss run in progress (Fase 4 step 9.5a)

    /// Why a save point qualifies as the v2 reference: a boss fight at a potion decision, in phase 2 or later with
    /// the next phase already marked, with scheduled effects, budgets and the rites of both sides in the last rolls, and
    /// a hero roll with a die rule (Tweeling) and a special face (Kroon).
    public static func isReferencePoint(_ run: RunState) -> Bool {
        guard let c = run.combat, c.cursor == .decision(.potion), c.encounter == .boss else { return false }
        let heroDice = c.lastRolls.hero?.roll.dice ?? []
        return c.enemy.phase >= 2 && c.enemy.pendingPhase != nil && !c.scheduled.isEmpty && !run.budget.counts.isEmpty
            && c.lastRolls.hero?.rite != nil && c.lastRolls.enemy?.rite != nil
            && heroDice.contains { $0.rule != nil } && heroDice.contains { $0.special != nil }
    }

    /// The run of `run_v2.json` before its fight: a mid-run hero on floor 10 with every run field filled, then the
    /// Tollenaar at ascension 6. Everything before the fight is data a run would have collected on the board
    /// (Fase 5 builds that loop); the fight itself is played with the real rules.
    ///
    /// One deliberate addition (user decision D, step 9.5): a timed modifier on the hero at the start of the fight
    /// (ATK +10 % for 9 rounds, from the Kroonsteen in the row). No ready content keeps a timed modifier over a round end
    /// yet, and without it the format of a timed `TimedModifier` (`roundsLeft` set, a die as source with its `iid`) would
    /// not be in the frozen file. The engine counts it down like any other; nothing else reads its source.
    public static func bossRunV2Start(seed: RunSeed, database db: ContentDatabase, balance: BalanceConfig) throws -> RunState {
        var run = try midRunHero(seed: seed, ascension: balance.scaling.boss.phase3FromAscension, database: db, balance: balance)
        try EnemyFactory(database: db, balance: balance).start(&run, enemy: "boss.pale_toll", encounter: .boss, shadows: run.board.shadows.count)
        let crown = run.hero.dice.first { $0.defID == "die.crown" }!.iid
        run.combat!.hero.modifiers = [TimedModifier(source: EffectSource("die.crown", iid: crown), stat: "atk", mode: .pct, amountMilli: 100, roundsLeft: 9)]
        return run
    }

    /// A hero on floor 10 after nine floors of board play, before the boss: every run field filled with what such a
    /// run collects (gear with rolled lines, blessings, reshaped and engraved dice, run gains, meta loadout, board).
    /// Also the hero of the DT-12 boss fights.
    public static func midRunHero(seed: RunSeed, ascension: Int, database db: ContentDatabase, balance: BalanceConfig) throws -> RunState {
        let meta = MetaLoadout(training: ["atk": 2, "hp": 1],
                               heirlooms: [HeirloomLoadout(slot: 0, defID: "die.bone", engravings: [0, 0, 0, 0, 1, 1])],
                               relics: [RelicLoadoutEntry(defID: "relic.last_stand", stars: 1), RelicLoadoutEntry(defID: "relic.thorn_seal", stars: 2)],
                               pet: .init(defID: "pet.grave_hound", level: 1), startOption: nil)
        var run = try RunFactory.newRun(runID: runID, seed: seed, ruleset: .expanded, stage: "stage.gravefields", meta: meta,
                                        database: db, balance: balance)
        run.ruleset.ascension = ascension
        // The board behind the hero: one lap of the core tiles, two beacons, two shadows (they strengthen the boss).
        let tiles: [ContentID] = ["tile.gate", "tile.quiet_road", "tile.duel_ring", "tile.shop", "tile.blessing_shrine", "tile.blood_path",
                                  "tile.omen", "tile.crucible", "tile.fortune_wheel", "tile.night_market", "tile.gamblers_crypt", "tile.doom",
                                  "tile.builder_field", "tile.boss_shadow"]
        run.board = BoardState(tiles: (0..<24).map { tiles[$0 % tiles.count] }, position: 23, beacons: [3, 11], shadows: [5, 17])
        run.floor = 10
        run.turn = 9
        run.hero.gold = 143
        run.hero.engravingTokens = 1
        run.hero.potionCapacity = 3
        run.hero.potionCharges = 2
        run.hero.blessings = ["bless.ember", "bless.anvil"]
        run.hero.gear["weapon"] = GearInstance(defID: "gear.weapon.toll_crown_sword", rarity: .legendary,
                                               lines: [GearLine(stat: "atk", amountMilli: 3000), GearLine(stat: "critRate", amountMilli: 20)])
        run.hero.statuses = [StatusInstance(status: "curse_slow", stacks: 1, roundsLeft: 2)]
        run.hero.statGainsMilli = ["atk": 8000, "maxHP": 200_000, "def": 4000, "speed": 50]
        // Dice: an engraved Kroonsteen, a reshaped Tweelingsteen, a Zielsteen with souls in the row; an inlaid die in
        // reserve (its fire face is not rolled: element statuses are Fase 8).
        if let i = run.hero.dice.firstIndex(where: { $0.location == .row(0) }) {
            run.hero.dice[i].defID = "die.crown"
            run.hero.dice[i].engravings = [0, 0, 1, 0, 0, 1]
        }
        if let i = run.hero.dice.firstIndex(where: { $0.location == .row(1) }) {
            run.hero.dice[i].defID = "die.twin"
            run.hero.dice[i].faceOverrides = ["0": FaceSpec(value: 4, special: "face.shield")]
        }
        if let i = run.hero.dice.firstIndex(where: { $0.location == .row(2) }) {
            run.hero.dice[i].defID = "die.soul"
            run.hero.dice[i].counters = ["soul": 2]
        }
        run.hero.dice.append(DieInstance(iid: DieIID(run.nextDieIID), defID: "die.iron", origin: .run, location: .reserve(0),
                                         element: .init(face: 5, element: "face.fire")))
        run.nextDieIID += 1
        run.counters = RunCounters(pendingEmbers: 12, pendingShards: 2,
                                   resources: ResourceCounters(goldFromTriggersThisFloor: 6, statStepsThisFloor: ["bless.ember": 1], lastWakeUsed: 0))
        run.stats = RunStatistics(combatsWon: 9, floorsCleared: 9, goldEarned: 210, highestStrike: 31)
        // Nine floors of board play moved every stream but the fight's.
        for (stream, draws) in [(RNGStream.board, 40), (.movement, 31), (.rewards, 17), (.events, 6), (.shop, 11), (.minigame, 3)] {
            _ = run.rng.with(stream) { rng in (0..<draws).map { _ in rng.next() } }
        }
        run.hero.hp = StatModifierStack(database: db, balance: balance).hero(run).combatStats.maxHP   // healed at the last Poort
        return run
    }

    /// The v2 reference run: the first seed (in a fixed order) whose fight reaches a reference point, played with the
    /// real rules and automatic choices up to that point.
    public static func bossRunV2(database db: ContentDatabase, balance: BalanceConfig) throws -> RunState {
        for k in 0..<UInt64(256) {
            let start = try bossRunV2Start(seed: RunSeed(seed.value &+ k), database: db, balance: balance)
            var s = try CombatSession(run: start, rules: CombatEngine(audit: true),
                                      context: CombatContext(database: db, balance: balance, ruleset: start.ruleset))
            while !s.isEnded {
                if isReferencePoint(s.run) { return s.run }
                if s.pendingDecision != nil {
                    _ = try s.decide(s.automaticChoice(threshold: balance.combat.decisionHPThreshold) ?? "")
                } else {
                    _ = try s.step()
                }
            }
        }
        throw FixtureError.noReferencePoint
    }

    public enum FixtureError: Error { case noReferencePoint }

    /// The app version written into every fixture envelope (fixed: a later app version never changes a fixture).
    public static let appVersion = "0.2.0"

    // MARK: Frozen fixtures (step 9.5b, F4-80)

    /// The frozen save fixtures and the SHA-256 of their bytes. Savegame v2 is frozen with these files: the generator
    /// never overwrites them, not even with `--force` (user decision 2, step 9.5b). Changing one is a deliberate change
    /// of this list in the source, with a reason in DECISION_LOG and a review; a change of the format itself needs
    /// schema v3 with a migration (an optional field with a safe default may be added within v2, user decision 1).
    public static let frozen: [String: String] = [
        "run_v1.json": "c92198402a996ee326340046d03949f521771326dcfcb605e70b3b229688f532",
        "run_v1_migrated_v2.json": "4e322a5ba01294c47cfde77d76187352193976faab5bcaa9011cbe3af7f763f5",
        "run_v2.json": "a673da2eb1a5ae16a5b7b4be1c68f0b8ed72296fa7891cc0d850bd218a680ee7",
        "profile_v1.json": "1b03a9c07025d60b8e5137e5c5fbecf8ced336b283a68938ec68fd9b077284d6",
        "settings_v1.json": "782ea2c97e5247cf2199ef5d3909673409fa187dd292f28a5d5ab5289ca72fc0",
    ]

    /// What `write` did with one generated file.
    public enum WriteOutcome: Equatable, Sendable {
        case wrote(String, sha: String)
        case unchanged(String)
        /// A frozen fixture with its pinned bytes, kept; `generated` is what the recipe gives now (it may differ
        /// when content or balance changed), `forced` whether `--force` named it (refused all the same).
        case frozen(String, generated: String, forced: Bool)
        /// A frozen fixture whose bytes are not the pinned ones: reported, never written.
        case frozenChanged(String, actual: String, pinned: String)
        /// A frozen fixture that is missing and that the recipe cannot restore byte for byte: not written.
        case frozenMissing(String, generated: String, pinned: String)
        case kept(String, old: String, new: String)
        case overwrote(String, old: String, new: String)

        /// Whether the outcome is an error for the tool (exit code 1).
        public var isError: Bool {
            switch self {
            case .frozenChanged, .frozenMissing: return true
            default: return false
            }
        }
    }

    /// Writes generated fixtures into `folder`. A missing file is written; an existing one is never replaced
    /// silently: a non-frozen file only when `force` names it, a frozen file never. A missing frozen file is only
    /// restored when the recipe gives exactly its pinned bytes.
    public static func write(_ files: [(name: String, data: Data)], to folder: URL, force: Set<String>) throws -> [WriteOutcome] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var out: [WriteOutcome] = []
        for (name, data) in files {
            let target = folder.appendingPathComponent(name)
            let generated = SHA256.hex(data)
            let old = FileManager.default.contents(atPath: target.path)
            if let pinned = frozen[name] {
                guard let old else {
                    if generated == pinned { try data.write(to: target); out.append(.wrote(name, sha: generated)) }
                    else { out.append(.frozenMissing(name, generated: generated, pinned: pinned)) }
                    continue
                }
                let actual = SHA256.hex(old)
                if actual != pinned { out.append(.frozenChanged(name, actual: actual, pinned: pinned)); continue }
                out.append(old == data ? .unchanged(name) : .frozen(name, generated: generated, forced: force.contains(name)))
                continue
            }
            guard let old else { try data.write(to: target); out.append(.wrote(name, sha: generated)); continue }
            if old == data { out.append(.unchanged(name)); continue }
            if force.contains(name) {
                try data.write(to: target)
                out.append(.overwrote(name, old: SHA256.hex(old), new: generated))
            } else {
                out.append(.kept(name, old: SHA256.hex(old), new: generated))
            }
        }
        return out
    }

    /// The schema v2 save of a run that has no v3 field set (no generated board, no pending move): the format of the
    /// frozen `run_v2.json` (F4-80). Savegame v3 only adds fields to v2 (F5-05, F5-14), so this is the v3 payload with
    /// version 2. Only for fixtures and tests that need a save as a player from before step 5.2 has it.
    public static func runV2Envelope(_ run: RunState, appVersion: String = appVersion, savedAt: Date = savedAt) throws -> Data {
        precondition(run.board.shopIndex == nil && run.pendingMove == nil && run.pendingReward == nil && run.pendingShop == nil
                     && run.phase != .movementPreview && run.phase != .reward && run.phase != .shop, "not a v2 run")
        var payload = try JSONValue.encode(run)
        payload["schemaVersion"] = 2
        return SaveEnvelope(kind: .run, schemaVersion: 2, appVersion: appVersion, contentHash: run.envelopeContentHash,
                            savedAt: SaveManager.timestamp(savedAt), payload: payload).data
    }

    public static func files(appVersion: String = appVersion) throws -> [(name: String, data: Data)] {
        let db = try PackLoader.load(profile: .expanded).database
        let balance = try BalanceConfig.load(profile: .expanded)
        // run_v2 (step 9.5a): the boss run in progress. (run_v1 was a run on the board, written by the v1 recipe.)
        let run = try bossRunV2(database: db, balance: balance)

        var profile = ProfileState.new(profileID: profileID, database: db)
        profile.embers = 40
        profile.training = ["atk": 1]
        profile.heirlooms = [.init(slot: 0, defID: "die.bone", engravings: [0, 0, 0, 0, 1, 1])]
        profile.codex.insert("enemy.ash_wraith")
        profile.statistics.runsStarted = 2
        profile.activeRunID = runID

        let settings = Settings.defaults(balance: balance)
        func envelope<D: SaveDocument>(_ d: D) throws -> Data {
            SaveEnvelope(kind: D.saveKind, schemaVersion: D.currentSchemaVersion, appVersion: appVersion,
                         contentHash: d.envelopeContentHash, savedAt: SaveManager.timestamp(savedAt),
                         payload: try JSONValue.encode(d)).data
        }
        // run_v2.json stays the v2 recipe (frozen, F4-80); a v3 reference fixture follows when v3 is frozen (step 5.11, F5-14).
        return [("run_v2.json", try runV2Envelope(run, appVersion: appVersion)),
                ("profile_v\(ProfileState.currentSchemaVersion).json", try envelope(profile)),
                ("settings_v\(Settings.currentSchemaVersion).json", try envelope(settings))]
    }
}
