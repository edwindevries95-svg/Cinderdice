# Fase 5 — Bord en runstructuur: implementatieplan

Status: **plan v1, ter beoordeling** · 2026-12-04. Fase 5 is **nog niet gestart**: stap 5.1 begint pas na goedkeuring van
dit plan. De besluiten staan in DECISION_LOG §3.3 (F5-01..F5-06); de open deelvragen zijn O-18 en O-19.
Basis: DEVELOPMENT_ROADMAP (Fase 5), GAME_DESIGN §3, §4, §8–§10, CONTENT_CATALOG §1, §2, §11, BALANCING §8, §9,
TECHNICAL_ARCHITECTURE §5.1, §7.1, §9, TEST_STRATEGY, en de code van Fase 2–4 (`Packages/CinderCore`).

Voorwaarde: Fase 4 is afgerond, Linux-CI groen bij `1d802fa` (367/367). **De macOS-CI van de laatste commits
(`5e594be`..`1d802fa`, F4-88..F4-90) staat nog open** en wordt apart gerapporteerd.

---

## 1. Werkafspraken (bewaakt in elke stap)
- Kleine functionele onderdelen: na elke stap is er iets speelbaars of toetsbaars.
- Per stap alleen gerichte tests, met de ID's uit TEST_STRATEGY. Nieuwe architectuurtests alleen bij een concrete behoefte.
- Bestaande infrastructuur hergebruiken (§2). **Geen nieuwe gevechtsmotor en geen tweede persistence-laag.**
- Niet opnieuw bewijzen wat Fase 4 al bewees (gevechtsregels, budgetten, plafonds, hervatten binnen een gevecht).
- Geen balanswaarden wijzigen. Geen nieuwe mechanieken: alles volgt uit de documenten. Open ontwerpvragen gaan naar de gebruiker.
- Na **elke** stap: volledige `Tools/ci.sh` op Linux, rapport (wijzigingen, tests, afwijkingen), commit en push alleen bij groen,
  daarna de macOS-CI door de gebruiker. Pas na controle volgt de volgende stap.
- README bij elke stap bijwerken; DECISION_LOG alleen bij een besluit of lezing.

---

## 2. Architectuur: inspectie van wat er is en wat hergebruikt wordt

| Bestaand (Fase 2–4) | Gebruik in Fase 5 |
|---|---|
| `RunState` (v2) met `BoardState { tiles, position, beacons, shadows }`, `RunPhase`, `RunStatistics`, `RunCounters` | Blijft de enige state. v3 voegt alleen velden toe (§5). |
| `RNGStreams` met de streams `board`, `movement`, `combat`, `rewards`, `events`, `shop`, `minigame` | Elke stap trekt uit zijn eigen stream (DT-05). Er komt geen nieuwe stream bij. |
| `RunFactory.newRun` | Blijft de start van een run. Het bord wordt in de eerste RunManager-stap gemaakt (§5, punt 5). |
| `EnemyFactory.start(_:enemy:encounter:shadows:)`, `CombatSession`, `CombatEngine`, `finishCombat` / `finish(savingTo:)` | **Elk** gevecht (Bloedpad, schaduw, Duelkring, Dief, baas) loopt hierlangs. De RunManager start het gevecht via de EnemyFactory, geeft `advanceCombat` door aan `CombatSession.advance(savingTo:)` en sluit af met `finish(savingTo:)`. |
| `SaveManager` (atomisch schrijven, P-1..P-3, `.bak`, quarantaine), `MigrationRegistry`, `SaveFailed`-semantiek (F4-75) | De RunManager slaat op met `SaveManager.save` na elke vastgelegde stap. Er komt geen eigen schrijf- of herstelcode bij. |
| Het commit-patroon van `CombatSession` (regelstap op een kopie → invarianten → vastleggen → opslaan) | De RunManager volgt hetzelfde patroon. Als het nodig blijkt, wordt het gedeeld, niet gekopieerd. |
| `Crucible` (Smeltkroes, Fase 3), `DiceLoadout` (Slagrij, reserve, Padslots), `RollPipeline` (context `movement`/`minigame`), `ComboDetector` | Smeltkroes, Slagrij-editor, de bewegingsworp, het Bouwveld en Eenentwintig. |
| `EffectResolver` en `TriggerBudget` (o.a. goud uit triggers ≤ 60 per verdieping) | Beweging- en vakjes-triggers en de goudbudgetten. |
| `BalanceConfig` (`structure`, `tileWeights`, `economy`, `drops`, `settlement`) | Alle getallen van Fase 5 staan er al in. Er komt geen nieuwe sleutel bij, behalve na een besluit. |
| `GoldenRecords` / `cinder-tool make-golden`, `simulate-batch`, de hervattingsharnas (DT-09) | Golden-bescherming, de release-run (F5-06) en hervattingstests op runniveau. |

