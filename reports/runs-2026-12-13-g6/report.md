# Runrapport Fase 5 stap 5.11 — bot `greedy` (geslaagd)

- Datum: 2026-12-13 · commit: `d4de1c8` · commando: `cinder-tool simulate-runs --n 10000 --seed 511000000010000 --determinism 20 --bot greedy`
- Profiel `core`, Stage `stage.gravefields`; contentHash `8cc11534271034e4e1e29c4cdf640a5a877d53f7870e9332b3c2fe5cffdc6421`; balanshash `ca5a378f176f6ef261f4ddc69145be14774c2a203b21294732ac42bf7fcdd147`.
- Methode: F5-125. De bot `greedy` (F5-137, `GreedyBot`) kiest met vaste regels uit `legalActions()`: drinken als het gevecht het vraagt, betere gear, de zeldzaamste steen, de laagste vlakken graveren, vaste eventkeuzes; een eigen RNG alleen voor de zegenkeuze. Na elke actie: PT-05 (goud ≥ 0, slots, Graveertekens, bakens, schaduwen, drankjes, triggergoud per verdieping, `goldEarned` daalt nooit); één niet-legale actie op een kopie moet `illegalAction` geven zonder wijziging; opslaan en laden in het geheugen via de volledige laadpijplijn, verder met de geladen run. PT-04: een run zonder einde na 20000 acties is een fout.
- Seeds: SplitMix64 vanaf `511000000010000` (`RunSimulator.seeds`), dus vast; dezelfde commit, content en balans geven dezelfde CSV.

## Eisen

| Eis | Uitkomst |
|---|---|
| Runs | 10000 |
| Beëindigd (overwinning of nederlaag) | 10000 / 10000 |
| Fouten (crash, illegale state, legale actie faalt, PT-04, PT-05, opslaan/laden) | 0 |
| Byte-identiek bij herhaling (20 seeds, met de andere opslaginstelling) | ja |

## Uitkomsten

| Grootheid | Waarde (95 %-interval) |
|---|---|
| Overwinningen | 2289 (22.89 % [22.08; 23.72]) |
| Nederlagen | 7711 |
| Baas bereikt | 5729 |
| Acties per run | 121.4 ± 0.6 (max 203) |
| Gewonnen gevechten per run | 10.05 ± 0.08 |
| Verdiend goud per run | 324.4 ± 3.1 |
| RunScore | 1283.0 ± 13.0 |
| Sintels na de afrekening | 74.1 ± 1.0 |
| Runs met HP boven max HP buiten een gevecht (sinds F5-130 ook een PT-05-fout) | 0 |
| Rekentijd | 1208.5 s (120.8 ms per run, alle kernen) |

## Bereikte verdieping

| Verdieping | Runs |
|---|---|
| 1 | 5 |
| 2 | 56 |
| 3 | 139 |
| 4 | 303 |
| 5 | 550 |
| 6 | 729 |
| 7 | 814 |
| 8 | 735 |
| 9 | 549 |
| 10 | 6120 |
