# Cinderdice

> **Dobbelstenen bepalen hoe je speelt. Stats versterken hoe goed je speelt.**

Cinderdice is een dark-fantasy **dobbelsteen-roguelite-RPG** voor macOS (Swift 6, SwiftUI, Apple Silicon),
volledig **offline**. Het is een persoonlijk project: geen aankopen, geen advertenties, geen premium valuta.
Alles wordt verdiend door te spelen.

Het spel bouwt voort op de gameplay van *Heroll: Dice Roguelike*: een rond bord, bewegingsdobbelstenen,
vakjes, automatische gevechten, uitrusting, zegeningen, relics, gezellen, oplopende verdiepingen en bazen.
Daarbovenop heeft Cinderdice eigen systemen. Er is een dobbelsteengevecht (**Dobbelslag**), en je hebt
combinaties (**rites**). Je bouwt je dobbelstenen uit en speelt meta-progressie over lange tijd vrij.

| | |
|---|---|
| **Platform** | macOS 14+ (Apple Silicon); de spelkern bouwt en test ook op Linux |
| **Taal** | Swift 6 (strict concurrency), SwiftUI voor de app (vanaf Fase 5) |
| **Status** | Fase 1–4 gereed (Fase 4 afgerond bij `ddd4e25`; open balansvragen O-3, O-16, O-17 volgen met echte runs in Fase 5) · **Fase 5 (bord en runstructuur) in uitvoering:** plan [docs/PHASE5_PLAN.md](docs/PHASE5_PLAN.md); stap 5.1 (bord en beweging, F5-13), 5.2 (RunManager, `legalActions()`, savegame v3; F5-14..F5-17) en 5.3 (Poort, Stille Weg, Zegenschrijn, Bloedpad, Smeltkroes; gevechten via de RunManager; F5-18..F5-26) gereed en goedgekeurd; 412/412 tests groen op Linux en macOS (macOS gelijk aan Linux bij elke build); enige CI `Tools/ci_fast.sh` (F5-27; `Tools/ci.sh` uitgefaseerd, F5-28, F5-28); DT-10 zonder vast bouwpad (F5-29, issue #24); `SaveV2FreezeTests` los van de gedeelde tijdelijke map (F5-30, issue #25); Linux en macOS groen bij `eefb8b3` (412/412, identieke contenthashes); issue #21 afgehandeld (F4-47..F4-68 aanvaard, DECISION_LOG v1.42); stap 5.4 (beloningen en drops) in uitvoering: F5-31..F5-50 besloten (V1–V14, P1–P4: fase `reward`, beloning bij `finishCombat`, goud, drops, gear-generatie, legendarisch tijdelijk zeldzaam, steenpool, keuzeacties, Mac-controle); implementatieplan akkoord; 5.4-1 (goud en helpers, `Rewards/RewardRules`) gereed en goedgekeurd: 418/418 op Linux en macOS bij `5e3e4ba`; 5.4-2 (acht gear-bases ready, CV-19, `Rewards/GearFactory`, golden opnieuw; F5-51) gereed en goedgekeurd: 426/426 op Linux en macOS bij `47f7d37`, identieke contenthashes; 5.4-3 (steenpool en -opties, `Rewards/DieDropFactory`, F5-52) gereed en goedgekeurd, 5.4-4 (`Rewards/RewardGenerator`, volledige trekvolgorde, F5-53) gereed en goedgekeurd, 5.4-5 (savegame v3 met `pendingReward` en fase `reward`, F5-54; macOS groen bij `f6d0dbf`) met de aanvulling F5-55 (strenge sleutels in `pendingReward`, geen legendarisch aanbod), 452/452 tests op Linux en macOS (`f37d21b`, identieke contenthashes); 5.4-6 (beloning in de RunManager-stap `finishCombat`, keuzeacties in fase `reward`, UT-LINT-03; F5-57) gereed op Linux, met F5-56 (issue #31: Sintel, Vorst en Storm tot en met Fase 8 buiten de steendrop-pool); 466/466 tests op Linux en macOS (`005885c`, identieke contenthashes); 5.4-7 (integratie, regressie en documentatie: hele runs, opslaan en hervatten, RNG; F5-58) gereed; 473/473 tests op Linux en macOS (`d818b96`, identieke contenthashes); **stap 5.4 definitief goedgekeurd** (2026-12-07); stap 5.5 (Smous, Nachtmarkt, gravure-dienst): plan, besluiten (F5-59..F5-67) en Engelse teksten akkoord; 5.5-1 (prijsregels, F5-68) goedgekeurd; 5.5-2 (stream-parameter, F5-69) goedgekeurd; 5.5-3 (ShopGenerator, F5-70) goedgekeurd; 5.5-4 (savegame: fase `shop` en `pendingShop`, F5-71) en 5.5-4a (issue #28 gesloten: geen balansgrens op een opgeslagen Zegenschrijn-keuze, F5-72) gereed; 511/511 tests op Linux en macOS (`4d86305`, identieke contenthashes); 5.5-4b (issue #35 gesloten: gewijzigde `boardSize` maakt een lopende run bewust incompatibel, F5-73) gereed en goedgekeurd; 517/517 tests op Linux en macOS (`f6c2ad5`, identieke contenthashes); 5.5-4c (issue #36 gesloten: een run boven de nieuwe laatste verdieping is bij het laden incompatibel, F5-74) gereed en goedgekeurd; substap 5.5-4 afgerond: 524/524 tests op Linux en macOS (`d2864f5`, identieke contenthashes); 5.5-5 (Smous en Nachtmarkt ready, Engelse teksten, nieuwe contenthashes, F5-75) gereed en goedgekeurd: 526/526 tests op Linux en macOS (`2df623c`, identieke contenthashes); 5.5-6 (landen opent de winkel, winkelacties, F5-76) afgerond: 546/546 op Linux en macOS (`e1b5c36`, identieke contenthashes); issue #27 (compilerwaarschuwing in `CrucibleTests`) opgelost bij `a00a610`; 5.5-7 (integratie en regressie: INT-SHOP-01..05, F5-77) gereed; **stap 5.5 definitief afgerond**: 551/551 op Linux en macOS (`75266f5`, identieke contenthashes); stap 5.6 (events) voorbereid: besluiten F5-78..F5-87, docs-commit `e3769f1` op Linux en macOS groen (551/551); 5.6-1 (`EventCycle`, F5-88) gereed: 567/567 op Linux en macOS (`eb1a158`); 5.6-2 (`EventRules`, F5-89; issue #43 → F5-90, gesloten) gereed: 596/596 op Linux en macOS (`6b6e6d2`); 5.6-3 (savegame voor events, F5-91) gereed: 609/609 op Linux en macOS (`9f9296c`, identieke contenthashes); voorstel 5.6-4 beoordeeld (F5-92: Engelse teksten akkoord, Dief blijft stub met `scaling.thief`, optielabels in de desc; issue #44 voor de NL-ontwerpnotatie); 5.6-4 (eventcontent, Engelse teksten, `scaling.thief`, CV-20; F5-93) gereed: 617/617 op Linux en macOS (`db37ccb`, identieke contenthashes), issue #45 gesloten; issue #44, eerste stap (zes NL- en twee EN-teksten zonder ontwerpnotatie, F5-94) gereed: 620/620 op Linux en macOS (`c35d15a`), nieuwe contenthashes, balans gelijk; 5.6-5 (events spelen: Voorteken en Onheil, eventacties, vervolg via `reward`/`choice`, vloek schrijven en aftellen; F5-95) afgerond bij `9e27c8a`: 632/632 op Linux en macOS, contenthashes en golden ongewijzigd; 5.6-6 (Dief-gevecht met terugbetaling + 20, Ketenvloek in elk gevecht; F5-96) afgerond bij `eb981c8`: 639/639 op Linux en macOS, nieuwe contenthashes (balans gelijk), golden opnieuw na vergelijking; 5.6-7 (INT-EVT-04/05, DT-05 voor events; F5-97, alleen tests) afgerond bij `819eaca`: 642/642 op Linux en macOS; stap 5.6 afgerond; 5.7 blok 1 (Bouwveld met bakens en bakengoud, Fortuinrad; Gokkerskrocht nog inert; F5-99..F5-105) afgerond bij `366dba1`: 662/662 op Linux en macOS, nieuwe contenthashes (balans gelijk), golden opnieuw na vergelijking; 5.7 blok 2 (Eenentwintig in de Gokkerskrocht, F5-106) afgerond bij `607a2e5`, tests versterkt bij `b57e6c6` (mutaties B16 en B24): 679/679 op Linux en macOS, mutaties B01–B24 gevangen, contenthashes en golden ongewijzigd; **stap 5.7 afgerond**; P2 (app-skelet) gestart: plan [docs/P2_PLAN.md](docs/P2_PLAN.md) (F5-107), P2-1 (documentatie) gereed; P2-2 (`CinderSession`: GameSession, EventPlayer, app-teksten NL en EN; F5-108) afgerond bij `b5d92b9`: 700/700 op Linux en macOS, mutaties P01–P27 gevangen; P2-3 (app-schil, F5-109): `SessionSetup` gereed op Linux, daarna het Xcode-project |
| **Tests** | `Tools/ci_fast.sh` (standaard-CI, F5-27): **551/551 groen** op Linux (Swift 6.0.3) en macOS arm64 (Swift 6.4.2) bij `75266f5` en `e3769f1`: testinventaris 551 = 551, identieke contenthashes, geen compilerwaarschuwingen; 5.6-1: **567/567 groen** op Linux en macOS (`eb1a158`); 5.6-2: **596/596 groen** op Linux en macOS (`6b6e6d2`); 5.6-3: **609/609 groen** op Linux; 5.6-4: **617/617 groen** op Linux en macOS (`db37ccb`); issue #44, eerste stap: **620/620 groen** op Linux en macOS (`c35d15a`); 5.6-5: **632/632 groen** op Linux en macOS (`9e27c8a`); 5.6-6: **639/639 groen** op Linux en macOS (`eb981c8`); 5.6-7: **642/642 groen** op Linux en macOS (`819eaca`); 5.7 blok 1: **662/662 groen** op Linux en macOS (`366dba1`): testinventaris 662 = 662, identieke contenthashes; 5.7 blok 2: **679/679 groen** op Linux en macOS (`b57e6c6`): testinventaris 679 = 679 (678 CinderCore + 1 CinderExpansion), identieke contenthashes; P2-2: **700/700 groen** op Linux en macOS (`b5d92b9`): testinventaris 700 = 700 (678 CinderCore + 1 CinderExpansion + 21 CinderSession), identieke contenthashes; P2-3 (`SessionSetup`): **708/708 groen** op Linux; P2-3 deel 2 (`UIText`, app-schil): **711/711 groen** op Linux en macOS (`c0b2d66`), mutaties 25/25 op Linux; de app bouwt zonder compilerwaarschuwingen en UX-07 (P2-3) is afgevinkt |
| **Content** | 387 content-ID's in packs; 115 `ready` in `expanded` en `lab` (77 in `core`), de rest `stub` |
| **Documentatie** | Nederlands; code en identifiers in het Engels |

---

## Inhoud

1. [Het spel in het kort](#1-het-spel-in-het-kort)
2. [Een run](#2-een-run)
3. [Het dobbelsteensysteem](#3-het-dobbelsteensysteem)
4. [Dobbelslag: het gevecht](#4-dobbelslag-het-gevecht)
5. [Builds en archetypen](#5-builds-en-archetypen)
6. [Projectstatus en roadmap](#6-projectstatus-en-roadmap)
7. [Wat er nu gebouwd is](#7-wat-er-nu-gebouwd-is)
8. [Architectuur](#8-architectuur)
9. [Aan de slag: bouwen, testen, proberen](#9-aan-de-slag-bouwen-testen-proberen)
10. [Testen en kwaliteitsbewaking](#10-testen-en-kwaliteitsbewaking)
11. [Hulpscripts](#11-hulpscripts)
12. [Documenten](#12-documenten)
13. [Werkwijze en conventies](#13-werkwijze-en-conventies)
14. [Woordenlijst](#14-woordenlijst)

---

## 1. Het spel in het kort

*"Elke worp leidt je verder over de Asring, en elke ronde wordt hij donkerder."*

Je bent een naamloze **Dobbelaar** die de **Asring** bewandelt: een vervloekte cirkel rond een gedoofde ster.
Elke verdieping wordt de ring gevaarlijker. Aan het einde wacht een **Asvorst**.

### De hoofdregel
- Elke belangrijke uitkomst komt uit een worp: waar je landt, hoe hard je slaat, welke combinatie je maakt en
  welke effecten afgaan.
- Statistieken **wijzigen** dobbelsteenresultaten (schaal, bodem, crit, trefkans, extra slagen). Ze
  **vervangen** ze nooit.
- "Eén stat stapelen" is nooit de beste strategie. Plafonds en de Defense-formule zorgen voor afnemende
  meeropbrengst, en elk archetype heeft een dobbelsteenkern.

### Pijlers (in volgorde van prioriteit)
1. **Dobbelstenen centraal**: welke stenen je gebruikt, verbetert, opstelt en in reserve houdt.
2. **Herkenbaar Heroll**: het bord, de verdiepingen, automatische gevechten, het item-ecosysteem.
3. **Builds met echte identiteit**: andere dobbelsteencombinaties geven andere speelstijlen, met sterktes
   én zwaktes.
4. **Risico en beloning**: steeds kiezen tussen zekerheid en een gok.
5. **Leesbaarheid**: elke worp, rite en slag is uit te leggen (worp-trace, slag-trace, gevechtslog).
6. **Respect voor je tijd**: snelheidsregeling, runs van 25–40 minuten, altijd te hervatten.

### Scope en profielen
De release bevat **CORE + EXPANSION**. De indeling bepaalt alleen de bouwvolgorde en de stabiliteitseisen.

| Profiel | Inhoud |
|---|---|
| `core` | de regels zonder EXPANSION: geen rerolls, 2 standaard Padstenen, max 5 slots, multiplier-plafond ×6 |
| `expanded` | de release: alle EXPANSION-systemen, max 6 slots, multiplier-plafond ×8 |
| `lab` | experimenteel, alleen in debugbuilds; mag `core` en `expanded` nooit beïnvloeden |

De speler kiest geen profiel. `core` is de regressiebaseline van de techniek.

---

## 2. Een run

```
PROFIEL ─► NIEUWE RUN: kies Stage · gezel · (startoptie) · (Asniveau) · relic-loadout (meta)
RUN = 1 Stage = 10 verdiepingen + baas
 └─ Verdieping (één ronde over het bord, 24 vakjes)
     └─ Beurt
         1. Bewegingsworp (2 Padstenen; EXP: + Voortekensteen)
         2. (EXP) Asgloed: een Padsteen opnieuw gooien
         3. Lopen → passeer-effecten (Poort, bakens)
         4. Landingsvakje → gevecht · event · winkel · zegen · minigame · Smeltkroes
         5. Beloning of keuze → Slagrij-editor
     └─ De Poort passeren → verdieping +1, drankjeslading +1, heal 10%
     └─ Verdieping 4 en 8: Slagrij +1 slot
     └─ Elke 3e verdieping: de Smous is er
     └─ Vanaf verdieping 5: Asvorst-schaduwen
 └─ Na verdieping 10: baasgevecht (2 fasen; Asniveau 6+: 3)
 └─ Einde: overwinning of nederlaag → afrekening → profiel
```

- **Bord**: vierkant, 24 vakjes. De hoeken zijn de Poort, het Bouwveld, de Nachtmarkt en de Gokkerskrocht. Bij
  elke nieuwe verdieping wordt de helft van de zijvakjes opnieuw getrokken.
- **Stages**: De Grafvelden, Het Verdronken Klooster, De Sterkrater (core) en De Asroos-tuin (expansion). Ze
  worden op volgorde ontgrendeld, elk met een eigen vijandpool en baas.
- **Risico**: de Gokkerskrocht, Onheil-keuzes, risicostenen, de Duelkring en de Vervloekte Schrijn.
- **Einde van een run**: alleen de afrekening verlaat de run. Meta-progressie (Training, Smidse en
  Erfstenen, Taxateur, gezelniveaus, ontgrendelingen) is strikt gescheiden van de run.

---

## 3. Het dobbelsteensysteem

### Begrippen
| Term | Betekenis |
|---|---|
| **Dobbelsteen** (`die.*`) | contentdefinitie met 6 vlakken (waarde 0–9, eventueel met een speciaal vlak) |
| **Padsteen** | een steen in een van de 2 Padslots, voor de beweging |
| **Slagsteen** | een steen in de **Slagrij** (3 slots bij de start, +1 op verdieping 4 en 8; max 5, in EXP 6) |
| **Reservesteen** | een steen in de reserve (max 3); doet niets |
| **Voortekensteen** (EXP) | 3e Padslot; telt alleen voor patronen en rites, niet voor de beweging |
| **Erfsteen** | permanente Slagsteen uit de meta-progressie |
| **Vuist** | wie geen Slagstenen heeft, slaat met een vaste waarde 1 (zo kan het spel niet vastlopen) |

### De worp-pipeline (elke context, vaste volgorde)
1. **Gooien**: per steen een uniform vlak, uit de RNG-stream van de context.
2. **Basiswaarde**: vlakwaarde + gravures + steen-tellers (Zielensteen, Assteen).
3. **Afgeleid**: Spiegelsteen, Tweelingsteen, Zandloper.
4. **Held-wijzigers**: bijvoorbeeld `bless.anvil` (1 → 2).
5. **Vijand- en baas-wijzigers**: bijvoorbeeld Zesloze Koning (6 → 0); waarden blijven tussen 0 en 9.
6. **Wildcards (★)**: de engine kiest de waarde 1–6 met de meeste rondeschade.
7. **Definitief**: combinatiedetectie, daarna de triggers `onFaceRolled`, `onNaturalMax` en `onCombo`.

Een gegooid **natuurlijk maximum** is altijd een **crit** en mist nooit.

### Combinaties
- **Slagrites** (CORE): de beste rite op de Slagrij geldt. De multiplier telt alleen voor de **scorende** stenen.
- **Bewegingspatronen** (dubbel, som, bevat) zijn triggers voor relics, zegeningen, gear en gezellen.
- **Wegrites** (EXP): bewegingspatronen leveren ladingen op voor het volgende gevecht.
- Eén `ComboDetector` dient beide contexten. Een 0 telt mee voor gelijken en straten. Er is geen
  wrap-around.

### Verbeteren
In de **Smeltkroes** en bij andere bronnen kun je **graveren** (een vlak +1, max +3 per steen),
**herschikken** (twee vlakken wisselen) en **smelten** (de steen wordt goud). Een **vloek** zet een vlak −1.
EXP voegt vlakbeitel, elementinleg en snoeien toe. Graveren maakt een steen sterker, maar verschuift ook
combinaties: van een 5 een 6 maken geeft paren, maar kan een straat breken.

---

## 4. Dobbelslag: het gevecht

Het gevecht verloopt automatisch in rondes. Op vaste beslispunten pauzeert het (drankje; in EXP ook een reroll).

### Verloop van een ronde
1. **Rondestart**: Regen (onder het heal-plafond), statusticks, cooldowns −1, Echo-accumulator.
2. **Worpen**: held en vijand gooien hun stenen. Beide worpen zijn zichtbaar.
3. **Rite**: de beste Slagrite van de held (en van een baas).
4. **Initiatief**: de hoogste ATK Speed begint; bij gelijkspel de held.
5. **Slagen om en om** (A1, B1, A2 …). Een Tweeling slaat twee keer. Een Doornsteen slaat niet.
6. **Echo**: een extra slag uit de Speed-accumulator, direct na de eigen laatste slag.
7. **Rondeeinde**: `onRoundEnd`, schilden vervallen, looptijden −1, beslispunt "drankje" bij HP < 40%.

Wie het eerst op 0 HP staat, verliest. Een kill stopt de resterende slagen.

### Een slag (StrikeResolver)
```
trefkans → crit (natuurlijk max of kans, max 75%)
voor-Def  = ATK × waarde ÷ 3,5 × mult (plafond ×6/×8) × CritDMG (max ×3) + platte bonussen
na-Def    = max(voor-Def × 0,25 ; voor-Def − Def)        (Defense heeft een bodem van 25%)
schade    = afronden(na-schild)  (half away from zero)
→ lifesteal (heal-plafond) → triggers → counter-kans
```

### Bijzondere regels
| Regel | Kort |
|---|---|
| **Echo** | waarde van de hoogste slaande steen, rite-mult 1, geen natuurlijke crit; max 1 per kant per ronde |
| **Counter** | kans bij elke ontvangen slag; waarde = de laagste slaande steen; nooit een counter op een counter |
| **Heal-plafond** | passieve heal (Regen, Lifesteal, getriggerde heals) max 15% van max HP per ronde, voor beide kanten |
| **Drankje** | 30% van max HP, tussen rondes, 1 per ronde, **buiten** het heal-plafond |
| **Kill Recovery** | heal bij een overwinning, buiten het plafond, max 25% |
| **Laatste Wake** | overleeft één dodelijke klap op 1 HP (1 per run) |
| **Sudden death** | vanaf ronde 12 (baas 20) +15% schade per ronde, lineair; op alle slagen en gezelschade, niet op status- en zelfschade |
| **Recursiediepte** | 1: een getriggerd effect triggert zelf niets (het wordt wel gelogd) |

Alle formules, getallen en hun bewijsniveau staan in [BALANCING](BALANCING.md).

---

## 5. Builds en archetypen

Elk archetype heeft een **dobbelsteenkern**, stat-ondersteuning, een **zwakte** en een baas die het afstraft.

| Archetype | Dobbelsteenkern | Zwakte |
|---|---|---|
| Combinatie (paren) | Spiegel, Tweeling, Kroon | lage piekwaarden |
| Straat | gevarieerde stenen, Prisma | waarde-wijzigers |
| Hoge waarden | IJzer, Bloed, Lood | weinig combinaties |
| Breedte / lage waarden | veel stenen, 1-en | Defense |
| Crit | Gebroken, Lood | Evasion-vijanden |
| Snelheid / Echo | Echosteen, hoge stenen | Lood; Wiergeest |
| Risico | Gebroken, Bloed, Vervloekt | variantie |
| Verdediging / Counter | Gezegend, Doorn | lage schade |
| Bord / economie | Goud, Windloper | zwakkere gevechten |
| Element, Controle/reroll, Rite/voorteken, Schaal (EXP) | Sintel/Vorst/Storm, Ster/Kompas, Voortekensteen, Zandloper/Ziel/As | korte gevechten, lage piek, complexiteit, zwak begin |

Content-categorieën (zie [CONTENT_CATALOG](CONTENT_CATALOG.md)): stages, vakjes, vijanden, bazen,
dobbelstenen, combinaties, zegeningen, sub-uitrusting, relics, gezellen, events, Tekens, meta,
ontgrendelingen, startopties, prestaties, codex/lore, en dagelijkse seed met Asniveaus.

---

## 6. Projectstatus en roadmap

| Fase | Inhoud | Status |
|---|---|---|
| 1 | Definitief ontwerp (game design, catalogus, balans, architectuur, teststrategie) | ✅ |
| 2 | Technische fundamenten: RNG, content-packs, validatie, Ruleset/BalanceConfig, savegame v1 | ✅ |
| 3 | Dobbelsteensystemen: steenmodel, Smeltkroes, Slagrij, RollPipeline, ComboDetector, wijzigers, TriggerBudget | ✅ |
| 4 | Combat: Dobbelslag volledig, reproduceerbaar en uitlegbaar | ✅ (afgerond bij `ddd4e25`) |
| **5** | **Bord en runstructuur + app-skelet + vertical slice** (eerste speelbare versie op de Mac) | 🟨 **stap 5.1–5.7 gereed; P2 (app-skelet) gestart** ([plan](docs/PHASE5_PLAN.md), [P2-plan](docs/P2_PLAN.md)) |
| 6 | Content en builds (alle CORE-buildlagen, 13 archetypen speelbaar) | ⬜ |
| 7 | Meta-progressie (afrekening, Training, Smidse/Erfstenen, Taxateur) → **CORE compleet** | ⬜ |
| 8 | Expanded-systemen (Padstenen, Asgloed, Wegrites, elementen, resonantie …) | ⬜ |
| 9 | Langetermijnprogressie (Asniveaus, prestaties, codex, dagelijkse seed) + presentatie | ⬜ |
| 10 | Balans en releasevoorbereiding (simulator, analyses, UX-tests, performance) | ⬜ |

### Fase 4 in detail ([plan](docs/PHASE4_PLAN.md), [audit](docs/PHASE4_AUDIT.md))
| Stap | Inhoud | Tests (Linux + macOS) |
|---|---|---|
| 0 | Besluiten F4-1..37; determinismeregels R-1..R-6; bewaarpunten en hervattingscontract | — |
| 1 | Schema en content-basis (vocabulaire, BalanceConfig-sleutels, CV-17/18) | 157 ✅ |
| 2 | Savegame v2 + migratie v1 → v2 | 168 ✅ |
| 2a | Hervattingsframework: `CombatSession`, bewaarpunten, harnas, `simulate-combat` | 178 ✅ |
| 3 | `StatModifierStack` + `CapPolicy` | 189 ✅ |
| 4 | `EffectResolver`, condities, budgetten | 209 ✅ |
| 5 | `StrikeResolver` + `StrikeEvaluator` (`StrikeTrace`) | 223 ✅ |
| 6 | `EnemyFactory` (schaaltabel zonder libm) + `StatusSystem` | 231 ✅ |
| 7 | `CombatEngine` + `CombatEvent`, inclusief een aanvullende controle (één dood-afhandeling, audit A1–A8, ketenhervatting) | 259 ✅ |
| 8 | **`BossRules`**: baasfasen (overgang bij de volgende rondestart, in volgorde), CORE-baasregels, immuniteit, `onBossStart`, audit A9 | **277 ✅** |
| 9.1 | Hervattingsharnas: vergelijking op elk bewaarpunt, veldgewijze diff, byte-identiek heropslaan, dekkingsscenario's | 286 ✅ |
| 9.2 | Inhoudelijke laadcontrole (alle RNG-streams, baasfasen, budgetten, content-ID's, profiel) → `.bak` (F4-74) | 295 ✅ |
| 9.3 | Opslaan na elke vastgelegde stap, `SaveFailed`, één seriële schrijver per bestand, crash- en corruptietests (F4-75) | 303 ✅ |
| 9.4 | Statistieken binnen de regelstappen, idempotente `finishCombat` (F4-76); een baas vlucht nooit (F4-77) | 316 ✅ |
| 9.5a | Referentiefixture `run_v2.json` (lopende baasrun), golden vervolg drink/skip, DT-12, DT-13, PT-09, velddekking (F4-78) | 328 ✅ |
| — | INT-05 combinatiematrix (420 gevechten, golden zonder open ontwerpvragen) en exploittests EX-01/02/05/06/07/09/10 (F4-79); geen problemen gevonden | 340 ✅ (macOS 340) |
| 9.5b | Savegame v2 bevroren: vastgepinde fixtures, generator weigert ze ook met `--force`, schemavingerafdruk (F4-80) | **346 ✅** (macOS 346) |
| O-7 | `onLowHP(p)` definitief (F4-81): elke schadebron controleert haar eigen daling, geneste schade vuurt nooit twee keer; UT-CMB-11 | **350 ✅** |
| O-6 | O-6(a)–(d), (f) bevestigd (F4-82..F4-86): Echo-keuze, `addEcho`, worp-slagmodifiers, statusdood, gezel-cooldown; daarna F4-84-reikwijdte en F4-66-volgorde van de rondestart bevestigd; code ongewijzigd, UT-CMB-12 | **356 ✅** (macOS 356) |
| 10 | Simulator-basis (F4-87): `simulate-batch`, SIM-02 (BALANCING §13) en SIM-04 (O-3, voorlopig), `sim_compare.py`; meetrapport `reports/sim-2026-12-03-5a587fb/` (n = 10.000, byte-identiek herhaald): rondeschade 7/7 binnen ±2 %, G5 gehaald, G3 deels, G4 niet gehaald (BALANCING §13.1), SIM-04 voorlopig (§3.8) | **360 ✅** |

Openstaande ontwerpvragen staan in [DECISION_LOG §4](DECISION_LOG.md) (O-3 sudden-death-waarden, O-16 baasgevecht haalt G4 niet, O-17 Asgeest haalt G3 niet;
O-16 en O-17 zijn balansvragen uit de nulmeting van stap 10: eerst onderzoek, geen balanswijziging). O-6 is helemaal afgehandeld: bevestigd (F4-82..F4-86) of besloten (O-6(g) → F4-88: `onKill` van een steen alleen bij zijn eigen slag; O-6(e) → F4-89: Laatste Wake redt tegen alle dodelijke schade behalve statusschade). Ze staan ook als open issues op GitHub. O-7 is besloten (F4-81): `onLowHP(p)` vuurt
bij het zakken van ≥ p naar < p max HP, één keer per daling, na de dood-check; er is nog geen content die het gebruikt.
Daarnaast heeft elk nieuw issue een prioriteitslabel: `prio: kritiek` (meteen oplossen, blokkeert verder werk), `prio: hoog` (vóór de
volgende fase), `prio: middel` (gepland, blokkeert niets) en `prio: laag` (wanneer het uitkomt). Het GitHub-issuebord volgt dezelfde indeling met labels: `question` voor ontwerpvragen (O-n), `balance` voor
balansvragen en -metingen, `enhancement` voor geplande uitbreidingen (DT-12 uitbreiden, EX-03/04, P1 debug-CLI,
stap 10), `documentation` voor documentatiewerk en bevestigingen (zoals O-6(a)–(d), (f), inmiddels besloten) en `bug` voor gevonden fouten. O-15 (schaduwgevecht in DT-12) is gesloten met optie (a): het
schaduwgevecht komt in DT-12 zodra `enemy.shadow_warden` ready is (Fase 5). Voor O-3 geldt een
**voorlopig besluit**: de huidige instellingen blijven (aan, ronde 12, baas ronde 20, +15 %) tot de simulator
(SIM-04, stap 10) aan en uit vergelijkt; het issue blijft open. De voorlopige SIM-04-meting staat in BALANCING §3.8; de definitieve
beslissing volgt na de runs van Fase 5 (F4-87).

---

## 7. Wat er nu gebouwd is

Alles hieronder zit in het Swift-package `Packages/CinderCore`. Er is nog geen app: die komt in Fase 5.

**Fundamenten (Fase 2)**
- Deterministische RNG (xoshiro256\*\*) met aparte **streams** per domein: `board`, `movement`, `combat`,
  `rewards`, `events`, `shop`, `minigame`. Een trekking in het ene domein verschuift het andere niet.
- **Seeds** als leesbare code (`7ZK3-M9QW-1XHT-R`) plus een dagelijkse seed per datum.
- **Content als data**: JSON-packs `core`, `expansion` en `lab` met NL/EN-lokalisatie, tags en een
  `deprecated`-map. De `ContentDatabase` heeft een SHA-256-contenthash.
- **ContentValidator** (CV-01..19): schema, verwijzingen, placeholders, vocabulaire, dobbelsteen- en
  gevechtsregels, catalogus = packs.
- **Ruleset** (profielen en flags) en **BalanceConfig** (alle getallen uit `balance.json`, met hash).
- **SaveManager** met envelope, checksum, atomisch schrijven, back-up en migraties (schema v1 → v2).

**Dobbelstenen (Fase 3)**
- Steenmodel met instanties, gravures, tellers en vlakoverschrijvingen. De **Smeltkroes** kan graveren,
  herschikken, smelten en vloeken.
- **DiceLoadout**: Slagrij, reserve, Padslots en Voortekenslot, met slotkosten (Tweeling = 2).
- **RollPipeline** (7 stappen) met `RollTrace`, **ComboDetector** (Slagrites, Wegrites, ★-wildcards) en
  waardewijzigers met **TriggerBudget** (per slag, ronde, gevecht, verdieping of run).

**Gevechten (Fase 4, tot en met stap 9.4)**
- **StatModifierStack** (basis → archetype → meta → relics → gear → zegeningen → Tekens → gezel) met een
  `StatBreakdown` per stat. **CapPolicy** dwingt alle plafonds af.
- **EffectResolver**: een gesloten effectvocabulaire, triggers, condities, budgetten, toestandseffecten en
  geplande effecten.
- **StrikeResolver**: één slag in 11 stappen met een volledige **StrikeTrace**. De **StrikeEvaluator**
  levert de rite-keuze en de ★-waarde.
- **EnemyFactory**: vijanden per verdieping en Stage geschaald, zonder libm. Champions, schaduwen en
  traits. **StatusSystem**: Schroei, Ketenvloek en looptijden.
- **CombatEngine**: hele rondes volgens het ontwerp. Initiatief, slagen om en om, Echo, counters, schilden,
  heal-plafond, drankje-beslispunt, sudden death, gezelvaardigheden met cooldown, Laatste Wake, vluchten
  en afsluiting met Kill Recovery.
- **BossRules**: baasfasen. Een drempel (inclusief) wordt na elke schade gemarkeerd; de nieuwe fase gaat in
  aan het begin van de volgende ronde, fase voor fase, zonder iets te resetten. Een baas die sterft, wisselt
  niet meer van fase. De CORE-baasregels: de Bleke Tollenaar (drankjes helen de helft), de Moeder der Ketenen
  (je hoogste steen telt als 1) en de Gedoofde Ster (Regen, extra steen en een schild elke derde ronde).
  Bazen verliezen geen stenen: in plaats daarvan −1 op elke baassteen in die ronde.
- **CombatSession**: het gevecht is te onderbreken en te hervatten op bewaarpunten (`roundStart(n)`,
  `decision(potion)`, `ended`). Hervatten geeft exact hetzelfde vervolg, ook na een herstart met opnieuw
  geladen content en balans.
- **Opslaan na elke stap**: regelstap op een kopie → vastleggen → atomisch opslaan → pas dan de events.
  Een mislukte opslag wordt altijd gemeld (`SaveFailed`); de sessie blijft geldig en de volgende opslag schrijft
  alles. Na een crash staat het vorige of het nieuwe bewaarpunt op schijf (primair, `.tmp` of `.bak`) en gaat het
  gevecht exact verder; niets wordt dubbel toegepast. Eén schrijver per savebestand (binnen één proces).
- **Laadcontrole**: een save die niet bij de content of de balans past (RNG-streams, baasfasen, budgetten,
  onbekende ID's, ander profiel) wordt niet gespeeld; de back-up wordt geladen.
- **Statistieken en afsluiting**: gewonnen gevechten, verdiend goud en de hoogste slag worden in de regelstappen
  bijgehouden. `finishCombat` brengt de run in één stap verder: verlies → nederlaag, baas verslagen →
  overwinning, anders terug naar het bord; vluchten telt nooit als winst. Een baas vlucht nooit.
- **Referentiefixture en golden bestanden** (stap 9.5a): `run_v2.json` is een echt gespeelde, lopende baasrun waarin
  elk opgeslagen veld gevuld is (of met reden leeg). Het vervolg met "drinken" en met "overslaan" en vijf
  referentiegevechten liggen vast als golden bestanden met een hash per bewaarpunt (gelijk op Linux en macOS).
- **Combinatiematrix en exploittests** (INT-05, EX): 420 gevechten (elke Slagrij × buildlaag × tegenstander × profiel),
  elk twee keer gespeeld met controle van alle invarianten na elk event; de uitkomsten liggen vast in
  `int05_matrix.json`, behalve cellen die een open ontwerpvraag raken (sinds F4-88 en F4-89 geen meer). De
  exploittests bewijzen per OP-scenario dat de grens geraakt wordt en houdt (multiplier, heal, crit, counters,
  Laatste Wake, zelfschade, Zielensteen, vijandstenen).
- **Savegame v2 bevroren** (stap 9.5b): de vijf savefixtures zijn met hun hash vastgepind en worden door de generator
  nooit overschreven, ook niet met `--force`. Een vingerafdruk van alle velden van `RunState` v2 bewaakt het formaat:
  een nieuw optioneel veld met een veilige standaard mag binnen v2 (bewust bijwerken en registreren), al het andere
  vraagt v3 met een migratie.
- **CombatEvent**: elke gebeurtenis (worp, initiatief, slag met trace, effect, onderdrukte trigger, heal,
  statustick, beslissing) is beschikbaar voor log, uitleg en tests.

---

## 8. Architectuur

```
Packages/CinderCore
├─ Sources/CinderCore          spelregels: alleen Foundation, geen UI, importeert nooit CinderExpansion
│  ├─ Foundation/              JSONValue, Milli fixed-point, SHA-256
│  ├─ Random/                  SeededRNG (xoshiro256**), RNGStreams, RunSeed
│  ├─ Content/                 ContentDatabase, RecordParser, ContentValidator, schema's, vocabulaire
│  │  ├─ Packs/{core,expansion,lab}   de content als JSON (+ loc/en, loc/nl)
│  │  └─ Balance/              balance.json
│  ├─ Rules/                   Ruleset, RulesetFlag, BalanceConfig, CapPolicy, Units
│  ├─ Model/                   RunState, CombatState, ProfileState, RunFactory
│  ├─ Dice/                    DieModel, Crucible, DiceLoadout, RollPipeline, ComboDetector, DiceModifiers
│  ├─ Effects/                 EffectResolver, EffectContext, TriggerBudget, ResourceBudget
│  ├─ Combat/                  CombatEngine, CombatSession, CombatEvent, StrikeResolver, StrikeEvaluator,
│  │                           StrikeTrace, StatModifierStack, StatBreakdown, EnemyFactory, ScalingTable,
│  │                           StatusSystem, CombatScenario
│  └─ Persistence/             SaveManager, SaveEnvelope, SaveDocument, migraties, fixtures
├─ Sources/CinderExpansion     EXPANSION- en lab-modules, via extensiepunten van CinderCore
├─ Sources/CinderTool          `cinder-tool` (validatie, seeds, fixtures, gevechtssimulatie)
└─ Tests/                      CinderCoreTests (258), CinderExpansionTests (1), fixtures
```

### Ontwerpprincipes
- **De spelkern is puur en platformonafhankelijk.** Alle regels zitten in `CinderCore`. Ze bouwen en testen op
  Linux en macOS, met identieke uitkomsten. De SwiftUI-app wordt een dunne laag erbovenop.
- **Data-gedreven content.** Elke steen, relic, vijand of zegen is een JSON-record met effectregels
  (`trigger × conditie × effect`, plus budget). Nieuwe content vraagt geen codewijziging, zolang de
  vocabulaire volstaat. Die vocabulaire is gesloten en groeit alleen via een vaste procedure.
- **Determinisme.** Dezelfde seed, content en balans geven exact dezelfde run. De regels R-1..R-6 borgen
  dat:
  - alles wat het vervolg beïnvloedt staat in `RunState`;
  - opgeslagen gevechtswaarden zijn gehele getallen (percentages in duizendsten);
  - geen libm in de gameplay;
  - stats worden bij de gevechtsstart vastgelegd;
  - in `Combat/` en `Effects/` wordt niet over dictionaries of sets geïtereerd;
  - een andere balanshash geeft een melding.
- **Hervatbaarheid.** Een gevecht is op elk bewaarpunt op te slaan en te laden, ook met een vers geladen
  database. De `ResumeHarness` bewijst dat het vervolg identiek is: events, eindtoestand, RNG-streams en
  budgetten.
- **Uitlegbaarheid.** Elke worp heeft een `RollTrace` en elke slag een `StrikeTrace` met alle tussenwaarden.
  Elke gebeurtenis is een `CombatEvent`.
- **De engine coördineert alleen.** De `CombatEngine` verzint geen regels. Worpen komen uit de RollPipeline,
  effecten uit de EffectResolver, een slag uit de StrikeResolver, statussen uit het StatusSystem en
  plafonds uit CapPolicy.
- **Audit-modus.** `CombatEngine(audit: true)` controleert na **elk** gevechtsevent acht invarianten:

  | Code | Invariant |
  |---|---|
  | A1 | RunState-invarianten (HP, schilden, statussen, cursor) |
  | A2 | passieve heal ≤ heal-plafond |
  | A3 | mult, crit en trefkans binnen de grenzen, geen negatieve schade |
  | A4 | counters correct, nooit een counter op een counter |
  | A5 | sudden-death-factor op elke slag en gezelschade |
  | A6 | Echo ≤ 1 per kant per ronde |
  | A7 | drankjes ≤ 1 per ronde, ladingen binnen capaciteit |
  | A8 | geen budget overschreden, Laatste Wake ≤ 1 per run |

  Een overtreding meldt eventnummer, ronde, bewaarpunt, het event zelf en de code met waarden.
- **Lint als test.** UT-LINT-01 staat in `Combat/` en `Effects/` geen getal-literals toe (behalve 0 en 1);
  alle getallen komen uit content of BalanceConfig. UT-LINT-02 verbiedt de iteratie over dictionaries en
  sets.

De volledige architectuur, het state-model, het savegame-formaat en de effectvocabulaire staan in
[TECHNICAL_ARCHITECTURE](TECHNICAL_ARCHITECTURE.md).

---

## 9. Aan de slag: bouwen, testen, proberen

### Vereisten
- **Swift 6** toolchain (getest met 6.0.3 op Linux en 6.4.x op macOS 26, arm64).
- **macOS**: een volledige **Xcode**-installatie. De Command Line Tools alleen bevatten geen XCTest, dus
  `swift test` werkt dan niet. Kies Xcode als actieve developer directory:
  ```bash
  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
  ```
- **python3** voor de documentcontroles en hulpscripts.

### Alles in één keer (CI)
```bash
Tools/ci_fast.sh
```
Dit is de standaard-CI (F5-27). Vanuit de root van de repository draait het in ongeveer een minuut:
1. een zelftest van de testcontrole, de documentverwijzingen (`check_doc_refs.py`) en catalogus-ID's = pack-ID's (387);
2. een toolchain-controle (op de Mac: Xcode actief?);
3. één build van de tests in release (`-c release -Xswiftc -enable-testing`); DT-10 gebruikt de `cinder-tool` uit diezelfde build (F5-29);
4. de **testinventaris** (`swift test list`), die gelijk moet zijn aan de `func test…()`-declaraties in de broncode;
5. alle testklassen parallel (één werker per CPU-kern, elk met een volledig testlog), daarna `SaveV2FreezeTests` apart
   en serieel. Elke test uit de inventaris moet precies één keer geslaagd zijn: een gefaalde, overgeslagen,
   afgebroken of niet-vermelde test maakt de CI rood;
6. contentvalidatie per profiel (`core`, `expanded`, `lab`), met de contenthash.

Logs komen in een unieke werkmap (`mktemp`); `CINDER_WRITE_GOLDEN` mag niet gezet zijn. Bij succes eindigt het met
`tests: 412 geslaagd, 0 gefaald`, `inventaris: 412 verwacht = 412 uitgevoerd en geslaagd` en `CI groen.`.

De oude referentie-CI `Tools/ci.sh` (debug, één test tegelijk, ~12 minuten) en het vergelijkingsscript
`Tools/ci_compare.sh` zijn uitgefaseerd en verwijderd (DECISION_LOG F5-28); `Tools/ci_fast.sh` is de enige CI.

### Los bouwen en testen
```bash
cd Packages/CinderCore
```
```bash
swift build
```
```bash
swift test
```
```bash
swift test --filter CombatEngineTests
```

### `cinder-tool`
```bash
swift run cinder-tool validate --profile expanded
```
Valideert alle content van een profiel en toont het aantal records, fouten, waarschuwingen en de contenthash.

```bash
swift run cinder-tool seed
```
Maakt een willekeurige seedcode (bijv. `13JR-MRE1-EVXF-F`). Met een code als argument krijg je de numerieke
waarde.

```bash
swift run cinder-tool daily 2026-12-03
```
Geeft de dagelijkse seed van die datum.

```bash
swift run cinder-tool simulate-combat --seed 7ZK3-M9QW-1XHT-R --enemy enemy.chain_knight --hp 60
```
Speelt een gevecht met de echte regels en print elk bewaarpunt en elk `CombatEvent` als JSON, inclusief de
volledige slag-trace. Met `--save FILE` sla je het gevecht op om het later te hervatten.

```bash
swift run -c release cinder-tool simulate-batch --n 10000 --sim04-reps 20 --out reports/sim-DATUM-COMMIT --commit COMMIT --date DATUM
```
De simulator van stap 10 (F4-87): SIM-02 (de scenario's van BALANCING §13: rondeschade, rondes, winst, HP-verlies) en
SIM-04 (sudden death uit en met start 10/18, 12/20, 14/22 over de INT-05-builds). Schrijft `report.md` en CSV-bestanden;
dezelfde commit, configuratie en seeds geven dezelfde uitkomst. `balance.json` wordt niet gewijzigd: varianten bestaan
alleen in het geheugen. Duurt met de standaardaantallen ongeveer 21 minuten; vergelijk daarna met `Tools/sim_compare.py` (hieronder).

```bash
swift run cinder-tool make-fixtures DIR
```
Schrijft ontbrekende savegame-fixtures. Savegame v2 is bevroren: de fixtures in `SaveFixtures.frozen` worden nooit
overschreven, ook niet met `--force` (de weigering staat in de uitvoer); een bevroren bestand met andere bytes geeft
een fout. Andere bestanden worden alleen met `--force NAAM` vervangen, met de oude en nieuwe hash in de uitvoer.

```bash
swift run cinder-tool make-golden Tests/CinderCoreTests/Fixtures/golden
```
Schrijft de golden bestanden (`run_v2_continuation.json`, `dt12_fights.json`, `int05_matrix.json`). Een bestaand bestand dat afwijkt
wordt gemeld en alleen met `--force` vervangen; registreer de reden dan in [DECISION_LOG](DECISION_LOG.md).

---

## 10. Testen en kwaliteitsbewaking

De teststrategie ([TEST_STRATEGY](TEST_STRATEGY.md)) kent vaste test-ID's. Elke test in de code verwijst
ernaar, en `check_doc_refs.py` controleert dat er geen ongedefinieerde ID's zijn.

| Soort | Voorbeelden | Wat het borgt |
|---|---|---|
| **CV** content-validatie | CV-01..19 | packs kloppen met schema, vocabulaire en catalogus |
| **UT** unit/golden | UT-RNG, UT-DIE, UT-STR-01..14, UT-CMB-01..10, UT-LINT-01..02 | elke formule en regel exact, golden worpen en slagen |
| **PT** property | PT-07 (80 willekeurige gevechten eindigen), PT-08 (invarianten na elk event), PT-09 (willekeurig bewaarpunt → identiek vervolg) | geen illegale toestand, ook niet in vreemde combinaties |
| **DT** determinisme | DT-09 (onafgebroken = opslaan/laden op elk bewaarpunt), DT-10, DT-11, DT-12 (golden gevechten), DT-13 (byte-identieke saves) | identiek vervolg op Linux én macOS |
| **INT** integratie | INT-01..04 (keten per profiel), INT-05 (combinatiematrix, 420 gevechten) | systemen werken samen, ook in combinaties |
| **EX** exploits | EX-01, 02, 05, 06, 07, 09, 10 (één per OP-scenario) | geen build breekt een plafond of budget |
| **SV** savegame | schema v1/v2, migraties, corrupte bestanden, inhoudelijke laadcontrole, crashes bij elke schrijfstap, afsluiting, referentiefixture met velddekking, bevroren fixtures (SV-06) en schemavingerafdruk (SV-25) | oude saves blijven laden, niets gaat stil verloren of dubbel |
| **SIM / PLAY / UX / PF** | simulator, speeltests, UI, performance | volgen in latere fasen |

Huidige stand (2026-12-07): **412 tests groen** (411 CinderCore + 1 CinderExpansion) op Linux en macOS (macOS met `Tools/ci_fast.sh` bij `eefb8b3`, gemeld 2026-12-07).
De contenthashes zijn op beide platforms identiek: core `47ebd1837755d16e…`, expanded `651abe61567e63fa…`, lab `fc9becfd9551b8d7…`. Sinds stap 5.4-2 (F5-51; Linux en macOS bij `47f7d37`, golden-tests groen): core `a1a022fb66d42fc8…`, expanded `ed8aa5cf93b9c272…`, lab `25bfdc67f82fe0ad…`; 426 tests. Sinds stap 5.5-5 (F5-75; Linux en macOS bij `2df623c`, 526 tests): core `004b2023f6e57d10…`, expanded `174eaec631bd4296…`, lab `1a13ba4fba56d61b…`.

---

## 11. Hulpscripts

```bash
python3 Tools/check_doc_refs.py
```
Controleert alle verwijzingen tussen documenten en test-ID's.

```bash
python3 Tools/catalog_to_packs.py --check
```
Controleert dat de catalogus en de packs dezelfde 387 ID's hebben.

```bash
python3 Tools/check_catalog_ids.py CONTENT_CATALOG.md --compare docs/history/CONTENT_CATALOG_v0.3.md
```
Vergelijkt de catalogus-ID's met een eerdere versie.

```bash
python3 Tools/sim_compare.py reports/sim-DATUM-COMMIT
```
Vergelijkt de gemeten rondeschade van `simulate-batch` met de exacte verwachting van `round_ev.py --rounding` (±2 % per
scenario) en voegt de tabel aan het rapport toe.

```bash
python3 Tools/combo_odds.py
```
Berekent de kansen van de Slagrites (BALANCING §5).

```bash
python3 Tools/round_ev.py 10 3 1
```
Berekent de verwachte rondeschade, de analytische referentie voor de simulator.

---

## 12. Documenten

Bij een conflict geldt: **DECISION_LOG > GAME_DESIGN > CONTENT_CATALOG/BALANCING**.

| Document | Inhoud |
|---|---|
| [GAME_DESIGN](GAME_DESIGN.md) | wat en waarom: visie, kernlus, bord, dobbelstenen, Dobbelslag, builds, meta, UX |
| [CONTENT_CATALOG](CONTENT_CATALOG.md) | alle content (387 ID's) met schema en ID-policy |
| [BALANCING](BALANCING.md) | formules, plafonds, budgetten en getallen, met bewijsniveau en changelog |
| [TECHNICAL_ARCHITECTURE](TECHNICAL_ARCHITECTURE.md) | architectuur, state-model, RollPipeline, StrikeResolver, CombatEngine, effectvocabulaire, saves |
| [TEST_STRATEGY](TEST_STRATEGY.md) | testsoorten, test-ID's en status per fase |
| [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) | fasen 1–10, het presentatiespoor en de stand per stap (inclusief macOS-runs) |
| [DECISION_LOG](DECISION_LOG.md) | alle besluiten (D, F3, F4), aannames, open beslissingen (O) en wijzigingshistorie |
| [docs/PHASE2_PLAN](docs/PHASE2_PLAN.md) | plan en resultaat Fase 2 |
| [docs/PHASE3_PLAN](docs/PHASE3_PLAN.md) | plan, besluiten F3-1..17 en resultaat Fase 3 |
| [docs/PHASE4_PLAN](docs/PHASE4_PLAN.md) | plan Fase 4 (stap 0–10) en de stand |
| [docs/PHASE4_AUDIT](docs/PHASE4_AUDIT.md) | architectuur- en risicoaudit van het Fase 4-plan |
| [docs/DECISION_LOG_AUDIT](docs/DECISION_LOG_AUDIT.md) | volledige audit van DECISION_LOG (na stap 10): bevindingen DL-01..DL-13, verwerkt in v1.28 |
| [CONTENT_AUDIT](CONTENT_AUDIT.md) | contentaudit 1.0 (historisch) |
| `docs/history/` | eerdere versies van documenten |

---

## 13. Werkwijze en conventies

- **Kleine, geverifieerde stappen.** Elke fase heeft een plan met genummerde stappen. Een stap is pas klaar
  als `Tools/ci_fast.sh` groen is op Linux. Daarna draait de eigenaar `Tools/ci_fast.sh` op de Mac, en wordt die
  macOS-run vastgelegd in de roadmap.
- **Besluiten worden vastgelegd.** Ontwerpkeuzes tijdens het bouwen worden F3-n/F4-n-besluiten in de
  DECISION_LOG, met hun bron in de documenten. Wat de documenten niet dragen, wordt een open beslissing
  (O-n) ter bevestiging. Er komen geen nieuwe mechanieken zonder toetsing aan het ontwerp.
- **Eerlijke rapportage.** Testresultaten worden letterlijk gerapporteerd. Een stap die niet gedaan is,
  wordt ook zo genoemd.
- **Taal.** Documenten in het Nederlands; code, identifiers en codecommentaar in het Engels.
- **Getallen.** Geen magische getallen in de gameplaycode: alles komt uit `balance.json` of de content
  (UT-LINT-01).
- **Saves.** Het schema heeft een versie. Elke schemawijziging krijgt een migratie en fixtures.
- **Versiebeheer.** Elke stap is één commit met een beschrijvende boodschap. De stand staat in de roadmap en
  de faseplannen.

---

## 14. Woordenlijst

| Term | Betekenis |
|---|---|
| Asring | de vervloekte cirkel (het bord) waarover je reist |
| Stage | een wereld van 10 verdiepingen plus een baas; een run is één Stage |
| Verdieping | één ronde over het bord |
| Gevechtsronde | één cyclus van worpen en slagen |
| Slag | één aanval met de waarde van één Slagsteen |
| Slagrij | je actieve gevechtsstenen (3–5, in EXP 6) |
| Slagrite | combinatie op de Slagrij (paar, straat …) met een multiplier voor de scorende stenen |
| Scorende stenen | de stenen die de gekozen Slagrite vormen |
| Echo | extra slag uit ATK Speed, met de hoogste steen; geen worp |
| Counter | tegenslag met de laagste steen; geen worp |
| Natuurlijk maximum | het hoogste vlak van een steen (na gravure), echt gegooid: crit en altijd raak |
| Smeltkroes | plek om stenen te graveren, herschikken of smelten |
| Beslispunt | pauzemoment in een automatisch gevecht |
| Bewaarpunt | moment waarop een gevecht exact op te slaan en te hervatten is |
| Budget | maximum aantal keer dat een trigger per scope mag afgaan |
| Profiel | Ruleset-bundel `core` / `expanded` / `lab` |
| Run-blijvend / permanent | geldt tot het einde van de run / blijft tussen runs (meta) |

---

*Persoonlijk project. Cinderdice is geïnspireerd op het concept van Heroll, maar heeft een eigen ontwerp,
eigen content en een eigen wereld. Er zijn geen assets of teksten uit Heroll gebruikt.*