**Nieuw (alleen wat ontbreekt):**
- `BoardGenerator` en `MovementResolver`;
- `TileResolver` met één handler per vakjestype;
- `EventRunner` (keuzegraaf + cyclus, F5-04);
- `ShopService` (Smous, Nachtmarkt, gravure);
- de minigames;
- `RewardGenerator`;
- `RunManager` met `legalActions()` / `apply(_:)`;
- `RunScore` en de afrekening;
- de bot `random` en `cinder-tool simulate-runs`.

**Technische keuze ter beoordeling:**
- **Wat de code nu doet.** TECH §5.1 beschrijft `RunPhase` met geassocieerde waarden. De code (Fase 2) gebruikt een
  string-enum plus een aparte optionele state (`combat`), met de invariant "fase ⇔ state".
- **Voorstel.** Dat patroon voortzetten: elke nieuwe fase (keuze, winkel, event, minigame) krijgt een eigen optioneel
  state-veld.
- **Documentatie.** TECH §5.1 wordt in stap 5.2 daarop aangepast.

---

## 3. Besluiten en open vragen

| # | Inhoud | Invloed op het plan |
|---|---|---|
| F5-01 | Smous: één trekking per run, vast vakje, in `RunState` | 5.1 trekt de positie; 5.5 gebruikt hem; v3-veld |
| F5-02 | Smous actief op verdieping 3, 6, 9 | 5.5 |
| F5-03 | Baas direct bij het passeren van de Poort op verdieping 10; restbeweging vervalt; één vastgelegde stap | 5.1 (stopregel), 5.9 (start) |
| F5-04 | Events: geen herhaling binnen een cyclus, nieuwe cyclus zonder direct herhalen; persistent | 5.6; v3-veld |
| F5-05 | Savegame v3 met migratie v2 → v3; v2 ongewijzigd; P-1 blijft | 5.2, §5 |
| F5-06 | CI-steekproef met vaste seeds; release-run 10.000 runs met rapport, verplicht | 5.11, §6 |
| **O-18** | Welke Poort-effecten gelden bij de laatste passage vóór de baas? | **open**, blokkeert 5.9 |
| **O-19** | Het v2-origineel bewaren na een geslaagde migratie? | **open**, blokkeert 5.2 |

De **lezingen** bij F5-01 en F5-04 (uniforme trekking, cyclus per pool, wat "toegestaan" is) zijn ter bevestiging bij dit plan.

---

## 4. Stappen

Elke stap: doel → inhoud → hergebruik → afhankelijkheden → tests → acceptatie. Na elke stap volgt de volledige CI.

### 5.1 Bord en beweging
- **Inhoud:**
  - `BoardGenerator`: 24 vakjes; hoeken 0/6/12/18 vast; zijvakjes gewogen volgens `tileWeights.core`; de Smous één keer
    per run (F5-01); 50 % verversing van de niet-vaste zijvakjes per verdieping; bakens en schaduwen blijven staan.
  - `MovementResolver`: 2 Padstenen via de `RollPipeline` (context `movement`); stappen; wrap-around; passeren en
    landen als aparte gebeurtenissen.
  - De Poort verhoogt de verdieping. Op verdieping 10 stopt de beweging bij de Poort (F5-03). Wat daar gebeurt, volgt in 5.9.
- **Nog niet:** vakjeseffecten; alle vakjes zijn nog neutraal.
- **Hergebruik:** RNG-streams `board`/`movement`, `RollPipeline`, `BalanceConfig.structure`.
- **Afhankelijk van:** niets.
- **Tests:** UT-BRD-01..08: 2d6-verdeling, wrap-around, passeren vs landen, Poort = verdieping voltooid, verversing 50 %,
  hoeken en Smous vast. "Bakens ≤ 10, schaduwen ≤ 4/5" volgt in 5.7/5.8.
