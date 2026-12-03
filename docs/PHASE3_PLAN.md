# Fase 3 — Dobbelsteensystemen: implementatieplan

Status: **gebouwd; Linux groen (2026-12-03), macOS-bevestiging open** · basis: DEVELOPMENT_ROADMAP v1.1 Fase 3, GAME_DESIGN §4.2–§4.4 en §5,
TECHNICAL_ARCHITECTURE v1.1 §5.3, §5.4, §6, §7.2, CONTENT_CATALOG §5–§6, BALANCING §5 en §12,
TEST_STRATEGY v1.1. Toolchain: Swift 6.0.3 (Linux) + Mac-run aan het einde.

## Uitgangspunten
- **Geen CombatEngine.** Fase 3 levert een zelfstandig dobbelsteensysteem: definities, instanties, de
  Slagrij, de RollPipeline, de ComboDetector en de Smeltkroes. Het gevecht (slagen, schade, statussen) is
  Fase 4. Wat een steen ín een slag doet (bijv. Gouden Steen ×0,75, schildvlak, vuurvlak), wordt in
  Fase 3 **declaratief vastgelegd** in de content, maar pas in Fase 4 uitgevoerd. Dat wordt zo
  gerapporteerd.
- **Alleen declaratieve content.** Speciaal gedrag van stenen staat als gesloten vocabulaire in de
  content (`die.rule`, `die.counters`, `die.pathFaces`, `die.engravable`), niet als `if id == …` in code.
  Combinaties zijn tabelgedreven uit `combo.*` en `rite.*`.
- **Alle getallen in BalanceConfig** (of in het `balance`-blok van een record, CATALOG §0.1).
- **Determinisme:** elke steen trekt in stap 1 precies één getal uit de stream van zijn context
  (`combat`, `movement`, `minigame`). Dezelfde seed + dezelfde state ⇒ hetzelfde `RollResult`.
- **Savegame:** `DieInstance` (TECH §7.2) bestaat al; Fase 3 verandert het schema niet (v1 blijft).
  Tellers per vlak worden `"<naam>.<vlak>"` in `counters` (bijv. `growth.3`).
- **Profielen:** core-content laadt overal; EXP-stenen, -vlakken, Even/Oneven Rij, Asvloed en de
  Wegrites alleen in expanded/lab. Gedrag dat een flag vereist (Padstenen X1, Voortekenslot X4, Asgloed
  X2, Tekens), is uit zonder die flag.

