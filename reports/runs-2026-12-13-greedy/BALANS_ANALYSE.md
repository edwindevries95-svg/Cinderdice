# Balansmeting met de bot `greedy` (issue #18, O-16)

- Datum: 2026-12-13. Code: `d2ebbd2` plus de bot `greedy` (F5-137). Profiel `core`.
- Besluit van de gebruiker (2026-12-13): "ja voer alles uit". Dat gold voor optie (a) in #18: eerst een eenvoudige strategische bot, daarna beslissen.
- **Er is geen balanswaarde, regel of content gewijzigd.** Dit rapport meet alleen.

## Bronnen

- `report.md` en `runs.csv`: 10.000 runs in de Grafvelden. Dit is `cinder-tool simulate-runs --bot greedy` met alle controles na elke actie.
- `stage2/` en `stage3/`: elk 1.000 runs met een nieuwe held direct in de Verdronken Abdij of de Sterrenkrater.
- Metingen per gevecht met de meettool `fightstats_main.swift.txt` (zie "Meetmethode"):
  - beide bots;
  - dezelfde seeds (`RunSimulationSeeds.release`);
  - dezelfde code.
- Analysescripts: `analyze_fights.py.txt` (tabellen) en `greedy_extra.py.txt` (baas, schaduw, doodsoorzaak).

Alle drie de runs met `simulate-runs` zijn geslaagd:
- 0 fouten;
- elke run eindigt;
- een herhaling van 100 seeds geeft byte-identiek dezelfde runs.

De meettool en `simulate-runs` tellen hetzelfde aantal overwinningen (617 van de 10.000). Ze spelen dus dezelfde runs.

## De bot `greedy`

De bot zit in `GreedyBot`, in `Simulation/GreedyBot.swift`. Hij kiest uit `legalActions()` met vaste regels. Hij kijkt nooit vooruit naar uitkomsten die van een trekking afhangen.

| Fase | Keuze |
|---|---|
| Gevecht | Altijd drinken als het gevecht het vraagt. Dat gebeurt alleen onder 40 % HP (F4-33). |
| Beloning | De gear alleen dragen als de krachtscore stijgt. De zeldzaamste steen kiezen, nooit overslaan. |
| Zegenschrijn | Een van de aangeboden zegeningen, uniform gekozen met de eigen RNG. Nooit overslaan. |
| Smeltkroes | Het laagste vlak van een steen in de Slagrij graveren. Nooit smelten of herschikken. |
| Winkel | In deze volgorde: een drankje (als er een lading mist), dan de gear met de grootste winst in krachtscore, dan een steen die in de Slagrij landt, dan een gravure op het laagste vlak. Nooit herrollen. |
| Events | Een vaste keuze per event. Bij < 50 % HP kiest de bot de heal (Verdwaalde Pelgrim) en vermijdt hij het Dief-gevecht. Wie kan betalen, betaalt goud in plaats van HP of een vloek. |
| Eenentwintig | Niet spelen. |

De krachtscore is aanval × effectieve HP. Hij weegt mee: ATK, trefkans, crits, Speed, max HP, DEF, ontwijking, lifesteal en kill recovery. Het is een heuristiek om gear te vergelijken, geen balansmodel.

**Beperking:** het schaduwgevecht is niet te vermijden. Je landt erop met een worp (S-3), en de bot kiest alleen uit legale acties.

## Uitkomst: runs (Grafvelden, 10.000)

| Grootheid | `random` | `greedy` |
|---|---|---|
| Overwinningen | 6 (0,06 %) | **617 (6,17 %** [5,72; 6,66]) |
| Baas bereikt | 219 (2,2 %) | **2.785 (27,9 %)** |
| Gewonnen gevechten per run | 5,24 | 8,0 |
| Doodsoorzaak: normaal gevecht | 5.689 | 2.865 |
| Doodsoorzaak: schaduwgevecht | 4.019 | **4.350** |
| Doodsoorzaak: baas | 213 | **2.168** |
| Doodsoorzaak: Dief | 73 | 0 |

Doel G6 (SIM-01) is een winstkans van 20–35 % in Stage 1 voor een nieuw profiel. Met greedy is dat 6,2 %. Een echte speler kiest beter dan deze bot, dus 6,2 % is nog een ondergrens. Toch ligt het ver onder het doel.

## Uitkomst: gevechten

### Per soort gevecht (Grafvelden)

| Soort | `random`: winst | `greedy`: n | `greedy`: rondes | `greedy`: 1 ronde | `greedy`: winst [95 %] | `greedy`: HP-verlies bij winst |
|---|---|---|---|---|---|---|
| Baas (Bleke Tollenaar) | 2,7 % | 2.785 | **3,23** | 15,1 % | **22,2 %** [20,7; 23,7] | 34,4 % |
| Schaduwwacht | 24,8 % | 12.337 | 2,04 | 36,7 % | **64,7 %** [63,9; 65,6] | 18,1 % |
| Duel | 54,6 % | 9.310 | 2,34 | 20,9 % | 67,0 % | 31,7 % |
| Normaal | 89,0 % | 65.944 | 2,34 | 21,9 % | 95,7 % | 10,4 % |
| Dief | 92,6 % | 2.050 | 1,78 | 36,6 % | 99,9 % | 8,4 % |

### Baasgevecht (G4: 7–12 rondes, krap winbaar)

Gemiddeld bij de start van het baasgevecht:
- HP: 70,2 % van max HP;
- max HP: 124;
- drankjes: 1,95. Daarvan drinkt de held er gemiddeld 0,96.

