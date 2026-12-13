# Fase 5 — Bord en runstructuur: implementatieplan

Status: **plan v2.1, goedgekeurd** · 2026-12-04 (ontwerp van Fase 5 akkoord; O-20 → F5-12). Plan v1 is als uitgangspunt goedgekeurd. v2 verwerkt O-18 → F5-07 en
O-19 → F5-08, en legt de technische voorstellen vast (F5-09..F5-11). Daarnaast voegt v2 per stap de acceptatietests en
foutscenario's toe. **Voortgang:** stap 5.1 (bord en beweging, F5-13) gereed en goedgekeurd (Linux en macOS, 376 tests). Stap 5.2 (RunManager, savegame v3, v2-kopie; F5-14..F5-17) gereed en goedgekeurd (Linux en macOS, 397 tests). Stap 5.3 (eenvoudige vakjes en Bloedpad; F5-18..F5-26) gereed en goedgekeurd (Linux en macOS, 412 tests; macOS met `Tools/ci_fast.sh` bij `8527454`). Elke volgende stap begint pas na de macOS-controle van de vorige. **Tussendoor:** CI-versnelling (F5-27): `Tools/ci_fast.sh` is goedgekeurd als standaard-CI (Linux en macOS groen, 412/412, identieke contenthashes; op de Mac 44 s).
Besluiten: DECISION_LOG §3.3 (F5-01..F5-52; F5-31..F5-52 horen bij stap 5.4).
Basis: DEVELOPMENT_ROADMAP (Fase 5), GAME_DESIGN §3, §4, §8–§10, CONTENT_CATALOG §1, §2, §11, BALANCING §8, §9,
TECHNICAL_ARCHITECTURE §5.1, §7.1, §9, TEST_STRATEGY, en de code van Fase 2–4 (`Packages/CinderCore`).

Voorwaarde: Fase 4 is afgerond. Linux-CI groen bij `ddd4e25` (367/367). macOS-CI groen voor alle gepushte commits
t/m `ddd4e25` met dezelfde aantallen; dat heeft de gebruiker op 2026-12-04 gemeld.

---

## 1. Werkafspraken (bewaakt in elke stap)
- Kleine functionele onderdelen: na elke stap is er iets speelbaars of toetsbaars.
- Per stap alleen gerichte tests, met de ID's uit TEST_STRATEGY. Nieuwe architectuurtests alleen bij een concrete behoefte.
- Bestaande infrastructuur hergebruiken (§2). **Geen nieuwe gevechtsmotor en geen tweede persistence-systeem.**
- Niet opnieuw bewijzen wat Fase 4 al bewees (gevechtsregels, budgetten, plafonds, hervatten binnen een gevecht).
- Geen balanswaarden wijzigen. Geen nieuwe mechanieken. Open ontwerpvragen gaan naar de gebruiker; een lezing wordt
  eerst voorgelegd.
- Na **elke** stap:
  - volledige CI op Linux: `Tools/ci_fast.sh` (standaard sinds F5-27, de enige CI sinds F5-28);
  - een rapport (wijzigingen, tests, afwijkingen);
  - commit en push alleen bij groen;
  - daarna de macOS-CI door de gebruiker.

  Pas na controle volgt de volgende stap.
- README bij elke stap bijwerken; DECISION_LOG alleen bij een besluit of lezing.

---

## 2. Architectuur: inspectie van wat er is en wat hergebruikt wordt

| Bestaand (Fase 2–4) | Gebruik in Fase 5 |
|---|---|
| `RunState` (v2) met `BoardState { tiles, position, beacons, shadows }`, `RunPhase`, `RunStatistics`, `RunCounters` | Blijft de enige state. v3 voegt alleen velden toe (§5). |
| `RNGStreams` met de streams `board`, `movement`, `combat`, `rewards`, `events`, `shop`, `minigame` | Elke stap trekt uit zijn eigen stream (DT-05). Er komt geen nieuwe stream bij. |
| `RunFactory.newRun` | Blijft de start van een run. Het bord wordt in de eerste RunManager-stap gemaakt (F5-10). |
| `EnemyFactory.start(_:enemy:encounter:shadows:)`, `CombatSession`, `CombatEngine`, `finishCombat` / `finish(savingTo:)` | **Elk** gevecht (Bloedpad, schaduw, Duelkring, Dief, baas) loopt hierlangs (F5-09). |
| `SaveManager` (atomisch schrijven, P-1..P-3, `.bak`, quarantaine, `faultInjection`), `MigrationRegistry`, `SaveFailed` (F4-75) | De RunManager slaat op met `SaveManager.save` na elke vastgelegde stap. De v2-kopie (F5-08) is een kleine uitbreiding van `SaveManager` zelf, geen tweede systeem. |
| Het commit-patroon van `CombatSession` (regelstap op een kopie → invarianten → vastleggen → opslaan) | De RunManager volgt hetzelfde patroon. Als het nodig blijkt, wordt het gedeeld, niet gekopieerd. |
| `Crucible`, `DiceLoadout`, `RollPipeline` (context `movement`/`minigame`), `ComboDetector` | Smeltkroes, Slagrij-editor, de bewegingsworp, het Bouwveld en Eenentwintig. |
| `EffectResolver` en `TriggerBudget` (goud uit triggers ≤ 60 per verdieping) | Beweging- en vakjes-triggers en de goudbudgetten. |
| `BalanceConfig` (`structure`, `tileWeights`, `economy`, `drops`, `settlement`) | Alle getallen van Fase 5 staan er al in. Er komt geen nieuwe sleutel bij, behalve na een besluit. |
| `GoldenRecords` / `make-golden`, `simulate-batch`, de hervattingsharnas (DT-09) | Golden-bescherming (F5-11), de release-run (F5-06) en hervattingstests op runniveau. |

**Nieuw (alleen wat ontbreekt):**
- `BoardGenerator` en `MovementResolver`;
- `TileResolver` met één handler per vakjestype;
- `EventRunner` (keuzegraaf + cycli, F5-04);
- `ShopService`;
- de minigames;
- `RewardGenerator`;
- `RunManager` met `legalActions()` / `apply(_:)`;
- `RunScore` en de afrekening;
- de bot `random` en `cinder-tool simulate-runs`.

**Fasearchitectuur (F5-09):**
- `RunPhase` blijft een string-enum.
- Elke nieuwe fase krijgt een eigen optioneel state-veld, met de invariant "fase ⇔ state", zoals `combat` nu.
- TECH §5.1 wordt in stap 5.2 daarop aangepast.

---

## 3. Besluiten

| # | Inhoud | Stap |
|---|---|---|
| F5-01 | Smous: één uniforme trekking per run over de 20 zijvakjes (stream `board`), buiten de 50 %-verversing, in `RunState` | 5.1, 5.5 |
| F5-02 | Smous actief op verdieping 3, 6, 9; anders Stille Weg | 5.5 |
| F5-03 | Baas direct bij het passeren van de Poort op verdieping 10; restbeweging vervalt; één vastgelegde stap | 5.1, 5.9 |
| F5-04 | Events: aparte cycli voor goede en slechte events; geen herhaling binnen een cyclus; de nieuwe cyclus begint waar mogelijk niet met het laatste event; persistent | 5.6 |
| F5-05 | Savegame v3 met migratie v2 → v3; v2 ongewijzigd; P-1 blijft | 5.2 |
| F5-06 | CI-steekproef met vaste seeds; release-run 10.000 runs met rapport, verplicht | 5.11 |
| F5-07 | Laatste Poort-passage: +1 drankjeslading, heal 10 %, geen goud, dan direct de baas; effecten en volgorde getest | 5.9 |
| F5-08 | Het v2-origineel in één extra kopie tot de run succesvol eindigt | 5.2 (kopie), 5.9 (verwijderen) |
| F5-09 | Fasearchitectuur; hergebruik van CombatEngine, CombatSession en SaveManager | 5.2 e.v. |
| F5-10 | Bord in de eerste RunManager-stap, deterministisch en atomisch; migratie en laden verbruiken geen RNG | 5.2 |
| F5-11 | Golden opnieuw maken met een uitkomstvergelijking; CI-steekproef 200 runs (voorlopig; definitief sinds F5-151) | 5.2 e.v., 5.11 |
| F5-12 | Ook een exacte landing op de laatste Poort: geen goud, dezelfde overgangsregel | 5.1, 5.9 |
| F5-13 | Verversing: elk niet-vast zijvakje los met 50 % kans | 5.1 |

**Bevestigd (2026-12-04):**
- Bij de laatste passage blijft de verdieping 10 en wordt `floorsCleared` 10; er bestaat geen verdieping 11 (F5-07).
- Een definitief opgeslagen eindstaat (overwinning, nederlaag, definitief opgeven/vluchten) mag de v2-kopie verwijderen. Tijdelijk afsluiten terwijl de run hervatbaar blijft, telt niet (F5-08).
- Een exacte landing op de laatste Poort valt onder dezelfde regel, zonder goud (F5-12).

---

## 4. Stappen

Elke stap: doel → inhoud → hergebruik → afhankelijkheden → **acceptatietests** → **foutscenario's**.
Na elke stap: volledige CI.

### 5.1 Bord en beweging
- **Inhoud:**
  - `BoardGenerator` (pure functie van seed-stream `board`, verdieping en content):
    - 24 vakjes; hoeken 0/6/12/18 vast;
    - zijvakjes gewogen volgens `tileWeights.core`;
    - de Smous één keer per run, uniform over de 20 zijvakjes (F5-01);
    - verversing per verdieping: elk niet-vast zijvakje los met 50 % kans (F5-13).
  - `MovementResolver`:
    - 2 Padstenen via de `RollPipeline` (context `movement`);
    - stappen en wrap-around;
    - passeren en landen als aparte gebeurtenissen.
  - De Poort verhoogt de verdieping. Op verdieping 10 stopt de beweging bij de Poort (F5-03).
- **Nog niet:**
  - vakjeseffecten: alle vakjes zijn nog neutraal;
  - er wordt nog niets in `RunState` vastgelegd (dat komt met de RunManager in 5.2).
- **Hergebruik:** RNG-streams `board`/`movement`, `RollPipeline`, `BalanceConfig.structure`.
- **Afhankelijk van:** niets.
- **Acceptatietests (UT-BRD-01..08):**
  - op verdieping 10 stopt de beweging bij de Poort, zowel met resterende stappen als bij een exacte landing (F5-12);
  - 2d6-verdeling;
  - wrap-around;
  - passeren vs landen;
  - Poort = verdieping voltooid;
  - verversing: elk niet-vast zijvakje los met 50 % kans opnieuw getrokken (F5-13);
  - hoeken, Smous, bakens en schaduwen blijven staan;
  - de Smous staat nooit op een hoek, en de verdeling over de 20 zijvakjes is uniform (vaste seeds, χ²-grens);
  - dezelfde seed geeft hetzelfde bord en dezelfde beweging.
- **Foutscenario's:**
  - een worp die verder gaat dan één ronde (wrap-around met de maximale som);
  - stoppen bij de Poort op verdieping 10 met resterende stappen;
  - `tileWeights` met een ID dat geen vakje in de content is: de generator geeft een duidelijke fout
    (`BoardError.unknownTile`), nooit een stille vervanging. **Afwijking in 5.1:** alle zijvakjes zijn nog stubs, dus
    de generator eist nog geen `ready`; dat controleert de TileResolver vanaf 5.3 (een stub-vakje is niet af te handelen).

### 5.2 RunManager, `legalActions()` en savegame v3
- **Inhoud:**
  - `RunManager.legalActions()` / `apply(_:)` (TECH §5.1) voor `awaitingRoll`, `movementPreview` en het afhandelen
    van een vakje.
  - Elke actie: regelstap op een kopie → invarianten → vastleggen → `SaveManager.save`.
  - `.illegalAction` bij een actie buiten de lijst.
  - Savegame v3 en de migratie v2 → v3 (§5).
  - De v2-kopie (F5-08).
  - Bordgeneratie in de eerste stap (F5-10).
  - TECH §5.1 bijwerken (F5-09).
- **Hergebruik:** `SaveManager`, `MigrationRegistry`, het commit-patroon van `CombatSession`, `SaveFailed`, `faultInjection`.
- **Afhankelijk van:** 5.1.
- **Acceptatietests:**
  - UT-RUN-01 (toestandsmachine) en UT-RUN-02 (elke legale actie slaagt, elke andere gooit `.illegalAction` zonder
    de state te wijzigen);
  - DT-01 en DT-04 op runniveau: opslaan en laden na elke actie geeft een identiek vervolg;
  - nieuwe SV-tests, toe te voegen aan TEST_STRATEGY in deze stap:
    - **v3-migratie golden:** `run_v2.json` → vaste verwachte v3-JSON; puur (twee keer dezelfde uitvoer); elk nieuw
      veld staat in `v2ToV3Changes`; geen v2-veld verdwijnt;
    - **schemavingerafdruk** `run_v3_fields.txt`; `run_v2_fields.txt` en de vastgepinde v1/v2-fixtures blijven
      ongewijzigd (SV-06, SV-25);
    - **geen RNG bij migratie en laden (F5-10):** de RNG-streams en het (lege) bord zijn na migratie en laden gelijk
      aan ervoor;
    - **bordgeneratie in de eerste stap:** een nieuwe run en een gemigreerde run met dezelfde seed krijgen hetzelfde
      bord; het bord staat in dezelfde vastgelegde stap op schijf;
    - **v2-kopie:**
      - na een geslaagde migratie bestaat `<naam>.v2` met exact de gelezen bytes (SHA-256-vergelijking);
      - na N opeenvolgende saves is de kopie byte-identiek;
      - een bestaande kopie wordt nooit overschreven.
