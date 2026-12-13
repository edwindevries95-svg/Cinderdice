import CinderCore
import CinderExpansion
import Foundation

// cinder-tool: developer commands on top of the real CinderCore (TECH §12).
//   cinder-tool validate [--profile core|expanded|lab] [--packs DIR] [--catalog FILE] [--warnings]
//   cinder-tool seed [CODE]          show a seed code, or a fresh one
//   cinder-tool daily YYYY-MM-DD     show the daily seed for a date
//   cinder-tool make-fixtures DIR [--force NAME …]   write missing save fixtures of the current schema versions (SV-06);
//                                    an existing fixture is only replaced when named after --force, and reported;
//                                    a frozen fixture (SaveFixtures.frozen, F4-80) never
//   cinder-tool make-golden DIR [--fixtures DIR] [--force]   write the golden records (DT-12, DT-13, INT-05); an existing one
//                                    that differs is reported and only replaced with --force
//   cinder-tool simulate-combat --seed CODE [--enemy ID] [--hp N] [--save FILE]
//   cinder-tool simulate-batch [--n 10000] [--sim04-reps 20] [--profiles core,expanded] [--out DIR] [--commit C] [--date D]
//                                    SIM-02 and SIM-04 of step 10 (F4-87): report.md + CSV; compare with Tools/sim_compare.py
//                                    play a scenario fight (CombatEngine) to the end and print every event and save point (DT-10)
//   cinder-tool simulate-runs [--n 10000] [--seed HEX] [--determinism 100] [--no-roundtrip] [--no-probe] [--max-actions N]
//                             [--relic ID]… [--pet ID] [--gear ID]…  (F6-3: measure one item)
//                                    [--stage ID] [--bot random|greedy] [--out DIR] [--commit C] [--date D]
//                                    step 5.11 (F5-125): whole runs with the bot `random`, checked after every action;
//                                    report.md + runs.csv; exit code 1 when a requirement fails

func argument(_ name: String, in args: [String]) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

func validate(_ args: [String]) -> Int32 {
    let profile = argument("--profile", in: args).flatMap(RulesetProfile.init(rawValue:)) ?? .lab
    do {
        let root = argument("--packs", in: args).map { URL(fileURLWithPath: $0) }
        let result = try PackLoader.load(profile: profile, from: root)
        let validator = ContentValidator(result.database, balance: try? BalanceConfig.load(profile: profile))
        var diags = result.diagnostics + validator.validate()
        if argument("--catalog", in: args) != nil, profile != .lab {
            print("note: --catalog compares the full catalog and needs --profile lab; skipped for profile \(profile.rawValue)")
        } else if let catalog = argument("--catalog", in: args) {
            let text = try String(contentsOfFile: catalog, encoding: .utf8)
            diags += validator.compare(withExpected: Set(text.split(whereSeparator: \.isNewline).map { ContentID(String($0)) }))
        }
        let shown = args.contains("--warnings") ? diags : diags.errors
        for d in shown { print(d) }
        let counts = result.database.counts
        print("profile \(profile.rawValue): \(result.database.definitions.count) records (ready \(counts.ready), stub \(counts.stub)) · "
              + "errors \(diags.errors.count) · warnings \(diags.warnings.count) · contentHash \(result.database.contentHash.prefix(16))…")
        return diags.errors.isEmpty ? 0 : 1
    } catch {
        print("error: \(error)")
        return 2
    }
}

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "validate":
    exit(validate(args))
case "seed":
    if let code = args.dropFirst().first {
        guard let seed = RunSeed(code: code) else { print("invalid seed code"); exit(1) }
        print("\(seed.code) = \(seed.value)")
    } else {
        var g = SystemRandomNumberGenerator()
        print(RunSeed.random(using: &g).code)
    }
case "daily":
    let parts = args.dropFirst().first?.split(separator: "-").compactMap { Int($0) } ?? []
    guard parts.count == 3 else { print("usage: cinder-tool daily YYYY-MM-DD"); exit(1) }
    let seed = RunSeed.daily(year: parts[0], month: parts[1], day: parts[2])
    print("\(seed.code) (day index \(RunSeed.dayIndex(year: parts[0], month: parts[1], day: parts[2])))")
