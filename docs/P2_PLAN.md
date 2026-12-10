# P2 — App-skelet: plan

Status: **plan v1.0, goedgekeurd** · 2026-12-10 (P2-1; ook bevestigd: de Slagrij-editor is een scherm binnen `awaitingRoll`,
zonder eigen fase `rowEditor`). Besluiten: DECISION_LOG §3.3 (F5-107, A1–A4; F5-108, S-1..S-6 voor P2-2).
**Voortgang:** P2-1 gereed (`4b29754`); P2-2 (`CinderSession`) afgerond bij `b5d92b9`: 700/700 op Linux en macOS, mutaties 27/27 gevangen. P2-3: besluiten T-1..T-9 (F5-109); `SessionSetup` met tests en
mutaties gereed (`e6d1b48`); het Xcode-project aangemaakt door de gebruiker (`fb0d8f1`, BUILD SUCCEEDED op de Mac);
deel 2 (projectbestand, `UIText`, app-bronnen): 711/711 op Linux, mutaties 25/25 op Linux; Mac bij `c0b2d66`: `xcodebuild` BUILD SUCCEEDED (Swift 6, macOS 14, 0 compilerwaarschuwingen), CI 711/711, UX-07 P2-3 door de gebruiker afgevinkt (nieuwe run, acties en log, hervatten, bevestiging, taal, save in de sandbox-container). **P2-3 afgerond.**
**P2-4 (F5-114):** bordscherm (`RunScreen` in CinderSession, `BoardView`, `RunPanelView`, HUD-balk), alleen-lezende winkelprijzen; UT-SCR-01..06, mutaties 28/28 op Linux (`mutate_p24.py`). Mac-build geslaagd; de eerste screenshot toonde een leeg bord: vóór `beginRun` heeft het bord nog geen vakjes, waardoor het rooster 1 × 1 werd en het paneel (met Begin) verdween. Opgelost: het scherm neemt dan de vorm uit `structure.boardSize`, de app toont lege tegelplekken; UT-SCR-07, mutatie R21 gevangen (29/29). De test-ID's heten nu UT-SCR (de UT-BRD-nummers botsten met stap 5.1; gebruikersbesluit 2026-12-10). Daarna (gebruikersbesluit 2026-12-10): de bewegingsworp rolt zichtbaar over het midden van het bord (`RollingDice.swift`), alleen beeld, getimed door de `EventPlayer` (600 ms bij 1×; snelheid, Overslaan, Instant en Reduce Motion gelden). Daarna: de held loopt vakje voor vakje als medaillon met de eigen ridder-art (`EventPlayer.heroStep` in `HeroWalk.swift`, UT-SCR-08, mutaties H01–H05 gevangen, 34/34); het paneel wacht tot worp en loop gespeeld zijn. Daarna het bord op tafel (F5-114 (8)): licht schuin, perkamenten vakken, aparte dobbelbak vóór het bord, keuzes als kaart op het bord. Gevechtsanimatie volgt in P2-5 (gebruikersbesluit: arena over het bord, vijanden in code getekend). Wacht op de Mac (UX-02, UX-07).
**P2-5 (F5-115):** gevechtsscherm als arena over het bord (`CombatScreen` in CinderSession, `ArenaView`, `EnemyFigure`): automatisch gevecht, worpen in de arena, uitleg van een slag op verzoek; UT-CBT-01..07, mutaties 23/23 op Linux (`mutate_p25.py`). Bij de mutaties bleken C05 (begrenzing van het drankje) en C13 (pauze bij een beslissing) equivalent: de engine begrenst de heling al en staat `combatStep` bij een beslissing niet toe; die dode code is weg. UT-CBT-07 vond een echte fout: een stap die de Poort passeert en op een gevecht landt, toonde de HP van vóór de heling van de Poort; opgelost. Wacht op de Mac (UX-02, UX-05 deels, UX-07).
**Na de eerste Mac-screenshot (F5-116):** een event toonde alleen "Choose option 2" (optie A mag pas met een zegen). Nu toont de kaart alle opties met hun tekst, een niet-mogelijke grijs met "Nu niet mogelijk"; de kaart is perkament; en de zet bevestigt zichzelf als er niets te kiezen valt. UT-SCR-09, UT-SCR-10, mutaties S01–S06 6/6 gevangen (`mutate_p25.py`, nu 29).
**Na de eerste Mac-screenshot van de arena (F5-117):** echte gevechtsanimatie (uitval, slagboog, vonken, terugslag, ontwijken, schudden, helings- en statuseffecten, rondebanner, vergaan tot sintels), grotere arena, gedetailleerde vijanden, logregels; Waarom? blijft tussen de slagen (UT-CBT-08, mutaties C20, C21 gevangen; `mutate_p25.py` nu 31).
**Uitrusting in de dobbelbak (F5-118):** in gevecht en beloning toont de dobbelbak de vier slots en de totale stats van de held (UT-SCR-11, mutaties Q01–Q12 gevangen; `mutate_p25.py` nu 43).
**Obsidian & Gold (F5-119, F5-120):** ontwerp goedgekeurd (`687f1a9`) en uitgevoerd in V1–V7: stijlbasis (`6c78096`), Sintelcirkel (`14092b8`), dobbelstenen per materiaal (`860f43d`), bovenbalk, zijpaneel en Slagrij-riem (`02c06af`), kaart zonder scrollen (`a7a5e14`), leesbare uitleg (`685d099`), bord- en HUD-afronding (`0e54bb6`), taferelen (`f9a5cea`), arena (`c14ca42`). Nieuwe tests UT-SCR-12..15, UT-CBT-09..11; mutaties V01–V06 in `mutate_p25.py` (nu 49; C09 en C17 wezen nog naar oude code en zijn bijgewerkt). Linux-CI 739/739. De app-code is alleen op syntaxis gecontroleerd (Linux): de Mac-build en het speeltesten staan nog open.
Basis: DEVELOPMENT_ROADMAP (Fase 5, rij P2), TECHNICAL_ARCHITECTURE §2, §5.1, §10, §13, GAME_DESIGN §15,
TEST_STRATEGY §4 en §9, en de code van Fase 2–5 (`Packages/CinderCore`, `main` = `6d960d3`).

