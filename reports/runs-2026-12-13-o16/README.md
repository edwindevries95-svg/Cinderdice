# Runs met de nieuwe baasbalans (O-16 optie A, F5-141)

- Datum: 2026-12-13 · balans: `scaling.boss.hpMultiplier` 8,0 → **16,0**, `atkMultiplier` 1,2 → **0,7** (commit `abe50af`), balanshash `afdc871c…`.
- Bot `greedy` (F5-137), dezelfde seeds als de basismeting in `../runs-2026-12-13-greedy/` (SplitMix64 vanaf `511000000010000`).
- `report.md` en `runs.csv`: 10.000 runs Grafvelden, determinism 20.
- `stage2/` en `stage3/`: elk 1.000 runs met een nieuwe held direct in de Verdronken Abdij of de Sterrenkrater, determinism 10.
- Alle runs beëindigd, 0 fouten (PT-04, PT-05, opslaan en laden), byte-identiek bij herhaling.

## Grafvelden (10.000 runs)

| Grootheid | Basis (×8 / ×1,2) | Optie A (×16 / ×0,7) |
|---|---|---|
| Overwinningen | 617 (6,17 % [5,72; 6,66]) | **1.087 (10,87 % [10,27; 11,50])** |
| Baas bereikt | 2.785 | 2.785 |
| Heldwinst tegen de baas | 22,2 % | **39,0 %** |
| Rondes per baasgevecht (gemiddeld) | 3,23 | **7,39** |
| Baasgevechten met 7–12 rondes | – | 46,9 % |
| Baasgevechten korter dan 7 rondes | – | 44,3 % |
| Baasgevechten langer dan 12 rondes | – | 8,8 % |
| RunScore | 927,2 ± 9,3 | 982,0 ± 11,1 |
| Sintels na de afrekening | 50,5 ± 0,6 | 55,2 ± 0,8 |

- De 7.215 runs die de baas niet halen, zijn identiek aan de basis (alle CSV-kolommen behalve de eindhash). De baasbalans verandert alleen het baasgevecht.
- Van de 617 runs die eerst wonnen, verliezen er nu 51; 521 runs winnen nu die eerst verloren.
- De rondes per baasgevecht komen uit de meting per gevecht van F5-139 (`../runs-2026-12-13-greedy/BAAS_VARIANTEN.md`, variant ATK × 0,7 / HP × 16). Die meting speelt dezelfde 2.785 gevechten en geeft dezelfde 1.087 baaswinsten als deze runs.
- **G4** (gemiddeld 7–12 rondes): gehaald (7,39). Het gevecht blijft spreiden: bijna de helft eindigt eerder dan ronde 7, vooral als de held met weinig HP aan de baas begint (HP-start onder 50 %: 5,10 rondes, 19,3 % winst; boven 75 %: 8,64 rondes, 54,9 % winst).
- **G6** (20–35 % runwinst in Stage 1): nog niet gehaald met `greedy` (10,9 %). De grootste doodsoorzaak blijft het schaduwgevecht (BALANS_ANALYSE.md); een echte speler kiest beter dan deze bot.

## Stage 2 en 3 (1.000 runs elk, nieuwe held)

| Stage | Baas bereikt | Overwinningen | Gewonnen gevechten per run |
|---|---|---|---|
| Verdronken Abdij | 9 (basis 9) | 0 (basis 0) | 2,11 (basis 2,11) |
| Sterrenkrater | 0 (basis 0) | 0 (basis 0) | 0,19 (basis 0,19) |

De multipliers gelden voor elke baas, maar een nieuwe held haalt de baas van Stage 2–3 bijna nooit. Het effect daar is met deze meting niet te zien.
