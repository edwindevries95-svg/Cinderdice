# Balansanalyse releaserun `c986a44` (O-3, O-16, O-17)

- Datum: 2026-12-13. Commit: `c986a44`. Profiel `core`. Bot `random` (F5-125).
- Besluit van de gebruiker (2026-12-13): de releaserun hier draaien, met een rapport met balansopties. **Er is geen balanswaarde gewijzigd.**
- Bronnen:
  - `report.md` en `runs.csv` in deze map: 10.000 runs in de Grafvelden;
  - `../runs-2026-12-13-c986a44-stage2/` en `-stage3/`: elk 1.000 runs met een nieuwe held direct in de Verdronken Abdij of de Sterrenkrater.
- Alle drie de runs zijn geslaagd: 0 fouten, elke run eindigt, en een herhaling geeft byte-identiek dezelfde runs.

## Meetmethode per gevecht

`simulate-runs` meet alleen per run. Voor O-3 en O-17 zijn cijfers per gevecht nodig. Daarom is eenmalig een meettool gebruikt; de bron staat als `fightstats_main.swift.txt` in deze map. Die tool:
- speelt dezelfde seeds (`RunSimulationSeeds.release`) met dezelfde bot, zonder probe en zonder roundtrip (die veranderen de run niet);
- schrijft per gevecht: vijand, soort gevecht, verdieping, rondes, uitkomst, HP aan begin en einde, en max HP;
- telt een gevecht als winst als `stats.combatsWon` tijdens dat gevecht stijgt.

**Controle:** per seed is het aantal gewonnen gevechten en de einduitkomst gelijk aan `runs.csv` (10.000 van de 10.000).

Voor O-3 zijn dezelfde 10.000 runs (en per Stage 2 en 3 elk 1.000) ook gespeeld met sudden death **uit**. Die balansvariant bestond alleen in het geheugen (`CombatSimulator.suddenDeath(_:enabled:false)`).

**Belangrijk voorbehoud:** de bot `random` is geen speler. Hij kiest uniform uit alle legale acties, dus ook:
- een drankje overslaan bij weinig HP;
- slechte gear dragen;
- het schaduwgevecht kiezen.

De cijfers zijn daarom een **ondergrens** voor een echte speler. Doelen die over runs gaan (G6 en G7: winstkans) zijn met deze bot niet te beoordelen. Daarvoor is een strategische bot nodig (SIM-01 en SIM-03, Fase 6).

## Runs (Grafvelden, 10.000)

| Grootheid | Waarde |
|---|---|
| Overwinningen | 8 (0,08 %) |
| Baas bereikt | 305 (3,05 %); daarvan gewonnen: 8 (2,6 %) |
| Waar runs eindigen (verdieping) | 5–7 voor 60 % van de runs (mediaan 6) |
| Doodsoorzaak | normaal gevecht 5.014, **schaduwgevecht 4.612**, baas 297, Dief 69 |
| Gewonnen gevechten per run | 5,6 |

## Gevechten


#### Per soort gevecht
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| boss | 305 | 2.30 ± 0.07 | 28.9 % | 0.0 % | 0.0 % | 2.6 % [1.3; 5.1] | 37.3 % |
| duel | 7463 | 2.38 ± 0.01 | 19.4 % | 0.0 % | 0.0 % | 60.1 % [59.0; 61.2] | 35.0 % |
| normal | 53861 | 2.45 ± 0.01 | 19.3 % | 0.0 % | 0.0 % | 90.7 % [90.4; 90.9] | 15.1 % |
| shadow | 6135 | 2.13 ± 0.01 | 35.9 % | 0.0 % | 0.0 % | 24.8 % [23.8; 25.9] | 30.6 % |
| thief | 1088 | 1.95 ± 0.02 | 27.8 % | 0.0 % | 0.0 % | 93.3 % [91.6; 94.6] | 9.7 % |

#### Normale gevechten verdieping 1, per vijand (G3, G5)
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| enemy.ash_wraith | 2242 | 1.73 ± 0.01 | 38.0 % | 0.0 % | 0.0 % | 100.0 % [99.8; 100.0] | 11.7 % |
| enemy.chain_knight | 2188 | 2.92 ± 0.02 | 5.9 % | 0.0 % | 0.0 % | 99.9 % [99.7; 100.0] | 17.2 % |
| enemy.grave_crawler | 2216 | 2.06 ± 0.01 | 15.7 % | 0.0 % | 0.0 % | 100.0 % [99.8; 100.0] | 11.5 % |
| enemy.mourning_wolf | 2312 | 1.72 ± 0.01 | 34.0 % | 0.0 % | 0.0 % | 99.9 % [99.7; 100.0] | 15.5 % |

