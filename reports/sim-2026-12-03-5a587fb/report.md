# Simulatierapport Fase 4 stap 10 — SIM-02 en SIM-04 (voorlopig)

- Datum: 2026-12-03 · commit: `5a587fb` · commando: `cinder-tool simulate-batch --n 10000 --sim04-reps 20`
- Methode: F4-87. Alle gevechten met de echte regels (CombatEngine via CombatSession), automatische keuzes (F4-33), zonder opslaan.
- 95 %-intervallen: **gemiddelden** met de normale benadering (centrale limietstelling), gemiddelde ± 1,96 · s/√n met de steekproef-standaardafwijking s (n − 1); **percentages** met het Wilson-score-interval (z = 1,96). Weergave: `gemiddelde ± halve breedte` en `p [onder; boven]`.
- Reproduceerbaar: elke seed is een vaste functie van scenario/cel en herhaling (`CombatSimulator.seed`, `sim04Seed`); dezelfde commit, configuratie en seeds geven byte-identieke CSV's (getest: `SimulatorTests`).
- `balance.json` wordt niet gewijzigd: afwijkende instellingen (sudden death uit voor de rondeschademeting, de SIM-04-varianten) zijn kopieën in het geheugen; hun hash staat hieronder.

## Content- en balanshashes

| Reeks | Profiel | contentHash | balanshash (bestand) | configuratie in het geheugen (SHA-256 van de canonieke codering) |
|---|---|---|---|---|
| SIM-02 gevechten | expanded | `b4865cf5357b619f82baa665880dd3ab142ba4ea31fce88753c5e191f4bb7dca` | `9d268698dc20dd93b2250635d394d605ca96cf488b628cfbbec68d5608ae39ff` | `bffddcba316d25b04670bfeed987f5628218d0b4f3ddf4c3371973168626ff3c` (ongewijzigd) |
| SIM-02 rondeschade | expanded | `b4865cf5357b619f82baa665880dd3ab142ba4ea31fce88753c5e191f4bb7dca` | `9d268698dc20dd93b2250635d394d605ca96cf488b628cfbbec68d5608ae39ff` | `71374dd00c90b54aaec98597ffadb0c4ae65f636e6a9f8338cd75b07d872e423` (sudden death uit) |
| SIM-04 uit | core | `f125cb6c737b1b51da00791fb9a9e239b719622b41bf12e8bb84a8f12c240416` | `65e2ee8ddf3df5e2be2286f26729554f8ac34fb34990e63ce0ccb9f0928d198c` | `e65e49a865917b17734637f99b90ba3258d3db3b20cf2e7ddccb7644ffc5ffc9` |
| SIM-04 10/18 | core | `f125cb6c737b1b51da00791fb9a9e239b719622b41bf12e8bb84a8f12c240416` | `65e2ee8ddf3df5e2be2286f26729554f8ac34fb34990e63ce0ccb9f0928d198c` | `243c2a084d6dbb57bb140674a1827ff33a7cfa98e9a9f8bd96c0818fd1628af2` |
| SIM-04 12/20 (huidig) | core | `f125cb6c737b1b51da00791fb9a9e239b719622b41bf12e8bb84a8f12c240416` | `65e2ee8ddf3df5e2be2286f26729554f8ac34fb34990e63ce0ccb9f0928d198c` | `62ed81533a9b55c2dc297154633b39fa25ad543c0cc1e14608113993a4ef6645` |
| SIM-04 14/22 | core | `f125cb6c737b1b51da00791fb9a9e239b719622b41bf12e8bb84a8f12c240416` | `65e2ee8ddf3df5e2be2286f26729554f8ac34fb34990e63ce0ccb9f0928d198c` | `74818b8a3b71dbf795e352d5dceeeb1c62d390187dcd14fd8a5a30b77f0926a0` |
| SIM-04 uit | expanded | `b4865cf5357b619f82baa665880dd3ab142ba4ea31fce88753c5e191f4bb7dca` | `9d268698dc20dd93b2250635d394d605ca96cf488b628cfbbec68d5608ae39ff` | `71374dd00c90b54aaec98597ffadb0c4ae65f636e6a9f8338cd75b07d872e423` |
| SIM-04 10/18 | expanded | `b4865cf5357b619f82baa665880dd3ab142ba4ea31fce88753c5e191f4bb7dca` | `9d268698dc20dd93b2250635d394d605ca96cf488b628cfbbec68d5608ae39ff` | `95562344c3aec6c4d2a27ae37711aa8e295c9a6de1ebd40c64706d2a41b65ba0` |
| SIM-04 12/20 (huidig) | expanded | `b4865cf5357b619f82baa665880dd3ab142ba4ea31fce88753c5e191f4bb7dca` | `9d268698dc20dd93b2250635d394d605ca96cf488b628cfbbec68d5608ae39ff` | `bffddcba316d25b04670bfeed987f5628218d0b4f3ddf4c3371973168626ff3c` |
| SIM-04 14/22 | expanded | `b4865cf5357b619f82baa665880dd3ab142ba4ea31fce88753c5e191f4bb7dca` | `9d268698dc20dd93b2250635d394d605ca96cf488b628cfbbec68d5608ae39ff` | `f72ddca02f596b7bc156e476eaebaf32d72ef5fb77d963e06ce8fc0e0a6f2c5d` |

