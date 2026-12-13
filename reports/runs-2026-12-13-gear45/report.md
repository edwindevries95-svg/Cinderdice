# Runrapport Fase 5 stap 5.11 — bot `greedy` (geslaagd)

- Datum: 2026-12-13 · commit: `ddada6a+F5-149` · commando: `cinder-tool simulate-runs --n 10000 --seed 511000000010000 --determinism 20 --bot greedy`
- Profiel `core`, Stage `stage.gravefields`; contentHash `31a041c28a9ad658d807789cf25be971eedee6e998af43da714a04e53fc8310e`; balanshash `3fcb0ea093080e39265fcda0801a0ac6679339d16f5309b10e94aed1bceb9d52`.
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
| Overwinningen | 2873 (28.73 % [27.85; 29.62]) |
| Nederlagen | 7127 |
| Baas bereikt | 6410 |
| Acties per run | 125.7 ± 0.6 (max 203) |
| Gewonnen gevechten per run | 10.54 ± 0.08 |
| Verdiend goud per run | 340.1 ± 3.1 |
| RunScore | 1385.2 ± 13.5 |
| Sintels na de afrekening | 81.6 ± 1.0 |
| Runs met HP boven max HP buiten een gevecht (sinds F5-130 ook een PT-05-fout) | 0 |
| Rekentijd | 1091.5 s (109.2 ms per run, alle kernen) |

## Bereikte verdieping

| Verdieping | Runs |
|---|---|
| 1 | 5 |
| 2 | 54 |
| 3 | 128 |
| 4 | 258 |
| 5 | 454 |
| 6 | 603 |
| 7 | 687 |
| 8 | 584 |
| 9 | 443 |
| 10 | 6784 |