Voorwaarde: stap 5.7 is afgerond (Linux- en macOS-CI 679/679 op `b57e6c6`; mutaties B01–B24 gevangen).

---

## 1. Doel en afbakening
- **Doel (ROADMAP P2):** een Xcode-project met `GameSession`, `EventPlayer`, een gevechtsscherm en een
  Slagrij-editor; functioneel, nog zonder art, audio of deeltjes.
- **Wel in P2:**
  - een run starten, spelen en hervatten met elke actie die de engine nu kent;
  - een functioneel scherm per fase;
  - stenen verplaatsen (`moveDie`) als engine-substap;
  - Nederlands en Engels vanaf het begin.
- **Niet in P2:**
  - art, `DieView` in 2,5D, SpriteKit-deeltjes en audio (P4);
  - het hoofdmenu volgens GAME_DESIGN §15: in P2 alleen Nieuwe Run en Doorgaan;
  - Archief, Codex, Statistieken en Instellingen (behalve de taalkeuze);
  - de baasovergang. De Poort van de laatste verdieping heeft tot stap 5.9 geen legale actie (G2), dus een run
    in P2 stopt daar.
  - XCUITest (UX-01): pas als de schermen stabiel zijn (P3).

## 2. Besluiten van de gebruiker (2026-12-10, F5-107)

| Besluit | Inhoud |
|---|---|
| **A1** | De gebruiker maakt het Xcode-project zelf aan via een stappenlijst. Daarna schrijft Claude de bronbestanden. |
| **A2** | De gebruiker bouwt op de Mac en levert de volledige logs aan; geen Remote Control. Elke stap noemt de exacte commando's en de resultaten die nodig zijn. |
| **A3** | `moveDie` hoort bij P2, als aparte engine-substap met eigen ontwerpbesluiten, tests en mutatietests. |
| **A4** | De app ondersteunt vanaf het begin Nederlands en Engels. Content-teksten komen uit de bestaande `loc/nl.json` en `loc/en.json`, zonder onnodige wijzigingen aan bestaande vertalingen. |

**Voorwaarden bij A3:**
- alleen toegestaan in fase `awaitingRoll`;
- niet tijdens gevechten, keuzes of andere lopende acties;
- geen wijziging aan het savegameschema; alleen de bestaande steenpositie verandert;
- RNG-streams mogen niet onbedoeld verschuiven;
- de actie wordt via `legalActions()` aangeboden.