## SIM-02 — rondeschade (BALANCING §13)

Rondeschade (F4-87 a): som van `rounded` van alle gewone slagen en Echo's van de gemeten kant in een volledige ronde, vóór schild- en HP-afkapping; missers tellen als 0. Gemeten tegen een doel met max HP ×1000 (beide kanten), rondes 1–20 per gevecht, sudden death uit in het geheugen (anders draagt ronde ≥ 12 een factor en klopt de Echo-frequentie niet over het venster). 10000 gevechten per scenario.

| ID | Scenario | Gemeten kant | ATK | stenen | Def doel | trefkans | crit | critDmg | Speed | rites | rondes | rondeschade | waarvan gewone slagen | Echo per ronde |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| S1 | Held f1 vs Grafkruiper | held | 10.0 | 3 | 1.0 | 0.950 | 0.050 | 1.50 | 1.00 | ja | 200000 | **36.30 ± 0.08** | 36.30 ± 0.08 | 0.00 ± 0.00 |
| S2 | Held f1 vs Ketenknecht | held | 10.0 | 3 | 4.0 | 0.950 | 0.050 | 1.50 | 1.00 | ja | 200000 | **28.32 ± 0.08** | 28.32 ± 0.08 | 0.00 ± 0.00 |
| S3 | Held f1 vs Asgeest | held | 10.0 | 3 | 0.0 | 0.750 | 0.050 | 1.50 | 1.00 | ja | 200000 | **33.93 ± 0.08** | 33.93 ± 0.08 | 0.00 ± 0.00 |
| S5 | Vijand f1 (Grafkruiper) vs held | vijand | 5.0 | 2 | 1.0 | 0.920 | 0.000 | 1.50 | 1.00 | nee | 200000 | **9.20 ± 0.02** | 9.20 ± 0.02 | 0.00 ± 0.00 |
| S6 | Held f10 vs baas 1 (Bleke Tollenaar), 5 stenen | held | 18.0 | 5 | 3.0 | 0.950 | 0.100 | 1.50 | 1.15 | ja | 200000 | **140.82 ± 0.29** | 137.05 ± 0.28 | 3.77 ± 0.04 |
| S7 | Held f10 vs baas 1, 4 stenen (zonder slotgroei) | held | 18.0 | 4 | 3.0 | 0.950 | 0.100 | 1.50 | 1.15 | ja | 200000 | **100.94 ± 0.21** | 97.30 ± 0.20 | 3.64 ± 0.04 |
| S8 | Baas 1 vs held f10 (Def 6) | vijand | 14.8 | 3 | 6.0 | 0.920 | 0.050 | 1.50 | 1.00 | ja | 200000 | **40.57 ± 0.11** | 40.57 ± 0.11 | 0.00 ± 0.00 |
| — | Bijdrage van rites op f1 (met / zonder rites) (§13 rij 4) | — | | | | | | | | | | niet gemeten: de engine kent geen schakelaar om rites uit te zetten; zo'n schakelaar zou productiecode toevoegen. De rij met rites is S1; het analytische verschil blijft status B | | |
| — | v0.3: baas ×6 (doorgestreept) (§13 rij 9) | — | | | | | | | | | | niet gemeten: historische rij, vervangen door D21 (×8); geen meting | | |

De vergelijking met `round_ev.py --rounding` (≤ 2 % per scenario) staat in de sectie *Vergelijking met round_ev.py* onderaan (`Tools/sim_compare.py`).

## SIM-02 — gevechten (rondes, winst, HP-verlies)

Volledige gevechten met de geladen configuratie (sudden death aan, 12/20). HP-verlies = (HP bij de start − HP aan het einde) / max HP; een nederlaag telt de hele start-HP; drankjes tellen mee (netto verlies). 10000 gevechten per scenario. Doelen: G3 gewone gevechten 2–4 rondes, G4 baas 7–12 rondes, G5 HP-verlies op f1 10–20 %.