#### Normale gevechten alle verdiepingen, per vijand
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| enemy.ash_wraith | 13398 | 2.04 ± 0.01 | 27.2 % | 0.0 % | 0.0 % | 92.3 % [91.9; 92.8] | 13.0 % |
| enemy.chain_knight | 13379 | 3.40 ± 0.01 | 7.7 % | 0.0 % | 0.0 % | 90.0 % [89.4; 90.5] | 17.1 % |
| enemy.grave_crawler | 13455 | 2.41 ± 0.01 | 15.4 % | 0.0 % | 0.0 % | 92.1 % [91.6; 92.5] | 12.1 % |
| enemy.mourning_wolf | 13629 | 1.96 ± 0.01 | 26.6 % | 0.0 % | 0.0 % | 88.4 % [87.9; 88.9] | 18.4 % |

#### Normale gevechten per verdieping
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| 1 | 8958 | 2.10 ± 0.01 | 23.6 % | 0.0 % | 0.0 % | 100.0 % [99.9; 100.0] | 14.0 % |
| 10 | 361 | 2.03 ± 0.07 | 42.7 % | 0.0 % | 0.0 % | 77.8 % [73.3; 81.8] | 7.9 % |
| 2 | 10250 | 2.34 ± 0.01 | 16.2 % | 0.0 % | 0.0 % | 98.9 % [98.6; 99.0] | 16.3 % |
| 3 | 10104 | 2.47 ± 0.01 | 15.1 % | 0.0 % | 0.0 % | 95.1 % [94.7; 95.5] | 15.7 % |
| 4 | 9329 | 2.69 ± 0.01 | 16.3 % | 0.0 % | 0.0 % | 88.8 % [88.1; 89.4] | 15.4 % |
| 5 | 6662 | 2.64 ± 0.02 | 19.7 % | 0.0 % | 0.0 % | 81.6 % [80.6; 82.5] | 15.3 % |
| 6 | 4148 | 2.56 ± 0.02 | 22.6 % | 0.0 % | 0.0 % | 77.6 % [76.3; 78.9] | 14.7 % |
| 7 | 2279 | 2.61 ± 0.03 | 25.1 % | 0.0 % | 0.0 % | 72.0 % [70.2; 73.9] | 13.8 % |
| 8 | 1140 | 2.40 ± 0.04 | 30.4 % | 0.0 % | 0.0 % | 70.7 % [68.0; 73.3] | 12.6 % |
| 9 | 630 | 2.17 ± 0.05 | 36.5 % | 0.0 % | 0.0 % | 77.3 % [73.9; 80.4] | 9.8 % |

#### Bijzondere gevechten per vijand
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| ('boss', 'boss.pale_toll') | 305 | 2.30 ± 0.07 | 28.9 % | 0.0 % | 0.0 % | 2.6 % [1.3; 5.1] | 37.3 % |
| ('duel', 'enemy.ash_wraith') | 1929 | 2.16 ± 0.02 | 21.9 % | 0.0 % | 0.0 % | 69.9 % [67.8; 71.9] | 31.0 % |
| ('duel', 'enemy.chain_knight') | 1773 | 3.01 ± 0.03 | 12.9 % | 0.0 % | 0.0 % | 49.4 % [47.0; 51.7] | 42.2 % |
| ('duel', 'enemy.grave_crawler') | 1879 | 2.43 ± 0.02 | 15.8 % | 0.0 % | 0.0 % | 63.2 % [61.0; 65.4] | 31.8 % |
| ('duel', 'enemy.mourning_wolf') | 1882 | 1.97 ± 0.02 | 26.7 % | 0.0 % | 0.0 % | 57.0 % [54.7; 59.2] | 37.7 % |
| ('shadow', 'enemy.shadow_warden') | 6135 | 2.13 ± 0.01 | 35.9 % | 0.0 % | 0.0 % | 24.8 % [23.8; 25.9] | 30.6 % |
| ('thief', 'enemy.thief') | 1088 | 1.95 ± 0.02 | 27.8 % | 0.0 % | 0.0 % | 93.3 % [91.6; 94.6] | 9.7 % |

