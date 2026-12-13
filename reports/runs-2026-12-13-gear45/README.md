# Runs met gearkans 45 % (F5-149)

- Datum: 2026-12-13 · balans: `drops.normalGearChance` 0,3 → **0,45** (keuze van de gebruiker), balanshash `3fcb0ea0…`; verder gelijk aan `../runs-2026-12-13-g6/` (F5-144).
- Bot `greedy` (F5-137), dezelfde seeds als `../runs-2026-12-13-g6/` (SplitMix64 vanaf `511000000010000`).
- `report.md` en `runs.csv`: 10.000 runs Grafvelden, determinism 20.
- `stage2/` en `stage3/`: elk 1.000 runs met een nieuwe held in de Verdronken Abdij of de Sterrenkrater, determinism 10.
- Alle runs beëindigd, 0 fouten (PT-04, PT-05, opslaan en laden), byte-identiek bij herhaling.

## Grafvelden (10.000 runs)

| Grootheid | Gear 30 % (F5-144) | Gear 45 % (F5-149) |
|---|---|---|
| Overwinningen | 2.289 (22,89 % [22,08; 23,72]) | **2.873 (28,73 % [27,85; 29,62])** |
| Baas bereikt | 5.729 | 6.410 |
| Baaswinst (overwinningen / baas bereikt) | 40,0 % | 44,8 % |
| Gewonnen gevechten per run | 10,05 | 10,54 |
| Verdiend goud per run | 324,4 | 340,1 |
| RunScore | 1.283,0 | 1.385,2 |
| Sintels na de afrekening | 74,1 | 81,6 |

- **G6** (20–35 % runwinst in Stage 1): gehaald, 28,7 % met `greedy`, ruim binnen de band en nog 6 procentpunt onder de bovengrens. `greedy` is een ondergrens voor een echte speler; die kan met meer gear sneller boven 35 % komen. Dat volgt uit de speltest (PLAY-01).
- **G4** (7–12 rondes tegen de baas): niet opnieuw gemeten; deze CSV bevat geen baasrondes.

## Stage 2 en 3 (1.000 runs elk, nieuwe held)

| Stage | Baas bereikt | Overwinningen | Gewonnen gevechten per run |
|---|---|---|---|
| Verdronken Abdij | 25 (was 22) | 1 (was 0) | 2,59 (was 2,43) |
| Sterrenkrater | 0 | 0 | 0,19 |