| ID | Scenario | winst | rondes (alle) | rondes (gewonnen) | HP-verlies (alle) | HP-verlies (gewonnen) | drankjes per gevecht | langer dan de sudden-death-start | sudden death bereikt |
|---|---|---|---|---|---|---|---|---|---|
| S1 | Held f1 vs Grafkruiper | 100.0 % [100.0; 100.0] | 2.07 ± 0.01 | 2.07 ± 0.01 | 11.7 % ± 0.1 | 11.7 % ± 0.1 | 0.00 ± 0.00 | 0.0 % [0.0; 0.0] | 0.0 % [0.0; 0.0] |
| S2 | Held f1 vs Ketenknecht | 100.0 % [100.0; 100.0] | 2.94 ± 0.02 | 2.94 ± 0.02 | 18.0 % ± 0.2 | 18.0 % ± 0.2 | 0.00 ± 0.00 | 0.0 % [0.0; 0.0] | 0.0 % [0.0; 0.0] |
| S3 | Held f1 vs Asgeest | 100.0 % [100.0; 100.0] | 1.74 ± 0.01 | 1.74 ± 0.01 | 12.2 % ± 0.1 | 12.2 % ± 0.1 | 0.00 ± 0.00 | 0.0 % [0.0; 0.0] | 0.0 % [0.0; 0.0] |
| S6 | Held f10 vs baas 1 (Bleke Tollenaar), 5 stenen | 14.5 % [13.8; 15.2] | 5.71 ± 0.03 | 6.80 ± 0.05 | 96.7 % ± 0.2 | 77.3 % ± 0.8 | 1.64 ± 0.01 | 0.0 % [0.0; 0.0] | 0.0 % [0.0; 0.0] |
| S7 | Held f10 vs baas 1, 4 stenen (zonder slotgroei) | 1.1 % [0.9; 1.3] | 5.87 ± 0.03 | 8.23 ± 0.21 | 99.8 % ± 0.0 | 82.8 % ± 2.6 | 1.67 ± 0.01 | 0.0 % [0.0; 0.0] | 0.0 % [0.0; 0.0] |

Verdeling van het aantal rondes (rondes:aantal gevechten):

- S1: 1:1412 2:6623 3:1867 4:94 5:4
- S2: 1:578 2:2603 3:4230 4:2099 5:437 6:49 7:4
- S3: 1:3707 2:5258 3:986 4:45 5:3 6:1
- S6: 1:52 2:191 3:640 4:1234 5:1957 6:2639 7:2254 8:848 9:177 10:8
- S7: 1:46 2:161 3:597 4:1240 5:1934 6:2397 7:2063 8:1099 9:361 10:92 11:9 12:1

S5 en S8 meten de vijandkant van de gevechten van S1 en S6; hun gevechtscijfers zijn die van S1 en S6.

## SIM-04 — sudden death (O-3), voorlopig

Voorlopige meting op gevechtsniveau (F4-87 c); de definitieve O-3-beslissing volgt pas na herhaling met echte runs in Fase 5. Builds: de INT-05-matrix (5 Slagrijen × 6 buildlagen × 7 tegenstanders: vier gewone vijanden op verdieping 5 en drie bazen op verdieping 10 met de runwinst van `bossRunGains`), 20 herhalingen per cel met andere seeds, voor elk profiel. Elke variant speelt **dezelfde** seeds. "Sudden death bereikt" = het gevecht duurde tot de startronde van die variant (bij *uit*: tot 12/20, de ronde waarop het zou beginnen). "Lang" = langer dan 12 rondes (gewoon) of 20 (baas). "Uitkomst anders dan uit" vergelijkt per seed met de variant zonder sudden death.

### Profiel `core`

**Gewone vijanden (verdieping 5)**

| variant | gevechten | winst | rondes | HP-verlies | sudden death bereikt | lang | uitkomst anders dan uit (winst→verlies / verlies→winst) |
|---|---|---|---|---|---|---|---|
| uit | 2400 | 80.0 % [78.4; 81.6] | 6.05 ± 0.20 | 50.8 % ± 1.2 | 16.2 % [14.8; 17.7] | 12.4 % [11.1; 13.8] | — |
| 10/18 | 2400 | 80.6 % [79.0; 82.2] | 5.76 ± 0.17 | 50.6 % ± 1.2 | 24.3 % [22.7; 26.1] | 8.8 % [7.7; 10.0] | 1.0 % [0.7; 1.5] (5 / 19) |
| 12/20 (huidig) | 2400 | 80.2 % [78.6; 81.8] | 5.89 ± 0.18 | 50.6 % ± 1.2 | 16.2 % [14.8; 17.7] | 11.8 % [10.6; 13.2] | 0.4 % [0.2; 0.7] (2 / 7) |
| 14/22 | 2400 | 80.2 % [78.5; 81.7] | 5.95 ± 0.18 | 50.7 % ± 1.2 | 8.2 % [7.2; 9.4] | 12.4 % [11.1; 13.8] | 0.1 % [0.0; 0.4] (0 / 3) |

**Bazen (verdieping 10)**