### Stage 2 en 3, nieuwe held (1.000 runs elk)

**Voorbehoud:** hier begint een held zonder build direct in Stage 2 of 3. In het spel kom je daar pas na een gewonnen Stage 1. Deze cijfers zeggen dus vooral iets over de **volgorde van zwaarte** tussen vijanden, en niet over de doelen.

**Verdronken Abdij**

#### Per soort gevecht
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| duel | 310 | 2.33 ± 0.07 | 31.0 % | 0.0 % | 0.0 % | 13.2 % [9.9; 17.5] | 63.1 % |
| normal | 2336 | 3.38 ± 0.03 | 14.6 % | 0.0 % | 0.0 % | 59.0 % [57.0; 61.0] | 38.5 % |
| shadow | 34 | 1.47 ± 0.13 | 67.6 % | 0.0 % | 0.0 % | 0.0 % [0.0; 10.2] | 0.0 % |
| thief | 47 | 2.77 ± 0.14 | 10.6 % | 0.0 % | 0.0 % | 78.7 % [65.1; 88.0] | 24.1 % |

#### Normale gevechten verdieping 1, per vijand (G3, G5)
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| enemy.bell_ringer | 225 | 3.85 ± 0.08 | 4.9 % | 0.0 % | 0.0 % | 66.2 % [59.8; 72.1] | 50.3 % |
| enemy.lanternless_monk | 190 | 4.13 ± 0.09 | 4.2 % | 0.0 % | 0.0 % | 91.1 % [86.1; 94.3] | 42.7 % |
| enemy.mirror_serpent | 211 | 3.44 ± 0.08 | 6.6 % | 0.0 % | 0.0 % | 85.8 % [80.4; 89.9] | 41.1 % |
| enemy.weir_ghost | 232 | 3.07 ± 0.07 | 6.9 % | 0.0 % | 0.0 % | 91.4 % [87.1; 94.4] | 33.5 % |

#### Normale gevechten alle verdiepingen, per vijand
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| enemy.bell_ringer | 620 | 3.34 ± 0.06 | 14.2 % | 0.0 % | 0.0 % | 40.0 % [36.2; 43.9] | 45.3 % |
| enemy.lanternless_monk | 548 | 3.94 ± 0.08 | 13.0 % | 0.0 % | 0.0 % | 64.2 % [60.1; 68.1] | 38.6 % |
| enemy.mirror_serpent | 585 | 3.27 ± 0.06 | 15.7 % | 0.0 % | 0.0 % | 62.9 % [58.9; 66.7] | 39.2 % |
| enemy.weir_ghost | 583 | 3.01 ± 0.05 | 15.4 % | 0.0 % | 0.0 % | 70.3 % [66.5; 73.9] | 33.5 % |

#### Normale gevechten per verdieping
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| 1 | 858 | 3.60 ± 0.04 | 5.7 % | 0.0 % | 0.0 % | 83.3 % [80.7; 85.7] | 41.1 % |
| 2 | 776 | 3.40 ± 0.06 | 15.3 % | 0.0 % | 0.0 % | 56.1 % [52.5; 59.5] | 36.1 % |
| 3 | 411 | 3.17 ± 0.09 | 21.9 % | 0.0 % | 0.0 % | 37.2 % [32.7; 42.0] | 33.8 % |
| 4 | 175 | 3.17 ± 0.15 | 28.6 % | 0.0 % | 0.0 % | 31.4 % [25.0; 38.6] | 41.8 % |
| 5 | 81 | 2.70 ± 0.18 | 28.4 % | 0.0 % | 0.0 % | 17.3 % [10.6; 26.9] | 28.6 % |
| 6 | 24 | 3.00 ± 0.31 | 20.8 % | 0.0 % | 0.0 % | 16.7 % [6.7; 35.9] | 0.8 % |
| 7 | 9 | 2.33 ± 0.44 | 44.4 % | 0.0 % | 0.0 % | 22.2 % [6.3; 54.7] | 5.4 % |
| 8 | 2 | 2.00 ± 0.71 | 50.0 % | 0.0 % | 0.0 % | 0.0 % [0.0; 65.8] | 0.0 % |

