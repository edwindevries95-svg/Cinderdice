# Runrapport Fase 5 stap 5.11 — bot `random` (geslaagd)

- Datum: 2026-12-13 · commit: `c986a44` · commando: `cinder-tool simulate-runs --n 1000 --seed 511000000010000 --determinism 100 --stage stage.star_crater`
- Profiel `core`, Stage `stage.star_crater`; contentHash `4620df2a5258e08a592d36b057f6babb63eb0f973b00eb4fa0eaa3afa74eb4b7`; balanshash `6bb0d6d1234bc9a28b8778aeb45dada3e60dce7bc5899b64ab6bd0263c141c92`.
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
| Acties per run | 17.3 ± 0.5 (max 71) |
| Gewonnen gevechten per run | 0.09 ± 0.02 |
| Verdiend goud per run | 21.9 ± 2.8 |
| RunScore | 77.8 ± 6.6 |
| Sintels na de afrekening | 26.9 ± 0.9 |
| Runs met HP boven max HP buiten een gevecht (sinds F5-130 ook een PT-05-fout) | 0 |
| Rekentijd | 15.7 s (15.7 ms per run, alle kernen) |

## Bereikte verdieping

| Verdieping | Runs |
|---|---|
| 1 | 604 |
| 2 | 274 |
| 3 | 81 |
| 4 | 24 |
| 5 | 12 |
| 6 | 4 |
| 7 | 1 |