| variant | gevechten | winst | rondes | HP-verlies | sudden death bereikt | lang | uitkomst anders dan uit (winst→verlies / verlies→winst) |
|---|---|---|---|---|---|---|---|
| uit | 1800 | 4.8 % [3.9; 5.9] | 9.32 ± 0.09 | 98.8 % ± 0.3 | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] | — |
| 10/18 | 1800 | 4.8 % [3.9; 5.9] | 9.32 ± 0.09 | 98.8 % ± 0.3 | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] (0 / 0) |
| 12/20 (huidig) | 1800 | 4.8 % [3.9; 5.9] | 9.32 ± 0.09 | 98.8 % ± 0.3 | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] (0 / 0) |
| 14/22 | 1800 | 4.8 % [3.9; 5.9] | 9.32 ± 0.09 | 98.8 % ± 0.3 | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] (0 / 0) |

**Per Slagrij** (variant 12/20 (huidig) tegenover uit)

| Slagrij | groep | gevechten | sudden death bereikt | winst uit | winst 12/20 (huidig) | uitkomst anders | rondes uit | rondes 12/20 (huidig) |
|---|---|---|---|---|---|---|---|---|
| bone×3 | gewoon | 480 | 0.0 % [0.0; 0.8] | 99.8 % [98.8; 100.0] | 99.8 % [98.8; 100.0] | 0.0 % [0.0; 0.8] (0 / 0) | 2.91 ± 0.11 | 2.91 ± 0.11 |
| bone×3 | baas | 360 | 0.0 % [0.0; 1.1] | 6.1 % [4.1; 9.1] | 6.1 % [4.1; 9.1] | 0.0 % [0.0; 1.1] (0 / 0) | 9.48 ± 0.20 | 9.48 ± 0.20 |
| broken+crown+mirror | gewoon | 480 | 0.0 % [0.0; 0.8] | 100.0 % [99.2; 100.0] | 100.0 % [99.2; 100.0] | 0.0 % [0.0; 0.8] (0 / 0) | 2.64 ± 0.11 | 2.64 ± 0.11 |
| broken+crown+mirror | baas | 360 | 0.0 % [0.0; 1.1] | 14.2 % [10.9; 18.1] | 14.2 % [10.9; 18.1] | 0.0 % [0.0; 1.1] (0 / 0) | 9.17 ± 0.21 | 9.17 ± 0.21 |
| blessed+gold+blood | gewoon | 480 | 0.0 % [0.0; 0.8] | 100.0 % [99.2; 100.0] | 100.0 % [99.2; 100.0] | 0.0 % [0.0; 0.8] (0 / 0) | 3.02 ± 0.11 | 3.02 ± 0.11 |
| blessed+gold+blood | baas | 360 | 0.0 % [0.0; 1.1] | 3.6 % [2.1; 6.1] | 3.6 % [2.1; 6.1] | 0.0 % [0.0; 1.1] (0 / 0) | 8.86 ± 0.19 | 8.86 ± 0.19 |
| twin | gewoon | 480 | 23.5 % [20.0; 27.5] | 82.1 % [78.4; 85.3] | 82.1 % [78.4; 85.3] | 0.8 % [0.3; 2.1] (2 / 2) | 9.00 ± 0.31 | 8.86 ± 0.29 |
| twin | baas | 360 | 0.0 % [0.0; 1.1] | 0.0 % [0.0; 1.1] | 0.0 % [0.0; 1.1] | 0.0 % [0.0; 1.1] (0 / 0) | 9.57 ± 0.20 | 9.57 ± 0.20 |
| vuist | gewoon | 480 | 57.5 % [53.0; 61.8] | 18.3 % [15.1; 22.0] | 19.4 % [16.1; 23.1] | 1.0 % [0.4; 2.4] (0 / 5) | 12.70 ± 0.40 | 12.00 ± 0.27 |
| vuist | baas | 360 | 0.0 % [0.0; 1.1] | 0.0 % [0.0; 1.1] | 0.0 % [0.0; 1.1] | 0.0 % [0.0; 1.1] (0 / 0) | 9.51 ± 0.20 | 9.51 ± 0.20 |

**Per buildlaag** (variant 12/20 (huidig) tegenover uit)