- **Foutscenario's (elk een test):**
  1. **Kapotte migratiestap:** het origineel blijft staan; er gaat een kopie naar `corrupt/` met de reden (P-1); de
     melding is `.incompatible`; er ontstaat géén `<naam>.v2`; er wordt geen RNG verbruikt.
  2. **Aanmaken van de v2-kopie mislukt** (gesimuleerd met `faultInjection`): laden faalt met een duidelijke fout; het
     origineel is ongewijzigd; er blijft geen halve kopie achter. Een volgende poging slaagt.
  3. **Crash tijdens het aanmaken van de kopie** (na het tijdelijke bestand): bij de volgende load wordt het tijdelijke
     bestand opgeruimd en de kopie opnieuw gemaakt; het origineel is ongewijzigd.
  4. **Opslagfout bij elke `WriteStep`** na de migratie: de kopie bestaat nog en is byte-identiek; daarna laadt óf de
     oude óf de nieuwe state (zoals SV-20).
  5. **Crash tijdens de eerste stap (bordgeneratie):** de save bevat nog geen bord; opnieuw laden en de stap herhalen
     geeft exact hetzelfde bord.
  6. **Nieuwere schemaversie (v4):** niet laden en niet overschrijven (SV-05, ongewijzigd).
  7. **Beide saves onbruikbaar, maar een v2-kopie bestaat:** de kopie wordt **niet** automatisch geladen. Ze staat
     buiten de laadvolgorde en dient alleen als bewaard origineel. De bestaande foutmelding blijft.
- **Golden (F5-11):** de opnieuw gemaakte golden bestanden worden vergeleken. Uitkomsten, HP, cursors en
  `eventsSHA256` moeten gelijk zijn; alleen de hashvelden mogen verschillen. Dit komt met een DECISION_LOG-vermelding.
- **Uitvoering (F5-14..F5-17):**
  - Gerealiseerd: UT-RUN-01/02, DT-01/04 op het bord, SV-25..SV-29 en foutscenario's 1–7 (`RunManagerTests`).
    Golden opnieuw gemaakt: alleen hashvelden verschillen (F5-17).
  - **Afwijkingen van dit plan:**
    - "Het afhandelen van een vakje": er is nog geen aparte fase `resolvingTile`. Alle vakjes zijn neutraal tot 5.3;
      `confirmMovement` meldt `tileReached` en gaat terug naar `awaitingRoll`. De afhandeling volgt in 5.3.
    - De laatste Poort heeft tot 5.9 geen legale actie (de preview blijft staan). Sinds 5.9 (F5-124): de baasovergang.
    - De kopie heet `<naam>.v<oude versie>`: ook een run die vanaf v1 migreert, krijgt een kopie (`.v1`).
    - "Hernoeming die nooit overschrijft" is uitgevoerd als harde link (`link`, faalt bij een bestaand doel) plus het
      verwijderen van het tijdelijke bestand.
    - Verwijderen van de kopie volgt in 5.9 (gebouwd, F5-124).
    - Bestaande v2-tests zijn omgezet naar v3 (DT-13: de gemigreerde fixture terug in v2-vorm geeft de vastgepinde
      bytes; SV-25: v2-vingerafdruk vastgepind, v3 apart).

### 5.3 Eenvoudige vakjes en gevechten op het bord
- **Inhoud:**
  - Vakjes: Poort (passeren/landen; Slagrij +1 op verdieping 4/8), Stille Weg, Zegenschrijn (1 uit 3), Smeltkroes.
  - Bloedpad: gevecht tegen een Stage-vijand via EnemyFactory en `CombatSession`; afsluiten met `finish(savingTo:)`.
  - De bijbehorende CORE-records worden `ready`.
- **Afhankelijk van:** 5.2.
- **Acceptatietests:**
  - per vakje het exacte effect uit CATALOG §2 (Poort: passeren vs landen, +15 goud alleen bij landen, drankjeslading
    tot de capaciteit, heal tot max HP);
  - SV-09/SV-10: een gevecht op het bord, opslaan en laden midden in het gevecht geeft een identiek vervolg;
  - een run loopt van verdieping 1 tot en met 9.
- **Foutscenario's:**
  - `SaveFailed` bij het afsluiten van een gevecht: opnieuw proberen geeft dezelfde run (F4-75/F4-76);
  - een actie buiten het gevecht tijdens een gevecht geeft `.illegalAction`;
  - een Zegenschrijn zonder voldoende `ready` zegeningen: de keuze bevat er minder, nooit een stub.
- **Uitvoering (F5-18..F5-26):**
  - Gerealiseerd: UT-TILE-01..05, SV-09/10 op het bord, UT-RUN-02 met keuze- en gevechtsacties, en de drie
    foutscenario's, plus een crash bij elke `WriteStep` tijdens de landing op een Bloedpad (`BoardTileTests`).
  - Golden opnieuw gemaakt door de nieuwe contenthash: alleen hashvelden verschillen (F5-26).
  - **Afwijkingen en aanvullingen:**
    - "Een run loopt van verdieping 1 tot en met 9": zonder beloningen (5.4) verliest de held soms een gevecht. De test
      speelt 12 seeds; elke run eindigt bij de laatste Poort of met een verloren gevecht, en minstens één run loopt tot
      de laatste Poort.
    - De Stille Weg geeft in `expanded` nog geen Asgloed (F5-20, Fase 8).
    - v3 kreeg de fase `choice` met `pendingChoice` (F5-14, additief).
    - Goud van de Poort en van smelten telt mee in `stats.goldEarned`.
    - `Crucible` accepteert nu ook fase `choice` (de Smeltkroes).
  - **Goedgekeurd (2026-12-04):** Linux en macOS groen, 412/412 tests met identieke contenthashes; de macOS-run
    gebeurde met de nieuwe standaard-CI `Tools/ci_fast.sh` (F5-27) bij `8527454`.