**Werkwijze per stap** (besluit van de gebruiker):
1. eerst inspectie en een concreet uitvoeringsvoorstel;
2. scope, bestanden, tests en risico's vastleggen;
3. pas na akkoord uitvoeren;
4. tests en de relevante mutatietests uitvoeren;
5. de resultaten volledig rapporteren;
6. stoppen voor beoordeling.

Commits, pushes en merges alleen met afzonderlijke toestemming. Bij engine-wijzigingen blijven determinisme,
savegamecompatibiliteit, RNG-onafhankelijkheid en de bestaande fixtures leidend.

## 3. Inventaris: wat de engine al levert

| Nodig voor de app | Aanwezig |
|---|---|
| Een run spelen | `RunManager`: `legalActions()`, `apply(_:)`, `apply(_:savingTo:as:)` (opslaan na elke stap, `SaveFailed` met `hasUnsavedState`), `persist`, `resume(from:)` |
| Knoppen | `GameAction`: 23 cases (bewegen, keuze, Smeltkroes, gevecht, beloning, winkel, events, `twentyOne`) |
| Animaties | `RunEvent`: 43 cases, waaronder `combat(CombatEvent)` voor elk gevechtsmoment |
| Uitleg | `RollTrace`, `StrikeTrace`, `StatBreakdown` (TECH P9) |
| Nieuwe run | `ContentDatabase.load(profile:)`, `BalanceConfig`, `RunFactory.newRun`, de stap `beginRun` |
| Opslaan | `SaveManager` (atomisch, `.bak`, quarantaine, migraties), `active_run.json` |
| Teksten | `ContentDatabase.text(_:_:)` met `loc/nl.json` en `loc/en.json` per pack |
| Slagrij | `DiceLoadout`: `combatDice`, `movementDice`, `capacity`, `move(_:to:in:)` (alleen intern), `violations` |

### Gaten
- **G1:** er is geen `GameAction` om een steen te verplaatsen (`DiceLoadout.move` bestaat, maar is geen actie). Dit
  wordt opgelost in P2-6a (A3).
- **G2:** de Poort van de laatste verdieping is tot stap 5.9 niet speelbaar (F5-03, F5-07). Niet op te lossen
  in P2.
- **G3:** SwiftUI bouwt niet op Linux. Observation werkt op Linux wel (gecontroleerd met Swift 6.0.3). Daarom zit alle
  sessielogica in een package-target dat op Linux en macOS getest wordt; de SwiftUI-laag blijft dun.
- **G4:** de schets van `RunPhase` en `GameAction` in TECH §5.1 wijkt af van de code. In P2-1 bijgewerkt naar
  de echte stand.

## 4. Opzet

```
Cinderdice/
├─ App/                                 # alles van de app (F5-109 T-2)
│  ├─ Cinderdice.xcodeproj              # aangemaakt door de gebruiker (A1, `fb0d8f1`); project.xcproj (JSON); bundle-ID nl.cinderdice.app
│  └─ Cinderdice/                       # gesynchroniseerde map (T-3): alleen SwiftUI-schermen
│     ├─ CinderdiceApp.swift · AppModel.swift · StartView.swift · RunView.swift (P2-3)
│     ├─ Screens/ (Start, Board, Combat, Choice, Reward, Shop, Event, Minigame, RowEditor)
│     └─ Assets.xcassets               # de app-teksten staan in CinderSession (F5-108 S-1 B)
└─ Packages/CinderCore/
   ├─ Sources/CinderSession/            # nieuw library-target: Foundation + Observation, geen SwiftUI
   │  ├─ SessionSetup.swift             # opslagmap, taal, sessie en een nieuwe seed (P2-3, F5-109)
   │  ├─ GameSession.swift              # @MainActor @Observable
   │  ├─ EventPlayer.swift              # wachtrij, snelheid, overslaan, tijd van buiten (EventPlayerDriver)
   │  ├─ EventTiming.swift              # vaste duur per eventsoort (S-2)
   │  ├─ SessionText.swift              # TextKey, SessionLine (S-1)
   │  ├─ UIText.swift                   # UIKey (schermteksten), UIMessages (P2-3)
   │  └─ Resources/loc/nl.json, en.json, ui/nl.json, ui/en.json # app-teksten NL + EN
   └─ Tests/CinderSessionTests/         # draait in Tools/ci_fast.sh op Linux en macOS
```

- **Afhankelijkheden:** `App → CinderSession → CinderCore`. CinderSession importeert nooit CinderExpansion in P2;
  dat komt pas met de EXP-schermen. De app spreekt de engine alleen aan via `GameSession` (TECH §2).