| buildlaag | groep | gevechten | sudden death bereikt | winst uit | winst 12/20 (huidig) | uitkomst anders | rondes uit | rondes 12/20 (huidig) |
|---|---|---|---|---|---|---|---|---|
| none | gewoon | 400 | 18.0 % [14.5; 22.1] | 72.2 % [67.7; 76.4] | 72.5 % [67.9; 76.6] | 0.2 % [0.0; 1.4] (0 / 1) | 6.17 ± 0.41 | 6.12 ± 0.40 |
| none | baas | 300 | 0.0 % [0.0; 1.3] | 2.0 % [0.9; 4.3] | 2.0 % [0.9; 4.3] | 0.0 % [0.0; 1.3] (0 / 0) | 9.17 ± 0.20 | 9.17 ± 0.20 |
| blessings | gewoon | 400 | 14.8 % [11.6; 18.6] | 76.0 % [71.6; 79.9] | 76.2 % [71.8; 80.2] | 0.2 % [0.0; 1.4] (0 / 1) | 5.57 ± 0.43 | 5.51 ± 0.42 |
| blessings | baas | 300 | 0.0 % [0.0; 1.3] | 4.3 % [2.5; 7.3] | 4.3 % [2.5; 7.3] | 0.0 % [0.0; 1.3] (0 / 0) | 8.78 ± 0.23 | 8.78 ± 0.23 |
| relics | gewoon | 400 | 16.2 % [13.0; 20.2] | 82.5 % [78.5; 85.9] | 82.5 % [78.5; 85.9] | 1.0 % [0.4; 2.5] (2 / 2) | 6.00 ± 0.42 | 5.94 ± 0.41 |
| relics | baas | 300 | 0.0 % [0.0; 1.3] | 6.0 % [3.8; 9.3] | 6.0 % [3.8; 9.3] | 0.0 % [0.0; 1.3] (0 / 0) | 9.55 ± 0.19 | 9.55 ± 0.19 |
| gear | gewoon | 400 | 13.0 % [10.1; 16.7] | 75.5 % [71.1; 79.5] | 75.5 % [71.1; 79.5] | 0.0 % [0.0; 1.0] (0 / 0) | 5.71 ± 0.40 | 5.68 ± 0.39 |
| gear | baas | 300 | 0.0 % [0.0; 1.3] | 1.0 % [0.3; 2.9] | 1.0 % [0.3; 2.9] | 0.0 % [0.0; 1.3] (0 / 0) | 9.20 ± 0.23 | 9.20 ± 0.23 |
| pet | gewoon | 400 | 24.5 % [20.5; 28.9] | 77.2 % [72.9; 81.1] | 77.2 % [72.9; 81.1] | 0.0 % [0.0; 1.0] (0 / 0) | 7.49 ± 0.64 | 6.97 ± 0.52 |
| pet | baas | 300 | 0.0 % [0.0; 1.3] | 3.0 % [1.6; 5.6] | 3.0 % [1.6; 5.6] | 0.0 % [0.0; 1.3] (0 / 0) | 9.47 ± 0.24 | 9.47 ± 0.24 |
| all | gewoon | 400 | 10.8 % [8.1; 14.2] | 96.8 % [94.5; 98.1] | 97.5 % [95.5; 98.6] | 0.8 % [0.3; 2.2] (0 / 3) | 5.38 ± 0.51 | 5.11 ± 0.43 |
| all | baas | 300 | 0.0 % [0.0; 1.3] | 12.3 % [9.1; 16.5] | 12.3 % [9.1; 16.5] | 0.0 % [0.0; 1.3] (0 / 0) | 9.75 ± 0.20 | 9.75 ± 0.20 |

**Per tegenstander** (variant 12/20 (huidig) tegenover uit)

| tegenstander | groep | gevechten | sudden death bereikt | winst uit | winst 12/20 (huidig) | uitkomst anders | rondes uit | rondes 12/20 (huidig) |
|---|---|---|---|---|---|---|---|---|
| ash_wraith | gewoon | 600 | 9.0 % [7.0; 11.6] | 84.7 % [81.6; 87.3] | 84.8 % [81.7; 87.5] | 0.2 % [0.0; 0.9] (0 / 1) | 5.03 ± 0.31 | 5.00 ± 0.31 |
| chain_knight | gewoon | 600 | 31.7 % [28.1; 35.5] | 76.3 % [72.8; 79.6] | 76.3 % [72.8; 79.6] | 0.3 % [0.1; 1.2] (1 / 1) | 8.34 ± 0.50 | 7.80 ± 0.41 |
| grave_crawler | gewoon | 600 | 20.8 % [17.8; 24.3] | 76.7 % [73.1; 79.9] | 77.3 % [73.8; 80.5] | 1.0 % [0.5; 2.2] (1 / 5) | 6.22 ± 0.37 | 6.15 ± 0.36 |
| mourning_wolf | gewoon | 600 | 3.3 % [2.2; 5.1] | 82.5 % [79.3; 85.3] | 82.5 % [79.3; 85.3] | 0.0 % [0.0; 0.6] (0 / 0) | 4.63 ± 0.28 | 4.59 ± 0.27 |
| pale_toll | baas | 600 | 0.0 % [0.0; 0.6] | 13.8 % [11.3; 16.8] | 13.8 % [11.3; 16.8] | 0.0 % [0.0; 0.6] (0 / 0) | 10.02 ± 0.15 | 10.02 ± 0.15 |
| mother_of_chains | baas | 600 | 0.0 % [0.0; 0.6] | 0.3 % [0.1; 1.2] | 0.3 % [0.1; 1.2] | 0.0 % [0.0; 0.6] (0 / 0) | 9.84 ± 0.14 | 9.84 ± 0.14 |
| extinguished_star | baas | 600 | 0.0 % [0.0; 0.6] | 0.2 % [0.0; 0.9] | 0.2 % [0.0; 0.9] | 0.0 % [0.0; 0.6] (0 / 0) | 8.10 ± 0.13 | 8.10 ± 0.13 |

