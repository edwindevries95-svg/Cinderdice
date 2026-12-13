import Foundation
import CinderCore

// `cinder-tool simulate-runs` (Fase 5 step 5.11, F5-125): whole runs with the bot `random` or (issue #18, F5-137)
// `greedy` (RunSimulator, `--bot`), a markdown
// report and one CSV line per run. The release run of PHASE5_PLAN §6 is `--n 10000`; the CI sample runs in the tests
// (`RunSimulationTests`).

struct RunBatch {
    let n: Int
    let base: UInt64
    let determinism: Int
    let options: RunSimulator.Options
    let commit: String
    let date: String
    let out: URL

    func f(_ x: Double, _ d: Int = 2) -> String { String(format: "%.\(d)f", x) }

    /// Returns false when a run violated a requirement or the determinism check failed.
    func run() throws -> Bool {
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let profile = options.ruleset.profile
        let db = try PackLoader.load(profile: profile).database
        let balance = try BalanceConfig.load(profile: profile)
        let seeds = RunSimulator.seeds(base: base, count: n)

        let started = Date()
        let results = RunSimulator.playAll(seeds: seeds, database: db, balance: balance, options: options)
        let seconds = Date().timeIntervalSince(started)

        // Determinism (§6: two runs byte-identical): the first `determinism` seeds again, with the opposite save setting.
        var other = options
        other.roundTrip.toggle()
        let replayed = RunSimulator.playAll(seeds: Array(seeds.prefix(determinism)), database: db, balance: balance, options: other)
        let mismatches = zip(results, replayed).filter { $0.finalSHA256 != $1.finalSHA256 || $0.actions != $1.actions }

        let violations = results.flatMap(\.violations)
        let ended = results.filter { $0.outcome != nil }
        let victories = results.filter { $0.outcome == .victory }.count
        let defeats = results.filter { $0.outcome == .defeat }.count
        let boss = results.filter(\.reachedBoss).count
        var actions = SimStatistics.Mean(), score = SimStatistics.Mean(), embers = SimStatistics.Mean()
        var kills = SimStatistics.Mean(), gold = SimStatistics.Mean()
        for r in results {
            actions.add(Double(r.actions)); score.add(Double(r.score)); embers.add(Double(r.embers))
            kills.add(Double(r.combatsWon)); gold.add(Double(r.goldEarned))
        }
        let maxActions = results.map(\.actions).max() ?? 0
        let hpAbove = results.filter { $0.hpAboveMaxSteps > 0 }.count
        let winRate = SimStatistics.Proportion(k: victories, n: results.count)
        let passed = violations.isEmpty && ended.count == results.count && mismatches.isEmpty

        var md: [String] = [
            "# Runrapport Fase 5 stap 5.11 — bot `\(options.bot.rawValue)` (\(passed ? "geslaagd" : "NIET geslaagd"))", "",
            "- Datum: \(date) · commit: `\(commit)` · commando: `cinder-tool simulate-runs --n \(n) --seed \(String(base, radix: 16)) --determinism \(determinism)\(options.roundTrip ? "" : " --no-roundtrip")\(options.probeIllegal ? "" : " --no-probe")\(options.stage == "stage.gravefields" ? "" : " --stage \(options.stage.rawValue)")\(options.bot == .random ? "" : " --bot \(options.bot.rawValue)")`",
            "- Loadout (F6-3): relics \(options.meta.relics.isEmpty ? "geen" : options.meta.relics.map { "`\($0.defID.rawValue)`" }.joined(separator: ", ")); "
                + "pet \(options.meta.pet.map { "`\($0.defID.rawValue)`" } ?? "geen"); gear vanaf de start "
                + "\(options.startGear.isEmpty ? "geen" : options.startGear.map { "`\($0.rawValue)` (legendary)" }.joined(separator: ", ")).",
            "- Profiel `\(profile.rawValue)`, Stage `\(options.stage.rawValue)`; contentHash `\(db.contentHash)`; balanshash `\(balance.hash)`.",
            "- Methode: F5-125. "
                + (options.bot == .random
                   ? "De bot kiest uniform uit `legalActions()` met een eigen RNG (`RandomBot`, los van de spelstreams). "
                   : "De bot `greedy` (F5-137, `GreedyBot`) kiest met vaste regels uit `legalActions()`: drinken als het gevecht het vraagt, betere gear, de zeldzaamste steen, de laagste vlakken graveren, vaste eventkeuzes; een eigen RNG alleen voor de zegenkeuze. ")
                + "Na elke actie: PT-05 (goud ≥ 0, slots, Graveertekens, bakens, schaduwen, drankjes, triggergoud per verdieping, `goldEarned` daalt nooit)"
                + (options.probeIllegal ? "; één niet-legale actie op een kopie moet `illegalAction` geven zonder wijziging" : "")
                + (options.roundTrip ? "; opslaan en laden in het geheugen via de volledige laadpijplijn, verder met de geladen run" : "")
                + ". PT-04: een run zonder einde na \(options.maxActions) acties is een fout.",
            "- Seeds: SplitMix64 vanaf `\(String(base, radix: 16))` (`RunSimulator.seeds`), dus vast; dezelfde commit, content en balans geven dezelfde CSV.", "",
            "## Eisen", "",
            "| Eis | Uitkomst |", "|---|---|",
            "| Runs | \(results.count) |",
            "| Beëindigd (overwinning of nederlaag) | \(ended.count) / \(results.count) |",
            "| Fouten (crash, illegale state, legale actie faalt, PT-04, PT-05, opslaan/laden) | \(violations.count) |",
            "| Byte-identiek bij herhaling (\(replayed.count) seeds, met de andere opslaginstelling) | \(mismatches.isEmpty ? "ja" : "nee, \(mismatches.count) verschillen") |", "",
            "## Uitkomsten", "",
            "| Grootheid | Waarde (95 %-interval) |", "|---|---|",
            "| Overwinningen | \(victories) (\(f(100 * winRate.p, 2)) % [\(f(100 * winRate.wilson.low, 2)); \(f(100 * winRate.wilson.high, 2))]) |",
            "| Nederlagen | \(defeats) |",
            "| Baas bereikt | \(boss) |",
            "| Acties per run | \(f(actions.mean, 1)) ± \(f(actions.halfWidth, 1)) (max \(maxActions)) |",
            "| Gewonnen gevechten per run | \(f(kills.mean, 2)) ± \(f(kills.halfWidth, 2)) |",
            "| Verdiend goud per run | \(f(gold.mean, 1)) ± \(f(gold.halfWidth, 1)) |",
            "| RunScore | \(f(score.mean, 1)) ± \(f(score.halfWidth, 1)) |",
            "| Sintels na de afrekening | \(f(embers.mean, 1)) ± \(f(embers.halfWidth, 1)) |",
            "| Runs met HP boven max HP buiten een gevecht (sinds F5-130 ook een PT-05-fout) | \(hpAbove) |",
            "| Rekentijd | \(f(seconds, 1)) s (\(f(1000 * seconds / Double(max(1, results.count)), 1)) ms per run, alle kernen) |", "",
            "## Bereikte verdieping", "", "| Verdieping | Runs |", "|---|---|"]
        let floors = Dictionary(grouping: results, by: \.floor).mapValues(\.count)
        for floor in floors.keys.sorted() { md.append("| \(floor) | \(floors[floor] ?? 0) |") }
        if !violations.isEmpty {
            md += ["", "## Fouten (eerste 50)", ""]
            md += violations.prefix(50).map { "- \($0)" }
        }
        if !mismatches.isEmpty {
            md += ["", "## Verschillen bij herhaling (eerste 20)", ""]
            md += mismatches.prefix(20).map { "- seed \(RunSeed($0.0.seed).code): \($0.0.actions) acties `\($0.0.finalSHA256.prefix(12))` ≠ \($0.1.actions) acties `\($0.1.finalSHA256.prefix(12))`" }
        }
        try (md.joined(separator: "\n") + "\n").write(to: out.appendingPathComponent("report.md"), atomically: true, encoding: .utf8)

        var csv = ["seed,outcome,floor,floorsCleared,combatsWon,goldEarned,highestStrike,actions,reachedBoss,score,embers,shards,hpAboveMaxSteps,violations,finalSHA256"]
        for r in results {
            csv.append([RunSeed(r.seed).code, r.outcome?.rawValue ?? "none", "\(r.floor)", "\(r.floorsCleared)", "\(r.combatsWon)",
                        "\(r.goldEarned)", "\(r.highestStrike)", "\(r.actions)", r.reachedBoss ? "1" : "0", "\(r.score)", "\(r.embers)",
                        "\(r.shards)", "\(r.hpAboveMaxSteps)", "\(r.violations.count)", r.finalSHA256].joined(separator: ","))
        }
        try (csv.joined(separator: "\n") + "\n").write(to: out.appendingPathComponent("runs.csv"), atomically: true, encoding: .utf8)
        print("simulate-runs: \(results.count) runs, \(ended.count) ended, \(victories) victories, \(violations.count) violations, "
              + "determinism \(mismatches.isEmpty ? "ok" : "FAILED"), \(f(seconds, 1)) s → \(out.path)")
        return passed
    }
}