- **Acceptatie:** dezelfde seed geeft hetzelfde bord en dezelfde beweging.

### 5.2 RunManager, `legalActions()` en savegame v3
- **Inhoud:**
  - `RunManager.legalActions()` / `apply(_:)` (TECH §5.1) voor de fasen `awaitingRoll`, `movementPreview` en het
    afhandelen van een vakje.
  - Elke actie: regelstap op een kopie → invarianten → vastleggen → `SaveManager.save`.
  - `.illegalAction` bij een actie buiten de lijst.
  - Savegame v3 en de migratie v2 → v3 (§5).
- **Hergebruik:** `SaveManager`, `MigrationRegistry`, het commit-patroon van `CombatSession`, `SaveFailed`.
- **Afhankelijk van:** 5.1 en O-19.
- **Tests:**
  - UT-RUN-01 (toestandsmachine) en UT-RUN-02 (elke legale actie slaagt, elke andere gooit);
  - DT-01 en DT-04 op runniveau;
  - nieuwe SV-tests voor v3, toe te voegen aan TEST_STRATEGY in deze stap:
    - migratie v2 → v3 golden (puur, geen veld verdwijnt zonder vermelding);
    - een kapotte migratie laat het origineel staan (P-1);
    - een crash bij elke schrijfstap met een v2-primaire;
    - schemavingerafdruk `run_v3_fields.txt`;
  - SV-06: de v1- en v2-fixtures blijven vastgepind en laden via de keten.
- **Acceptatie:** opslaan en laden na elke actie geven een identiek vervolg; golden opnieuw gemaakt volgens §5, punt 6.

### 5.3 Eenvoudige vakjes en gevechten op het bord
- **Inhoud:**
  - Vakjes: Poort (passeren/landen; Slagrij +1 op verdieping 4/8), Stille Weg, Zegenschrijn (1 uit 3), Smeltkroes.
  - Bloedpad: gevecht tegen een Stage-vijand via EnemyFactory en `CombatSession`; afsluiten met `finish`.
  - De bijbehorende CORE-records worden `ready`. De inhoud staat exact in CATALOG §2.
- **Hergebruik:** EnemyFactory, CombatSession/Engine, Crucible, `blessingChoiceCount`.
- **Afhankelijk van:** 5.2.
- **Tests:** gericht per vakje; SV-09/SV-10 (een gevecht op het bord, opslaan en laden midden in het gevecht);
  contentvalidatie.
- **Acceptatie:** een run loopt van verdieping 1 tot en met 9 met alleen deze vakjes.

### 5.4 Beloningen en drops
- **Inhoud:** `RewardGenerator`:
  - goud volgens BALANCING §8.1;
  - gear- en steenkansen;
  - zeldzaamheid per verdieping;
  - keuze 1 uit 2/3;
  - plaatsen of weggooien.