### Profiel `expanded`

**Gewone vijanden (verdieping 5)**

| variant | gevechten | winst | rondes | HP-verlies | sudden death bereikt | lang | uitkomst anders dan uit (winst→verlies / verlies→winst) |
|---|---|---|---|---|---|---|---|
| uit | 2400 | 83.8 % [82.2; 85.2] | 5.02 ± 0.18 | 45.5 % ± 1.2 | 11.7 % [10.5; 13.1] | 8.9 % [7.8; 10.1] | — |
| 10/18 | 2400 | 84.0 % [82.4; 85.4] | 4.79 ± 0.15 | 45.4 % ± 1.2 | 16.2 % [14.8; 17.7] | 6.5 % [5.6; 7.6] | 0.2 % [0.1; 0.5] (0 / 5) |
| 12/20 (huidig) | 2400 | 83.8 % [82.3; 85.3] | 4.88 ± 0.16 | 45.4 % ± 1.2 | 11.7 % [10.5; 13.1] | 8.4 % [7.4; 9.6] | 0.1 % [0.0; 0.3] (0 / 2) |
| 14/22 | 2400 | 83.8 % [82.3; 85.3] | 4.93 ± 0.17 | 45.4 % ± 1.2 | 6.5 % [5.6; 7.6] | 8.9 % [7.8; 10.1] | 0.1 % [0.0; 0.3] (0 / 2) |

**Bazen (verdieping 10)**

| variant | gevechten | winst | rondes | HP-verlies | sudden death bereikt | lang | uitkomst anders dan uit (winst→verlies / verlies→winst) |
|---|---|---|---|---|---|---|---|
| uit | 1800 | 5.6 % [4.6; 6.7] | 9.24 ± 0.09 | 98.5 % ± 0.3 | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] | — |
| 10/18 | 1800 | 5.6 % [4.6; 6.7] | 9.24 ± 0.09 | 98.5 % ± 0.3 | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] (0 / 0) |
| 12/20 (huidig) | 1800 | 5.6 % [4.6; 6.7] | 9.24 ± 0.09 | 98.5 % ± 0.3 | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] (0 / 0) |
| 14/22 | 1800 | 5.6 % [4.6; 6.7] | 9.24 ± 0.09 | 98.5 % ± 0.3 | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] | 0.0 % [0.0; 0.2] (0 / 0) |

**Per Slagrij** (variant 12/20 (huidig) tegenover uit)

| Slagrij | groep | gevechten | sudden death bereikt | winst uit | winst 12/20 (huidig) | uitkomst anders | rondes uit | rondes 12/20 (huidig) |
|---|---|---|---|---|---|---|---|---|
| bone×3 | gewoon | 480 | 0.0 % [0.0; 0.8] | 100.0 % [99.2; 100.0] | 100.0 % [99.2; 100.0] | 0.0 % [0.0; 0.8] (0 / 0) | 2.92 ± 0.12 | 2.92 ± 0.12 |
| bone×3 | baas | 360 | 0.0 % [0.0; 1.1] | 6.1 % [4.1; 9.1] | 6.1 % [4.1; 9.1] | 0.0 % [0.0; 1.1] (0 / 0) | 9.31 ± 0.20 | 9.31 ± 0.20 |
| broken+crown+mirror | gewoon | 480 | 0.0 % [0.0; 0.8] | 100.0 % [99.2; 100.0] | 100.0 % [99.2; 100.0] | 0.0 % [0.0; 0.8] (0 / 0) | 2.74 ± 0.12 | 2.74 ± 0.12 |
| broken+crown+mirror | baas | 360 | 0.0 % [0.0; 1.1] | 15.0 % [11.7; 19.1] | 15.0 % [11.7; 19.1] | 0.0 % [0.0; 1.1] (0 / 0) | 9.22 ± 0.20 | 9.22 ± 0.20 |
| blessed+gold+blood | gewoon | 480 | 0.0 % [0.0; 0.8] | 100.0 % [99.2; 100.0] | 100.0 % [99.2; 100.0] | 0.0 % [0.0; 0.8] (0 / 0) | 2.94 ± 0.10 | 2.94 ± 0.10 |
| blessed+gold+blood | baas | 360 | 0.0 % [0.0; 1.1] | 3.1 % [1.7; 5.4] | 3.1 % [1.7; 5.4] | 0.0 % [0.0; 1.1] (0 / 0) | 8.85 ± 0.19 | 8.85 ± 0.19 |
| twin | gewoon | 480 | 0.0 % [0.0; 0.8] | 100.0 % [99.2; 100.0] | 100.0 % [99.2; 100.0] | 0.0 % [0.0; 0.8] (0 / 0) | 3.76 ± 0.16 | 3.76 ± 0.16 |
| twin | baas | 360 | 0.0 % [0.0; 1.1] | 3.6 % [2.1; 6.1] | 3.6 % [2.1; 6.1] | 0.0 % [0.0; 1.1] (0 / 0) | 9.26 ± 0.21 | 9.26 ± 0.21 |
| vuist | gewoon | 480 | 58.5 % [54.1; 62.9] | 18.8 % [15.5; 22.5] | 19.2 % [15.9; 22.9] | 0.4 % [0.1; 1.5] (0 / 2) | 12.74 ± 0.38 | 12.06 ± 0.26 |
| vuist | baas | 360 | 0.0 % [0.0; 1.1] | 0.0 % [0.0; 1.1] | 0.0 % [0.0; 1.1] | 0.0 % [0.0; 1.1] (0 / 0) | 9.54 ± 0.21 | 9.54 ± 0.21 |