#### Bijzondere gevechten per vijand
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| ('duel', 'enemy.bell_ringer') | 81 | 2.16 ± 0.11 | 32.1 % | 0.0 % | 0.0 % | 3.7 % [1.3; 10.3] | 65.0 % |
| ('duel', 'enemy.lanternless_monk') | 74 | 2.38 ± 0.15 | 35.1 % | 0.0 % | 0.0 % | 10.8 % [5.6; 19.9] | 57.4 % |
| ('duel', 'enemy.mirror_serpent') | 83 | 2.45 ± 0.13 | 30.1 % | 0.0 % | 0.0 % | 19.3 % [12.2; 29.0] | 60.1 % |
| ('duel', 'enemy.weir_ghost') | 72 | 2.35 ± 0.13 | 26.4 % | 0.0 % | 0.0 % | 19.4 % [12.0; 30.0] | 69.5 % |
| ('shadow', 'enemy.shadow_warden') | 34 | 1.47 ± 0.13 | 67.6 % | 0.0 % | 0.0 % | 0.0 % [0.0; 10.2] | 0.0 % |
| ('thief', 'enemy.thief') | 47 | 2.77 ± 0.14 | 10.6 % | 0.0 % | 0.0 % | 78.7 % [65.1; 88.0] | 24.1 % |

**Sterrenkrater**

#### Per soort gevecht
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| duel | 135 | 2.09 ± 0.06 | 21.5 % | 0.0 % | 0.0 % | 0.7 % [0.1; 4.1] | 70.8 % |
| normal | 1074 | 3.98 ± 0.06 | 13.1 % | 0.0 % | 0.0 % | 7.9 % [6.4; 9.7] | 67.4 % |
| shadow | 2 | 1.00 ± 0.00 | 100.0 % | 0.0 % | 0.0 % | 0.0 % [0.0; 65.8] | 0.0 % |
| thief | 28 | 3.75 ± 0.14 | 3.6 % | 0.0 % | 0.0 % | 17.9 % [7.9; 35.6] | 52.8 % |

#### Normale gevechten verdieping 1, per vijand (G3, G5)
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| enemy.cinder_witch | 189 | 4.16 ± 0.10 | 4.8 % | 0.0 % | 0.0 % | 15.9 % [11.4; 21.8] | 68.9 % |
| enemy.crater_colossus | 153 | 5.49 ± 0.18 | 5.2 % | 0.0 % | 0.0 % | 0.7 % [0.1; 3.6] | 85.0 % |
| enemy.extinguished_knight | 165 | 4.74 ± 0.15 | 6.1 % | 0.0 % | 0.0 % | 0.0 % [0.0; 2.3] | 0.0 % |
| enemy.sky_moth | 167 | 3.81 ± 0.10 | 6.6 % | 0.0 % | 0.0 % | 26.3 % [20.3; 33.5] | 65.8 % |

#### Normale gevechten alle verdiepingen, per vijand
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| enemy.cinder_witch | 308 | 3.62 ± 0.09 | 14.3 % | 0.0 % | 0.0 % | 10.7 % [7.7; 14.7] | 67.3 % |
| enemy.crater_colossus | 238 | 4.79 ± 0.15 | 11.8 % | 0.0 % | 0.0 % | 0.4 % [0.1; 2.3] | 85.0 % |
| enemy.extinguished_knight | 274 | 4.17 ± 0.12 | 12.0 % | 0.0 % | 0.0 % | 0.0 % [0.0; 1.4] | 0.0 % |
| enemy.sky_moth | 254 | 3.44 ± 0.09 | 14.2 % | 0.0 % | 0.0 % | 20.1 % [15.6; 25.4] | 67.1 % |