- **GameSession:**
  - houdt de `RunManager`, de `SaveManager`, de content en de taal;
  - begint een nieuwe run (de seed komt alleen bij de start uit het systeem en staat daarna in `RunState`);
  - hervat `active_run.json`;
  - geeft `legalActions()` door en voert een actie uit met `apply(_:savingTo:)`;
  - zet de events in de `EventPlayer`;
  - meldt `illegalAction` en `SaveFailed` aan de UI zonder de stap te herhalen.
- **EventPlayer:**
  - speelt `RunEvent`s af met snelheid 1×/2×/4×/direct en een knop om over te slaan;
  - de UI-state komt altijd uit de engine-state na afloop (TR-6);
  - animaties veranderen nooit gameplay;
  - de klok is vervangbaar, zodat de tests zonder wachten draaien.
- **Teksten (A4):**
  - content-namen en -beschrijvingen komen via `ContentDatabase.text` uit de bestaande `loc/nl.json` en
    `loc/en.json`; die blijven byte-identiek;
  - de teksten van de app zelf (acties, events, waarden) staan in `CinderSession/Resources/loc/nl.json` en
    `en.json`, los van de content-loc (F5-108 S-1 B; eerder gepland: `Localizable.xcstrings` in `App/`);
  - de stabiele sleutel per actie en per event bepaalt CinderSession (testbaar); de SwiftUI-laag zoekt alleen de
    tekst op.
- **Knoppen:** een knop is alleen actief als zijn actie in `legalActions()` staat (GAME_DESIGN §15, UX-02).

## 5. Stappen

