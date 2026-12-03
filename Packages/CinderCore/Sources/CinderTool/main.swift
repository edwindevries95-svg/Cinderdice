import CinderCore
import CinderExpansion
import Foundation

// cinder-tool: developer commands on top of the real CinderCore (TECH §12).
//   cinder-tool validate [--profile core|expanded|lab] [--packs DIR] [--catalog FILE] [--warnings]
//   cinder-tool seed [CODE]          show a seed code, or a fresh one
//   cinder-tool daily YYYY-MM-DD     show the daily seed for a date
//   cinder-tool make-fixtures DIR [--force]   write the save fixtures of the current schema versions (SV-06)
//   cinder-tool simulate-combat --seed CODE [--enemy ID] [--hp N] [--save FILE]
//                                    play a scenario fight (CombatEngine) to the end and print every event and save point (DT-10)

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
    guard let dir = args.dropFirst().first(where: { !$0.hasPrefix("--") }) else { print("usage: cinder-tool make-fixtures DIR [--force]"); exit(1) }
    do {
        let folder = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, data) in try SaveFixtures.files(appVersion: CinderExpansion.version) {
            let target = folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: target.path) && !args.contains("--force") {
                print("kept \(name) (exists; fixtures of released schemas must not change)")
                continue
            }
            try data.write(to: target)
            print("wrote \(name)")
        }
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
default:
    print("usage: cinder-tool validate|seed|daily|make-fixtures|simulate-combat …  (CinderExpansion \(CinderExpansion.version))")
    exit(args.isEmpty ? 0 : 1)
}
