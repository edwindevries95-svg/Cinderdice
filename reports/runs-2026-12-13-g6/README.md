# Runs met de G6-balans (O-23 optie C, F5-144)

- Datum: 2026-12-13 · balans: `scaling.shadow.statMult` 1,5 → **1,2**, `combat.gateHealPct` 0,1 → **0,2** (commit `d4de1c8`), balanshash `ca5a378f…`.
- Bot `greedy` (F5-137), dezelfde seeds als `../runs-2026-12-13-o16/` (SplitMix64 vanaf `511000000010000`).
- `report.md` en `runs.csv`: 10.000 runs Grafvelden, determinism 20.
- `stage2/` en `stage3/`: elk 1.000 runs met een nieuwe held in de Verdronken Abdij of de Sterrenkrater, determinism 10.
- Alle runs beëindigd, 0 fouten (PT-04, PT-05, opslaan en laden), byte-identiek bij herhaling.
- De Poort-tekst (F5-145) veranderde daarna alleen de contenthash, geen regel of getal in het spel; deze runs gelden ook daarvoor.

## Grafvelden (10.000 runs)

| Grootheid | Na F5-141 | Nu (F5-144) |
|---|---|---|
| Overwinningen | 1.087 (10,87 %) | **2.289 (22,89 % [22,08; 23,72])** |
| Baas bereikt | 2.785 | 5.729 |
| Gewonnen gevechten per run | 8,04 | 10,05 |
| Verdiend goud per run | 247,1 | 324,4 |
| RunScore | 982,0 | 1.283,0 |
| Sintels na de afrekening | 55,2 | 74,1 |

- **G6** (20–35 % runwinst in Stage 1): gehaald met `greedy` (22,9 %), een ondergrens voor een echte speler.
- Gelijk aan de meting van F5-143 (`../runs-2026-12-13-o16/G6_VARIANTEN.md`, variant m12g20): 2.289 overwinningen en 5.729 keer de baas bereikt. Daar ook: baaswinst 40,0 % in 7,87 rondes (**G4** blijft gehaald), het baasgevecht begint gemiddeld op 84,4 % van max HP, en de doodsoorzaken zijn baas 3.440, schaduw 2.148, normaal of duel 2.123.

## Stage 2 en 3 (1.000 runs elk, nieuwe held)

| Stage | Baas bereikt | Overwinningen | Gewonnen gevechten per run |
|---|---|---|---|
| Verdronken Abdij | 22 (was 9) | 0 | 2,43 (was 2,11) |
| Sterrenkrater | 0 | 0 | 0,19 |

Een nieuwe held maakt in Stage 2–3 nog steeds geen kans; dat blijft een vraag voor Fase 7.