## Ontwerpbesluiten die Fase 3 nodig heeft (worden A-aannames in DECISION_LOG)
| # | Vraag | Besluit |
|---|---|---|
| F3-1 | Waarde van een ★-vlak dat niet geëvalueerd wordt (meer dan `caps.wildcardsEvaluatedMax`) | de `value` van het vlak in de content (Sterrensteen: 1) |
| F3-2 | Herschikken en gravures | een gravure hoort bij het vlak en verhuist mee |
| F3-3 | Waar Spiegel van kopieert | hoogste basiswaarde (stap 2) van de andere Slagstenen, behalve Spiegels, Tweelingen en stenen die ★ gooiden |
| F3-4 | Padstenen in `core` (geen X1) | twee virtuele stenen uit `structure.defaultPathDice` (BalanceConfig) |
| F3-5 | Beste rite bij gelijke schade én gelijke rang | de rite met het laagste ID (alleen voor determinisme) |
| F3-6 | Rondeschade voor de rite- en ★-keuze vóór Fase 4 | Σ waarde × rite-mult op scorende stenen + Σ waarde van de rest (= `combo_odds.py`). Fase 4 vervangt dit door de StrikeResolver via een protocol (`RollEvaluator`) |
| F3-7 | `combo_odds.py` breekt gelijke schade af op de naam van de rite | gerepareerd: op rang (GAME_DESIGN §5.5); de oude en nieuwe verdeling worden gerapporteerd |
| F3-8 | Wijzigingen op een steen met eigen Padvlakken (Bloedsteen) | `faceOverrides` (herschikken, vloek, vlakbeitel) vervangen alleen `die.faces`; gravures en tellers gelden per vlakindex in elke context |
| F3-9 | Wat een Smeltkroes-actie doet als hij niet kan | altijd `throws` zonder wijziging; een vloek op een vlak van 0 doet niets (`false`), Graveertekens of tellers boven het plafond gaan verloren en dat wordt teruggegeven |
| F3-10 | Lege Padslot met X1 | de bewegingsworp gebruikt voor die slot de standaardsteen uit `structure.defaultPathDice`; het Voortekenslot telt nooit voor de beweging |
| F3-11 | Waar een nieuwe steen landt | eerste vrije plek in volgorde Slagrij (als de slotkosten passen) → Padslot → reserve; geen plek = fout (de keuze smelten/weigeren is Fase 5) |
| F3-12 | Reroll en afgeleide waarden | een reroll trekt één nieuw getal voor die ene steen en rekent stap 2+ opnieuw uit voor de hele worp (een Spiegel volgt de nieuwe waarde); elke steen trekt in stap 1 ook als zijn waarde later vervangen wordt (Spiegel), zodat de RNG-volgorde niet van de inhoud van de rij afhangt |
| F3-13 | Hoe de Prismasteen een straat vult | met een Prismasteen in de worp mag een straat één waarde missen (ook aan de rand, één gat per straat, ook met meerdere prisma's; zoals `relic.prism_shard`); de aanwezige stenen scoren, de prisma houdt zijn eigen waarde |
| F3-14 | Wegrite bij gelijke rang | de rite met het laagste ID (gelijke rang komt in de huidige tabel alleen voor bij patronen die elkaar uitsluiten) |
| F3-15 | Wijzigers op een ★ | een ★ heeft vóór stap 6 geen waarde en wordt in stap 4–5 overgeslagen |
| F3-16 | Budget van een wijziger die meerdere stenen raakt | elke gewijzigde steen telt als één keer vuren (per broninstantie, effect-index en scope) |
| F3-17 | Welke wijziger in stap 4 en welke in stap 5 | een worp van kant X luistert naar zijn eigen worptrigger (`onCombatRoll` held, `onEnemyRoll` vijand); wijzigers van X zelf = stap 4, van de tegenstander = stap 5; de aanroeper levert ze in TECH §5.3-volgorde |

## Stappen
| Stap | Inhoud | Bestanden (nieuw/gewijzigd) | Tests | Acceptatie |
|---|---|---|---|---|
| 1 | **Schema**: `DieData` (+`pathFaces`, `engravable`, `rule`, `counters` als `CounterSpec`), `FaceData` (+`role`), nieuwe getypeerde kinds `combo` en `rite` (`ComboData`: context, patroon, rang, minimum, scorend), `NumberRef` (getal, `{placeholder}` of `@balance.pad`); validator **CV-15** (steenregels) en **CV-16** (combinaties) | `Content/ContentDefinition.swift`, `Content/DiceSchema.swift`, `RecordParser`, `ContentValidator` | CV-15, CV-16 met kapotte fixtures | bestaande 69 tests groen; elke regel vangt zijn fixture |
| 2 | **Content**: alle 9 vlakken, 13 Slagrites, 11 Wegrites, 25 heldstenen en 7 vijand-/systeemstenen `ready` met EN + NL; balanssleutels `structure.defaultPathDice`; `combo_odds.py` tie-break op rang + `--json` | `Packs/*/{die,face,combo,rite}.json`, `loc/*`, `balance.json`, `Tools/combo_odds.py`, fixture `combo_odds.json` | CV op alle packs; 387 ID's | 0 fouten in core/expanded/lab; 387 ID's |
| 3 | **Steenmodel + Smeltkroes**: effectieve vlakken (overrides + gravures + tellers), natuurlijk maximum, gravure (≤ 3, vlak ≤ 9), herschikken, smelten (goud uit BalanceConfig), vloek, Graveertekens (max 3); EXP: vlakbeitel, elementinleg, snoeien (alleen met de juiste flag); tellers met plafond | `Dice/DieModel.swift`, `Dice/Crucible.swift` | UT-DIE-04..07, UT-DIE-11..12 | alle plafonds uit BalanceConfig; fouten als `throws`, nooit stil |
| 4 | **Slagrij, reserve, Padslots**: capaciteit per verdieping (3→4→5, D19), slotkosten (Tweeling 2), contexten, Voortekenslot (X4), verplaatsen alleen buiten gevechten, Vuist bij 0 Slagstenen | `Dice/DiceLoadout.swift` | UT-DIE-01..03, 08..10 | ongeldige zetten gooien; state blijft consistent |
| 5 | **RollPipeline** stap 1–3, 6, 7: gooien per stream, basis, Spiegel/Tweeling/Zandloper, clamp, natuurlijk max, `RollTrace`, reroll (`rerollable`), contextvlakken (Bloedsteen), vijandstenen en Lotsteen | `Dice/RollPipeline.swift`, `Dice/RollTypes.swift` | UT-PIPE-01..04, 06, 08..10, 12..13 | zelfde seed + state ⇒ zelfde resultaat |
| 6 | **ComboDetector + Slagrites + Wegrites**: tabelgedreven patronen, scorende stenen, beste rite (schade, dan rang), ★-keuze (brute force ≤ 6², gelijk → laagste), Prismasteen (één gat), Tweeling telt als 2; Wegrites met prioriteit (EXP) | `Dice/ComboDetector.swift`, `Dice/RollEvaluator.swift` | UT-COMBO-01..09, UT-PIPE-07, 11 | exacte verdeling = `combo_odds.py` (6ⁿ opgesomd); Monte Carlo via de pipeline ±0,5 pp |
| 7 | **Wijzigers stap 4–5 + TriggerBudget**: `dieValueAdd`/`setDieValue` uit content-effecten (doel `each`/`lowest`/`highest`, condities `valueIs`, `faceIs`, `dieIs`, `dieTag`, `chance`, `and`/`or`/`not`), volgorde held → vijand, budgetten per scope, recursiediepte 1, trigger-events uit stap 7 (alleen gemeld) | `Dice/DiceModifiers.swift`, `Effects/TriggerBudget.swift` | UT-PIPE-05, UT-BUD-01..02 | budget wordt nooit overschreden; events met diepte ≥ 1 vuren niets |
| 8 | **Integratie**: save/load van aangepaste stenen (SV-17), fixtures v1 laden nog, profielen, property-tests PT-01..03, determinisme DT-08, `ci.sh`, docs, BALANCING §5 status B → U | `IntegrationTests`, `DicePropertyTests`, docs | SV-17, PT-01..03, DT-08, INT-04 | `ci.sh` groen op Linux + Mac |

## Test-ID's
Bestaand (TEST_STRATEGY §4): UT-DIE-01..10, UT-PIPE-01..09, UT-COMBO-01..08, PT-01..03, UT-BUD-01..02.
Nieuw: CV-15, CV-16, UT-DIE-11..12, UT-PIPE-10..13, UT-COMBO-09, SV-17, DT-08, INT-04.

## Wat bewust níet in Fase 3 zit
Slag- en schadeberekening (StrikeResolver), schild, statussen, elementen, Echo, Counter, goud bij een
kill, Asgloed als resource (X2), Wegrite-ladingen uitvoeren (X3), groei-triggers van Ziel/As uitvoeren
(de tellers en hun plafonds wel), de Eenentwintig-minigame. De content van die effecten staat er wel.

## Risico's
| Risico | Maatregel |
|---|---|
| Speciale regels lekken als `if id ==` in code | gesloten `die.rule`-vocabulaire + test die broncode op content-ID's controleert |
| Rite-keuze in Fase 3 ≠ schade in Fase 4 | `RollEvaluator`-protocol; Fase 4 levert de echte evaluator |
| Effectvorm van slag-effecten blijkt in Fase 4 anders | alleen namen zijn nu gevalideerd; vorm aanpassen is een contentwijziging |
| 125+ nieuwe teksten | generator-script, EN + NL verplicht door CV-11 |

## Resultaat (2026-12-03)
Alle acht stappen zijn gebouwd en gecommit. `Tools/ci.sh` op Linux x86_64 (Swift 6.0.3): **147/147 tests**
(146 CinderCore + 1 CinderExpansion), 0 validatiefouten in core/expanded/lab, 387 ID's (ready 71, stub 316).
**macOS:** t/m stap 7 groen (139/139). De macOS-run van de eindstand staat open; verwacht: 147/147, contenthashes core
`9c4b952a…`, expanded `068680ea…`, lab `66163ea4…`, en de golden worpen van DT-08 slagen. Pas daarna is Fase 3 definitief afgerond.

**Gebouwd en getest**
| Onderdeel | Code | Tests |
|---|---|---|
| Schema + validatie | `Content/DiceSchema.swift`, `ContentValidator` (CV-15, CV-16) | `DiceSchemaTests`, `DiceContentTests` |
| Content | 9 vlakken, 13 Slagrites, 11 Wegrites, 25 held- en 7 vijand-/systeemstenen `ready` (EN + NL) | `DiceContentTests` |
| Steenmodel + Smeltkroes | `Dice/DieModel.swift`, `Dice/Crucible.swift` | UT-DIE-04..07, 11..12 (`CrucibleTests`), PT-03 |
| Slagrij, reserve, Padslots, Voortekenslot | `Dice/DiceLoadout.swift` | UT-DIE-01..03, 08..10 (`DiceLoadoutTests`) |
| RollPipeline stap 1–3, 6, 7 | `Dice/RollPipeline.swift`, `Dice/RollTypes.swift` | UT-PIPE-01..04, 06, 08..10, 12..13 |
| ComboDetector, Slagrites, Wegrites, ★ | `Dice/ComboDetector.swift`, `Dice/RollEvaluator.swift` | UT-COMBO-01..09, UT-PIPE-07, 11, PT-02 |
| Wijzigers stap 4–5, events stap 7, TriggerBudget | `Dice/DiceModifiers.swift`, `Effects/TriggerBudget.swift` | UT-PIPE-05, UT-BUD-01..02, PT-01 |
| Integratie | — | SV-17, DT-08 (incl. golden worpen), INT-04 (`DiceIntegrationTests`) |

**Alleen ontwerp/schema (bewust niet uitgevoerd)**
- Slag- en gevechtseffecten (`bonusDamage`, `modifyStrike`, schild, statussen, elementen, Echo, Counter,
  goud bij een kill): de content staat er, de uitvoering volgt in Fase 4. `SumEvaluator` is een tijdelijke
  `RollEvaluator`; Fase 4 levert de echte schade-evaluator.
- Runcondities (`hpBelowPct`, `floorGte`, `isBoss`, `isElite` …): gooien een fout in de pipeline tot Fase 4.
- Trigger-events worden alleen gemeld; luisteraars uitvoeren is Fase 4.
- Wegrite-ladingen (X3), groei-triggers van Ziel/As (de tellers en plafonds wél), Asgloed (X2),
  de Eenentwintig-minigame, `sixth_finger`/`chain_link`, betaalde gravure, het Voortekenslot vrijspelen via meta.