- **Hergebruik:** RNG-stream `rewards`, `drops`, `TriggerBudget`.
- **Afhankelijk van:** 5.3.
- **Tests:** gerichte verdelingstests met vaste seeds; EX-04 deels (goud uit triggers ≤ 60 per verdieping, #14).
- **Acceptatie:** drops volgen `balance.json`; de goudbudgetten worden niet overschreden.

### 5.5 Smous, Nachtmarkt en de gravure-dienst
- **Inhoud:**
  - aanbod (2/3 stenen, gear, drankje, dienst);
  - prijzen, inflatie +10 % per aankoop per bezoek, Nachtmarkt ×1,5 zonder reroll;
  - Smous-reroll 10 (+5) en actief op 3/6/9 (F5-02);
  - gravure 30 × 1,5^n.
- **Hergebruik:** `economy`, Crucible (gravure), RNG-stream `shop`.
- **Afhankelijk van:** 5.4.
- **Tests:** UT-ENC (inflatie, Nachtmarkt); DT-05 (een reroll verandert de volgende gevechtsworp niet).
- **Acceptatie:** prijzen gelijk aan BALANCING §8.2.

### 5.6 Events
- **Inhoud:** de 13 CORE-events (CATALOG §11) als keuzegraaf; Voorteken/Onheil; de cyclus volgens F5-04 in de v3-state.
  `event.thief` speelt via `enemy.thief`, dat `ready` wordt.
- **Hergebruik:** RNG-stream `events`, het bestaande gevechtspad voor de Dief.
- **Afhankelijk van:** 5.4.
- **Tests:**
  - UT-ENC (events: keuzegraaf, kosten);
  - cyclustests: geen herhaling binnen een cyclus, de nieuwe cyclus begint niet met het laatste event, en opslaan en
    laden midden in een cyclus geeft hetzelfde vervolg.
- **Acceptatie:** elk event is speelbaar; elke uitkomst houdt de invarianten.

### 5.7 Minigames
- **Inhoud:**
  - Fortuinrad (Lotsteen);
  - Bouwveld (⌊som/2⌋ bakens, 1–5, max 10; goud per passage);
  - Eenentwintig (inzet 0/20/40; de geest trekt tot ≥ 17; ×2/×3).
- **Hergebruik:** RollPipeline (context `minigame`), RNG-stream `minigame`, `die.system.fate`.
- **Afhankelijk van:** 5.4.
- **Tests:** UT-ENC (Eenentwintig: bust, stand, gelijk; Bouwveld; Fortuinrad); UT-BRD (bakens ≤ 10).
- **Acceptatie:** uitkomsten exact volgens CATALOG §2.

### 5.8 Schaduwen, Duelkring en Kampioen
- **Inhoud:**
  - Schaduwen vanaf verdieping 5: +1 per verdieping op een Bloedpad, max 4 (`event.shadow_grows` mag de 5e geven).
  - `enemy.shadow_warden` en `enemy.champion` worden `ready`.
  - Duelkring: reeks, geen drankjes, stopt op 1 HP.
- **Hergebruik:** EnemyFactory (`shadows:`, schaal `scaling.shadow`/`scaling.champion` bestaan al).
- **Afhankelijk van:** 5.3 en 5.6.
- **Tests:**
  - UT-BRD (schaduwen ≤ 4/5);
  - DT-12 uitgebreid met het schaduwgevecht (O-15, #13);
  - de invarianten voor de Duelkring.
- **Acceptatie:** het schaduwgevecht staat in de golden DT-12.

### 5.9 Baas, afrekening, RunScore en statistieken
- **Inhoud:**
  - De baasovergang op verdieping 10 als één vastgelegde stap (F5-03, O-18); schaduwbonus.
  - Overwinning en nederlaag; de afrekening (BALANCING §9.2, alleen naar `pending…`; het profiel volgt in Fase 7).
  - RunScore (GAME_DESIGN §9.3) en RunStatistics (§9.4, de velden die Fase 5 al heeft).
- **Hergebruik:** `BossRules`, `finishCombat`, `settlement`.
- **Afhankelijk van:** 5.3, 5.8 en O-18.
- **Tests:**
  - UT-RUN (afrekening, RunScore, statistieken);
  - de baasovergang: opslaan en laden precies op de overgang geeft hetzelfde vervolg;
  - een crash tijdens de overgang laat óf de staat ervoor óf erna achter.
- **Acceptatie:** een volledige Stage 1-run eindigt in overwinning of nederlaag.

### 5.10 Content Stage 2–3
- **Inhoud:**
  - de 8 normale vijanden van Stage 2–3 en `stage.drowned_abbey` / `stage.star_crater` worden `ready`, volgens
    CATALOG §1 en §3 (de bazen zijn al ready);
  - de resterende CORE-zegeningen en gearbasissen die een run nodig heeft, worden ook `ready`.
- **Hergebruik:** ContentValidator, EnemyFactory, `stageFactor`.
- **Afhankelijk van:** 5.9.
- **Tests:** contentvalidatie; DT-12 uitgebreid met Stage 2–3 (#13); EX-03 en EX-04 met runstructuur (#14).
- **Acceptatie:** runs op alle drie de Stages zijn speelbaar.

### 5.11 Integratie, bot en acceptatie
- **Inhoud:**
  - Bot `random`: kiest uniform uit `legalActions()` met een eigen RNG, los van de spelstreams.
  - `cinder-tool simulate-runs` (vaste seeds, rapport in `reports/`, twee runs byte-identiek).
  - CI-steekproef (§6).
- **Tests:** PT-04..06, SV-11, SV-12 voor runs, DT-06, SIM-02 op volledige runs.
- **Acceptatie:** de acceptatiecriteria van Fase 5 (§6). Daarna komen de balansvragen O-3, O-16 en O-17 met echte runs
  aan bod, als aparte besluiten.

### P2 en P3 (Mac, parallel)
- **P2:** het app-skelet. Kan beginnen na 5.2, omdat de UI dan `legalActions()` heeft.
- **P3:** de vertical slice van Stage 1. Kan beginnen na 5.9.
- Beide alleen op de Mac van de gebruiker; resultaten pas melden als de gebruiker ze heeft gestuurd.

---

## 5. Savegame v3 en de migratie v2 → v3 (F5-05)
1. **v2 blijft ongewijzigd.**
   - `RunState` v2, `run_v2.json`, `run_v1_migrated_v2.json` en `run_v2_fields.txt` blijven zoals ze zijn.
   - De vastgepinde SHA-256 (F4-80) blijft gelden, en de generator blijft weigeren ze te overschrijven.
2. **v3 voegt alleen velden toe:**
   - de positie van de Smous (F5-01);
   - de eventcycli (F5-04);
   - de state per nieuwe fase (winkel, event, minigame, keuze);
   - de bewegingsstand die nodig is voor F5-03.
   Elk nieuw veld heeft een vaste beginwaarde.
3. **De migratie is een pure functie** (T5), zoals v1 → v2.
   - Ze vult de nieuwe velden met hun beginwaarde en verwijdert niets.
   - `v2ToV3Changes` noemt elk veld.
   - Een v2-fase (`awaitingRoll`, `combat`, `victory`, `defeat`) behoudt zijn betekenis.
   - Een lopend v2-gevecht blijft een lopend gevecht.
4. **Veilig uitvoeren** (bestaand mechanisme, geen nieuwe code):
   - Laden migreert alleen in het geheugen.
   - Bij een fout (migratie, decoderen, invarianten, inhoudelijke controle) blijft het bestand staan: P-1 met een kopie
     en de reden in `corrupt/`, daarna `.bak`, en de melding `.incompatible`.
   - Een nieuwere versie wordt nooit overschreven (SV-05).
   - Pas de eerste save na een geslaagde migratie schrijft v3. Hoe lang het v2-origineel daarna bewaard blijft, is O-19.
5. **Een v2-run heeft geen bord.** Er bestond nog geen BoardGenerator.
   - De migratie kan geen bord maken: ze is puur en kent de content niet.
   - Voorstel: de RunManager maakt het bord in zijn eerste stap als `board.tiles` leeg is. Een nieuwe run (uit `RunFactory`)
     en een gemigreerde run volgen dan precies hetzelfde pad.
6. **Golden bestanden.** v3 verandert de bytes van elke `RunState`; nieuwe content verandert de contenthash. Daarom
   veranderen in 5.2, en bij elke contentstap, de save-hashes in `dt12_fights.json`, `int05_matrix.json` en
   `run_v2_continuation.json`. Werkwijze:
   - opnieuw maken met `make-golden --force`;
   - een DECISION_LOG-vermelding;
   - een vergelijking die aantoont dat uitkomsten, HP, cursors en `eventsSHA256` per bewaarpunt **ongewijzigd** zijn;
     alleen de hashvelden mogen verschillen.

---

## 6. Acceptatie van Fase 5 (DEVELOPMENT_ROADMAP, F5-06)
- **CI (elke stap vanaf 5.11): steekproef.**
  - Voorstel: 200 runs met vaste seeds (bot `random`). Het definitieve aantal volgt na een tijdmeting in 5.11.
  - Eisen: geen crash, geen illegale state, elke legale actie slaagt, opslaan en laden na elke actie geeft een identiek
    vervolg, de goudbudgetten worden niet overschreden.
- **Release-run (verplicht voor de releaseacceptatie):**
  - `cinder-tool simulate-runs`: 10.000 runs met vaste seeds, met een rapport in `reports/`.
  - Dezelfde vier eisen als de steekproef.
  - Twee runs moeten byte-identiek zijn.
- **Gereed:** tests groen op Linux en macOS, de release-run is geslaagd, en de vertical slice (P3) is speelbaar op de Mac.

## 7. Buiten scope
- Meta-progressie in het profiel (Fase 7).
- EXP-systemen en EXP-vakjes (Fase 6).
- Balansaanpassingen (aparte besluiten na 5.11).
- #12 (gelijktijdig opslaan uit meerdere processen) en #15 (debug-CLI), tenzij de gebruiker anders besluit.
- De bevestiging van #21, groepen B–G, loopt los van dit plan.