| Stap | Inhoud | Controle |
|---|---|---|
| **P2-1** | Docs: dit plan; TECH §2, §5.1, §10 en §13; DECISION_LOG F5-107; TEST_STRATEGY (test-ID's P2); ROADMAP, README en PHASE5_PLAN | Linux (`check_doc_refs`, CI) |
| **P2-2** | `CinderSession`: `GameSession` en `EventPlayer` met tests (UT-SES, UT-EVP); `Package.swift` krijgt een target; `ci_fast.sh` vindt de nieuwe testklassen zelf (geen scriptwijziging) · **uitgevoerd** (F5-108) | Linux en Mac (CI, mutaties) |
| **P2-3** | Stappenlijst voor het Xcode-project (A1); app-schil: venster ≥ 1100×720, start met Nieuwe Run en Doorgaan, opslagmap in Application Support (sandbox), taalkeuze NL/EN | Mac (`xcodebuild`, UX-07) |
| **P2-4** | Bord en HUD; panelen voor keuze, beloning, winkel, event en Eenentwintig | Mac (UX-02, UX-07) |
| **P2-5** | Gevechtsscherm met de `EventPlayer` (worpen, rite-label, slag-trace, log, beslispunten, snelheid) | Mac (UX-05 deels, UX-07) |
| **P2-6a** | Engine: `GameAction.moveDie` (A3) met ontwerpbesluiten, tests (UT-ROW) en mutatietests | Linux en Mac (CI, mutaties) |
| **P2-6b** | Slagrij-editor: rij, reserve, Padslots en vlakken tonen; verplaatsen via `moveDie` | Mac (UX-07) |
| **P2-7** | CI: `xcodebuild build` voor de app in `ci_fast.sh` (alleen macOS, T8); docs en het eindrapport | Linux en Mac |

Elke stap volgt de werkwijze van §2: eerst inspectie en een voorstel, pas na akkoord uitvoeren, daarna rapporteren en
stoppen. Engine-werk (P2-6a) komt vóór de editor (P2-6b). De volgorde P2-2 → P2-7 ligt vast, behalve dat P2-6a naar
voren mag als de gebruiker dat wil.

### Open punten, te beslissen in de stap zelf
- **P2-2 (besloten, F5-108):** tekstsleutels en app-teksten in CinderSession (S-1 B); vaste duur per eventsoort
  (S-2); nieuwe run alleen met bevestiging, nooit over een nieuwer schema (S-3); na `SaveFailed` geen acties tot
  `retrySave()` slaagt (S-4 A); profiel `core`, `stage.gravefields` (S-5); geen automatische acties (S-6).
- **P2-3 (besloten, F5-109):** bundle-ID `nl.cinderdice.app` (T-1); project en bronnen in `App/` (T-2) met
  gesynchroniseerde mappen (T-3); macOS 14 (T-4); taalkeuze in `UserDefaults` (T-5), standaard Engels (F5-110, vervangt T-6 "systeemtaal");
  `appVersion` 0.2.0 (T-7); App Sandbox zonder netwerk, Sign to Run Locally (T-8); `mutlogs/` en `*_mac.log` in
  `.gitignore` (T-9).
- **P2-6a:** welke verplaatsingen legaal zijn: rij ↔ reserve ↔ Padslots, capaciteit (Tweeling telt 2 slots), alleen
  padstenen in een Padslot, wisselen of alleen naar een vrije plek; of een lege Slagrij (Vuist) mag ontstaan.
  Dit zijn ontwerpvragen voor de gebruiker.

## 6. Tests (ID's in TEST_STRATEGY)
- **UT-SES-01..06 (P2-2):** de `GameSession` start, hervat, voert alleen legale acties uit, slaat na elke stap op,
  gaat correct om met `illegalAction` en `SaveFailed`, en geeft voor elke actie en elk event een tekstsleutel met
  NL- en EN-tekst.
- **UT-EVP-01..05 (P2-2):** de `EventPlayer` houdt de volgorde, kent de snelheden en het overslaan, eindigt altijd in
  de engine-state en verandert nooit de run.
- **UT-ROW-01..06 (P2-6a):** `moveDie` alleen in `awaitingRoll`, de legaliteitsregels, opslaan en hervatten, geen
  RNG-verschuiving, een crash bij elke schrijfstap, geen schemawijziging.
- **UX-02, UX-04, UX-05 (deels), UX-07 (P2-3..P2-7):** op de Mac, met een handmatige checklist; UX-01 (XCUITest)
  volgt in P3.
- **UT-SES-07, 08 (P2-3):** `SessionSetupTests` en `UITextTests` (TEST_STRATEGY).
- **Mutatietests:** voor P2-2 en P2-6a, met een script dat de gebruiker op de Mac draait (zoals `mutate_57b.py`);
  P2-2: `mutate_p22.py` (27 mutaties op CinderSession); P2-3: `mutate_p23.py` (25 mutaties op `SessionSetup` en
  `UIText`); P2-4: `mutate_p24.py` (34 mutaties op `RunScreen`, `HeroWalk`, de winkelprijzen en de schermteksten).

## 7. Risico's

| Risico | Maatregel |
|---|---|
| SwiftUI-code is op Linux niet te bouwen of te testen (G3) | Logica in CinderSession met Linux-tests; dunne schermen; elke app-stap een `xcodebuild` op de Mac met volledig log (A2) |
| EventPlayer en engine lopen uit de pas (TR-6) | De UI leest de state na de events; de EventPlayer verandert de run niet (UT-EVP) |
| Opslaan op de main thread duurt te lang (PF-04) | Eerst meten in P2-3; pas een maatregel als de meting dat vraagt |
| Onbedoelde engine-wijziging via de app | De app gebruikt alleen `GameSession`; de engine verandert alleen in P2-6a, met eigen besluiten en tests |
| `moveDie` verschuift een RNG-stream of breekt een save | P2-6a: trekt niets, alle zeven streams bit-identiek getest, geen nieuw veld, bestaande fixtures en golden-bestanden ongewijzigd |
| Conflicten in `project.pbxproj` | Het project wordt één keer aangemaakt (A1); bestanden in `App/Cinderdice/` horen via een gesynchroniseerde map (F5-109 T-3) vanzelf bij het target |
| Strict concurrency (`@MainActor` versus `Sendable`) | `RunManager` is een `Sendable` struct; `GameSession` werkt alleen op de main actor; getest in P2-2 |

## 8. Definitie van klaar (P2)
- Linux- en macOS-CI groen, inclusief CinderSessionTests en (vanaf P2-7) `xcodebuild build` van de app.
- Op de Mac: een nieuwe run kan van start tot de laatste Poort worden gespeeld, in het Nederlands en in het Engels.
  Elk scherm biedt alleen legale acties aan. Afsluiten en hervatten levert hetzelfde vervolg (UX-07).
- `moveDie` is gebouwd en getest; alle mutaties zijn gevangen.
- De contenthashes, golden-bestanden, fixtures en `loc/*.json` zijn ongewijzigd, tenzij de gebruiker een wijziging
  apart goedkeurt.
