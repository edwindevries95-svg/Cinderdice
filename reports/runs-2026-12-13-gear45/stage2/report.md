# Runrapport Fase 5 stap 5.11 — bot `greedy` (geslaagd)

- Datum: 2026-12-13 · commit: `ddada6a+F5-149` · commando: `cinder-tool simulate-runs --n 1000 --seed 511000000010000 --determinism 10 --stage stage.drowned_abbey --bot greedy`
- Profiel `core`, Stage `stage.drowned_abbey`; contentHash `31a041c28a9ad658d807789cf25be971eedee6e998af43da714a04e53fc8310e`; balanshash `3fcb0ea093080e39265fcda0801a0ac6679339d16f5309b10e94aed1bceb9d52`.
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
| Overwinningen | 1 (0.10 % [0.02; 0.56]) |
| Nederlagen | 999 |
| Baas bereikt | 25 |
| Acties per run | 48.8 ± 1.8 (max 171) |
| Gewonnen gevechten per run | 2.59 ± 0.14 |
| Verdiend goud per run | 109.7 ± 8.9 |
| RunScore | 344.0 ± 17.7 |
| Sintels na de afrekening | 36.6 ± 1.4 |
| Runs met HP boven max HP buiten een gevecht (sinds F5-130 ook een PT-05-fout) | 0 |
| Rekentijd | 35.2 s (35.2 ms per run, alle kernen) |

## Bereikte verdieping

| Verdieping | Runs |
|---|---|
| 1 | 95 |
| 2 | 255 |
| 3 | 230 |
| 4 | 137 |
| 5 | 105 |
| 6 | 58 |
| 7 | 44 |
| 8 | 29 |
| 9 | 15 |
| 10 | 32 |
