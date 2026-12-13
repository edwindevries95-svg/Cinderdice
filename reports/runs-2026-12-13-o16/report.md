# Runrapport Fase 5 stap 5.11 — bot `greedy` (geslaagd)

- Datum: 2026-12-13 · commit: `abe50af` · commando: `cinder-tool simulate-runs --n 10000 --seed 511000000010000 --determinism 20 --bot greedy`
- Profiel `core`, Stage `stage.gravefields`; contentHash `8cc11534271034e4e1e29c4cdf640a5a877d53f7870e9332b3c2fe5cffdc6421`; balanshash `afdc871c87246c50ed041c4f10247f9377361b2a6517c98ea52dbca3435169d4`.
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
| Overwinningen | 1087 (10.87 % [10.27; 11.50]) |
| Nederlagen | 8913 |
| Baas bereikt | 2785 |
| Acties per run | 102.0 ± 0.7 (max 203) |
| Gewonnen gevechten per run | 8.04 ± 0.08 |
| Verdiend goud per run | 247.1 ± 2.9 |
| RunScore | 982.0 ± 11.1 |
| Sintels na de afrekening | 55.2 ± 0.8 |
| Runs met HP boven max HP buiten een gevecht (sinds F5-130 ook een PT-05-fout) | 0 |
| Rekentijd | 856.9 s (85.7 ms per run, alle kernen) |

## Bereikte verdieping

| Verdieping | Runs |
|---|---|
| 1 | 5 |
| 2 | 83 |
| 3 | 224 |
| 4 | 518 |
| 5 | 1114 |
| 6 | 1381 |
| 7 | 1397 |
| 8 | 1145 |
| 9 | 812 |
| 10 | 3321 |