**Per buildlaag** (variant 12/20 (huidig) tegenover uit)

| buildlaag | groep | gevechten | sudden death bereikt | winst uit | winst 12/20 (huidig) | uitkomst anders | rondes uit | rondes 12/20 (huidig) |
|---|---|---|---|---|---|---|---|---|
| none | gewoon | 400 | 11.0 % [8.3; 14.4] | 80.0 % [75.8; 83.6] | 80.0 % [75.8; 83.6] | 0.0 % [0.0; 1.0] (0 / 0) | 5.24 ± 0.37 | 5.19 ± 0.36 |
| none | baas | 300 | 0.0 % [0.0; 1.3] | 1.7 % [0.7; 3.8] | 1.7 % [0.7; 3.8] | 0.0 % [0.0; 1.3] (0 / 0) | 9.05 ± 0.23 | 9.05 ± 0.23 |
| blessings | gewoon | 400 | 12.2 % [9.4; 15.8] | 80.0 % [75.8; 83.6] | 80.0 % [75.8; 83.6] | 0.0 % [0.0; 1.0] (0 / 0) | 4.51 ± 0.39 | 4.47 ± 0.38 |
| blessings | baas | 300 | 0.0 % [0.0; 1.3] | 5.7 % [3.6; 8.9] | 5.7 % [3.6; 8.9] | 0.0 % [0.0; 1.3] (0 / 0) | 9.10 ± 0.22 | 9.10 ± 0.22 |
| relics | gewoon | 400 | 10.5 % [7.9; 13.9] | 85.2 % [81.4; 88.4] | 85.5 % [81.7; 88.6] | 0.2 % [0.0; 1.4] (0 / 1) | 5.03 ± 0.37 | 5.01 ± 0.37 |
| relics | baas | 300 | 0.0 % [0.0; 1.3] | 4.7 % [2.8; 7.7] | 4.7 % [2.8; 7.7] | 0.0 % [0.0; 1.3] (0 / 0) | 9.33 ± 0.21 | 9.33 ± 0.21 |
| gear | gewoon | 400 | 10.5 % [7.9; 13.9] | 80.0 % [75.8; 83.6] | 80.0 % [75.8; 83.6] | 0.0 % [0.0; 1.0] (0 / 0) | 4.82 ± 0.37 | 4.77 ± 0.35 |
| gear | baas | 300 | 0.0 % [0.0; 1.3] | 1.7 % [0.7; 3.8] | 1.7 % [0.7; 3.8] | 0.0 % [0.0; 1.3] (0 / 0) | 8.99 ± 0.22 | 8.99 ± 0.22 |
| pet | gewoon | 400 | 16.8 % [13.4; 20.7] | 80.0 % [75.8; 83.6] | 80.0 % [75.8; 83.6] | 0.0 % [0.0; 1.0] (0 / 0) | 6.10 ± 0.58 | 5.72 ± 0.47 |
| pet | baas | 300 | 0.0 % [0.0; 1.3] | 1.7 % [0.7; 3.8] | 1.7 % [0.7; 3.8] | 0.0 % [0.0; 1.3] (0 / 0) | 9.39 ± 0.24 | 9.39 ± 0.24 |
| all | gewoon | 400 | 9.2 % [6.8; 12.5] | 97.2 % [95.1; 98.5] | 97.5 % [95.5; 98.6] | 0.2 % [0.0; 1.4] (0 / 1) | 4.43 ± 0.50 | 4.15 ± 0.41 |
| all | baas | 300 | 0.0 % [0.0; 1.3] | 18.0 % [14.1; 22.7] | 18.0 % [14.1; 22.7] | 0.0 % [0.0; 1.3] (0 / 0) | 9.55 ± 0.22 | 9.55 ± 0.22 |

**Per tegenstander** (variant 12/20 (huidig) tegenover uit)

