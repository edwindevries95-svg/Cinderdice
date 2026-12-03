import Foundation
import CinderCore

// `cinder-tool simulate-batch` (Fase 4 step 10, F4-87): runs SIM-02 and SIM-04 and writes a markdown report and CSV
// files. The analytic comparison with `round_ev.py --rounding` is added by `Tools/sim_compare.py`.

struct SimBatch {
    let n: Int
    let reps: Int
    let commit: String
    let date: String
    let out: URL
    let profiles: [RulesetProfile]

    typealias Mean = SimStatistics.Mean
    typealias Proportion = SimStatistics.Proportion

    func f(_ x: Double, _ d: Int = 2) -> String { String(format: "%.\(d)f", x) }
    func pct(_ p: Proportion) -> String {
        let w = p.wilson
        return "\(f(100 * p.p, 1)) % [\(f(100 * w.low, 1)); \(f(100 * w.high, 1))]"
    }
    func mean(_ m: Mean, _ d: Int = 2) -> String { "\(f(m.mean, d)) ± \(f(m.halfWidth, d))" }

    func run() throws {
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var md: [String] = []
        let started = Date()
        md += ["# Simulatierapport Fase 4 stap 10 — SIM-02 en SIM-04 (voorlopig)", "",
               "- Datum: \(date) · commit: `\(commit)` · commando: `cinder-tool simulate-batch --n \(n) --sim04-reps \(reps)`",
               "- Methode: F4-87. Alle gevechten met de echte regels (CombatEngine via CombatSession), automatische keuzes (F4-33), zonder opslaan.",
               "- 95 %-intervallen: **gemiddelden** met de normale benadering (centrale limietstelling), gemiddelde ± 1,96 · s/√n met de steekproef-standaardafwijking s (n − 1); **percentages** met het Wilson-score-interval (z = 1,96). Weergave: `gemiddelde ± halve breedte` en `p [onder; boven]`.",
               "- Reproduceerbaar: elke seed is een vaste functie van scenario/cel en herhaling (`CombatSimulator.seed`, `sim04Seed`); dezelfde commit, configuratie en seeds geven byte-identieke CSV's (getest: `SimulatorTests`).",
               "- `balance.json` wordt niet gewijzigd: afwijkende instellingen (sudden death uit voor de rondeschademeting, de SIM-04-varianten) zijn kopieën in het geheugen; hun hash staat hieronder.", ""]

        // Hashes.
        md += ["## Content- en balanshashes", "", "| Reeks | Profiel | contentHash | balanshash (bestand) | configuratie in het geheugen (SHA-256 van de canonieke codering) |", "|---|---|---|---|---|"]
        var worlds: [RulesetProfile: (db: ContentDatabase, balance: BalanceConfig)] = [:]
        for p in Set(profiles + [CombatSimulator.profile]).sorted(by: { $0.rawValue < $1.rawValue }) {
            worlds[p] = (try PackLoader.load(profile: p).database, try BalanceConfig.load(profile: p))
        }
        let main = worlds[CombatSimulator.profile]!
        md.append("| SIM-02 gevechten | \(CombatSimulator.profile.rawValue) | `\(main.db.contentHash)` | `\(main.balance.hash)` | `\(try CombatSimulator.configHash(main.balance))` (ongewijzigd) |")
        md.append("| SIM-02 rondeschade | \(CombatSimulator.profile.rawValue) | `\(main.db.contentHash)` | `\(main.balance.hash)` | `\(try CombatSimulator.configHash(CombatSimulator.suddenDeath(main.balance, enabled: false)))` (sudden death uit) |")
        for p in profiles {
            let w = worlds[p]!
            for v in CombatSimulator.variants(w.balance) {
                md.append("| SIM-04 \(v.name) | \(p.rawValue) | `\(w.db.contentHash)` | `\(w.balance.hash)` | `\(try CombatSimulator.configHash(CombatSimulator.balance(w.balance, v)))` |")
            }
        }
        md.append("")

        // SIM-02 round damage.
        var csv = ["id,title,profile,measured,atk,dice,def,hit,crit,critdmg,speed,rites,fights,rounds,round_mean,round_hw,round_sd,normal_mean,normal_hw,echo_per_round_mean,echo_per_round_hw,echoes,params_vary"]
        md += ["## SIM-02 — rondeschade (BALANCING §13)", "",
               "Rondeschade (F4-87 a): som van `rounded` van alle gewone slagen en Echo's van de gemeten kant in een volledige ronde, vóór schild- en HP-afkapping; missers tellen als 0. Gemeten tegen een doel met max HP ×\(CombatSimulator.measureHPFactor) (beide kanten), rondes 1–\(CombatSimulator.measureRounds) per gevecht, sudden death uit in het geheugen (anders draagt ronde ≥ 12 een factor en klopt de Echo-frequentie niet over het venster). \(n) gevechten per scenario.", "",
               "| ID | Scenario | Gemeten kant | ATK | stenen | Def doel | trefkans | crit | critDmg | Speed | rites | rondes | rondeschade | waarvan gewone slagen | Echo per ronde |",
               "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
        for (i, sc) in CombatSimulator.scenarios.enumerated() {
            let r = try CombatSimulator.roundDamage(i, n: n, database: main.db, balance: main.balance)
            let p = r.parameters
            md.append("| \(sc.id) | \(sc.title) | \(sc.measured == .hero ? "held" : "vijand") | \(f(p.atk, 1)) | \(p.dice) | \(f(p.def, 1)) | \(f(p.hit, 3)) | \(f(p.crit, 3)) | \(f(p.critDmg, 2)) | \(f(p.speed, 2)) | \(p.rites ? "ja" : "nee") | \(r.rounds) | **\(mean(r.round))** | \(mean(r.normal)) | \(mean(r.echoPerRound)) |")
            csv.append([sc.id, "\"\(sc.title)\"", CombatSimulator.profile.rawValue, sc.measured.rawValue, f(p.atk, 4), "\(p.dice)", f(p.def, 4), f(p.hit, 6), f(p.crit, 6), f(p.critDmg, 4), f(p.speed, 4),
                        p.rites ? "1" : "0", "\(r.fights)", "\(r.rounds)", f(r.round.mean, 6), f(r.round.halfWidth, 6), f(r.round.sd, 6),
                        f(r.normal.mean, 6), f(r.normal.halfWidth, 6), f(r.echoPerRound.mean, 6), f(r.echoPerRound.halfWidth, 6), "\(r.echoes)", r.hitParamsVary ? "1" : "0"].joined(separator: ","))
            if r.hitParamsVary { md.append("|  | ⚠️ \(sc.id): trefkans, crit of Def verschilden tussen slagen (de tabel toont de eerste slag) | | | | | | | | | | | | | |") }
        }
        for row in CombatSimulator.notMeasured {
            md.append("| — | \(row.title) (\(row.source)) | — | | | | | | | | | | niet gemeten: \(row.reason) | | |")
        }
        try (csv.joined(separator: "\n") + "\n").write(to: out.appendingPathComponent("sim02_round_damage.csv"), atomically: true, encoding: .utf8)
        md += ["", "De vergelijking met `round_ev.py --rounding` (≤ 2 % per scenario) staat in de sectie *Vergelijking met round_ev.py* onderaan (`Tools/sim_compare.py`).", ""]

        // SIM-02 fights.
        var fcsv = ["id,title,n,wins,rounds_mean,rounds_hw,rounds_won_mean,hp_loss_mean,hp_loss_hw,hp_loss_won_mean,hp_loss_won_hw,potions_mean,long_k,sd_k,histogram"]
        md += ["## SIM-02 — gevechten (rondes, winst, HP-verlies)", "",
               "Volledige gevechten met de geladen configuratie (sudden death aan, 12/20). HP-verlies = (HP bij de start − HP aan het einde) / max HP; een nederlaag telt de hele start-HP; drankjes tellen mee (netto verlies). \(n) gevechten per scenario. Doelen: G3 gewone gevechten 2–4 rondes, G4 baas 7–12 rondes, G5 HP-verlies op f1 10–20 %.", "",
               "| ID | Scenario | winst | rondes (alle) | rondes (gewonnen) | HP-verlies (alle) | HP-verlies (gewonnen) | drankjes per gevecht | langer dan de sudden-death-start | sudden death bereikt |",
               "|---|---|---|---|---|---|---|---|---|---|"]
        var histograms: [String] = []
        for (i, sc) in CombatSimulator.scenarios.enumerated() where sc.fights {
            let s = try CombatSimulator.fights(i, n: n, database: main.db, balance: main.balance)
            md.append("| \(sc.id) | \(sc.title) | \(pct(s.wins)) | \(mean(s.rounds)) | \(mean(s.roundsWon)) | \(f(100 * s.hpLoss.mean, 1)) % ± \(f(100 * s.hpLoss.halfWidth, 1)) | \(f(100 * s.hpLossWon.mean, 1)) % ± \(f(100 * s.hpLossWon.halfWidth, 1)) | \(mean(s.potions)) | \(pct(s.longFights)) | \(pct(s.suddenDeath)) |")
            let hist = s.roundsHistogram.keys.sorted().map { "\($0):\(s.roundsHistogram[$0]!)" }.joined(separator: " ")
            histograms.append("- \(sc.id): \(hist)")
            fcsv.append([sc.id, "\"\(sc.title)\"", "\(s.wins.n)", "\(s.wins.k)", f(s.rounds.mean, 6), f(s.rounds.halfWidth, 6), f(s.roundsWon.mean, 6),
                         f(s.hpLoss.mean, 6), f(s.hpLoss.halfWidth, 6), f(s.hpLossWon.mean, 6), f(s.hpLossWon.halfWidth, 6), f(s.potions.mean, 6),
                         "\(s.longFights.k)", "\(s.suddenDeath.k)", hist].joined(separator: ","))
        }
        md += ["", "Verdeling van het aantal rondes (rondes:aantal gevechten):", ""] + histograms + [""]
        md.append("S5 en S8 meten de vijandkant van de gevechten van S1 en S6; hun gevechtscijfers zijn die van S1 en S6.")
        md.append("")
        try (fcsv.joined(separator: "\n") + "\n").write(to: out.appendingPathComponent("sim02_fights.csv"), atomically: true, encoding: .utf8)

        // SIM-04.
        md += try sim04(worlds)
        md += ["", "Rekentijd: \(f(Date().timeIntervalSince(started), 0)) s (niet reproduceerbaar; geen deel van de resultaten).", ""]
        try (md.joined(separator: "\n") + "\n").write(to: out.appendingPathComponent("report.md"), atomically: true, encoding: .utf8)
    }

    struct Aggregate {
        var n = 0
        var wins = Proportion(), rounds = Mean(), hpLoss = Mean(), reached = Proportion(), long = Proportion()
        var flips = Proportion(), winToLoss = 0, lossToWin = 0
    }

    /// Variant `v` over the cells `cells`; `off` = variant 0 (same seeds) for the paired comparison.
    func aggregate(_ cells: [CombatSimulator.CellResult], _ v: Int, _ vs: [CombatSimulator.Variant], base: BalanceConfig) -> Aggregate {
        var a = Aggregate()
        for c in cells {
            let start = c.boss ? (vs[v].enabled ? vs[v].bossStart : base.suddenDeath.bossStartRound) : (vs[v].enabled ? vs[v].start : base.suddenDeath.startRound)
            let longLimit = c.boss ? base.suddenDeath.bossStartRound : base.suddenDeath.startRound
            for (k, fight) in c.fights[v].enumerated() {
                a.n += 1
                a.wins.add(fight.won); a.rounds.add(Double(fight.rounds)); a.hpLoss.add(fight.hpLoss)
                a.reached.add(fight.rounds >= start); a.long.add(fight.rounds > longLimit)
                let off = c.fights[0][k]
                a.flips.add(off.won != fight.won)
                if off.won && !fight.won { a.winToLoss += 1 }
                if !off.won && fight.won { a.lossToWin += 1 }
            }
        }
        return a
    }

    func sim04(_ worlds: [RulesetProfile: (db: ContentDatabase, balance: BalanceConfig)]) throws -> [String] {
        var md = ["## SIM-04 — sudden death (O-3), voorlopig", "",
                  "Voorlopige meting op gevechtsniveau (F4-87 c); de definitieve O-3-beslissing volgt pas na herhaling met echte runs in Fase 5. Builds: de INT-05-matrix (5 Slagrijen × 6 buildlagen × 7 tegenstanders: vier gewone vijanden op verdieping 5 en drie bazen op verdieping 10 met de runwinst van `bossRunGains`), \(reps) herhalingen per cel met andere seeds, voor elk profiel. Elke variant speelt **dezelfde** seeds. \"Sudden death bereikt\" = het gevecht duurde tot de startronde van die variant (bij *uit*: tot 12/20, de ronde waarop het zou beginnen). \"Lang\" = langer dan 12 rondes (gewoon) of 20 (baas). \"Uitkomst anders dan uit\" vergelijkt per seed met de variant zonder sudden death.", ""]
        var csv = ["profile,cell,row,layer,opponent,boss,variant,n,wins,rounds_mean,rounds_hw,hp_loss_mean,hp_loss_hw,sd_reached_k,long_k,flips_k,win_to_loss,loss_to_win"]
        var all: [RulesetProfile: [CombatSimulator.CellResult]] = [:]
        for p in profiles {
            let w = worlds[p]!
            all[p] = try CombatSimulator.sim04(profile: p, reps: reps, database: w.db, balance: w.balance)
        }
        for p in profiles {
            let w = worlds[p]!, cells = all[p]!, vs = CombatSimulator.variants(w.balance)
            md += ["### Profiel `\(p.rawValue)`", ""]
            for (group, isBoss) in [("Gewone vijanden (verdieping 5)", false), ("Bazen (verdieping 10)", true)] {
                let sel = cells.filter { $0.boss == isBoss }
                md += ["**\(group)**", "", "| variant | gevechten | winst | rondes | HP-verlies | sudden death bereikt | lang | uitkomst anders dan uit (winst→verlies / verlies→winst) |", "|---|---|---|---|---|---|---|---|"]
                for v in vs.indices {
                    let a = aggregate(sel, v, vs, base: w.balance)
                    md.append("| \(vs[v].name) | \(a.n) | \(pct(a.wins)) | \(mean(a.rounds)) | \(f(100 * a.hpLoss.mean, 1)) % ± \(f(100 * a.hpLoss.halfWidth, 1)) | \(pct(a.reached)) | \(pct(a.long)) | \(v == 0 ? "—" : "\(pct(a.flips)) (\(a.winToLoss) / \(a.lossToWin))") |")
                }
                md.append("")
            }
            // Which builds are hit: per row and per layer, the current variant against off.
            let current = 2
            for (title, key) in [("Slagrij", { (c: CombatSimulator.CellResult) in c.row }), ("buildlaag", { (c: CombatSimulator.CellResult) in c.layer }),
                                 ("tegenstander", { (c: CombatSimulator.CellResult) in c.opponent })] {
                md += ["**Per \(title)** (variant \(vs[current].name) tegenover uit)", "",
                       "| \(title) | groep | gevechten | sudden death bereikt | winst uit | winst \(vs[current].name) | uitkomst anders | rondes uit | rondes \(vs[current].name) |", "|---|---|---|---|---|---|---|---|---|"]
                var keys: [String] = []
                for c in cells where !keys.contains(key(c)) { keys.append(key(c)) }
                for k in keys {
                    for isBoss in [false, true] {
                        let sel = cells.filter { key($0) == k && $0.boss == isBoss }
                        guard !sel.isEmpty else { continue }
                        let off = aggregate(sel, 0, vs, base: w.balance), cur = aggregate(sel, current, vs, base: w.balance)
                        md.append("| \(k) | \(isBoss ? "baas" : "gewoon") | \(cur.n) | \(pct(cur.reached)) | \(pct(off.wins)) | \(pct(cur.wins)) | \(pct(cur.flips)) (\(cur.winToLoss) / \(cur.lossToWin)) | \(mean(off.rounds)) | \(mean(cur.rounds)) |")
                    }
                }
                md.append("")
            }
            for c in cells {
                for v in vs.indices {
                    let a = aggregate([c], v, vs, base: w.balance)
                    csv.append([p.rawValue, "\(c.number)", c.row, c.layer, c.opponent, c.boss ? "1" : "0", "\"\(vs[v].name)\"", "\(a.n)", "\(a.wins.k)",
                                f(a.rounds.mean, 6), f(a.rounds.halfWidth, 6), f(a.hpLoss.mean, 6), f(a.hpLoss.halfWidth, 6),
                                "\(a.reached.k)", "\(a.long.k)", "\(a.flips.k)", "\(a.winToLoss)", "\(a.lossToWin)"].joined(separator: ","))
                }
            }
        }
        try (csv.joined(separator: "\n") + "\n").write(to: out.appendingPathComponent("sim04_cells.csv"), atomically: true, encoding: .utf8)
        return md
    }
}