case "make-fixtures":
    guard let dir = args.dropFirst().first, !dir.hasPrefix("--") else { print("usage: cinder-tool make-fixtures DIR [--force NAME …]"); exit(1) }
    let forced = Set(args.drop { $0 != "--force" }.dropFirst())
    do {
        var failed = false
        for outcome in try SaveFixtures.write(try SaveFixtures.files(), to: URL(fileURLWithPath: dir), force: forced) {
            switch outcome {
            case .wrote(let name, let sha): print("wrote \(name) (sha256 \(sha))")
            case .unchanged(let name): print("unchanged \(name)")
            case .frozen(let name, let generated, let forced):
                print("frozen \(name): kept\(forced ? "; --force refused: savegame v2 fixtures are frozen (F4-80), a format change needs schema v3" : "") (generator now \(generated.prefix(12)))")
            case .frozenChanged(let name, let actual, let pinned):
                print("ERROR \(name) is frozen but its bytes changed (sha256 \(actual) ≠ pinned \(pinned)); restore it from git"); failed = true
            case .frozenMissing(let name, let generated, let pinned):
                print("ERROR \(name) is frozen and missing; the recipe gives \(generated) ≠ pinned \(pinned); restore it from git"); failed = true
            case .kept(let name, let old, let new):
                print("kept \(name): differs from the generator (sha256 \(old) → \(new)); fixtures are never replaced silently, name it after --force to replace it")
            case .overwrote(let name, let old, let new): print("OVERWROTE \(name): sha256 \(old) → \(new)")
            }
        }
        if failed { exit(1) }
    } catch {
        print("error: \(error)"); exit(2)
    }
case "make-golden":
    guard let dir = args.dropFirst().first, !dir.hasPrefix("--") else { print("usage: cinder-tool make-golden DIR [--fixtures DIR] [--force]"); exit(1) }
    do {
        let folder = URL(fileURLWithPath: dir)
        let fixtures = URL(fileURLWithPath: argument("--fixtures", in: args) ?? folder.deletingLastPathComponent().appendingPathComponent("saves").path)
        let database = try PackLoader.load(profile: .expanded).database
        let balance = try BalanceConfig.load(profile: .expanded)
        let fixtureData = try Data(contentsOf: fixtures.appendingPathComponent("run_v2.json"))
        // Decoding only: nothing is ever written next to the fixture.
        let manager = SaveManager(directory: FileManager.default.temporaryDirectory, appVersion: "make-golden")
        let fixture = try manager.decode(RunState.self, data: fixtureData, database: database, balance: balance).0
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var failed = false
        // Each record with its own comparison (the matrix has its own format, INT-05).
        let records: [(String, Data, (Data) throws -> [String])] = try [
            (GoldenRecords.fileNames.continuation,
             try GoldenRecords.continuation(of: fixture, fixtureData: fixtureData, database: database, balance: balance)),
            (GoldenRecords.fileNames.fights, try GoldenRecords.fights(database: database, balance: balance)),
        ].map { (name, file) in (name, try GoldenRecords.data(file), { GoldenRecords.compare(committed: try GoldenRecords.parse($0), fresh: file) }) }
            + [try { () throws -> (String, Data, (Data) throws -> [String]) in
                let matrix = try GoldenMatrix.make()
                return (GoldenMatrix.fileName, try GoldenMatrix.data(matrix), { GoldenMatrix.compare(committed: try GoldenMatrix.parse($0), fresh: matrix) })
            }()]
        for (name, data, compare) in records {
            let target = folder.appendingPathComponent(name)
            guard let old = FileManager.default.contents(atPath: target.path) else {
                try data.write(to: target)
                print("wrote \(name) (sha256 \(SHA256.hex(data)))")
                continue
            }
            if old == data { print("unchanged \(name)"); continue }
            for d in try compare(old) { print("  \(d)") }
            if args.contains("--force") {
                try data.write(to: target)
                print("OVERWROTE \(name): sha256 \(SHA256.hex(old)) → \(SHA256.hex(data)); register the reason in DECISION_LOG")
            } else {
                print("kept \(name): differs (see above); golden files are only replaced with --force")
                failed = true
            }
        }
        if failed { exit(1) }
    } catch {
        print("error: \(error)"); exit(2)
    }