#### Normale gevechten per verdieping
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| 1 | 674 | 4.52 ± 0.07 | 5.6 % | 0.0 % | 0.0 % | 11.1 % [9.0; 13.7] | 67.3 % |
| 2 | 281 | 3.29 ± 0.11 | 21.4 % | 0.0 % | 0.0 % | 3.2 % [1.7; 6.0] | 71.3 % |
| 3 | 80 | 2.64 ± 0.19 | 36.2 % | 0.0 % | 0.0 % | 1.2 % [0.2; 6.7] | 40.0 % |
| 4 | 24 | 2.17 ± 0.20 | 33.3 % | 0.0 % | 0.0 % | 0.0 % [0.0; 13.8] | 0.0 % |
| 5 | 11 | 2.18 ± 0.40 | 45.5 % | 0.0 % | 0.0 % | 0.0 % [0.0; 25.9] | 0.0 % |
| 6 | 3 | 4.33 ± 0.27 | 0.0 % | 0.0 % | 0.0 % | 0.0 % [0.0; 56.2] | 0.0 % |
| 7 | 1 | 1.00 ± 0.00 | 100.0 % | 0.0 % | 0.0 % | 0.0 % [0.0; 79.3] | 0.0 % |

#### Bijzondere gevechten per vijand
| groep | n | rondes gem ± se | 1 ronde | ≥ 12 (baas ≥ 20) | > 12 | heldwinst [95 %] | HP-verlies (% max, winst) |
|---|---|---|---|---|---|---|---|
| ('duel', 'enemy.cinder_witch') | 36 | 2.11 ± 0.11 | 16.7 % | 0.0 % | 0.0 % | 0.0 % [0.0; 9.6] | 0.0 % |
| ('duel', 'enemy.crater_colossus') | 36 | 1.81 ± 0.12 | 36.1 % | 0.0 % | 0.0 % | 0.0 % [0.0; 9.6] | 0.0 % |
| ('duel', 'enemy.extinguished_knight') | 37 | 2.24 ± 0.12 | 13.5 % | 0.0 % | 0.0 % | 0.0 % [0.0; 9.4] | 0.0 % |
| ('duel', 'enemy.sky_moth') | 26 | 2.23 ± 0.17 | 19.2 % | 0.0 % | 0.0 % | 3.8 % [0.7; 18.9] | 70.8 % |
| ('shadow', 'enemy.shadow_warden') | 2 | 1.00 ± 0.00 | 100.0 % | 0.0 % | 0.0 % | 0.0 % [0.0; 65.8] | 0.0 % |
| ('thief', 'enemy.thief') | 28 | 3.75 ± 0.14 | 3.6 % | 0.0 % | 0.0 % | 17.9 % [7.9; 35.6] | 52.8 % |

## O-3 — sudden death (#7)

**Meting:**
- In 10.000 runs met 68.852 gevechten haalt **één** gevecht ronde 12. Het langste gevecht duurt 14 rondes.
- In Stage 2 en 3 haalt geen enkel gevecht ronde 12 (maximaal 11).
- Geen enkel baasgevecht haalt ronde 20.
- Met sudden death **uit** zijn alle 12.000 runs identiek: 0 andere gevechtsuitkomsten, 0 andere einduitkomsten.

In deze runs heeft sudden death dus geen enkel effect. Gevechten > 12 rondes: 0,0 % (doel SIM-04: < 5 %). In stap 10 was dat nog 11,8 % (INT-05-matrix, kunstmatige builds met de Vuist-rij).

**Opties:**
- **(a) Behouden zoals het is (aan, 12/20, +15 %) als vangnet, en O-3 sluiten.** Het kost niets in gewone runs. Het beschermt tegen patstellingen van defensieve builds (Vuist-rij, schild en regen), die de random bot niet maakt. Opnieuw bekijken als de strategische bot van Fase 6 meer dan 5 % gevechten boven 12 rondes laat zien. **Aanbeveling.**
- (b) Uitzetten. Dat verandert nu niets, maar dan ontbreekt het vangnet bij de builds uit stap 10.
- (c) Eerder laten ingaan (bijvoorbeeld 8/15). Dat heeft nu ook geen meetbaar effect, maakt gevechten van sterke defensieve builds korter en vraagt een nieuwe meting.

## O-16 — baasgevecht (#18)

**Meting:**
- De Bleke Tollenaar duurt gemiddeld **2,30 rondes**; 28,9 % eindigt in ronde 1.
- De held wint **2,6 %** (8 van de 305; 95 %-interval 1,3–5,1 %).
- Het HP-verlies bij winst is 37 %.
- Doel G4: 7–12 rondes en "krap winbaar".
- In stap 10 (kunstmatige held op verdieping 10 met 5 stenen) was dat 5,7 rondes en 14,5 % winst. De random bot komt met een zwakkere held bij de baas: lager HP en vaak minder drankjes.

