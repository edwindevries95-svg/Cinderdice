# Runrapport Fase 5 stap 5.11 — bot `greedy` (geslaagd)

- Datum: 2026-12-13 · commit: `d4de1c8` · commando: `cinder-tool simulate-runs --n 1000 --seed 511000000010000 --determinism 10 --stage stage.drowned_abbey --bot greedy`
- Profiel `core`, Stage `stage.drowned_abbey`; contentHash `31a041c28a9ad658d807789cf25be971eedee6e998af43da714a04e53fc8310e`; balanshash `ca5a378f176f6ef261f4ddc69145be14774c2a203b21294732ac42bf7fcdd147`.
- Methode: F5-125. De bot `greedy` (F5-137, `GreedyBot`) kiest met vaste regels uit `legalActions()`: drinken als het gevecht het vraagt, betere gear, de zeldzaamste steen, de laagste vlakken graveren, vaste eventkeuzes; een eigen RNG alleen voor de zegenkeuze. Na elke actie: PT-05 (goud ≥ 0, slots, Graveertekens, bakens, schaduwen, drankjes, triggergoud per verdieping, `goldEarned` daalt nooit); één niet-legale actie op een kopie moet `illegalAction` geven zonder wijziging; opslaan en laden in het geheugen via de volledige laadpijplijn, verder met de geladen run. PT-04: een run zonder einde na 20000 acties is een fout.
- Seeds: SplitMix64 vanaf `511000000010000` (`RunSimulator.seeds`), dus vast; dezelfde commit, content en balans geven dezelfde CSV.

## Eisen

| Eis | Uitkomst |
|---|---|
| Runs | 1000 |
| Beëindigd (overwinning of nederlaag) | 1000 / 1000 |
| Fouten (crash, illegale state, legale actie faalt, PT-04, PT-05, opslaan/laden) | 0 |
| Byte-identiek bij herhaling (10 seeds, met de andere opslaginstelling) | ja |

## Uitkomsten

| Grootheid | Waarde (95 %-interval) |
|---|---|
| Overwinningen | 0 (0.00 % [0.00; 0.38]) |
| Nederlagen | 1000 |
| Baas bereikt | 22 |
| Acties per run | 46.8 ± 1.6 (max 163) |
| Gewonnen gevechten per run | 2.43 ± 0.13 |
| Verdiend goud per run | 102.0 ± 8.2 |
| RunScore | 328.4 ± 16.4 |
| Sintels na de afrekening | 35.2 ± 1.3 |
| Runs met HP boven max HP buiten een gevecht (sinds F5-130 ook een PT-05-fout) | 0 |
| Rekentijd | 66.4 s (66.4 ms per run, alle kernen) |

## Bereikte verdieping

| Verdieping | Runs |
|---|---|
| 1 | 94 |
| 2 | 261 |
| 3 | 246 |
| 4 | 140 |
| 5 | 101 |
| 6 | 52 |
| 7 | 41 |
| 8 | 29 |
| 9 | 11 |
| 10 | 25 |
