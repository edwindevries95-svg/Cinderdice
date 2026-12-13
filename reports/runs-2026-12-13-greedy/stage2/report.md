# Runrapport Fase 5 stap 5.11 — bot `greedy` (geslaagd)

- Datum: 2026-12-13 · commit: `d2ebbd2+greedy` · commando: `cinder-tool simulate-runs --n 1000 --seed 511000000010000 --determinism 100 --stage stage.drowned_abbey --bot greedy`
- Profiel `core`, Stage `stage.drowned_abbey`; contentHash `8cc11534271034e4e1e29c4cdf640a5a877d53f7870e9332b3c2fe5cffdc6421`; balanshash `b80bece5548b6abe34fc6d956812c1b8cfbd0da4aee46d77b3a50749466501c3`.
- Methode: F5-125. De bot `greedy` (F5-137, `GreedyBot`) kiest met vaste regels uit `legalActions()`: drinken als het gevecht het vraagt, betere gear, de zeldzaamste steen, de laagste vlakken graveren, vaste eventkeuzes; een eigen RNG alleen voor de zegenkeuze. Na elke actie: PT-05 (goud ≥ 0, slots, Graveertekens, bakens, schaduwen, drankjes, triggergoud per verdieping, `goldEarned` daalt nooit); één niet-legale actie op een kopie moet `illegalAction` geven zonder wijziging; opslaan en laden in het geheugen via de volledige laadpijplijn, verder met de geladen run. PT-04: een run zonder einde na 20000 acties is een fout.
- Seeds: SplitMix64 vanaf `511000000010000` (`RunSimulator.seeds`), dus vast; dezelfde commit, content en balans geven dezelfde CSV.

## Eisen

| Eis | Uitkomst |
|---|---|
| Runs | 1000 |
| Beëindigd (overwinning of nederlaag) | 1000 / 1000 |
| Fouten (crash, illegale state, legale actie faalt, PT-04, PT-05, opslaan/laden) | 0 |
| Byte-identiek bij herhaling (100 seeds, met de andere opslaginstelling) | ja |

## Uitkomsten

| Grootheid | Waarde (95 %-interval) |
|---|---|
| Overwinningen | 0 (0.00 % [0.00; 0.38]) |
| Nederlagen | 1000 |
| Baas bereikt | 9 |
| Acties per run | 42.5 ± 1.3 (max 140) |
| Gewonnen gevechten per run | 2.11 ± 0.10 |
| Verdiend goud per run | 83.4 ± 6.1 |
| RunScore | 293.8 ± 13.8 |
| Sintels na de afrekening | 32.6 ± 1.1 |
| Runs met HP boven max HP buiten een gevecht (sinds F5-130 ook een PT-05-fout) | 0 |
| Rekentijd | 36.3 s (36.3 ms per run, alle kernen) |

## Bereikte verdieping

| Verdieping | Runs |
|---|---|
| 1 | 94 |
| 2 | 287 |
| 3 | 265 |
| 4 | 134 |
| 5 | 100 |
| 6 | 55 |
| 7 | 34 |
| 8 | 16 |
| 9 | 5 |
| 10 | 10 |