case "simulate-combat":
    guard let code = argument("--seed", in: args), let seed = RunSeed(code: code) else {
        print("usage: cinder-tool simulate-combat --seed CODE [--enemy ID] [--hp N] [--save FILE]"); exit(1)
    }
    do {
        let database = try PackLoader.load(profile: .expanded).database
        let balance = try BalanceConfig.load(profile: .expanded)
        let run = try CombatScenario.probe(seed: seed, enemy: ContentID(argument("--enemy", in: args) ?? "enemy.chain_knight"),
                                           hp: argument("--hp", in: args).flatMap(Int.init) ?? 60,
                                           database: database, balance: balance)
        let (lines, final) = try CombatScenario.simulate(run, database: database, balance: balance)
        for line in lines { print(line) }
        if let path = argument("--save", in: args) {
            let file = URL(fileURLWithPath: path)
            // Fixed app version and clock: the save bytes depend only on the fight (DT-10).
            let manager = SaveManager(directory: file.deletingLastPathComponent(), appVersion: "simulate-combat",
                                      clock: { Date(timeIntervalSince1970: 0) })
            try manager.save(final, as: file.lastPathComponent)
        }
    } catch {
        print("error: \(error)"); exit(2)
    }
case "simulate-batch":
    // Fase 4 step 10 (F4-87): SIM-02 and SIM-04 → report.md and CSV files in --out (release build recommended).
    let n = argument("--n", in: args).flatMap(Int.init) ?? 10_000
    let reps = argument("--sim04-reps", in: args).flatMap(Int.init) ?? 20
    let profiles = (argument("--profiles", in: args) ?? "core,expanded").split(separator: ",").compactMap { RulesetProfile(rawValue: String($0)) }
    let out = URL(fileURLWithPath: argument("--out", in: args) ?? "reports/sim")
    do {
        try SimBatch(n: n, reps: reps, commit: argument("--commit", in: args) ?? "unknown", date: argument("--date", in: args) ?? "unknown",
                     out: out, profiles: profiles).run()
        print("simulate-batch: written to \(out.path)")
    } catch {
        print("error: \(error)"); exit(2)
    }
case "simulate-runs":
    // Step 5.11 (F5-125): the release run of PHASE5_PLAN §6 (release build recommended: swift run -c release cinder-tool …).
    var options = RunSimulator.Options()
    options.roundTrip = !args.contains("--no-roundtrip")
    options.probeIllegal = !args.contains("--no-probe")
    if let max = argument("--max-actions", in: args).flatMap(Int.init) { options.maxActions = max }
    // Step 5.10 (F5-127): Stage 2 and 3 are ready; a run starts in the given Stage (default stage.gravefields).
    if let stage = argument("--stage", in: args) { options.stage = ContentID(stage) }
    // Issue #18 (F5-137): the bot `greedy` next to `random` (default).
    if let bot = argument("--bot", in: args) {
        guard let kind = BotKind(rawValue: bot) else { print("unknown bot \(bot); use random or greedy"); exit(1) }
        options.bot = kind
    }
    // Fase 6 (F6-3): measure one item. `--relic ID` (☆1) and `--pet ID` go in the profile loadout, `--gear ID` is worn
    // from the start; each may be given more than once.
    func all(_ name: String) -> [String] { args.indices.filter { args[$0] == name && $0 + 1 < args.count }.map { args[$0 + 1] } }
    options.meta.relics = all("--relic").map { RelicLoadoutEntry(defID: ContentID($0), stars: 1) }
    if let pet = argument("--pet", in: args) { options.meta.pet = MetaLoadout.PetLoadout(defID: ContentID(pet), level: 1) }
    options.startGear = all("--gear").map { ContentID($0) }
    let batch = RunBatch(n: argument("--n", in: args).flatMap(Int.init) ?? 10_000,
                         base: argument("--seed", in: args).flatMap { UInt64($0, radix: 16) } ?? RunSimulationSeeds.release,
                         determinism: argument("--determinism", in: args).flatMap(Int.init) ?? 100,
                         options: options, commit: argument("--commit", in: args) ?? "unknown",
                         date: argument("--date", in: args) ?? "unknown",
                         out: URL(fileURLWithPath: argument("--out", in: args) ?? "reports/runs"))
    do {
        exit(try batch.run() ? 0 : 1)
    } catch {
        print("error: \(error)"); exit(2)
    }
default:
    print("usage: cinder-tool validate|seed|daily|make-fixtures|make-golden|simulate-combat|simulate-batch|simulate-runs …  (CinderExpansion \(CinderExpansion.version))")
    exit(args.isEmpty ? 0 : 1)
}
