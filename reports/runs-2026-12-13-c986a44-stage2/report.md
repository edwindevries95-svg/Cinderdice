# Runrapport Fase 5 stap 5.11 — bot `random` (geslaagd)

- Datum: 2026-12-13 · commit: `c986a44` · commando: `cinder-tool simulate-runs --n 1000 --seed 511000000010000 --determinism 100 --stage stage.drowned_abbey`
- Profiel `core`, Stage `stage.drowned_abbey`; contentHash `4620df2a5258e08a592d36b057f6babb63eb0f973b00eb4fa0eaa3afa74eb4b7`; balanshash `6bb0d6d1234bc9a28b8778aeb45dada3e60dce7bc5899b64ab6bd0263c141c92`.
- Methode: F5-125. De bot kiest uniform uit `legalActions()` met een eigen RNG (`RandomBot`, los van de spelstreams). Na elke actie: PT-05 (goud ≥ 0, slots, Graveertekens, bakens, schaduwen, drankjes, triggergoud per verdieping, `goldEarned` daalt nooit); één niet-legale actie op een kopie moet `illegalAction` geven zonder wijziging; opslaan en laden in het geheugen via de volledige laadpijplijn, verder met de geladen run. PT-04: een run zonder einde na 20000 acties is een fout.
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
| Acties per run | 35.2 ± 1.0 (max 100) |
| Gewonnen gevechten per run | 1.46 ± 0.07 |
| Verdiend goud per run | 58.5 ± 3.8 |
| RunScore | 229.5 ± 10.5 |
| Sintels na de afrekening | 27.5 ± 0.8 |
| Runs met HP boven max HP buiten een gevecht (sinds F5-130 ook een PT-05-fout) | 0 |
| Rekentijd | 32.6 s (32.6 ms per run, alle kernen) |

## Bereikte verdieping

| Verdieping | Runs |
|---|---|
| 1 | 143 |
| 2 | 344 |
| 3 | 261 |
| 4 | 123 |
| 5 | 79 |
| 6 | 31 |
| 7 | 14 |
| 8 | 5 |