**Wat dit zegt:** de baas is voor een ongerichte held veel te zwaar. Het verschil met stap 10 komt vooral van de held, niet van de baas. Een besluit over de baaswaarden vraagt een held die bouwt zoals een speler. Dat is ook het eerdere besluit (c): "met echte builds uit Fase 5".

**Opties:**
- **(a) Eerst een eenvoudige strategische bot (`greedy`), daarna beslissen. Aanbeveling.** De bot drinkt onder 40 % HP, kiest gear met de hoogste score en vermijdt het schaduwgevecht als zijn HP laag is. Met die runs is G4 te meten aan echte runhelden. Werk: een tweede `Bot` naast `RandomBot` en `simulate-runs --bot greedy`. Er verandert geen spelregel.
- (b) De halvering van drankjes door de Tollenaar (F4-70) verzachten, bijvoorbeeld ×0,75 in plaats van ×0,5. In stap 10 was dat de grootste factor (+19 procentpunt winst).
- (c) Baas-HP of ATK omlaag, bijvoorbeeld HP ×0,85. Dat maakt het gevecht korter, terwijl het al te kort is, dus alleen in combinatie met (b).
- (d) De bazen van Stage 2 en 3 (Moeder der Ketenen, Gedoofde Ster) meenemen in dezelfde meting zodra (a) er is. Vandaag haalt geen enkele random-run in Stage 2 of 3 de baas.

## O-17 — Asgeest en Rouwwolf (#19)

**Meting** (normale gevechten op verdieping 1, ruim 2.200 per vijand):

| Vijand | Rondes | 1 ronde | Doel G3 (2–4) |
|---|---|---|---|
| Asgeest | **1,73** | 38,0 % | niet gehaald (stap 10: 1,74) |
| Rouwwolf | **1,72** | 34,0 % | niet gehaald (voorspeld in #19) |
| Grafkruiper | 2,06 | 15,7 % | gehaald (krap) |
| Ketenknecht | 2,92 | 5,9 % | gehaald |

- Het HP-verlies per gevecht (G5, 10–20 %) is overal gehaald: 11,5–17,2 %.
- Deze meting komt overeen met stap 10. De oorzaak is dezelfde: het vijand-HP is kleiner dan ongeveer 1,2 keer de verwachte rondeschade van de held.

**Opties:**
- **(a) Vijand-HP omhoog: Asgeest 38 → 48 en Rouwwolf 42 → 50. Aanbeveling.** Dat brengt de verhouding HP / rondeschade naar die van de Grafkruiper (≈ 1,4), en daarmee ongeveer 2,0–2,2 rondes. Het HP-verlies stijgt naar schatting 2–4 procentpunt, en blijft dan binnen G5. Na het besluit volgt een meting (alleen in het geheugen, dezelfde seeds) voordat `balance.json` verandert.
- (b) Asgeest: ontwijking van 20 % naar 30 %, bij gelijk HP. Dat geeft meer spreiding en minder 1-rondegevechten, maar het gemiddelde stijgt weinig (stap 10).
- (c) G3 voor verdieping 1 versoepelen naar 1,7–4. Dat is een doelwijziging en geen balanswijziging, en het past niet bij het besluit (a) van 2026-12-04 ("per vijand").

## Extra bevindingen (geen O-punt)

1. **Schaduwgevecht:** de held wint maar **24,8 %** van de schaduwgevechten (Grafvelden, verdieping 5–10). Dat is de oorzaak van 46 % van alle nederlagen. Het gevecht is bedoeld als keuze met risico (F5-121). Met de random bot is niet te zeggen of het te zwaar is: hij kiest het ook met weinig HP. Meenemen in de meting met de strategische bot (zie O-16 (a)).
2. **Duelkring:** 60 % winst. Een verloren duel stopt op 1 HP (F5-121). Dat werkt in de meting zoals bedoeld: 0 nederlagen in duels.
3. **Stage 3 met een nieuwe held:** de Gedoofde Ridder (0 % winst) en de Kraterkolos (0,7 %) zijn voor een held zonder build niet te verslaan. Dat is te verwachten voor Stage 3, maar het moet met de strategische bot na een gewonnen Stage 1–2 opnieuw worden bekeken.