### 5.4 Beloningen en drops
- **Voorbereiding (2026-12-07):** besloten F5-31 (fase `reward` met `pendingReward`), F5-32 (beloning in de
  RunManager-stap `finishCombat`, alleen bij een gewonnen gewoon gevecht), F5-33 (één afsluitroute: `internal` +
  UT-LINT-03) en F5-34 (getrokken waarden vast, P-1, laadcontrole zonder herberekening; issue #28 buiten 5.4);
  F5-35 (gevechtsgoud buiten het triggerbudget), F5-36 (goud = round((8 + 2f) × √stageFactor), zonder libm),
  F5-37 (encountertype als invoer, alleen `normal`, andere types trekken niets) en F5-38 (onafhankelijke drops,
  trekvolgorde gear-kans → steenkans → details); F5-39 (acht gear-bases ready; slot, dan basis; trekvolgorde
  zeldzaamheid → slot → basis → bonusregels), F5-40 (gear-regels), F5-41 (legendarisch tijdelijk zeldzaam), F5-42
  (steenpool en zeldzaamheid), F5-43 (eerst gear, dan steen; elke keuze apart opgeslagen), F5-44 (EX-04 deels;
  `onMovementRoll` heeft nog geen stap), F5-45 (geen nieuwe statistieken) en F5-46 (Mac-controle). Tests gepland:
  UT-RWD-01..12, UT-LINT-03, EX-04 deels. Alle ontwerpvragen V1–V14 zijn beantwoord.
- **Implementatieplan (akkoord 2026-12-07, F5-47..F5-49):** 5.4-1 goud en helpers → 5.4-2 gear-content, CV-19 en
  gear-generatie (Mac-controle) → 5.4-3 steenpool en -opties → 5.4-4 RewardGenerator → 5.4-5 v3 `pendingReward`
  (Mac-controle) → 5.4-6 RunManager en keuzeacties (Mac-controle) → 5.4-7 integratie, regressie en documentatie
  (definitieve Mac-controle). Elke substap een eigen commit. Ook bij één kandidaat wordt getrokken (F5-47).
- **5.4-1 gereed (Linux):** `Rewards/RewardRules` met goud, toekenning buiten het triggerbudget, dropkansen en de
  zeldzaamheidstrekking; UT-RWD-01..05 op regelniveau (`RewardTests`); 418 tests groen. **Goedgekeurd** (2026-12-07):
  macOS groen bij `5e3e4ba` (418/418, identieke contenthashes). P2 vastgelegd als F5-50.
- **5.4-2 gereed (Linux, F5-51):** acht gear-bases ready, CV-19, `Rewards/GearFactory`; golden opnieuw met
  uitkomstvergelijking (alleen hashvelden anders); nieuwe contenthashes, balanshashes gelijk; 426 tests groen.
  **Goedgekeurd** (2026-12-07): macOS groen bij `47f7d37` (426/426, identieke contenthashes, golden-tests groen;
  simulatie met `sim_compare.py` 7 van 7 binnen ±2 %).
- **5.4-3 gereed (Linux, F5-52):** `Rewards/DieDropFactory` (steenpool en steenopties volgens F5-42/F5-50);
  UT-RWD-05/10; contenthashes en golden ongewijzigd; 433 tests groen. **Goedgekeurd** (2026-12-07): `optionCount`
  als constante, mythisch buiten de zoekvolgorde, per optie altijd eerst de zeldzaamheidstrekking (F5-52).
- **5.4-4 gereed (Linux, F5-53):** `Rewards/RewardGenerator` (encountertype als invoer, alleen `normal` beloont;
  volledige trekvolgorde in `rewards`); UT-RWD-03/04/05/06/10; contenthashes en golden ongewijzigd; 439 tests groen.
  **Goedgekeurd** (2026-12-07); de RunManager moet in 5.4-6 strikt bewaken dat alleen een gewonnen `normal`-gevecht
  de generator aanroept; generatortest op Stage 2–4 zodra die ready zijn.
- **5.4-5 gereed (Linux, F5-54):** fase `reward` met `pendingReward` in savegame v3 (invarianten, laadcontrole zonder
  herberekening, P-1, manipulatie); SV-25/26/30; `run_v2_migrated_v3.json` byte-identiek; 449 tests groen. macOS groen bij
  `f6d0dbf` (449/449). Beoordeling (F5-55): onbekende sleutels in `pendingReward` → incompatibel, geen legendarisch
  aanbod; 452 tests groen op Linux en macOS (`f37d21b`).
- **5.4-6 gereed (Linux, F5-57):** de beloning in de RunManager-stap `finishCombat` (alleen een gewonnen `normal`-gevecht;
  goud buiten het triggerbudget), de acties in fase `reward` (eerst gear, dan steen; elke keuze apart opgeslagen),
  `finishCombat()`/`finish(savingTo:)` `internal` met UT-LINT-03; UT-RWD-05/06/11/12, EX-04 deels. Issue #31 (F5-56):
  Sintel, Vorst en Storm blijven tot en met Fase 8 buiten de steendrop-pool (expanded 15 → 12). Contenthashes en
  golden ongewijzigd; 466 tests groen op Linux en macOS (`005885c`, identieke contenthashes). **Goedgekeurd** (2026-12-07): geen extra laadregel voor element-stenen in een aangepaste save, Bloedsteen buiten 5.4-6 (F5-44), baasdekking voldoende tot 5.9.
- **5.4-7 gereed (Linux, F5-58):** integratie, regressie en documentatie: hele runs met een audit na elke stap
  (INT-RWD-01..05), EX-04 deels over hele runs, onafgebroken = opgeslagen en hervat, crashes op elke schrijfstap,
  RNG-reproduceerbaarheid en onafhankelijkheid van `rewards`; geen broncode gewijzigd; 473 tests groen op Linux en macOS
  (`d818b96`, identieke contenthashes).
- **Stap 5.4 definitief goedgekeurd** (2026-12-07, 5.4-1 t/m 5.4-7). Open buiten 5.4: `onMovementRoll` (padgoud van de
  Gouden Steen, `teleport` van de Bloedsteen) krijgt een eigen implementatiestap (F5-44); geen laadregel voor
  element-stenen in aangepaste saves; issues #12 en #27 buiten scope.
- **Inhoud:** `RewardGenerator`:
  - goud volgens BALANCING §8.1;
  - gear- en steenkansen;
  - zeldzaamheid per verdieping;
  - keuze 1 uit 2/3;
  - plaatsen of weggooien.
- **Afhankelijk van:** 5.3.
- **Acceptatietests:**
  - verdelingstests met vaste seeds tegen `drops`;
  - EX-04 deels: goud uit triggers ≤ 60 per verdieping (#14);
  - beloningen gebruiken alleen de stream `rewards`.
- **Foutscenario's:**
  - een volle inventaris of een vol slot: alleen kiezen of weggooien is legaal;
  - het budget is bereikt: geen goud boven het plafond.

### 5.5 Smous, Nachtmarkt en de gravure-dienst
- **Inhoud:**
  - aanbod;
  - prijzen, inflatie +10 % per aankoop per bezoek, Nachtmarkt ×1,5 zonder reroll;
  - Smous-reroll 10 (+5) en actief op 3/6/9 (F5-02);
  - gravure 30 × 1,5^n.
- **Afhankelijk van:** 5.4.
- **Acceptatietests:**
  - UT-ENC (inflatie, Nachtmarkt), uitgewerkt als UT-SHOP-01..12;
  - de Smous is actief op precies 3, 6, 9;
  - DT-05: een reroll verandert de volgende gevechtsworp niet.
- **Foutscenario's:**
  - onvoldoende goud: `buy` staat niet in `legalActions()`;
  - een reroll in de Nachtmarkt is nooit legaal;
  - de inflatie begint opnieuw bij een nieuw bezoek.
- **5.5-1 gereed (Linux, F5-68):** `Shop/ShopPricing` (intern, puur): factoren, basisprijzen, vaste prijsformule met
  gecontroleerde gehele rekenkunde en één afronding, rerollprijs; overloop = onbetaalbaar en monotoon (issue #32 vóór
  de commit gevonden en opgelost); UT-SHOP-01..03; content, balans, hashes, savegame en RNG ongewijzigd.
- **5.5-1 definitief goedgekeurd** (2026-12-07; de lagere overloopgrens van F5-68 blijft).
- **5.5-2 gereed (Linux, F5-69):** stream-parameter (standaard `rewards`) voor `drawRarity`, `GearFactory` en
  `DieDropFactory`; de beloningstrekking is bit-identiek (vingerafdruk vóór en na gelijk), met `shop` beweegt alleen
  `shop`; UT-SHOP-05 (deel); content, balans, hashes, golden en savegame ongewijzigd.
- **5.5-2 goedgekeurd** (2026-12-07): standaardstream `rewards`, de winkel gebruikt expliciet `shop`.
- **5.5-3 gereed (Linux, F5-70):** `Shop/ShopGenerator` (aanbod en reroll, alleen `shop`, transactioneel); vooraf
  besloten: verkochte stenen uitgesloten bij een reroll, lege plaatsen opnieuw getrokken, parameters `count`/`exclude`
  en `minimumRarity` in de bestaande generatoren; UT-SHOP-04/05/06 en DT-05 op generatorniveau; RunManager, savegame,
  content, balans, hashes en golden ongewijzigd.
- **5.5-3 goedgekeurd** (2026-12-07): W5-uitleg bevestigd (zeldzaamheid één keer getrokken en dan opgehoogd, regels
  volgen de eindzeldzaamheid, de extra regeltrekking is in orde).
- **5.5-4 gereed (Linux, F5-71):** fase `shop` en `pendingShop` in savegame v3 (additief), strikte sleutels op elk
  niveau, invarianten en contentcontrole (gedeeld met de beloning), geen herberekening; migratie weigert `pendingShop` en
  fase `shop` in v2; `run_v3_fields.txt` +33 regels, golden migratie byte-identiek; SV-31 (15 tests), SV-25, SV-26.
  Afwijking: `legalActions()` geeft in fase `shop` voorlopig `[]` (acties in 5.5-6). Content, balans, hashes en RNG ongewijzigd.
- **5.5-4a gereed (Linux, F5-72, issue #28 optie A):** de laadcontrole van een Zegenschrijn-keuze gebruikt de huidige
  `blessingChoiceCount` niet meer; alle overige controles blijven. Onderzoek: de bordcontrole leest `boardSize` uit de
  huidige balans (issue #35, alleen geregistreerd). 5.5-5 pas na beoordeling en akkoord.
- **5.5-4 en 5.5-4a: Mac-controle akkoord** (2026-12-07): macOS 511/511 bij `4d86305`, testinventaris 511 = 511,
  documentreferenties 0 fouten, catalogus-ID's 0 problemen, contenthashes identiek aan Linux. Issue #28 gesloten; #35
  open (ontwerpvoorstel volgt, niet oplossen zonder toestemming). 5.5-5 nog niet toegestaan.
- **5.5-4b gereed (Linux, F5-73, issue #35 richting 1):** een gewijzigde `boardSize` maakt een lopende run bewust
  incompatibel, met een eigen melding vóór `BoardGenerator.validate`; save en back-up blijven; SV-29 (6 tests).
  Mac-controle en definitieve beoordeling volgen; #35 daarna pas gesloten. Issue #36 (`floorsPerStage`) alleen
  onderzocht; aanvullend ontwerpvoorstel gevraagd.
- **5.5-4b definitief goedgekeurd** (2026-12-07): macOS 517/517 bij `f6c2ad5`, testinventaris 517 = 517,
  documentreferenties 0 fouten, catalogus-ID's 387/387 zonder problemen, contenthashes identiek aan Linux; issue #35
  gesloten. De bekende waarschuwing over een ongebruikte variabele in `CrucibleTests.swift` blokkeert niet. #36:
  richting 1, laag a goedgekeurd als substap 5.5-4c; richting 2 uitgesteld tot het ontwerpbesluit vóór de release over
  de Stage-structuur per run (`boardSize` en `floorsPerStage`). 5.5-5 nog niet toegestaan.
- **5.5-4c gereed (Linux, F5-74, issue #36 richting 1, laag a):** een run met `floor > floorsPerStage` is bij het laden
  incompatibel met een eigen melding; `floor == floorsPerStage` speelbaar, verhoging toegestaan; save en back-up
  blijven; SV-29 (7 tests). Mac-controle en beoordeling volgen; 5.5-5 pas na afzonderlijke toestemming.
- **5.5-4c definitief goedgekeurd** (2026-12-07): macOS 524/524 bij `d2864f5`, testinventaris 524 = 524,
  documentreferenties 0 fouten, catalogus-ID's 387/387, contenthashes identiek aan Linux; issue #36 gesloten.
  **Substap 5.5-4 (met 4a, 4b en 4c) afgerond.** Toestemming voor 5.5-5 gegeven (2026-12-07).
- **5.5-5 gereed (Linux, F5-75):** `tile.shop` en `tile.night_market` ready met de goedgekeurde Engelse teksten (NL
  ongewijzigd); contenthashes core `004b2023f6e57d10…`, expanded `174eaec631bd4296…`, lab `1a13ba4fba56d61b…`; golden
  bestanden opnieuw na uitkomstvergelijking (alleen hashvelden verschillen); landen doet nog niets tot 5.5-6; balans,
  RNG, savegame en beloning ongewijzigd. Mac-controle volgt; 5.5-6 pas na afzonderlijke toestemming.
- **5.5-5 goedgekeurd** (2026-12-07): macOS 526/526 bij `2df623c` (525 CinderCore + 1 CinderExpansion), testinventaris
  526 = 526, documentreferenties 0 fouten, catalogus 387 records zonder problemen, 0 validatiefouten (de bekende 8
  waarschuwingen), contenthashes identiek aan Linux; de bekende waarschuwing in `CrucibleTests.swift:55` blokkeert niet.
  5.5-6 (landen opent de winkel) is een afzonderlijke stap en wacht op expliciete toestemming.
- **Toestemming voor 5.5-6** (2026-12-07). Vooraf besloten (F5-76): `rerollShop` is niet legaal als alle steen- en
  gearplaatsen verkocht zijn; de gravure-dienst gebruikt een smalle `Crucible`-bron `shop` (alleen `engrave`, alleen in
  fase `shop`).
- **5.5-6 gereed (Linux, F5-76):** landen op de actieve Smous (3/6/9) of de Nachtmarkt (elke verdieping) opent een nieuw
  bezoek (alleen stream `shop`); de zes winkelacties en zeven events van F5-67, elke actie één opgeslagen stap; prijzen
  uit het opgeslagen bezoek; goud eraf, `goldEarned` ongewijzigd. UT-SHOP-07..12, DT-05 in de run, SV-31, UT-RUN-02
  (`ShopRunTests`, 20 tests); de audit van `RewardIntegrationTests` aangepast (uitgaven alleen in fase `shop`).
  Savegame-schema, golden, fixtures, content, balans, hashes en de beloning ongewijzigd.
- **5.5-6 afgerond** (2026-12-07): macOS bij `e1b5c36`: 546/546 (545 CinderCore + 1 CinderExpansion), testinventaris 546 = 546, documentreferenties 0 fouten, catalogus 387 records zonder problemen, contenthashes identiek aan Linux. Daarna, op verzoek vóór de afronding, issue #27 (ongebruikte variabele in `CrucibleTests.swift:55`) opgelost in de afzonderlijke commit `a00a610` (één regel verwijderd, geen andere wijziging); Linux en macOS daarna groen, 546/546, zonder compilerwaarschuwing.
  5.5-7 (integratie, regressie en documentatie) pas na afzonderlijke toestemming.
- **Toestemming voor 5.5-7** (2026-12-07), met de besluiten B1–B4 (F5-77).
- **5.5-7 gereed (Linux, F5-77):** INT-SHOP-01..05 in `ShopIntegrationTests` (5 tests): strategieën `leave`, `buyer`,
  `reroller`, `mixed`, een eigen onafhankelijke audit na elke stap, opslaan en hervatten, crashes bij elke winkelstap,
  reproduceerbaarheid en streamonafhankelijkheid na elke stap. Alleen tests en documentatie. Definitieve Mac-controle
  van stap 5.5 volgt; daarna de afronding van stap 5.5.
- **Stap 5.5 definitief afgerond** (2026-12-07): macOS bij `75266f5`: 551/551 (550 CinderCore + 1 CinderExpansion), testinventaris 551 = 551, documentreferenties 0 fouten, catalogus 387 records zonder problemen, 0 validatiefouten, geen compilerwaarschuwingen, contenthashes identiek aan Linux (core `004b2023f6e57d10…`, expanded `174eaec631bd4296…`, lab `1a13ba4fba56d61b…`).
  Alle substappen 5.5-1 t/m 5.5-7 zijn goedgekeurd op Linux en macOS. Een volgende stap pas na afzonderlijke toestemming.
- **Status:** plan en besluiten akkoord (2026-12-07); besluiten F5-59..F5-67. 5.5-1 gestart na expliciete
  toestemming (2026-12-07); elke volgende substap pas na een afzonderlijk rapport en akkoord.

#### 5.5.1 Bronnen
| Bron | Wat het zegt over 5.5 |
|---|---|
| CATALOG §2 | `tile.shop` (Smous): zijde, elke 3e verdieping actief (anders Stille Weg); 2 stenen, 3 gear, 1 drankje, 1 dienst (gravure); reroll 10 goud (+5). `tile.night_market`: hoek 12; 3 stenen + 3 gear (ongewoon+), 1 dienst; prijzen ×1,5; geen reroll |
| CATALOG §5 | prijs = basisprijs bij de Smous (per steen `balance.price`); `die.soul` prijs 0, nooit in een winkel |
| BALANCING §8.2 | gear 30/50/90/160; drankjeslading 35; gravure 30 × 1,5^n; reroll 10, +5; inflatie +10 % per aankoop per bezoek; Nachtmarkt ×1,5 |
| `balance.json` `economy` | alle benodigde sleutels bestaan al; **geen nieuwe balanssleutel, geen balanswijziging** |
| GAME_DESIGN §4.1, §5.6, §5.7 | Nachtmarkt = hoek 12; Smous 2 / Nachtmarkt 3 stenen; gravure +1 (max 3 per steen, vlak max 9) |
| F5-01, F5-02, F5-13 | positie van de Smous één keer per run (`board.shopIndex`), actief op 3/6/9, buiten de verversing |
| F5-09, F5-14, F5-34, F5-55 | nieuwe fase + eigen optioneel v3-veld; getrokken waarden vast; strenge sleutels |
| F5-39..F5-43, F5-50, F5-56 | gear-generatie, steenpool en zoekvolgorde, uitrusten vervangt, geen element-stenen |
| TECH §5.1, §7.1 | winkelacties; stream `shop`; DT-05 |

#### 5.5.2 Afhankelijkheden
- 5.1: `board.shopIndex`; hoek 12 = `tile.night_market`.
- 5.2: RunManager, `legalActions()`, v3-save, één save per stap, `SaveFailed`/`persist`.
- 5.3: `land(on:)` (Smous en Nachtmarkt vallen nu in `default: break`, F5-24); `Crucible.engrave` (nu alleen in fase
  `awaitingRoll`/`choice`, bron `free`/`token`).
- 5.4: `GearFactory`, `DieDropFactory` (pool met F5-56), `RewardRules.drawRarity` (nu vast op `rewards`); het patroon
  fase + optioneel veld + invarianten + laadcontrole; `RewardIntegrationTests` (de audit gaat uit van "geen uitgaven
  vóór 5.5" en wordt in 5.5-6 aangepast).
- Content: `tile.shop` en `tile.night_market` zijn stub; de Engelse teksten ontbreken.

#### 5.5.3 Besluiten W1–W17 (DECISION_LOG F5-59..F5-64)
| # | Besluit | F5 |
|---|---|---|
| W1 | alleen landen opent de winkel; elke landing is een nieuw bezoek met een nieuw aanbod; `leaveShop` altijd legaal; de Nachtmarkt is op iedere verdieping actief, de Smous alleen op 3, 6 en 9 | F5-59, F5-67 |
| W2 | Smous: 2 stenen, 3 gear, 1 drankjeslading, 1 gravure-dienst; Nachtmarkt: 3 stenen, 3 gear, 1 gravure-dienst, geen drankje | F5-59 |
| W3 | steenpool en zeldzaamheid als bij drops (F5-42, F5-50, F5-56); geen dubbele steen per aanbod; "ongewoon+" alleen voor gear | F5-59 |
| W4 | steenprijs = catalogusprijs; Benen 25 en IJzer 40 bewust | F5-61 |
| W5 | Nachtmarkt: gewoon gear wordt ongewoon, zonder extra trekking | F5-59 |
| W6 | gekochte gear direct uitgerust; het oude stuk in dat slot verdwijnt | F5-60 |
| W7 | steen via `DiceLoadout.acquire`, herkomst `run`; bij `noRoom` niet legaal | F5-60 |
| W8 | hoogstens 1 drankjeslading per bezoek; niet bij volle capaciteit | F5-60 |
| W9 | gravures onbeperkt per bezoek, elk een aankoop; n = bestaande gravures; limieten van `Crucible`; prijsverloop en overloop gecontroleerd | F5-60, F5-61 |
| W10 | additieve inflatie, één afronding (half weg van nul), exacte gehele rekenkunde, Nachtmarkt ×1,5 op alles | F5-61 |
| W11 | reroll alleen Smous, 10 + 5 × r, geen aankoop; alleen niet-verkochte plaatsen; drankje en dienst blijven | F5-61, F5-62 |
| W12 | alleen stream `shop`, vaste trekvolgorde; stream-parameter met standaard `rewards` | F5-62 |
| W13 | basisprijzen en factoren vastgelegd in `pendingShop`, nooit herberekend | F5-63 |
| W14 | onbekende sleutel in `pendingShop` → incompatibel | F5-63 |
| W15 | geen statistiek "goud uitgegeven" tot Fase 7 | F5-64 |
| W16 | tegels pas ready na goedkeuring van de Engelse teksten | F5-64 |
| W17 | buiten 5.5: `sell`, `modifyPrice`, `onShopEnter`, Asniveau 4, Zwervende Handelaar, Graveertekens buiten de winkel | F5-64 |

Technische voorwaarden: F5-65. Plan: F5-66. Aanvullende bevestigingen (overloop, Nachtmarkt, namen, Engelse teksten): F5-67.

#### 5.5.4 Prijzen (F5-61)
prijs = afronding(basis × marktfactor × (10 + k) / 10), k = aankopen in dit bezoek; marktfactor Smous 1, Nachtmarkt
3/2; afronding één keer, half weg van nul; alles als exacte breuk (geen `Double`). Rerollprijs 10 + 5 × r (geen
marktfactor, geen inflatie). Gravurebasis 30 × (3/2)^n, n ∈ {0, 1, 2}. Voorbeelden (k = 0..5):

| Item (basis) | Smous | Nachtmarkt |
|---|---|---|
| gravure n = 0 (30) | 30, 33, 36, 39, 42, 45 | 45, 50, 54, 59, 63, 68 |
| gravure n = 1 (45) | 45, 50, 54, 59, 63, 68 | 68, 74, 81, 88, 95, 101 |
| gravure n = 2 (67,5) | 68, 74, 81, 88, 95, 101 | 101, 111, 122, 132, 142, 152 |
| gear gewoon (30) | 30, 33, 36, 39, 42, 45 | — (wordt ongewoon) |
| gear ongewoon (50) | 50, 55, 60, 65, 70, 75 | 75, 83, 90, 98, 105, 113 |
| gear zeldzaam (90) | 90, 99, 108, 117, 126, 135 | 135, 149, 162, 176, 189, 203 |
| drankjeslading (35) | 35, 39, 42, 46, 49, 53 | — |
| Benen (25) | 25, 28, 30, 33, 35, 38 | 38, 41, 45, 49, 53, 56 |
| Spiegel (110) | 110, 121, 132, 143, 154, 165 | 165, 182, 198, 215, 231, 248 |

De volledige tabel wordt in UT-SHOP-01..03 vastgelegd. Overloop: de prijs groeit lineair in k en r, n is begrensd;
alle stappen met gecontroleerde gehele rekenkunde (geen stille wrap-around). Bevestigd (F5-67): een prijs die
overloopt, telt als onbetaalbaar (actie niet legaal); dat geldt voor elke tussenstap, ook bij de rerollprijs.

#### 5.5.5 Engelse teksten (W16, **goedgekeurd** 2026-12-07, F5-67; in `en.json` in 5.5-5)
De Nederlandse teksten blijven ongewijzigd. Voorstel, in de stijl van de bestaande Engelse vakteksten ("The Gate",
"Quiet Road", "Crucible"):

| Sleutel | Nederlands (bestaand) | Engels (voorstel) |
|---|---|---|
| `tile.shop.name` | Smous | Peddler |
| `tile.shop.desc` | Elke 3e verdieping actief (anders Stille Weg). 2 stenen, 3 gear, 1 drankje, 1 dienst (gravure). Reroll 10 goud (+5 per keer). | Active every 3rd floor (otherwise Quiet Road). 2 dice, 3 gear, 1 potion charge, 1 service (engraving). Reroll 10 gold (+5 each time). |
| `tile.night_market.name` | De Nachtmarkt | The Night Market |
| `tile.night_market.desc` | Winkel: 3 stenen + 3 gear (ongewoon+), 1 dienst; prijzen ×1,5; geen reroll. | Shop: 3 dice + 3 gear (uncommon+), 1 engraving service; prices ×1.5; no reroll. |

Opmerking: de Engelse Smous-tekst zegt "1 potion charge" waar het Nederlands "1 drankje" zegt (W2: het is een
drankjeslading); de Engelse Nachtmarkt-tekst noemt de dienst expliciet "1 engraving service" (voorkeur van de gebruiker, F5-67). De NL-teksten worden niet
aangepast zonder afzonderlijk besluit.

#### 5.5.6 Substappen
Elke substap: eigen commit, volledige Linux-CI, rapport; geen volgende substap zonder akkoord.

**5.5-1 Prijsregels (puur)**
- Bestanden: nieuw `Sources/CinderCore/Shop/ShopPricing.swift`; `Tests/CinderCoreTests/ShopTests.swift`; LintTests: `Shop/` in UT-LINT-01/02.
- Inhoud: basisprijs steen (W4), gear, drankje, gravure; marktfactor; inflatie (W10); rerollprijs (W11); exacte rekenkunde, één afronding, overloopbewaking.
- Tests: UT-SHOP-01, UT-SHOP-02, UT-SHOP-03.
- Risico's: afronding van halve waarden (67,5; 101,25; 74,25) — afgedekt door de vaste tabel.
- Savegame, RNG, hashes: geen. Acceptatie: tabel exact; lint en CI groen.

**5.5-2 Stream-parameter voor de generatoren (refactor zonder gedragswijziging)**
- Bestanden: `Rewards/GearFactory.swift`, `Rewards/DieDropFactory.swift`, `Rewards/RewardRules.swift` (parameter `stream` met standaard `rewards`); tests.
- Tests: alle UT-RWD-replays, INT-RWD-01..05 en de golden-bestanden ongewijzigd groen; nieuw: met `shop` verandert alleen `shop`, en dezelfde streamstand geeft hetzelfde resultaat (UT-SHOP-05, deel).
- Risico's: ongemerkt een andere trekvolgorde in de beloning — afgedekt door UT-RWD-04/07/10 en INT-RWD.
- Savegame, hashes: geen. RNG: `rewards` bit-identiek. Acceptatie: geen bestaande test of golden gewijzigd; CI groen.

**5.5-3 ShopGenerator: aanbod en reroll (puur)**
- Bestanden: nieuw `Shop/ShopGenerator.swift` (`ShopOffer`); tests.
- Inhoud: aanbod van Smous en Nachtmarkt (W2, W3, W5), trekvolgorde W12, alleen `shop`; reroll van de niet-verkochte plaatsen (W11); transactioneel op een kopie.
- Tests: UT-SHOP-04, UT-SHOP-05, UT-SHOP-06, DT-05 (op generatorniveau).
- Risico's: een kleine pool (core 7 stenen, ruim genoeg voor 3); stub-slots (F5-48).
- Savegame, hashes: geen. Acceptatie: tests groen; geen andere stream geraakt.

**5.5-4 Savegame v3: fase `shop` en `pendingShop` (Mac-controle)**
- Bestanden: `Model/RunState.swift`, `Persistence/SaveDocument.swift` (invarianten), `Persistence/RunContentCheck.swift` (laadcontrole zonder herberekening), `Persistence/Migrations/RunMigrations.swift` (v2 weigert `pendingShop`/fase `shop`), `SaveFixtures.swift`, `Fixtures/schema/run_v3_fields.txt` (regels erbij, niets weg); tests.
- Inhoud: W13, W14.
- Tests: SV-25, SV-26 (`run_v2_migrated_v3.json` byte-identiek, SHA ongewijzigd), SV-31 (nieuw).
- Risico's: v2-fixtures en gepinde SHA's; bestaande saves zonder `pendingShop` blijven laadbaar.
- Hashes: geen contentwijziging. Acceptatie: alle saves laadbaar; fixtures byte-identiek; Mac groen.

**5.5-5 Content: Smous en Nachtmarkt ready (Mac-controle)**
- Voorwaarde: de Engelse teksten van §5.5.5 zijn goedgekeurd (F5-67).
- Bestanden: `Packs/core/tile.json` (status ready), `Packs/core/loc/en.json` (twee namen en beschrijvingen); golden-bestanden opnieuw na uitkomstvergelijking (F5-11); tests.
- Gevolgen: **contenthashes van core, expanded en lab veranderen** (alleen in deze substap); golden-bestanden met `contentHash` (`dt12_fights.json`, `int05_matrix.json`, `run_v2_continuation.json`) opnieuw, alleen als alle uitkomsten gelijk zijn. Balanshash en v2-fixtures ongewijzigd.
- Tests: CV-validatie voor alle profielen; contenttests; golden uitkomst gelijk.
- Risico's: tot 5.5-6 doet landen nog niets (zoals nu). Acceptatie: 0 validatiefouten; nieuwe hashes identiek op Linux en macOS.

**5.5-6 RunManager: landen, kopen, reroll, gravure, vertrekken (Mac-controle)**
- Bestanden: `Run/RunManager.swift` (acties, events), `Run/TileRules.swift` (Smous actief op 3/6/9), `Dice/Crucible.swift` (gravure in fase `shop`, betaald met goud); tests; `RewardIntegrationTests` (audit: uitgaven alleen in fase `shop`).
- Acties (vastgesteld, F5-67): `buyDie(index)`, `buyGear(index)`, `buyPotion`, `buyEngraving(die, face)`, `rerollShop` (alleen Smous), `leaveShop` (altijd legaal). Elke actie is één vastgelegde en opgeslagen stap.
- Events (vastgesteld, F5-67): `shopOpened`, `diePurchased`, `gearPurchased`, `potionPurchased`, `engravingPurchased`, `shopRerolled`, `shopLeft`.
- Tests: UT-SHOP-07..12, UT-RUN-02 met de winkelacties, DT-05 in de run.
- Risico's: de audit van 5.4-7 (geen uitgaven) moet worden aangepast; `Crucible.requireBoard` krijgt een extra fase.
- Acceptatie: alles groen; Mac groen.

**5.5-7 Integratie, regressie en documentatie (definitieve Mac-controle)**
- Bestanden: tests (hele runs met winkelstrategieën), documentatie.
- Tests: INT-SHOP-01..05; EX-04 en INT-RWD-01..05 blijven groen.
- Acceptatie: alles groen op Linux en macOS; documentatie, inventaris en DECISION_LOG kloppen.

#### 5.5.7 Gevolgen
- **Savegame:** v3 additief (fase `shop`, `pendingShop`); geen nieuwe schemaversie; bestaande saves blijven laadbaar; `run_v2_migrated_v3.json` en de gepinde SHA's blijven gelijk.
- **RNG:** alleen `shop` voor het aanbod en de reroll; aankopen trekken niets; `rewards` blijft bit-identiek (DT-05).
- **Contenthashes:** veranderen alleen in 5.5-5; de balanshash nergens.
- **Linux/macOS:** exacte gehele rekenkunde, één afronding; Mac-controle na 5.5-4, 5.5-5, 5.5-6 en 5.5-7.

### 5.6 Events
- **Inhoud:**
  - de 13 CORE-events als keuzegraaf;
  - aparte cycli voor goed en slecht (F5-04) in de v3-state;
  - de Dief: `enemy.thief` blijft stub; zijn stats en `trait.flee` staan in `scaling.thief` en hij wordt in 5.6-6 gebouwd
    (F5-92 T1; deze regel zei eerder "`enemy.thief` wordt `ready`", rechtgezet bij F5-94).
- **Afhankelijk van:** 5.4.
- **Acceptatietests:**
  - UT-ENC (keuzegraaf, kosten);
  - geen herhaling binnen een cyclus;
  - de nieuwe cyclus begint niet met het laatste event;
  - opslaan en laden midden in een cyclus geeft hetzelfde vervolg;
  - de cycli zijn onafhankelijk van elkaar.
- **Foutscenario's:**
  - één toegestaan event: herhaling, geen fout;
  - een event dat tijdens een cyclus niet meer toegestaan is, wordt overgeslagen.
- **Voor te leggen bij die stap:** een optie die de held niet kan betalen (bijv. Tolpoort met < 30 goud) is volgens
  mijn lezing niet legaal. **Besloten** in F5-79 (E6).
- **Voorbereiding (2026-12-07):** uitvoeringsvoorstel beoordeeld; besloten F5-78..F5-83 (E1–E17 en de voorwaarden
  1–8), plan F5-84; O-21 → F5-85 (Dief: `stolenGold`, nooit dubbele terugbetaling), O-22 → F5-86 (grensgevallen
  Ketenvloek), F5-87 (vijf tests mogen in 5.6-4 `balanceHashChanged` wegfilteren; v2-fixtures byte-identiek; Engelse
  teksten vóór 5.6-4). Docs-commit `e3769f1`: macOS groen (551/551, testinventaris 551 = 551, documentreferenties 0
  fouten, catalogus 387 records zonder problemen, contenthashes ongewijzigd, geen compilerwaarschuwingen).
- **Toestemming voor 5.6-1** (2026-12-07), met de bevestiging: ook bij één kandidaat precies één trekking uit `events`;
  oude ID's in `used` worden niet opgeschoond, niet meer toegestane events genegeerd (F5-88).
- **5.6-1 gereed (Linux, F5-88):** `Events/EventCycle` (intern, puur, transactioneel; alleen stream `events`);
  UT-EVT-01..05 (`EventCycleTests`, 16 tests); UT-LINT-01/02 ook over `Events/`; zes mutaties gevangen. RunManager,
  `RunState`, savegame, content, balans, hashes, fixtures en golden ongewijzigd; 567 tests groen; macOS groen bij `eb1a158`
  (567/567).
- **Toestemming voor 5.6-2** (2026-12-07) met de besluiten P1–P4 (F5-89; P4 = alternatief B: een event zonder legale
  optie wordt niet getrokken en verandert de cyclus niet).
- **Issue #43** (E7 tegenover voorwaarde 4 bij De Scheve Teerling) besloten (F5-90): legaliteit in beide pools; A alleen
  met een Slagrij-steen die de vloek echt met 1 verlaagt, uniform over alleen die stenen; B alleen met minstens 40 goud;
  De Oude Smid B alle 15 vlakparen; E7 ongewijzigd.
- **5.6-2 gereed (Linux, F5-89, F5-90):** `Events/EventRules` (intern, puur, transactioneel; alleen stream `events`);
  `blessingOptions(count:stream:)` en `DieDropFactory.options(rarity:)` met standaardwaarden; `rewards` bit-identiek
  (vingerafdruk vóór de wijziging); UT-EVT-06..15 op uitkomstniveau (`EventRulesTests`, `EventStreamTests`); elf mutaties
  gevangen. RunManager, `RunState`, savegame, content, balans, hashes, fixtures en golden ongewijzigd; 596 tests groen;
  macOS groen bij `6b6e6d2` (596/596). Issue #43 gesloten.
- **Toestemming voor 5.6-3** (2026-12-07) met de besluiten V1–V5 (F5-91): node `options`/`engrave(die:)`, strikt en alleen
  bij De Oude Smid; geen opties of kosten in `pendingEvent`, een event zonder uitvoerbare optie maakt de save incompatibel;
  `thief` en `stolenGold` al nu, de `EnemyFactory` weigert `thief` tot 5.6-6; strikte sleutels; docs van 5.6-2 mee.
- **5.6-3 gereed (Linux, F5-91):** fase `event`, `pendingEvent`, `eventCycles`, `curses`, `thief` en `stolenGold` in v3
  (additief, optioneel); invarianten, contentcontrole en migratieweigeringen; SV-32 (`EventSaveTests`, 13 tests), SV-25
  (21 regels erbij), SV-26; mutaties gevangen. Content, balans, hashes, fixtures en golden ongewijzigd; 609 tests groen;
  macOS groen bij `9f9296c` (609/609, documentreferenties 0 fouten, alle contentprofielen gevalideerd, contenthashes
  ongewijzigd).
- **Voorstel 5.6-4 beoordeeld** (2026-12-07, F5-92): Engelse teksten (E15) akkoord, met Kaars in het Raam als
  "A: choose 1 of 2 blessings." en "Engraving Token" voor Graveerteken; T1 optie A (`enemy.thief` blijft stub, stats en
  `trait.flee` in `scaling.thief`: de gekozen interpretatie van F5-82); T2 optielabels alleen in de desc; T3 NL-notaties
  blijven staan (issue #44); T4 "Dief ✚" blijft, Engels "Thief" (5.6-6); T5 letterlijke getallen, risico vastgelegd.
  Definitief uitvoeringsvoorstel: §5.6.6. Docs-commit `c1d8f45`.
- **Toestemming voor 5.6-4** (2026-12-08). Bij de eerste testrun drie onaangekondigde gevolgen: gestopt, issue #45;
  besloten (2026-12-08): `test_drinkAndSkipResumeExactly` stempelt ook de balanshash; SV-32 regel 357 met een
  stub-contentvariant; de niet-gespecificeerde validatorcontrole `validateThiefScaling` verwijderd (alleen tests); CV-05
  telt de getallen die een handler leest als gebruikt; `origin` X voor de twaalf events (precedent: de zegeningen).
- **5.6-4 gereed (Linux, F5-93):** twaalf events en `tile.omen`/`tile.doom` ready, 28 Engelse sleutels, `nl.json`
  byte-identiek; `scaling.thief`; CV-20; contentSpec; golden opnieuw na een groene uitkomstvergelijking; 617 tests;
  mutaties M1–M15 gevangen. 5.6-5 pas na afzonderlijke toestemming.
- **`db37ccb` (5.6-4) op macOS groen** (2026-12-08): 617/617, contenthashes gelijk aan Linux; issue #45 gesloten.
- **Issue #44, eerste stap (F5-94, Linux):** ontwerpnotatie weg uit zes ready NL-teksten (Ketenvloek, Diefstal, Voorteken,
  Onheil, de Poort, de Zegenschrijn) en uit de EN-teksten van de Poort en de Zegenschrijn. Contenthashes van core, expanded
  en lab veranderen nog een keer (balans gelijk); golden opnieuw na een groene uitkomstvergelijking; `LocCleanupTests`
  (3 tests); 620 tests; mutaties M1–M11 gevangen. De overige sleutels van #44 wachten op een afzonderlijk besluit;
  5.6-5 pas na afzonderlijke toestemming.
- **`c35d15a` (issue #44, eerste stap) op macOS groen** (2026-12-08): 620/620, contenthashes gelijk aan Linux; #44 blijft
  open.
- **Voorstel 5.6-5 akkoord** (2026-12-08, F5-95): B-1 smalle Smeltkroes-bron voor fase `event`; B-2 Kaars-keuze ook op
  het Voorteken; B-3 Diefstal B tijdelijk niet legaal (T-a); B-4 vloek schrijven, verversen en aftellen (effect in 5.6-6);
  B-5 koppeltest `floors`; B-6 een vakje zonder toegestaan event doet niets. B-7 en B-8 blijven open.
- **5.6-5 gereed (Linux, F5-95):** de RunManager speelt de events: landen op Voorteken/Onheil, selectie via
  `EventRules.allowed` en `EventCycle` (alleen `events`), `GameAction.resolveEvent`, vervolg via `reward`/`choice`/de
  tweede Smid-knoop, `curses` geschreven en afgeteld. Bij de eerste testrun verviel de enige drankjesaankoop van
  INT-SHOP-01 (andere runverloop door de events): gestopt en voorgelegd; besloten optie 1 (`potionFirst`, alleen in
  INT-SHOP-01). Nieuw: `EventRunTests` (9), `EventIntegrationTests` (3), `EventTestSupport`; aangepast (E17): SV-32,
  UT-EVT-12, de audits van INT-RWD/EX-04 en INT-SHOP; 632 tests; mutaties M1–M10 gevangen. Content, balans, hashes,
  fixtures en golden ongewijzigd. Nummering (besloten 2026-12-08, F5-95, optie A): INT-EVT-01..03 horen bij 5.6-5
  (`EventIntegrationTests`); de oorspronkelijke reservering INT-EVT-01..05 voor 5.6-7 is daarmee aangepast, 5.6-7 gaat
  verder vanaf INT-EVT-04. 5.6-6 pas na afzonderlijke toestemming.
- **`9e27c8a` (5.6-5) op macOS groen** (2026-12-08): 632/632, gelijk aan Linux; 5.6-5 afgerond. 5.6-6 pas na
  afzonderlijke toestemming.
- **Voorstel 5.6-6 akkoord** (2026-12-08, F5-96): D-1 Dief met geschaalde HP/ATK en Def altijd 0; D-2 laadcontrole staat
  `enemy.thief` alleen bij encounter `thief` toe; D-3 `winBonus` 20 in `event.thief.balance`; D-4 vloek als
  gevechtswijziger, niet stapelend met Ijzige aanraking; D-5 baasgevecht op factoryniveau (herhalen in 5.9); D-6 alleen
  de Engelse naam "Thief"; D-7 UT-EVT-25 en verder. Docs-commit `ff59561`.
- **5.6-6 gereed (Linux, F5-96):** Diefstal B start het Dief-gevecht (gebouwd uit `scaling.thief`), een gewonnen
  gevecht betaalt in `finishCombat` precies één keer `stolenGold` + 20 terug (alleen de 20 in `goldEarned`), vluchten
  betaalt niets terug; de Ketenvloek geeft elk gevecht Speed −0,2. Het tijdelijke Diefstal-B-filter, de combat-guard en
  de weigering in de `EnemyFactory` zijn weg. Nieuw: `ThiefCurseRunTests` (UT-EVT-25..31, 7 tests); aangepast: SV-32
  (Dief-gevecht speelbaar, golden-pins), UT-EVT-19/20, INT-EVT-01 (Diefstal B en vloekgevechten gedekt), de goudaudits
  van INT-RWD, EX-04 en INT-SHOP (terugbetaling), `EventContentTests` en de spec in `EventRulesTests` (`winBonus`, de
  Engelse naam). Contenthashes nieuw (`winBonus`, Engelse naam), balans gelijk; golden opnieuw na een groene
  uitkomstvergelijking; fixtures en `nl.json` byte-identiek; 639 tests; mutaties M1–M18 gevangen. 5.6-7 pas na
  afzonderlijke toestemming.
- **`eb981c8` (5.6-6) op macOS groen** (2026-12-08): 639/639, gelijk aan Linux; 5.6-6 afgerond.
- **Voorstel 5.6-7 akkoord** (2026-12-08, F5-97): V-1 streamonafhankelijkheid per stap, (a) en (b); V-2 een eigen
  DT-05-test voor events; V-3 eventstappen = landing, eventkeuze, `finishCombat` van een Dief-gevecht; V-4 extra seeds
  voor alle twaalf events, geen geforceerde scenario's.
- **5.6-7 gereed (Linux, F5-97):** alleen tests. INT-EVT-04 (crash bij elke eventstap: 211 crashes in 24 runs, alle
  schrijfstappen, alle twaalf events, nooit dubbel), INT-EVT-05 (streamonafhankelijkheid per stap) en DT-05 voor events;
  mutaties M1–M12 gevangen; 642 tests. Productiecode, content, balans, hashes, golden, fixtures en schema ongewijzigd. Stap 5.6 is
  daarmee op Linux afgerond; de definitieve Mac-controle volgt. Een volgende stap pas na afzonderlijke toestemming.
- **`819eaca` (5.6-7) op macOS groen** (2026-12-08): 642/642, gelijk aan Linux (testinventaris 642, identieke
  contenthashes, catalogus 387 ID's zonder problemen, geen compilerwaarschuwingen); de definitieve Mac-controle is gedaan
  en stap 5.6 is afgerond. 5.7 pas na afzonderlijke toestemming.
- **Issue #44 na 5.6 (F5-98, 2026-12-08):** de NL Dief-teksten (`enemy.thief.name` "Dief ✚" en `enemy.thief.desc`)
  volgen in een aparte taalronde na 5.6-7, niet samen met 5.8; tot dan ongewijzigd. Afgerond: 6 sleutels (8 teksten) in
  de eerste stap (F5-94) en de EN-naam "Thief" (F5-96); open: 87 sleutels en de vragen V5–V9, V11 en V13. Uitvoering
  van de taalronde pas na een akkoord op de teksten.

#### 5.6.1 Afbakening
- **Erin:** selectie volgens F5-04 (twee cycli, stream `events`); twaalf CORE-events als keuzegraaf (goed: Pelgrim,
  Kaars in het Raam, Vergeten Graf, Zingende Put, Oude Smid, Kraaiengift; slecht: Tolpoort, Ketenvloek, Asregen,
  Diefstal, Verdorde Zegen, De Scheve Teerling); `tile.omen` en `tile.doom` ready; savegame v3 additief
  (`eventCycles`, fase `event` met `pendingEvent`, `curses`); balansblok `scaling.thief` met de Dief-stats en
  `trait.flee` (`enemy.thief` blijft stub, zoals de Schaduwwacht; F5-92 T1).
- **Erbuiten:** `event.shadow_grows` (stub tot 5.8, E14); alle EXP-events; minigames (5.7); schaduwen, Schaduwwacht en
  Duelkring (5.8); afrekening en nederlaag buiten gevechten (5.9); Graveertekens uitgeven (E16); nieuwe statistieken;
  wijzigingen van Nederlandse teksten; andere balanswijzigingen dan `scaling.thief`.

#### 5.6.2 Besluiten E1–E17 (DECISION_LOG F5-78..F5-83)
| # | Besluit | F5 |
|---|---|---|
| E1 | getypeerde `event`-payload (pool, opties met kosten), getallen in de `balance` van het record, effect in `EventRules`, nieuwe CV-regel | F5-78 |
| E2 | fase `event` + optioneel `pendingEvent`; optioneel `eventCycles`; vervolg via `reward` en `choice` | F5-78 |
| E3 | event getrokken bij het landen, toevalsuitkomsten in de optiestap, alleen `events` | F5-78 |
| E4 | ook één-uitkomst-events via fase `event` met één optie | F5-78 |
| E5 | % van max HP, half weg van nul, nooit onder 1 HP, heal tot max | F5-79 |
| E6 | onbetaalbaar = niet legaal; 25 % van het huidige goud; eventgoud buiten het triggerbudget, in `goldEarned` | F5-79 |
| E7 | optie zonder mogelijk effect niet legaal; altijd minstens één legale optie | F5-79 |
| E8 | Kaars: 1 uit 2 uit het record, stream `events` via parameter, `rewards` bit-identiek | F5-80 |
| E9 | Vergeten Graf via `GearFactory`/`DieDropFactory` (`events`) en fase `reward` | F5-80 |
| E10 | Oude Smid: A zeldzaamheid +1 (max zeldzaam, regels opnieuw); B herschikken dan gravure | F5-80 |
| E11 | Scheve Teerling: Slagrij-steen uniform, hoogste effectieve vlak, laagste index, `Crucible.curse` | F5-80 |
| E12 | Ketenvloek: `curses` met `floorsLeft` 2, telt af bij verdiepingsverhoging; grensgevallen (9/10 geldt in het baasgevecht, verversen tot 2, lopend gevecht ongewijzigd) | F5-81, F5-86 |
| E13 | `scaling.thief` in de balans; balanshash vóór en na vastgelegd en gecontroleerd | F5-82 |
| E13b | optie B: eerst 25 % afnemen (`stolenGold` in de `CombatState`), bij winst terug + 20 (alleen 20 in `goldEarned`), vlucht: weg; nooit dubbele terugbetaling | F5-82, F5-85 |
| E14 | Schaduw Groeit stub tot 5.8 | F5-83 |
| E15 | Engelse teksten afzonderlijk voorgelegd vóór 5.6-4 | F5-83 |
| E16 | Graveertekens verzamelen, nog niet uitgeven | F5-83 |
| E17 | bestaande integratietests krijgen een eventregel; audits aangepast | F5-83 |

#### 5.6.3 Tests
- **Unit:** UT-EVT-01..05 (cyclus: geen herhaling, nieuwe cyclus niet met het laatste, één toegestaan event, overslaan,
  onafhankelijke cycli, uniforme verdeling); UT-EVT-06..15 (per event effect, kosten, legaliteit, afronding, HP-ondergrens,
  plafonds; Ketenvloek-grensgevallen F5-86; Dief zonder dubbele terugbetaling F5-85); in de run (5.6-6, F5-96 D-7):
  UT-EVT-25..31 (`ThiefCurseRunTests`: de Dief, de vloek bij elke gevechtsstart en zonder stapelen, de looptijd met
  F5-86 a/b, Diefstal B, het einde van het gevecht, nooit dubbel betalen).
- **Regressie:** UT-RUN-02 met de eventacties; UT-RWD, UT-SHOP, INT-RWD-01..05, INT-SHOP-01..05, EX-04 groen; `rewards`
  bit-identiek na de refactor (vingerafdruk).
- **Savegame:** SV-32 (nieuw: round trip, canonieke JSON, strikte sleutels, laden trekt niets); SV-25/SV-26 alleen regels
  erbij; `run_v2_migrated_v3.json` en de gepinde SHA's ongewijzigd.
- **Integratie:** INT-EVT-01..03 in 5.6-5 (hele runs met audit en dekkingseigenschap, opslaan en hervatten na elke stap,
  reproduceerbaarheid); INT-EVT-04 (crash bij elke eventstap) en INT-EVT-05 (streamonafhankelijkheid per stap) in 5.6-7
  (F5-97; nummering aangepast door F5-95).
- **RNG-invarianten:** eventstappen trekken alleen `events` (het Dief-gevecht daarna `combat`); `board`, `movement`,
  `rewards`, `shop`, `minigame` onaangeroerd; andere vakjes trekken niets uit `events`; laden en migreren trekken niets;
  DT-05 uitgebreid (een eventkeuze verandert de volgende gevechtsworp niet; `test_DT_05_anEventChoiceDoesNotChangeTheNextRolls`
  in 5.6-7, F5-97).
- **Mutaties:** laatste-event-regel weg; herhaling binnen een cyclus; gedeelde cyclus; `rewards` in plaats van `events`;
  onbetaalbare Tolpoort legaal; HP-ondergrens weg; afronding; eventgoud in het triggerbudget; onbekende sleutel in
  `pendingEvent`; trekking bij laden; Dief-uitbetaling; Ketenvloek een verdieping te lang of te kort.

#### 5.6.4 Gevolgen
- **Savegame:** v3 additief en optioneel; geen nieuwe schemaversie; bestaande saves en fixtures byte-identiek;
  `run_v3_fields.txt` alleen regels erbij; v2 weigert de nieuwe velden.
- **Contenthashes:** core, expanded en lab veranderen één keer (5.6-4); daarna nog een keer buiten de eventscope, door de
  tekstopschoning van issue #44 (F5-94), en in 5.6-6 door `winBonus` en de Engelse naam van de Dief (F5-96).
- **Balanshash:** verandert één keer (5.6-4, `scaling.thief`); oud: core `65e2ee8ddf3df5e2…`, expanded
  `9d268698dc20dd93…`; nieuw wordt vastgelegd en gecontroleerd. De v2-fixtures blijven ongewijzigd en geven daarna ook
  `balanceHashChanged` bij het laden: vijf assertions in `SaveV2FreezeTests` en `RunManagerTests` filteren die melding
  in 5.6-4 ook weg (toegestaan, F5-87).
- **Golden:** opnieuw na uitkomstvergelijking (F5-11), alleen de hashvelden en de daarvan afgeleide state-SHA's mogen
  verschillen (precedent F5-75).

#### 5.6.5 Substappen (F5-84)
Elke substap: eigen commit, volledige Linux-CI, rapport; geen volgende substap zonder akkoord. Bij een onverwachte
afwijking: stoppen, oorzaak rapporteren (GitHub-issue), geen productiecodewijziging zonder toestemming.

| Substap | Inhoud | Controles |
|---|---|---|
| 5.6-1 | `Events/EventCycle` (puur, `events`, F5-04) | UT-EVT-01..05, mutaties |
| 5.6-2 | `Events/EventRules` (puur, zonder Dief-gevecht); `blessingOptions` met stream-parameter | UT-EVT-06..15, `rewards` bit-identiek |
| 5.6-3 | savegame: fase `event`, `pendingEvent`, `eventCycles`, `curses`, `stolenGold` | SV-32, SV-25/26, fixtures byte-identiek, **Mac** |
| 5.6-4 | content: eventpayload + CV-20, events en vakjes ready, Engelse teksten (E15, F5-92), `scaling.thief` (`enemy.thief` blijft stub); golden opnieuw (§5.6.6) | CV alle profielen, hashes vóór/na, **Mac** |
| 5.6-5 | RunManager: landen, eventacties, vervolg via `reward`/`choice`; integratietests uitgebreid (E17) | UT-RUN-02, DT-05 in de run, **Mac** |
| 5.6-6 | Dief-gevecht (afnemen, terug + 20, vlucht; gebouwd uit `scaling.thief`, F5-92) en Ketenvloek in de gevechtsstart; Engelse tekst `enemy.thief` ("Thief") | grensgevallen F5-86, geen dubbele terugbetaling (hervatten, crash per `WriteStep`), **Mac** |
| 5.6-7 | INT-EVT vanaf 04 (01..03 in 5.6-5, F5-95), documentatie | **definitieve Mac-controle** |

#### 5.6.6 Uitvoeringsvoorstel 5.6-4 (definitief na F5-92; uitgevoerd, F5-93, met de besluiten van issue #45)
- **Engelse teksten (E15, akkoord):** alleen `loc/en.json`, 28 nieuwe sleutels (212 → 240); `loc/nl.json` byte-identiek.

| Record | EN name | EN desc |
|---|---|---|
| `event.ash_rain` | Ash Rain | −10% HP. |
| `event.candle_window` | Candle in the Window | A: choose 1 of 2 blessings. |
| `event.chain_curse` | Chain Curse | A: cursed for 2 floors (Speed −0.2) · B: pay 50 gold. |
| `event.crooked_dice` | The Crooked Die | A: a random Strike die loses 1 on its highest face · B: pay 40 gold. |
| `event.forgotten_grave` | Forgotten Grave | A: gear (uncommon+) · B: dig (50%: a rare die · 50%: −15% HP). |
| `event.lost_pilgrim` | The Lost Pilgrim | A: heal 20% · B: 30 gold. |
| `event.old_smith` | Old Smith | A: gear rarity +1 · B: rearrange and engrave one Strike die. |
| `event.raven_gift` | Raven's Gift | A: 25 gold. |
| `event.singing_well` | The Singing Well | A: +1 potion charge · B: +1 Engraving Token. |
| `event.thief` | Theft | A: lose 25% of your gold · B: fight the Thief (win: your gold back + 20). |
| `event.toll_gate` | Toll Gate | A: pay 30 gold · B: −15% HP. |
| `event.withered_blessing` | Withered Blessing | A: lose a random blessing · B: −20% HP. |
| `tile.omen` | Omen | A random good event. |
| `tile.doom` | Doom | A random bad event. |

  `enemy.thief`, `event.shadow_grows` en `modifier.curse_slow` krijgen geen Engelse tekst (stub; de Dief in 5.6-6).
- **Contentrecords (alleen het core-pack):** twaalf events stub → ready, design-notities weg, getypeerde payload
  `event: {pool, options: [{key, goldCost}]}` (geen loc-sleutels per optie, T2) en de getallen in `balance`, exact gelijk
  aan de specs van 5.6-2 (`EventRulesTests`):

| Event | Pool | Opties (goudkosten) | `balance` |
|---|---|---|---|
| `event.lost_pilgrim` | good | a, b | healPct 0.2, gold 30 |
| `event.candle_window` | good | a | blessings 2 |
| `event.forgotten_grave` | good | a, b | dieChance 0.5, hpLossPct 0.15 |
| `event.singing_well` | good | a, b | potionCharges 1, tokens 1 |
| `event.old_smith` | good | a, b | — |
| `event.raven_gift` | good | a | gold 25 |
| `event.toll_gate` | bad | a (30), b | hpLossPct 0.15 |
| `event.chain_curse` | bad | a, b (50) | floors 2 |
| `event.ash_rain` | bad | a | hpLossPct 0.1 |
| `event.thief` | bad | a, b | goldLossPct 0.25 |
| `event.withered_blessing` | bad | a, b | hpLossPct 0.2 |
| `event.crooked_dice` | bad | a, b (40) | — |

  `tile.omen` en `tile.doom` stub → ready (geen payload; het bord plaatst ze al, het landen doet tot 5.6-5 niets, dus
  geen bord- of uitkomstwijziging). Ongewijzigd stub: `enemy.thief` (T1), `enemy.shadow_warden`, `event.shadow_grows`
  (E14), `modifier.curse_slow`. Ready-aantallen: core 77 → 91, expanded en lab 115 → 129.
- **Code:** `event` in de getypeerde soorten van de `ContentValidator` met een strikte payload-parser (onbekende sleutel,
  ontbrekende pool, negatieve `goldCost` → fout); **CV-20** (nieuw): een ready event heeft een handler in
  `EventRules.handlers`, exact die optiesleutels in die volgorde en alle getallen die zijn handler leest; een event
  zonder handler mag niet ready zijn; `EventRules.chainCurseModifier` bestaat. `EventRules.contentSpec` leest de spec
  uit het record (`nil` voor stub of zonder payload). `BalanceConfig.Scaling.Thief` (`statMult`, `def`, `evasion`,
  `speed`, `die`, `dice`, `traits`); de `EnemyFactory` gebruikt het pas in 5.6-6 en weigert `thief` tot dan (F5-91).
- **Balans (`balance.json`, alleen toegevoegd):**
  `scaling.thief = {statMult 0.8, def 0, evasion 0.15, speed 1.3, die "die.enemy.d6", dice 2, traits ["trait.flee"]}`,
  met een `_note` zoals `scaling.shadow`. Geen bestaande waarde wijzigt; `balance.expanded.json` en `balance.lab.json`
  byte-identiek. `def` is een absolute basiswaarde (CATALOG "Def: 0"), anders dan `scaling.shadow.defAdd` (+1 op het
  gemiddelde). **Open voor 5.6-6 (niet in 5.6-4 beslist):** of de verdiepings- en Stage-stappen van Def (en HP/ATK) op
  de Dief gelden zoals bij de Schaduwwacht; besloten in F5-96 (D-1): HP en ATK geschaald, Def altijd 0.
- **Hashes, vóór (exact):** content core `004b2023f6e57d10aaa186df37475e34355d31828df64ec8361a76cf06321ae6`, expanded
  `174eaec631bd42963b23e971b80e12fe0e292d06bc2a04b451455c4bcad30ac2`, lab (vastgelegd bij de start van de uitvoering);
  balans core `65e2ee8ddf3df5e2be2286f26729554f8ac34fb34990e63ce0ccb9f0928d198c`, expanded
  `9d268698dc20dd93b2250635d394d605ca96cf488b628cfbbec68d5608ae39ff`. **Na:** alle contenthashes en de balanshashes
  van core en expanded (en lab, dat de basis erft) veranderen één keer; de nieuwe waarden komen exact in F5-93.
- **Golden (F5-11):** eerst een volledige uitkomstvergelijking oud ↔ nieuw van `dt12_fights`, `int05_matrix` en
  `run_v2_continuation`; alleen `balanceHash`, `contentHash`, `hashes` en de daarvan afgeleide state-SHA's mogen
  verschillen. Pas als die vergelijking volledig groen is: `cinder-tool make-golden` (`CINDER_WRITE_GOLDEN` ongezet).
  Bij elk ander verschil: onmiddellijk stoppen, issue, geen regeneratie. Daarna de golden-SHA-pins in SV-32
  (`test_SV_32_existingFixturesAndGoldensAreByteIdentical`) bijwerken (gemelde testwijziging; de fixture-pins blijven).
- **De vijf aangepaste tests (F5-87):** de helper `withoutContentChanges` filtert ook `.balanceHashChanged`; dat raakt
  alleen `SaveV2FreezeTests` (drie assertions) en `RunManagerTests` (twee assertions). Vooraf leg ik de volledige
  meldingslijst van die vijf plekken vast; na de wijziging mag die alleen `balanceHashChanged` erbij hebben. Een
  helpertest bewijst dat precies `contentHashChanged` en `balanceHashChanged` wegvallen en elke andere melding blijft.
  De overige tests met een expliciete `balanceHashChanged` (zelfgemaakte varianten) blijven ongewijzigd.
- **Overige testaanpassingen (gemeld):** in `EventSaveTests` wordt "pending event zonder uitvoerbare optie" herschreven
  met een contentvariant waarin het event stub is (de weigering blijft getest) en wordt "fase `event` niet speelbaar vóór
  5.6-5" een geladen, geldige save in fase `event` met `legalActions() == []`; ready-aantallen in `ContentPackTests` en
  `CombatSchemaTests`.
- **Nieuwe tests:** `EventContentTests` (per event de verwachte EN-tekst, de ongewijzigde NL-tekst en de verwachte spec
  in één tabel: tekst en payload kunnen niet los van elkaar veranderen, T5); CV-20 positief en negatief (handler
  ontbreekt, sleutels, volgorde, ontbrekend getal, `shadow_grows` ready); de payload-parser (onbekende sleutel,
  negatieve kosten); `scaling.thief` in core, expanded en lab gelijk aan F5-82 met `traits == ["trait.flee"]` en
  `trait.flee` ready; de Dief: `enemy.thief` stub en in geen enkele vijandpool van een Stage in alle profielen;
  EN-dekking van de veertien records; `nl.json` byte-identiek (SHA-pin).
- **Fixtures:** alle v2-fixtures, `run_v2_migrated_v3.json` en `run_v3_fields.txt` byte-identiek (bestaande pins en
  `cmp`); geen fixture wordt opnieuw gemaakt; de DT_13-receptcontrole slaat zichzelf over zoals nu.
- **Controles:** volledige Linux-CI (`Tools/ci_fast.sh`: build zonder waarschuwingen, alle tests, testinventaris,
  documentreferenties, contentvalidatie core/expanded/lab met 0 fouten en het exacte aantal waarschuwingen, catalogus);
  `cmp` op `nl.json`, de balans-overlays en de fixtures; de golden-uitkomstvergelijking.
- **Mutaties** (back-up in de scratchpad, herstel met `cmp` gecontroleerd): M1 één event stub; M2 een EN-tekst gewijzigd
  of verwijderd; M3 Tolpoort-kosten 30 → 31; M4 optievolgorde verwisseld; M5 CV-20 uit (een CV-20-test moet falen);
  M6 pool verwisseld; M7 `scaling.thief.evasion` gewijzigd; M8 `trait.flee` uit `scaling.thief.traits`; M9 de Dief in
  een Stage-pool; M10 de hash-filter alleen op content; M11 de hash-filter filtert ook een andere melding; M12
  `contentSpec` geeft `nil`; M13 `shadow_grows` ready; M14 een getal in `balance` gewijzigd zonder de tekst.
- **Docs:** README, DECISION_LOG (F5-93: uitvoering en de nieuwe hashes), TEST_STRATEGY, TECHNICAL_ARCHITECTURE, dit plan,
  DEVELOPMENT_ROADMAP en BALANCING (`scaling.thief`, risico T5).
- **Risico's:** een onverwacht golden-verschil (stoppen); tekst en balans uit de pas bij een latere balanswijziging (T5,
  afgedekt door `EventContentTests`); de Dief als stub vraagt in 5.6-6 een bouwpad zonder contentrecord-stats.

### 5.7 Minigames
- **Inhoud:** Fortuinrad, Bouwveld (⌊som/2⌋ bakens, 1–5, max 10), Eenentwintig (inzet 0/20/40; geest tot ≥ 17; ×2/×3).
- **Afhankelijk van:** 5.4.
- **Acceptatietests:**
  - UT-ENC (bust, stand, gelijk; Bouwveld; Fortuinrad);
  - UT-BRD: bakens ≤ 10;
  - bakengoud bij passeren telt niet mee in het triggerbudget.
- **Foutscenario's:**
  - geen vrije vakjes meer voor bakens;
  - een inzet hoger dan het goud is niet legaal.
- **Besluiten (2026-12-09, F5-99..F5-103):**
  - content: de drie minigamevakjes worden `ready`, met hun getallen in de `balance` van het record (M-1);
  - savegame: fase `minigame` met `pendingMinigame`, alleen voor Eenentwintig (M-2);
  - RNG: alle trekkingen uit stream `minigame` (M-3); het Bouwveld gooit de padvlakken van de 2 Padstenen (M-4);
  - bakens: plaatsing vanaf positie + 1 op elk vakje zonder baken; bakengoud `5 × stageFactor[Stage]` (5/10/17/23),
    0,5 naar boven, buiten het triggerbudget, wel in `stats.goldEarned`; geen scoreveld (M-5..M-7, C-1);
  - Fortuinrad: uitkomsten met exacte zeldzaamheid, één uncommon steen bij uitkomst 6 (M-8, C-2, C-3);
  - Eenentwintig: regels van F5-102 (M-9); test-ID's UT-ENC-01..08, UT-BRD-08, PT-05 (M-10).
- **Uitvoering:** blok 1 = stap 1–5 (docs, content, Bouwveld, bakengoud, Fortuinrad), daarna tests, rapport en stop;
  blok 2 = stap 6–10 (savegame, Eenentwintig-regels, RunManager, integratie en mutaties, afronding) na afzonderlijk
  akkoord (F5-103). Golden-bestanden alleen na afzonderlijke toestemming.
- **Blok 1 afgerond** bij `366dba1` (F5-105; Linux en macOS 662/662).
- **Blok 2, besluiten (2026-12-09, F5-106):** alleen de winst telt als verdiend (E-1); trekken met teruglegging (E-2);
  bij inzet 0 eerst de keuze, dan pas de gear (E-3); stoppen kan altijd na de inzet, ook bij 0 en bij 21 (E-4).
- **Blok 2, uitvoering:** fase `minigame` met `pendingMinigame`, de regels in `MinigameRules`, de acties
  `twentyOne(…)` in de RunManager; tests UT-ENC-05..08 (`TwentyOneTests`); geen content- of hashwijziging.
- **Blok 2, afgerond:** code `607a2e5`, testversterking `b57e6c6` (B16, B24); Linux- en macOS-CI 679/679 groen op
  `b57e6c6`; mutaties B01–B24 op macOS allemaal gevangen en byte-identiek hersteld. Stap 5.7 is daarmee klaar.

### 5.8 Schaduwen, Duelkring en Kampioen
- **Inhoud:**
  - schaduwen vanaf verdieping 5: +1 per verdieping op een Bloedpad, max 4 (`event.shadow_grows` mag de 5e geven);
  - `enemy.shadow_warden` en `enemy.champion` worden `ready`;
  - Duelkring.
- **Afhankelijk van:** 5.3 en 5.6.
- **Acceptatietests:**
  - UT-BRD: schaduwen ≤ 4/5;
  - DT-12 uitgebreid met het schaduwgevecht (O-15, #13);
  - de Duelkring stopt op 1 HP en heeft geen drankjes.
- **Foutscenario's:**
  - geen Bloedpad om een schaduw op te zetten;
  - een duel verloren: de reeks gaat naar 0 en de run gaat door.

- **Uitgevoerd (2026-12-10, F5-121, besluiten S-1..S-6 zelfstandig genomen op verzoek van de gebruiker):**
  `ShadowDuelRules`, de RunManager (plaatsing bij de Poort, schaduwgevecht bij landen, Duelkring, `finishCombat`), het
  duel in de CombatEngine (geen drankjes, stopt op 1 HP), `RewardGenerator` voor `shadow`, savegame-veld `duelStreak`,
  sessieteksten en de duel-badge in de arena. Nieuwe tests `ShadowDuelTests` (9, slagen op Linux).
  Bestaande tests die het gedrag van vóór 5.8 vastlegden zijn met toestemming van de gebruiker (2026-12-10) bijgewerkt:
  UT-TILE-01/02, UT-RUN-01, SV-26, UT-RWD-06 (2×), de beloningsaudit van INT-RWD-01/EX-04, UT-EVT-28, SV-25
  (`run_v3_fields.txt`), de veld-dekking van SaveV2FreezeTests, UT-SES-06 en INT-EVT-05.
- **Afgerond (2026-12-12, F5-126):** `event.shadow_grows` ready (vanaf verdieping 3 één schaduw op een vrij Bloedpad uit
  stream `events`, tot `caps.shadowsTotalMax`, dus ook de 5e; anders −10 % HP) en DT-12 met het schaduwgevecht (#13).
  Golden-bestanden opnieuw gemaakt na de uitkomstvergelijking (alleen hashes verschillen, plus de nieuwe DT-12-regel).

### 5.9 Baas, afrekening, RunScore en statistieken
- **Inhoud:**
  - de laatste Poort-passage en de baasovergang als **één** vastgelegde stap (F5-03, F5-07);
  - overwinning, nederlaag en opgeven;
  - de afrekening (BALANCING §9.2, alleen naar `pending…`; het profiel volgt in Fase 7);
  - RunScore en RunStatistics;
  - het verwijderen van de v2-kopie (F5-08).
- **Afhankelijk van:** 5.3 en 5.8.
- **Acceptatietests F5-07** (effecten én volgorde):
  - de held passeert de Poort op verdieping 10 met resterende stappen. Daarna geldt:
    - positie 0; de resterende stappen vervallen;
    - drankjesladingen +1 (tot de capaciteit);
    - HP + 10 % max HP (tot max HP);
    - goud **ongewijzigd**;
    - verdieping 10;
    - fase `combat` met een baasgevecht op `roundStart(1)`, met de schaduwbonus;
  - de **eventvolgorde** is exact: beweging gestopt → drankjeslading → heal → baasgevecht gestart (incl. `onBossStart`);
  - randgevallen: drankjeslading al op de capaciteit; HP al op max; HP zo laag dat de heal de volgorde zichtbaar maakt;
  - er is precies één save, en die staat op het startpunt van het baasgevecht;
  - **exacte landing (F5-12):** een worp die precies op de Poort eindigt, geeft dezelfde toestand en eventvolgorde als
    een passage met resterende stappen, en ook geen goud;
  - de verdieping blijft 10 en `floorsCleared` wordt 10.
- **Invarianten (F5-07, toegevoegd aan de laadcontrole):**
  - verdieping ≤ `floorsPerStage`;
  - `floorsCleared` ≤ verdieping;
  - `floorsCleared` = `floorsPerStage` alleen in het baasgevecht of in een eindstaat.

  Een save die dit schendt, is incompatibel (P-1).
- **Foutscenario's F5-07:**
  - een crash bij elke `WriteStep` van de overgang: daarna laadt óf de staat vóór de worp óf de staat bij de start van
    het baasgevecht, nooit iets ertussen;
  - opslaan en laden op de overgang geeft een identiek vervolg.
- **Acceptatietests F5-08:**
  - na een definitief opgeslagen eindstaat (overwinning, nederlaag, opgeven/vluchten) wordt `<naam>.v2` verwijderd, maar
    alleen als de `runID` in de kopie gelijk is aan die van de run;
  - het spel afsluiten en hervatten midden in een run verwijdert de kopie niet.
- **Foutscenario's F5-08:**
  - het opslaan van de eindstaat mislukt: de kopie blijft;
  - een andere `runID`: de kopie blijft;
  - het verwijderen zelf mislukt: alleen een melding, de run is wel beëindigd.
- **Overige acceptatietests:** UT-RUN (afrekening, RunScore, statistieken); een volledige Stage 1-run eindigt in
  overwinning of nederlaag.
- **Uitgevoerd (2026-12-12, F5-124):**
  - de overgang in `RunManager.confirmMovement`: `stoppedAtFinalGate` → `finalGatePassed(potionCharges:healed:)` (lading en
    herstel in één gebeurtenis, in die volgorde toegepast) → `combatStarted(boss)` met `onBossStart`; exacte landing gelijk;
  - het einde in de stap zelf: `runEnded(RunEnding)` na de overwinning op de baas of een nederlaag, `RunManager.abandon` voor
    opgeven (menuactie buiten `legalActions()`, B-5); afrekening `RunSettlementRules.settle`, score `RunScore`;
  - statistieken: de bestaande `RunStats` (verdiepingen, gevechten, goud, hoogste slag) in het runoverzicht `RunSummary`;
    geen nieuwe velden, geen schemawijziging;
  - de invarianten hierboven in `invariantViolations` en `RunContentCheck`;
  - de v2-kopie: `SaveManager.removePreservedOriginal` na de opslag van de eindstaat (`lastCopyRemoval` meldt `removed`/`kept`);
  - tests UT-RUN-03..08 (`RunEndTests`) en UT-SES-09 (`RunEndSessionTests`); de tests die "niet voor 5.9" vastlegden, zijn
    met toestemming aangepast.

### 5.10 Content Stage 2–3
- **Inhoud:**
  - de 8 normale vijanden van Stage 2–3 en `stage.drowned_abbey` / `stage.star_crater` worden `ready`;
  - de resterende CORE-zegeningen en gearbasissen die een run nodig heeft, worden ook `ready`.
- **Afhankelijk van:** 5.9.
- **Acceptatietests:**
  - contentvalidatie;
  - DT-12 uitgebreid met Stage 2–3 (#13);
  - EX-03 en EX-04 met runstructuur (#14);
  - golden opnieuw gemaakt met de uitkomstvergelijking (F5-11).
- **Foutscenario's:** een save die verwijst naar een record dat niet meer `ready` is, is incompatibel (F4-74,
  ongewijzigd).
- **Gebouwd (2026-12-12, F5-127):**
  - de acht vijanden en de twee stages zijn ready (CATALOG §3.1, met flavor; ontgrendeling `winStage`, volgt in Fase 7);
  - negen zegeningen met bestaande gevechtseffecten zijn ready, omdat eigen zegeningen uit de pool vallen;
  - stub blijven Poortzegen, Pelgrim, Raaf, Zeven en Tweelingen (bord- en runtriggers) en Torenschild en Kliefschild
    (dobbelsteenkoppeling zonder effect; een run heeft ze niet nodig);
  - DT-12 heeft twee regels voor Stage 2 en 3;
  - SIM-RUN-05 speelt volledige runs in Stage 2 en 3; `simulate-runs --stage`;
  - golden opnieuw gemaakt na de uitkomstvergelijking (alleen hashes verschillen, plus de twee nieuwe regels).
- **Open:** EX-03 en het Zevenster/Raaf-deel van EX-04, want de content is stub en de bewegingstriggers ontbreken.
- **Opgelost (2026-12-13, issue #54, F5-136):** `RunTriggers` vuurt `onMovementRoll`, `onDouble`, `onLapComplete`,
  het nieuwe `onFloorComplete` en de nieuwe runtrigger `onCombatWon`; Poortzegen, Pelgrim, Raaf, Zeven en Tweelingen en
  de talismannen Tweelingmunt en Zevenster zijn ready; EX-03 en EX-04 staan volledig in de suite (`RunTriggerTests`).
  Torenschild en Kliefschild blijven stub (#55); de padeffecten van stenen volgen met issue #58.

### 5.11 Integratie, bot en acceptatie
- **Inhoud:**
  - bot `random`: kiest uniform uit `legalActions()` met een eigen RNG, los van de spelstreams;
  - `cinder-tool simulate-runs` met vaste seeds en een rapport in `reports/`;
  - de CI-steekproef.
- **Acceptatietests:**
  - PT-04..06, SV-11, SV-12 voor runs, DT-06, SIM-02 op volledige runs;
  - de steekproef en de release-run (§6);
  - een tijdmeting legt het definitieve aantal van de CI-steekproef vast (F5-11).
- **Foutscenario's:**
  - een bot-actie buiten `legalActions()` laat de test meteen falen;
  - opslaan en laden na **elke** actie in de steekproef geeft een identiek vervolg.
- Daarna komen de balansvragen O-3, O-16 en O-17 met echte runs aan bod, als aparte besluiten.
- **Gebouwd (2026-12-12, F5-125):** `RandomBot` en `RunSimulator` (CinderCore), `cinder-tool simulate-runs` (rapport en CSV),
  `RunSimulationTests` SIM-RUN-01..04 (de steekproef van 200 runs met opslaan en laden na elke actie, determinisme, de bot,
  de controles zelf). **Open:** de tijdmeting (definitief aantal van de steekproef) en de release-run van 10.000 runs
  (door de gebruiker op de Mac); SV-11, SV-12 voor runs en DT-06 vragen het profiel en de replaybestanden (Fase 7).

### P2 en P3 (Mac, parallel)
- **P2:** het app-skelet. Kan beginnen na 5.2. Plan: [P2_PLAN.md](P2_PLAN.md) (F5-107, gestart 2026-12-10).
- **P3:** de vertical slice van Stage 1. Kan beginnen na 5.9.
- Beide alleen op de Mac van de gebruiker; resultaten pas melden als de gebruiker ze heeft gestuurd.

---

## 5. Savegame v3, de migratie v2 → v3 en de v2-kopie (F5-05, F5-08, F5-10)
1. **v2 blijft ongewijzigd.**
   - `RunState` v2, `run_v2.json`, `run_v1_migrated_v2.json` en `run_v2_fields.txt` blijven zoals ze zijn.
   - De vastgepinde SHA-256 (F4-80) blijft gelden.
2. **v3 voegt alleen velden toe:**
   - de positie van de Smous;
   - de eventcycli;
   - de state per nieuwe fase;
   - de bewegingsstand voor F5-03.

   Elk veld heeft een vaste beginwaarde.
3. **De migratie is een pure functie** (T5).
   - Ze vult de nieuwe velden en verwijdert niets.
   - Ze verbruikt geen RNG en maakt geen bord (F5-10).
   - Een v2-fase behoudt zijn betekenis; een lopend v2-gevecht blijft een lopend gevecht.
4. **Veilig uitvoeren met het bestaande mechanisme:**
   - laden migreert in het geheugen;
   - een fout laat het bestand staan (P-1: kopie en reden in `corrupt/`, daarna `.bak`, melding `.incompatible`);
   - een nieuwere versie wordt nooit overschreven (SV-05).
5. **De v2-kopie (F5-08), een uitbreiding van `SaveManager`:**
   - **Aanmaken:**
     - Wanneer: als een load slaagt met een migratie vanaf v2.
     - Wat: `SaveManager` schrijft exact de gelezen bytes (uit primair, `.tmp` of `.bak`) naar `<naam>.v2`.
     - Hoe: met de bestaande `writeDurably` (fsync) naar een tijdelijk bestand, gevolgd door een hernoeming die
       **nooit** overschrijft, en een fsync van de map.
   - **Bestaande kopie:** bestaat `<naam>.v2` al, dan blijft die ongemoeid.
   - **Opslaan:** de gewone save-volgorde (`.tmp` → `.bak` → primair) raakt `<naam>.v2` nooit aan, dus ook een
     opslagfout kan de kopie niet verwijderen.
   - **Laadvolgorde:** de kopie hoort er niet bij (primair → `.tmp` → `.bak` blijft ongewijzigd).
   - **Verwijderen** kan alleen via één functie die de RunManager aanroept nadat de eindstaat zonder fout is opgeslagen.
     Die functie controleert de `runID` in de kopie.
6. **Bordgeneratie (F5-10):**
   - Een run met een leeg bord heeft maar één legale actie: de eerste stap.
   - Die stap maakt het bord deterministisch uit de stream `board` en wordt atomisch vastgelegd en opgeslagen.
   - Een nieuwe run (uit `RunFactory`) en een gemigreerde run volgen hetzelfde pad.
7. **Golden (F5-11):** in 5.2 en bij elke contentstap opnieuw maken met `make-golden --force`, met een DECISION_LOG-
   vermelding en een vergelijking van de speluitkomsten (alleen hashvelden mogen verschillen).

---

## 6. Acceptatie van Fase 5 (DEVELOPMENT_ROADMAP, F5-06, F5-11)
- **CI-steekproef:**
  - 200 runs met vaste seeds (bot `random`); eerst voorlopig, sinds F5-151 definitief (issue #56: op de Mac groen met
    200 en 500, de tijden per klasse niet meer beschikbaar; de gebruiker houdt 200);
  - eisen: geen crash, geen illegale state, elke legale actie slaagt, opslaan en laden na elke actie geeft een
    identiek vervolg, de goudbudgetten worden niet overschreden.
- **Release-run (verplicht voor de releaseacceptatie):**
  - `cinder-tool simulate-runs`: 10.000 runs met vaste seeds, met een rapport in `reports/`;
  - dezelfde eisen als de steekproef;
  - twee runs moeten byte-identiek zijn.
- **Gereed:** tests groen op Linux en macOS, de release-run is geslaagd, en de vertical slice (P3) is speelbaar op de Mac.

## 7. Buiten scope
- Meta-progressie in het profiel (Fase 7).
- EXP-systemen en EXP-vakjes (Fase 6).
- Balansaanpassingen (aparte besluiten na 5.11).
- Automatisch herstel vanuit de v2-kopie.
- #12 (gelijktijdig opslaan uit meerdere processen): geaccepteerd risico (F4-75), herbeoordeling na de eerste app,
  of eerder bij een concrete aanleiding (F5-104).
- #15 (debug-CLI): doorgeschoven tot na Fase 5 (F5-104).
- De bevestiging van #21, groepen B–G (buiten de Fase 5-stappen afgehandeld: aanvaard op 2026-12-04, DECISION_LOG v1.42).
