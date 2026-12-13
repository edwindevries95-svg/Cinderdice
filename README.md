# Cinderdice

> **Dobbelstenen bepalen hoe je speelt. Stats versterken hoe goed je speelt.**

Cinderdice is een dark-fantasy **dobbelsteen-roguelite-RPG** voor macOS (Swift 6, SwiftUI, Apple Silicon),
volledig **offline**. Het is een persoonlijk project: geen aankopen, geen advertenties, geen premium valuta.
Alles wordt verdiend door te spelen.

Het spel bouwt voort op de gameplay van *Heroll: Dice Roguelike*: een rondlopend bord, bewegingsdobbelstenen,
vakjes, automatische gevechten, uitrusting, zegeningen, relics, gezellen, oplopende verdiepingen en bazen.
Daarbovenop heeft Cinderdice eigen systemen. Er is een dobbelsteengevecht (**Dobbelslag**), en je hebt
combinaties (**rites**). Je bouwt je dobbelstenen uit en speelt meta-progressie over lange tijd vrij.

| | |
|---|---|
| **Platform** | macOS 14+ (Apple Silicon); de spelkern bouwt en test ook op Linux |
| **Taal** | Swift 6 (strict concurrency); de app in SwiftUI (Xcode-project in `App/`) |
| **Status** | Fase 1–4 gereed. **Fase 5** (bord en runstructuur): stap 5.1–5.7 gereed; stap 5.8 (schaduwen en Duelkring, F5-121) gereed. **P2** (app-skelet, [docs/P2_PLAN.md](docs/P2_PLAN.md)): P2-1 t/m P2-3 afgerond; startscherm en kamp met eigen artwork (F5-112, F5-113); P2-4 (bordscherm, HUD en fasepanelen, F5-114) gereed op Linux, de app draait op de Mac; **P2-5** (gevechtsscherm als arena over het bord, F5-115) gereed op Linux, de Mac-controle volgt. Daarna P2-6 (Slagrij-editor). Zie [§6](#6-projectstatus-en-roadmap) |
| **Tests** | `Tools/ci_fast.sh`: **739/739 groen** op Linux (678 CinderCore + 1 CinderExpansion + 60 CinderSession), geen compilerwaarschuwingen. Laatste volledige Mac-run: 711/711 bij `c0b2d66`, identieke contenthashes |
| **Content** | 391 content-ID's in packs; `ready`: 144 in `core`, 182 in `expanded` en `lab`; de rest `stub` |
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
| 4 | Combat: Dobbelslag volledig, reproduceerbaar en uitlegbaar ([plan](docs/PHASE4_PLAN.md), [audit](docs/PHASE4_AUDIT.md)) | ✅ (afgerond bij `ddd4e25`) |
| **5** | **Bord en runstructuur + app-skelet + vertical slice** (eerste speelbare versie op de Mac) | 🟨 **stap 5.1–5.8 gereed; P2 (app-skelet) loopt: P2-4 van 7** ([plan](docs/PHASE5_PLAN.md), [P2-plan](docs/P2_PLAN.md)) |
| 6 | Content en builds (alle CORE-buildlagen, 13 archetypen speelbaar) | ⬜ |
| 7 | Meta-progressie (afrekening, Training, Smidse/Erfstenen, Taxateur) → **CORE compleet** | ⬜ |
| 8 | Expanded-systemen (Padstenen, Asgloed, Wegrites, elementen, resonantie …) | ⬜ |
| 9 | Langetermijnprogressie (Asniveaus, prestaties, codex, dagelijkse seed) + presentatie | ⬜ |
| 10 | Balans en releasevoorbereiding (simulator, analyses, UX-tests, performance) | ⬜ |

### Fase 5 en P2 in detail
Elke stap is pas klaar als de CI op Linux groen is en de Mac dezelfde uitkomst geeft. De volledige geschiedenis per
substap staat in [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md), [docs/PHASE5_PLAN](docs/PHASE5_PLAN.md),
[docs/P2_PLAN](docs/P2_PLAN.md) en de besluiten in [DECISION_LOG](DECISION_LOG.md).

| Stap | Inhoud | Tests (Linux + macOS) |
|---|---|---|
| 5.1 | `BoardGenerator` en `MovementResolver`: bord van 24 vakjes, bewegingsworp, passeren en landen (F5-13) | 376 ✅ |
| 5.2 | `RunManager` met `legalActions()`/`apply`, savegame v3 met het bewaarde v2-origineel (F5-14..F5-17) | 397 ✅ |
| 5.3 | Poort, Stille Weg, Zegenschrijn, Bloedpad, Smeltkroes; gevechten via de RunManager (F5-18..F5-26) | 412 ✅ |
| — | `Tools/ci_fast.sh` als enige CI (F5-27..F5-30) | 412 ✅ |
| 5.4 | Beloningen en drops: goud, gear, steenpool, fase `reward` (F5-31..F5-58) | 473 ✅ |
| 5.5 | Smous, Nachtmarkt en de gravure-dienst: prijzen, `ShopGenerator`, fase `shop` (F5-59..F5-77) | 551 ✅ |
| 5.6 | Events: Voorteken, Onheil, Dief, Ketenvloek (F5-78..F5-97) | 642 ✅ |
| 5.7 | Bouwveld met bakens, Fortuinrad, Eenentwintig in de Gokkerskrocht (F5-99..F5-106) | 679 ✅ |
| 5.8 | Asvorst-schaduwen, Schaduwwacht, Duelkring met duelreeks (F5-121) | 748 ✅ |
| P2-1 | Plan en documentatie van het app-skelet (F5-107) | — |
| P2-2 | `CinderSession`: `GameSession`, `EventPlayer`, app-teksten NL en EN (F5-108) | 700 ✅ |
| P2-3 | App-schil: Xcode-project, startscherm, kamp, nieuwe run en doorgaan, taalkeuze (F5-109) | 711 ✅ (`xcodebuild` en UX-07 op de Mac) |
| — | Startscherm en kamp met de eigen artwork van de eigenaar (F5-112, F5-113) | 711 ✅ (Linux; Mac-build geslaagd) |
| P2-4 | Bordscherm in code getekend, HUD-balk, panelen per fase, winkelprijzen (F5-114) | 719 ✅ Linux (Mac-build geslaagd; UX volgt) |
| **P2-5** | **Gevechtsscherm: arena over het bord, automatisch gevecht, uitleg op verzoek (F5-115); eventkaart en zet zonder keuze (F5-116); gevechtsanimatie (F5-117); uitrusting in de dobbelbak (F5-118)** | **730 ✅ Linux** (Mac volgt) |
| P2-4/P2-5 visueel | Obsidian & Gold (F5-119, F5-120): Sintelcirkel, dobbelstenen per materiaal, bovenbalk, zijpaneel, Slagrij-riem, taferelen per gebeurtenis, Bouwveld/Fortuinrad, arena met gewichtsklassen, statussen, schild en bazen; art vervangbaar per assetnaam | 739 ✅ Linux (Mac-build en speeltest volgen) |
| P2-6a/b | Engine: `GameAction.moveDie`; daarna de Slagrij-editor | ⬜ |
| P2-7 | `xcodebuild` in de CI (alleen macOS), eindrapport | ⬜ |

### Open vragen en issues
Openstaande ontwerp- en balansvragen staan in [DECISION_LOG §4](DECISION_LOG.md) en als issues op GitHub:
- **O-3** sudden death: voorlopig blijven de huidige waarden (aan, ronde 12, baas ronde 20, +15 %); de definitieve
  beslissing volgt met SIM-04 en echte runs (BALANCING §3.8).
- **O-16** het baasgevecht haalt doel G4 niet; **O-17** de Asgeest haalt G3 niet. Eerst onderzoek, geen balanswijziging.

Issues krijgen een prioriteitslabel (`prio: kritiek`, `hoog`, `middel`, `laag`) en een soortlabel: `question` voor
ontwerpvragen (O-n), `balance` voor balansvragen en metingen, `enhancement` voor geplande uitbreidingen,
`documentation` voor documentatiewerk en `bug` voor gevonden fouten.

---

## 7. Wat er nu gebouwd is

De spelregels zitten in het Swift-package `Packages/CinderCore` (targets `CinderCore`, `CinderExpansion`, `CinderSession`,
`CinderTool`). De macOS-app in `App/` is een dunne laag erbovenop.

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

**Bord en run (Fase 5)**
- **Bord**: `BoardGenerator` trekt de 24 vakjes (vaste hoeken, gewogen zijvakjes, verversing per verdieping, bakens
  en schaduwen); `MovementResolver` laat de held lopen en meldt passeren, landen, de Poort en de laatste Poort.
- **RunManager**: de hele run als toestandsmachine met fasen (`awaitingRoll`, `movementPreview`, `choice`, `reward`,
  `shop`, `event`, `minigame`, `combat`, `victory`, `defeat`). `legalActions()` geeft precies de toegestane
  `GameAction`s; `apply` voert er één uit, deterministisch en opgeslagen na elke stap.
- **Vakjes**: Poort (verdieping +1, drankjeslading, heal), Stille Weg, Zegenschrijn, Bloedpad, Smeltkroes, gevechtsvakjes,
  Bouwveld met bakens en bakengoud, Fortuinrad en de Gokkerskrocht met **Eenentwintig**.
- **Beloningen**: goud, gear (`GearFactory`), stenen (`DieDropFactory`) en keuzes via `RewardGenerator`.
- **Winkels**: de Smous (elke derde verdieping) en de Nachtmarkt, met prijzen, rerolls en de gravure-dienst
  (`ShopGenerator`, `ShopPricing`); de app leest de prijzen via `PendingShop` (F5-114).
- **Events**: Voorteken en Onheil met eigen cyclus (`EventCycle`, `EventRules`), de Dief en de Ketenvloek.
- **Savegame v3**: run, gevecht, beloning, winkel, event en minigame; elke stream blijft onafhankelijk.

**Sessie (P2, target `CinderSession`)**
- **GameSession**: de brug tussen app en engine: nieuwe run, doorgaan, acties uitvoeren, opslaan, foutmelding bij
  een mislukte opslag. De app roept de engine nooit rechtstreeks aan.
- **EventPlayer**: speelt de events van een stap af in leesbaar tempo (snelheden, overslaan).
- **SessionSetup** en **UIText**: opslagmap, taalkeuze (standaard Engels) en alle app-teksten in NL en EN.
- **RunScreen** (P2-4): het bordscherm als pure data: de plaats van elk vakje, de bewegingsvoorvertoning, de HUD en
  het paneel van de huidige fase met elke legale actie precies één keer.

**App (P2, `App/Cinderdice`)**
- **Startscherm** met de ridder-artwork van de eigenaar en een gloeiende dobbelsteen.
- **Kamp** met kampvuur-artwork, levend vuur en sintels, gotische schildjes en de keuze Nieuwe run / Doorgaan.
- **Bordscherm** (P2-4): het bord ligt als fysiek spelbord licht schuin op een houten tafel, met een houten rand,
  perkamenten vakken (icoon, kleur en naam per soort), eigen bordillustratie in het midden, bakens en schaduwen. De
  ridder loopt als medaillon vakje voor vakje. Vóór het bord staat de dobbelbak: daar rollen de dobbelstenen, met
  Begin en Roll; valt er na de worp niets te kiezen, dan zet de ridder zelf door. Een keuze (zegen, beloning, winkel
  met prijzen, event, Eenentwintig) ligt als perkamenten kaart op het bord; een event toont al zijn opties, een optie
  die nu niet mag grijs. De HUD-balk staat bovenaan, rechts het log met snelheid en overslaan.
- **Gevechtsscherm** (P2-5): een gevecht schuift als arena over het bord. De ridder staat links, de vijand rechts
  (in code getekend per soort, met wapen of kenmerk, eigen kleur en gloeiende ogen). Beide kanten hebben een HP-balk,
  hun worp rolt in de arena met het rite-label eronder. Een slag is echt te zien: aanloop, uitval, slagboog en vonken,
  terugslag of ontwijken, schudden bij een kritieke treffer; een verslagen vijand vergaat tot sintels. Onder de
  vechters staan de laatste regels van het gevecht. Het gevecht speelt vanzelf; knoppen
  verschijnen alleen bij een beslissing (drankje) en aan het einde. **Waarom?** legt de laatste slag stap voor stap uit.
- **Instellingen** (⌘,): taal (NL/EN); de afspeelsnelheid staat bij het log.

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
│  ├─ Model/                   RunState, CombatState, EventSave, MinigameSave, ProfileState, RunFactory
│  ├─ Dice/                    DieModel, Crucible, DiceLoadout, RollPipeline, ComboDetector, DiceModifiers
│  ├─ Effects/                 EffectResolver, EffectContext, TriggerBudget, ResourceBudget
│  ├─ Combat/                  CombatEngine, CombatSession, CombatEvent, StrikeResolver, StrikeEvaluator,
│  │                           StrikeTrace, StatModifierStack, StatBreakdown, EnemyFactory, ScalingTable,
│  │                           StatusSystem, CombatScenario
│  ├─ Board/                   BoardGenerator, MovementResolver
│  ├─ Run/                     RunManager, TileRules
│  ├─ Rewards/                 RewardRules, RewardGenerator, GearFactory, DieDropFactory
│  ├─ Shop/                    ShopGenerator, ShopPricing, ShopPrices
│  ├─ Events/                  EventCycle, EventRules
│  ├─ Minigames/               MinigameRules (Fortuinrad, Eenentwintig)
│  ├─ Simulation/              CombatSimulator
│  └─ Persistence/             SaveManager, SaveEnvelope, SaveDocument, migraties, fixtures, golden
├─ Sources/CinderExpansion     EXPANSION- en lab-modules, via extensiepunten van CinderCore
├─ Sources/CinderSession       GameSession, EventPlayer, SessionSetup, UIText, RunScreen, HeroWalk (+ loc/ui/{en,nl}.json)
├─ Sources/CinderTool          `cinder-tool` (validatie, seeds, fixtures, golden, gevechtssimulatie)
└─ Tests/                      CinderCoreTests (678), CinderExpansionTests (1), CinderSessionTests (51), fixtures

App
├─ Cinderdice.xcodeproj        macOS-app (Swift 6, macOS 14+), gesynchroniseerde map: nieuwe bestanden horen er vanzelf bij
└─ Cinderdice/                 SwiftUI: AppModel, StartView, CampView, RunView, BoardView, RunPanelView,
                               DiceTray, RollingDice, CombatArena, EnemyFigure, SettingsPanel, Theme,
                               artwork (Assets.xcassets)
```

### Ontwerpprincipes
- **De spelkern is puur en platformonafhankelijk.** Alle regels zitten in `CinderCore`. Ze bouwen en testen op
  Linux en macOS, met identieke uitkomsten. De SwiftUI-app is een dunne laag erbovenop: alle logica die de app
  nodig heeft, zit in `CinderSession` en wordt op Linux getest.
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
1. een zelftest van de testcontrole, de documentverwijzingen (`check_doc_refs.py`) en catalogus-ID's = pack-ID's (391);
2. een toolchain-controle (op de Mac: Xcode actief?);
3. één build van de tests in release (`-c release -Xswiftc -enable-testing`); DT-10 gebruikt de `cinder-tool` uit diezelfde build (F5-29);
4. de **testinventaris** (`swift test list`), die gelijk moet zijn aan de `func test…()`-declaraties in de broncode;
5. alle testklassen parallel (één werker per CPU-kern, elk met een volledig testlog), daarna `SaveV2FreezeTests` apart
   en serieel. Elke test uit de inventaris moet precies één keer geslaagd zijn: een gefaalde, overgeslagen,
   afgebroken of niet-vermelde test maakt de CI rood;
6. contentvalidatie per profiel (`core`, `expanded`, `lab`), met de contenthash.

Logs komen in een unieke werkmap (`mktemp`); `CINDER_WRITE_GOLDEN` mag niet gezet zijn. Bij succes eindigt het met
`tests: 730 geslaagd, 0 gefaald`, `inventaris: 730 verwacht = 730 uitgevoerd en geslaagd` en `CI groen.`.

De oude referentie-CI `Tools/ci.sh` (debug, één test tegelijk, ~12 minuten) en het vergelijkingsscript
`Tools/ci_compare.sh` zijn uitgefaseerd en verwijderd (DECISION_LOG F5-28); `Tools/ci_fast.sh` is de enige CI.

### De app bouwen (alleen macOS)
Vanuit de root van de repository:
```bash
xcodebuild -project App/Cinderdice.xcodeproj -scheme Cinderdice -configuration Debug -destination 'platform=macOS,arch=arm64' build 2>&1 | tee xcode_mac.log | tail -5
```
De build moet eindigen met `** BUILD SUCCEEDED **`, zonder compilerwaarschuwingen. Je kunt het project ook in Xcode
openen en starten met ⌘R. Logbestanden `*_mac.log` worden door git genegeerd.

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
swift run -c release cinder-tool simulate-runs --n 10000 --out reports/runs-DATUM-COMMIT --commit COMMIT --date DATUM
```
De release-run van Fase 5 stap 5.11 (F5-125, PHASE5_PLAN §6): hele runs met de bot `random` (uniform uit `legalActions()`,
eigen RNG), na elke actie gecontroleerd (PT-04, PT-05, een niet-legale actie wordt geweigerd, opslaan en laden in het
geheugen geeft dezelfde run). De eerste 100 seeds worden nog eens gespeeld met de andere opslaginstelling en moeten
byte-identiek eindigen. Schrijft `report.md` en `runs.csv`; exitcode 1 als een eis faalt. Opties: `--seed HEX`,
`--determinism N`, `--no-roundtrip`, `--no-probe`, `--max-actions N`, `--stage ID` (sinds stap 5.10 ook `stage.drowned_abbey`
en `stage.star_crater`; standaard `stage.gravefields`). De CI-steekproef (200 runs) zit in `RunSimulationTests`;
`CINDER_RUN_SAMPLE=N` verandert het aantal voor een tijdmeting.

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
| **Run en sessie** | INT-SHOP-01..05, INT-EVT-04/05, UT-SES, UT-SCR (bordscherm) | hele runs met winkels en events; de app ziet precies de legale acties en de echte prijzen |
| **Mutatietests** | `mutate_p22.py`, `mutate_p23.py`, `mutate_p24.py` | elke bewust ingebouwde fout wordt door een test gevangen en byte-identiek teruggedraaid |
| **SIM / PLAY / UX / PF** | simulator (SIM-02, SIM-04), UX-controles op de Mac (UX-07), speeltests en performance | deels; de rest volgt in latere fasen |

Huidige stand (2026-12-10): **730 tests groen** op Linux (678 CinderCore + 1 CinderExpansion + 51 CinderSession),
0 validatiefouten. Contenthashes: core `bfa9be89624b8f62…`, expanded `eba6df3b4c986ebe…`, lab `7b8c20814dd35ac7…`.
De laatste volledige Mac-run was 711/711 bij `c0b2d66`, met identieke contenthashes; de Mac-controle van P2-4 volgt.

---

## 11. Hulpscripts

```bash
python3 Tools/check_doc_refs.py
```
Controleert alle verwijzingen tussen documenten en test-ID's.

```bash
python3 Tools/catalog_to_packs.py --check
```
Controleert dat de catalogus en de packs dezelfde 391 ID's hebben.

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
python3 mutate_p24.py
```
Mutatietests van een app-stap (`mutate_p22.py`, `mutate_p23.py`, `mutate_p24.py`), op Linux en macOS. Per mutatie: back-up,
fout inbouwen, bouwen, de betrokken tests draaien, terugzetten en byte-voor-byte controleren. Met namen als argument
(bijv. `R05 P02`) draait alleen een selectie; `--check` controleert alleen de patronen. Logs komen in `mutlogs/`
(genegeerd door git). Commit nooit terwijl een mutatierun loopt: het script wijzigt tijdelijk bronbestanden.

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
| [CONTENT_CATALOG](CONTENT_CATALOG.md) | alle content (391 ID's) met schema en ID-policy |
| [BALANCING](BALANCING.md) | formules, plafonds, budgetten en getallen, met bewijsniveau en changelog |
| [TECHNICAL_ARCHITECTURE](TECHNICAL_ARCHITECTURE.md) | architectuur, state-model, RollPipeline, StrikeResolver, CombatEngine, RunManager, effectvocabulaire, saves, app en sessie |
| [TEST_STRATEGY](TEST_STRATEGY.md) | testsoorten, test-ID's en status per fase |
| [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) | fasen 1–10, het presentatiespoor en de stand per stap (inclusief macOS-runs) |
| [DECISION_LOG](DECISION_LOG.md) | alle besluiten (D, F3, F4, F5), aannames, open beslissingen (O) en wijzigingshistorie |
| [docs/PHASE2_PLAN](docs/PHASE2_PLAN.md) | plan en resultaat Fase 2 |
| [docs/PHASE3_PLAN](docs/PHASE3_PLAN.md) | plan, besluiten F3-1..17 en resultaat Fase 3 |
| [docs/PHASE4_PLAN](docs/PHASE4_PLAN.md) | plan Fase 4 (stap 0–10) en de stand |
| [docs/PHASE4_AUDIT](docs/PHASE4_AUDIT.md) | architectuur- en risicoaudit van het Fase 4-plan |
| [docs/PHASE5_PLAN](docs/PHASE5_PLAN.md) | plan Fase 5 (stap 5.1–5.7: bord, run, beloningen, winkels, events, minigames) en de stand |
| [docs/P2_PLAN](docs/P2_PLAN.md) | plan van het app-skelet (P2-1..P2-7) en de stand per stap |
| [docs/DECISION_LOG_AUDIT](docs/DECISION_LOG_AUDIT.md) | volledige audit van DECISION_LOG (na stap 10): bevindingen DL-01..DL-13, verwerkt in v1.28 |
| [CONTENT_AUDIT](CONTENT_AUDIT.md) | contentaudit 1.0 (historisch) |
| `docs/history/` | eerdere versies van documenten |

---

## 13. Werkwijze en conventies

- **Kleine, geverifieerde stappen.** Elke fase heeft een plan met genummerde stappen. Een stap is pas klaar
  als `Tools/ci_fast.sh` groen is op Linux. Daarna draait de eigenaar `Tools/ci_fast.sh` op de Mac (en bij app-stappen
  `xcodebuild` en de UX-controle), en wordt die macOS-run vastgelegd in de roadmap en het faseplan.
- **Voorstel vóór uitvoering.** Een nieuwe stap begint met inspectie en een voorstel; pas na akkoord volgt de code,
  daarna tests, mutatietests en een rapport. Fixtures, content en het savegameschema veranderen alleen na expliciete
  toestemming; golden-bestanden worden nooit blind opnieuw geschreven.
- **Besluiten worden vastgelegd.** Ontwerpkeuzes tijdens het bouwen worden F3-n/F4-n/F5-n-besluiten in de
  DECISION_LOG, met hun bron in de documenten. Wat de documenten niet dragen, wordt een open beslissing
  (O-n) ter bevestiging. Er komen geen nieuwe mechanieken zonder toetsing aan het ontwerp.
- **Eerlijke rapportage.** Testresultaten worden letterlijk gerapporteerd. Een stap die niet gedaan is,
  wordt ook zo genoemd.
- **Taal.** Documenten in het Nederlands; code, identifiers en codecommentaar in het Engels. De app is tweetalig
  (EN standaard, NL), met teksten in `loc/ui/{en,nl}.json`.
- **Getallen.** Geen magische getallen in de gameplaycode: alles komt uit `balance.json` of de content
  (UT-LINT-01).
- **Saves.** Het schema heeft een versie (nu v3). Elke schemawijziging krijgt een migratie en fixtures; oude saves blijven laden.
- **Versiebeheer.** Elke stap is één commit met een beschrijvende boodschap. De stand staat in de roadmap en
  de faseplannen.

---

## 14. Woordenlijst

| Term | Betekenis |
|---|---|
| Asring | de vervloekte ring waarover je reist; in het spel een rondlopend, vierkant bord van 24 vakjes |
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
eigen content en een eigen wereld. Er zijn geen assets of teksten uit Heroll gebruikt; de artwork in de app is van de
eigenaar zelf of in code getekend.*