| tegenstander | groep | gevechten | sudden death bereikt | winst uit | winst 12/20 (huidig) | uitkomst anders | rondes uit | rondes 12/20 (huidig) |
|---|---|---|---|---|---|---|---|---|
| ash_wraith | gewoon | 600 | 9.0 % [7.0; 11.6] | 86.0 % [83.0; 88.5] | 86.0 % [83.0; 88.5] | 0.0 % [0.0; 0.6] (0 / 0) | 4.27 ± 0.30 | 4.25 ± 0.30 |
| chain_knight | gewoon | 600 | 19.0 % [16.1; 22.3] | 83.3 % [80.1; 86.1] | 83.3 % [80.1; 86.1] | 0.0 % [0.0; 0.6] (0 / 0) | 6.87 ± 0.46 | 6.44 ± 0.37 |
| grave_crawler | gewoon | 600 | 15.3 % [12.7; 18.4] | 81.8 % [78.5; 84.7] | 82.2 % [78.9; 85.0] | 0.3 % [0.1; 1.2] (0 / 2) | 5.03 ± 0.34 | 4.97 ± 0.33 |
| mourning_wolf | gewoon | 600 | 3.5 % [2.3; 5.3] | 83.8 % [80.7; 86.6] | 83.8 % [80.7; 86.6] | 0.0 % [0.0; 0.6] (0 / 0) | 3.90 ± 0.26 | 3.88 ± 0.25 |
| pale_toll | baas | 600 | 0.0 % [0.0; 0.6] | 15.7 % [13.0; 18.8] | 15.7 % [13.0; 18.8] | 0.0 % [0.0; 0.6] (0 / 0) | 9.88 ± 0.14 | 9.88 ± 0.14 |
| mother_of_chains | baas | 600 | 0.0 % [0.0; 0.6] | 1.0 % [0.5; 2.2] | 1.0 % [0.5; 2.2] | 0.0 % [0.0; 0.6] (0 / 0) | 9.87 ± 0.14 | 9.87 ± 0.14 |
| extinguished_star | baas | 600 | 0.0 % [0.0; 0.6] | 0.0 % [0.0; 0.6] | 0.0 % [0.0; 0.6] | 0.0 % [0.0; 0.6] (0 / 0) | 7.95 ± 0.14 | 7.95 ± 0.14 |


Rekentijd: 1269 s (niet reproduceerbaar; geen deel van de resultaten).

## Vergelijking met round_ev.py

`Tools/sim_compare.py`: exacte verwachting van `round_ev.py --rounding` met de parameters die de engine gebruikte (tabel hierboven) en de rite-tabel van het profiel uit de content (CORE-rites van `round_ev.py`, bij `expanded` ook `combo.even_row`/`combo.odd_row`, ×1,6, die `round_ev.py` niet kent), tolerantie ±2 % per scenario (PHASE4_PLAN stap 10). Verwachting per ronde = gewone slagen (beste rite per worp; zonder rites voor een kant zonder rites) + Echo-frequentie × Echo-slag; de Echo-frequentie is die van het meetvenster (20 rondes, accumulator vanaf 0).

| ID | gemeten rondeschade | verwacht (round_ev) | afwijking | verwachting binnen het 95 %-interval | gewone slagen gemeten / verwacht | afwijking gewone slagen | Echo per ronde gemeten / verwacht | oordeel |
|---|---|---|---|---|---|---|---|---|
| S1 | 36.30 ± 0.08 | 36.26 | +0.11 % | ja | 36.30 / 36.26 | +0.11 % | 0.00 / 0.00 | ✅ binnen ±2 % |
| S2 | 28.32 ± 0.08 | 28.38 | -0.21 % | ja | 28.32 / 28.38 | -0.21 % | 0.00 / 0.00 | ✅ binnen ±2 % |
| S3 | 33.93 ± 0.08 | 33.97 | -0.14 % | ja | 33.93 / 33.97 | -0.14 % | 0.00 / 0.00 | ✅ binnen ±2 % |
| S5 | 9.20 ± 0.02 | 9.21 | -0.18 % | ja | 9.20 / 9.21 | -0.18 % | 0.00 / 0.00 | ✅ binnen ±2 % |
| S6 | 140.82 ± 0.29 | 141.07 | -0.18 % | ja | 137.05 / 137.29 | -0.18 % | 3.77 / 3.78 | ✅ binnen ±2 % |
| S7 | 100.94 ± 0.21 | 100.90 | +0.04 % | ja | 97.30 / 97.27 | +0.03 % | 3.64 / 3.63 | ✅ binnen ±2 % |
| S8 | 40.57 ± 0.11 | 40.59 | -0.05 % | ja | 40.57 / 40.59 | -0.05 % | 0.00 / 0.00 | ✅ binnen ±2 % |

Resultaat: 7 van 7 scenario's binnen ±2 %.
