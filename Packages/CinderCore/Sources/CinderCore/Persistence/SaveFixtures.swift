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

    public static func files(appVersion: String) throws -> [(name: String, data: Data)] {
        let db = try PackLoader.load(profile: .expanded).database
        let balance = try BalanceConfig.load(profile: .expanded)
        let meta = MetaLoadout(training: ["atk": 1], heirlooms: [HeirloomLoadout(slot: 0, defID: "die.bone", engravings: [0, 0, 0, 0, 1, 1])],
                               relics: [], pet: nil, startOption: nil)
        var run = try RunFactory.newRun(runID: runID, seed: seed, ruleset: .expanded, stage: "stage.gravefields", meta: meta,
                                        database: db, balance: balance)
        _ = run.rng.with(.board) { $0.next() }
        run.turn = 3
        run.hero.gold = 17
        run.counters.pendingEmbers = 5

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
        return [("run_v\(RunState.currentSchemaVersion).json", try envelope(run)),
                ("profile_v\(ProfileState.currentSchemaVersion).json", try envelope(profile)),
                ("settings_v\(Settings.currentSchemaVersion).json", try envelope(settings))]
    }
}
