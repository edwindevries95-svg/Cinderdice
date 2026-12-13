# Runrapport Fase 5 stap 5.11 — bot `greedy` (geslaagd)

- Datum: 2026-12-13 · commit: `d2ebbd2+greedy` · commando: `cinder-tool simulate-runs --n 1000 --seed 511000000010000 --determinism 100 --stage stage.star_crater --bot greedy`
- Profiel `core`, Stage `stage.star_crater`; contentHash `8cc11534271034e4e1e29c4cdf640a5a877d53f7870e9332b3c2fe5cffdc6421`; balanshash `b80bece5548b6abe34fc6d956812c1b8cfbd0da4aee46d77b3a50749466501c3`.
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
| Baas bereikt | 0 |
| Acties per run | 19.2 ± 0.6 (max 82) |
| Gewonnen gevechten per run | 0.19 ± 0.03 |
| Verdiend goud per run | 25.9 ± 3.3 |
| RunScore | 89.9 ± 7.4 |
| Sintels na de afrekening | 28.6 ± 1.1 |
| Runs met HP boven max HP buiten een gevecht (sinds F5-130 ook een PT-05-fout) | 0 |
| Rekentijd | 14.4 s (14.4 ms per run, alle kernen) |

## Bereikte verdieping

| Verdieping | Runs |
|---|---|
| 1 | 561 |
| 2 | 292 |
| 3 | 89 |
| 4 | 33 |
| 5 | 15 |
| 6 | 7 |
| 7 | 2 |
| 8 | 1 |