| HP bij de start | n | winst [95 %] | rondes |
|---|---|---|---|
| < 50 % | 585 | 8,9 % [6,8; 11,5] | 2,08 |
| 50–75 % | 887 | 13,9 % [11,7; 16,3] | 3,07 |
| ≥ 75 % | 1.313 | **33,7 %** [31,2; 36,3] | 3,85 |

- Verdeling van de rondes: 1: 421, 2: 597, 3: 634, 4: 584, 5: 299, 6: 156, 7: 61, 8 of meer: 33.
- Bij winst duurt het gevecht 4,12 rondes, bij verlies 2,98.

**Conclusie G4.** Ook met een strategische bot is G4 niet gehaald. Het gevecht duurt 3,2 rondes in plaats van 7–12, en de held wint 22 %. Een held die vol aankomt, wint 34 %; dat ligt dicht bij "krap winbaar".
- De duur is het grootste probleem. Bij winst duurt het gevecht ook maar 4,1 rondes, dus de held doet genoeg schade.
- Met de kunstmatige held van stap 10 was de pure schaderace 7,9 rondes. Een echte build haalt dus meer schade dan die held.
- Het gevecht is kort aan beide kanten: de baas doodt snel, en een opgebouwde held ook.
- Dit bevestigt de factoranalyse van stap 10 (BALANCING §13.2): het probleem is overleven tegen de baasschade, plus de halvering van drankjes.

### Schaduwgevecht

| HP bij de start | n | winst | gem. verdieping |
|---|---|---|---|
| < 50 % | 4.313 | 37,3 % | 7,5 |
| ≥ 50 % | 8.024 | 79,5 % | 7,6 |

- Met betere keuzes stijgt de winst tegen de Schaduwwacht van 25 % naar 65 %.
- Toch blijft het schaduwgevecht de grootste doodsoorzaak (4.350 van de 9.383 nederlagen).
- Een derde van de schaduwgevechten begint onder 50 % HP. De held landt erop met een worp en kan er niet omheen.

### Normale gevechten (G3)

Op verdieping 1 met greedy:
- Asgeest 2,05 rondes;
- Rouwwolf 2,03;
- Grafkruiper 2,03;
- Ketenknecht 2,90.

Na F5-134 (HP 48/54) halen alle vier G3 (2–4 rondes).

Op latere verdiepingen worden normale gevechten met greedy korter: 2,66 rondes op verdieping 4, maar 1,53 op verdieping 10 (60 % in één ronde). Met `random` blijft het rond 2,2–2,9.

Een opgebouwde held loopt dus uit op de normale vijanden, maar niet op de baas. Dat is een aanwijzing voor de schaalcurve (BALANCING §4). Het is geen besluit.

### Stage 2 en 3 met een nieuwe held (1.000 runs elk)

| Stage | Bot | Baas bereikt | Overwinningen | Gewonnen gevechten per run | Winst in normale gevechten |
|---|---|---|---|---|---|
| Verdronken Abdij | greedy | 9 | 0 | 2,11 | 68,3 % |
| Sterrenkrater | greedy | 0 | 0 | 0,19 | 14,9 % |

- Een nieuwe held zonder build maakt in Stage 2 en 3 geen kans.
- Een run speelt één Stage (F5-127), en het vrijspelen en de metaprogressie volgen in Fase 7.
- Of een run in Stage 2–3 met een sterkere start moet beginnen (profiel, erfstukken) of dat de Stage zelf te zwaar is, is een ontwerpvraag voor Fase 7. Deze meting kan het niet beslissen.

## Meetmethode

- De meettool speelt dezelfde seeds met dezelfde bot (`RunBot`), zonder probe en zonder roundtrip. Die veranderen de run niet: SIM-RUN-02 en SIM-RUN-07.
- Per gevecht schrijft de tool:
  - vijand en soort gevecht;
  - verdieping en rondes;
  - uitkomst;
  - HP en drankjes aan het begin en het einde;
  - max HP.
- Een gevecht telt als winst als `stats.combatsWon` stijgt tijdens dat gevecht.
- De vergelijking met `random` is opnieuw gemeten op dezelfde code (na F5-134 en F5-136). De cijfers van `c986a44` gelden voor de oude content.

## Opties voor O-16 (keuze bij de gebruiker)

> **Vervolg (F5-139):** optie (c) is uitgevoerd. De varianten en de nieuwe opties (A)–(E) staan in `BAAS_VARIANTEN.md`.

- **(a) Baas-ATK omlaag en baas-HP omhoog** (D21: HP × 8, ATK × 1,2). Doel: het gevecht duurt langer zonder dat de winstkans daalt. Met de meettool hierboven kan ik varianten in het geheugen meten, bijvoorbeeld ATK × 1,0 met HP × 9 of × 10.
- **(b) De Tollenaar-halvering van drankjes verzachten** (F4-70, × 0,5 → × 0,75). Dit was in stap 10 de grootste factor voor overleven. Het verlengt het gevecht weinig.
- **(c) Eerst varianten meten, dan beslissen.** Ik meet (a) en (b), apart en samen, met de greedy bot op dezelfde 10.000 seeds. Dan kies jij met cijfers. **Aanbeveling.** Er verandert niets aan de balans tot jij kiest.

Los daarvan:
- **Schaduwgevecht:** 4.350 nederlagen bij greedy. Mogelijke richtingen zijn de schaduwbonus of het niveau van de Schaduwwacht, of de held vooraf waarschuwen. Dat is een aparte vraag.
- **G6:** 6,2 % runwinst. Dat volgt grotendeels uit O-16 en het schaduwgevecht. Opnieuw meten na een besluit over O-16.
