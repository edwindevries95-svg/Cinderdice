# CINDERDICE — Development Roadmap v1.2

Versie **1.2** · 2026-12-04 (v1.1: 2026-12-02; v1.2: Fase 4 afgerond, Fase 5 in uitvoering met stap 5.1–5.3). **Vervangt `ROADMAP.md` v0.3** (D35; het oude bestand staat in
`docs/history/ROADMAP_v0.3.md`).
Gerelateerd: [GAME_DESIGN](GAME_DESIGN.md) · [TECHNICAL_ARCHITECTURE](TECHNICAL_ARCHITECTURE.md) ·
[TEST_STRATEGY](TEST_STRATEGY.md) · [BALANCING](BALANCING.md) · [DECISION_LOG](DECISION_LOG.md).

**Principe:** de volledige Expanded-visie ligt vast in het ontwerp en de architectuur; de bouw gebeurt
gecontroleerd per fase. Elke fase eindigt met een **stabiele, testbare** stand (alle tests groen, geen
bekende crashes). Na elke fase rapporteer ik: wat er gebouwd is · gewijzigde bestanden · testresultaten
(echte uitvoer) · openstaande problemen · volgende stap.

Status: ✅ klaar · 🟡 bezig · ⬜ gepland · ⏸ wacht op een beslissing

---

## 0. Volgorde en motivering van wijzigingen
De fasen 1–10 volgen jouw indeling. Er zijn twee aanpassingen (D32), beide zonder een fase te verplaatsen:
1. **Parallel presentatiespoor P1–P4.** In de oorspronkelijke volgorde komt er pas na Fase 9 een
   speelbare app; dan worden UX-problemen (bijv. "voelt Dobbelslag passief?", V-06) te laat ontdekt.
   Het P-spoor bouwt de app mee, telkens op een stabiele engine-fase.
2. **Vertical slice aan het einde van Fase 5** (P3): één Stage van begin tot eind speelbaar in de app,
   profiel `core`. Dit is de eerste speeltest (PLAY-01).

Daarnaast wordt de **simulator-basis** al in Fase 4 gebouwd (niet pas in Fase 10), omdat de
rekencontroles van BALANCING §13 (V-03, V-05) bepalen of Fase 5–6 op de juiste getallen voortbouwen.
Fase 10 breidt de simulator uit tot de volledige validatie.

```
Fase:  1 ─ 2 ─ 3 ─ 4 ─ 5 ─ 6 ─ 7 ─ 8 ─ 9 ─ 10
P:             P1  P2  P3 ─────────── P4
               CLI app  slice        presentatie
```
**Mac nodig vanaf P2** (Xcode). Fase 2–4 en P1 kunnen zonder Mac (Swift-toolchain op Linux).

---

## Fase 1 — Definitief ontwerp ✅ (deze oplevering)
| Onderdeel | Inhoud |
|---|---|
| **Doel** | Eén samenhangende Expanded-visie met consistente termen, ID's en formules. |
| **Deliverables** | GAME_DESIGN v1.0 · CONTENT_CATALOG v1.0 (387 ID's) · BALANCING v1.0 · TECHNICAL_ARCHITECTURE v1.0 · DEVELOPMENT_ROADMAP v1.0 · DECISION_LOG v1.0 · TEST_STRATEGY v1.0 · `Tools/check_catalog_ids.py`, `combo_odds.py`, `round_ev.py` |
| **Systemen** | Geen code. |
| **Afhankelijkheden** | Onderzoek (R1–R25), CONTENT_AUDIT 1.0. |
| **Acceptatiecriteria** | Alle 18 contentcategorieën uitgewerkt · elke waarde A of B · geen ID verdwenen t.o.v. v0.3 · elke kruisverwijzing tussen documenten klopt · O-1/O-2 besloten, O-3 open. |
| **Tests** | `check_catalog_ids.py --compare` (0 duplicaten, 0 ontbrekend, 0 ongedefinieerd) · rekencontroles `round_ev.py`/`combo_odds.py` (status B). |
| **Gereed** | Jouw akkoord op het ontwerp. |

## Fase 2 — Technische fundamenten ✅
| Onderdeel | Inhoud |
|---|---|
| **Doel** | Een stevig, deterministisch fundament waarop alle content als data geladen en gevalideerd wordt. |
| **Deliverables** | Swift Package `CinderCore` (+ leeg `CinderExpansion`) · SeededRNG + streams · `ContentID`, contentschema per kind (TECH §4.2) · PackLoader + ContentDatabase · **ContentValidator** · `tags.json`, `deprecated.json` · `Ruleset` + profielen · `BalanceConfig` + `CapPolicy` (waarden uit BALANCING) · SaveEnvelope + SaveManager + migratieketen (v1) · core-pack met een eerste subset (Stage 1, Benen Steen, 3 vijanden) · CI-script. |
| **Systemen** | TECH §2, §3.1, §4, §8, §9 |
| **Afhankelijkheden** | Fase 1. |
| **Acceptatiecriteria** | Alle packs laden in alle drie de profielen · de validator vindt elke opzettelijk kapotte fixture · saves overleven round-trip, corruptie en de `.bak`-fallback · RNG is reproduceerbaar per stream. |
| **Tests** | UT-RNG-01..04 · CV-01..12 · SV-01..08 · UT-CFG-01..03 (TEST_STRATEGY). |
| **Gereed** | `swift test` groen op Linux en macOS; geen TODO in publieke API's; rapport met echte testuitvoer. |
| **Stand 2026-12-02** | Alle zeven stappen gebouwd ([docs/PHASE2_PLAN.md](docs/PHASE2_PLAN.md)). `Tools/ci.sh` groen op Linux: 69/69 tests, 0 validatiefouten in core/expanded/lab, 387 ID's. Extra getest: UT-JSON, UT-SHA, SV-12, INT-01..03, DT-05, DT-07. **macOS-run (2026-12-02):** `Tools/ci.sh` groen op je Mac (macOS 26, arm64, Xcode, Swift 6.4.2): build, 69/69 tests (68 CinderCore + 1 CinderExpansion, commit `3d232c2`), 0 validatiefouten, contenthashes identiek aan Linux. Bewust verschoven: CV-13 (Fase 4), SV-09..11 (Fase 4–5). 10 records `ready`, 377 `stub`. |

## Fase 3 — Dobbelsteensystemen ✅
| Onderdeel | Inhoud |
|---|---|
| **Doel** | Het hart van het spel: stenen, de Slagrij, de pipeline en de rites — volledig getest vóór er gevochten wordt. |
| **Deliverables** | `DieDefinition`/`FaceDefinition`/`DieInstance` · DiceRowManager (Slagrij 3→5, reserve 3, Padslots 2, slotkosten, D19) · **RollPipeline** (7 stappen) · **ComboDetector** (contexten combat/movement) · Slagrites (`combo.*`) · Crucible (gravure, herschikken, smelten) · Graveertekens · alle CORE-stenen in de core-pack · `RollTrace`. |
| **Systemen** | TECH §5.4, §7.2; GAME_DESIGN §5 |
| **Afhankelijkheden** | Fase 2 (content, RNG, BalanceConfig). |
| **Acceptatiecriteria** | De rite-verdeling van 3/4/5 standaardstenen ligt binnen ±0,5 procentpunt van `combo_odds.py` (10⁶ worpen) · alle randgevallen uit GAME_DESIGN §5.3/5.5 (Spiegel, Tweeling, 0-waarden, geen wrap-around, ★) · elke steen voldoet aan D22 (CV-09). |
| **Tests** | UT-DIE-01..12 · UT-PIPE-01..13 · UT-COMBO-01..09 · UT-BUD-01..02 · CV-15..16 · PT-01..03 (property) · SV-17 · DT-08 · INT-04. |
| **Gereed** | Tests groen; de rite-kansen zijn gemeten en gerapporteerd (status B → U voor BALANCING §5). |
| **Stand 2026-12-03** | Alle acht stappen gebouwd ([docs/PHASE3_PLAN.md](docs/PHASE3_PLAN.md), besluiten F3-1..F3-17 in DECISION_LOG §3.1). `Tools/ci.sh` groen op Linux: 147/147 tests (146 CinderCore + 1 CinderExpansion), 0 validatiefouten in core/expanded/lab, 387 ID's; ready: core 33, expanded/lab 71. De ComboDetector reproduceert `combo_odds.py` exact over alle 6ⁿ worpen (n = 1..5) → BALANCING §5 status **U**. **macOS-run (2026-12-03):** `Tools/ci.sh` groen op je Mac: 147/147 tests (146 CinderCore + 1 CinderExpansion), 0 validatiefouten, contenthashes identiek aan Linux, golden worpen DT-08 gelijk. **Fase 3 afgerond.** Bewust verschoven: alle slag- en gevechtseffecten (Fase 4), runcondities, Wegrite-ladingen, groei-triggers, Asgloed, Eenentwintig. |

## Fase 4 — Combat ✅  (P1 verschoven, GitHub-issue 15)
| Onderdeel | Inhoud |
|---|---|
| **Doel** | Dobbelslag volledig en uitlegbaar: elke slag reproduceerbaar en terug te rekenen naar BALANCING. |
| **Deliverables** | StatModifierStack · EffectResolver + gesloten vocabulaire (TECH §6) · **TriggerBudget** · CombatEngine (rondes, initiatief, Echo, beslispunten, sudden death als config) · **StrikeResolver** + `StrikeTrace` · vijandstenen · statussen (Schroei, Ketenvloek) · BossRules (fasen) · bazen van Stage 1 · **simulator-basis** (gevechten in batch). |
| **Systemen** | TECH §5.2, §5.3, §5.5, §6, §7.3 |
| **Afhankelijkheden** | Fase 3. |
| **Acceptatiecriteria** | Golden tests reproduceren elke formule van BALANCING §3 exact · de verwachte rondeschade uit de simulator wijkt ≤ 2% af van `round_ev.py` voor de scenario's van BALANCING §13 · alle plafonds en budgetten worden afgedwongen · elk OP-scenario (OP-01..10) is begrensd. |
| **Tests** | UT-STAT-01..06 · UT-STR-01..14 · UT-CMB-01..10 · UT-ENM-01..07 · UT-BOSS-01..06 · UT-BUD-03..06 · UT-EFF-xx · UT-LINT-01..02 · PT-06..10 · DT-02..03, DT-09..13 · SV-09..10, SV-18..24 · EX-01..02, EX-05..07, EX-09..10 · INT-05..06 · eerste SIM-02 (alleen gevechten). |
| **Plan** | [docs/PHASE4_PLAN.md](docs/PHASE4_PLAN.md) (stappen 0–10, incl. 2a) na de audit [docs/PHASE4_AUDIT.md](docs/PHASE4_AUDIT.md); besluiten F4-1..F4-37 in DECISION_LOG §3.2. |
| **Stand 2026-12-03** | Stap 0 (besluiten en documentatie) en stap 1 (schema en content-basis: CV-17/18, F4-38..46) gereed. **macOS-run stap 1 (2026-12-03):** `Tools/ci.sh` groen op je Mac: 157/157 tests, 0 validatiefouten, contenthashes identiek aan Linux (core `f125cb6c…`, expanded `b4865cf5…`, lab `9a0230af…`). **Stap 2** (savegame v2 en persistence: schema v2 met CombatState, migratie v1 → v2, P-1..P-3, `balanceHashChanged`; F4-47..48) gereed: `Tools/ci.sh` groen op Linux, 168/168 tests, 0 validatiefouten, 387 ID's; ready: core 62, expanded/lab 100. **macOS-run stap 2 (2026-12-03):** `Tools/ci.sh` groen op je Mac: 168/168 tests (167 CinderCore + 1 CinderExpansion), 0 validatiefouten, contenthashes identiek aan Linux (UT-JSON-05: canonieke getallen gelijk). **Stap 2a** (hervattingsframework: CombatSession, bewaarpunten, harnas, `cinder-tool simulate-combat`; DT-09..11 met een proefgevecht) gereed: `Tools/ci.sh` groen op Linux, 178/178 tests. **macOS-run stap 2a (2026-12-03):** `Tools/ci.sh` groen op je Mac: 178/178 tests (177 CinderCore + 1 CinderExpansion, DT-10 uitgevoerd, niet overgeslagen), 0 validatiefouten, contenthashes identiek aan Linux. **Stap 3** (StatModifierStack, StatBreakdown, grenzen via CapPolicy, lint; F4-49..52) gereed: `Tools/ci.sh` groen op Linux, 189/189 tests. **macOS-run stap 3 (2026-12-03):** `Tools/ci.sh` groen op je Mac: 189/189 tests (188 CinderCore + 1 CinderExpansion), 0 validatiefouten, contenthashes identiek aan Linux. **Stap 4** (EffectResolver, condities, resourcebudgetten; F4-53..57) gereed: `Tools/ci.sh` groen op Linux, 209/209 tests. **macOS-run stap 4 (2026-12-03):** `Tools/ci.sh` groen op je Mac: 209/209 tests (208 CinderCore + 1 CinderExpansion), 0 validatiefouten, contenthashes identiek aan Linux. **Stap 5** (StrikeResolver, StrikeTrace, StrikeEvaluator, `round_ev.py --rounding`; F4-58..60) gereed: `Tools/ci.sh` groen op Linux, 223/223 tests. **macOS-run stap 5 (2026-12-03):** `Tools/ci.sh` groen op je Mac: 223/223 tests (222 CinderCore + 1 CinderExpansion), 0 validatiefouten, contenthashes identiek aan Linux. **Stap 6** (EnemyFactory, ScalingTable zonder libm, StatusSystem; F4-61..63; `scaling.shadow`/`scaling.champion` in `balance.json`) gereed: `Tools/ci.sh` groen op Linux, 231/231 tests. **macOS-run stap 6 (2026-12-03):** `Tools/ci.sh` groen op je Mac: 231/231 tests (230 CinderCore + 1 CinderExpansion; UT-CFG-04: schaaltabel gelijk op beide platforms), 0 validatiefouten, contenthashes identiek aan Linux. **Stap 7** (CombatEngine en CombatEvent: rondes volgens GAME_DESIGN §6.1, initiatief, slagen om en om, Echo, counters, schilden, heal-plafond, drankje-beslispunt, sudden death, triggers; proefgevecht verwijderd; F4-64..68) gereed: `Tools/ci.sh` groen op Linux, 248/248 tests (UT-CMB-01..10, PT-07, PT-08, DT-09..11 met de echte regels). Aanvullende controle stap 7 (worp-triggers in twee fasen, één dood-afhandeling, geplande effecten verwerkt, `onLowHP` voorlopig volgens O-7, audit-invarianten A1–A8 met lokaliseerbare melding, ketenhervatting; ongedragen interpretaties in O-6): `Tools/ci.sh` groen op Linux, 259/259 tests. **macOS-run stap 7 (2026-12-03):** `Tools/ci.sh` groen op je Mac: 259/259 tests (258 CinderCore + 1 CinderExpansion), 0 validatiefouten, contenthashes identiek aan Linux (core `f125cb6c…`, expanded `b4865cf5…`, lab `9a0230af…`). **Stap 8** (BossRules en baasfasen, F4-69..73: overgang bij de volgende rondestart in volgorde, drempel inclusief, Tollenaar-drankje vóór de heal, immuniteit −1, `onBossStart`, audit A9; `rerollCost` voorbereid voor Fase 8) gereed: `Tools/ci.sh` groen op Linux, 277/277 tests (UT-BOSS-01..06 en extra baastests). **macOS-run stap 8 (2026-12-03):** `Tools/ci.sh` groen op je Mac: 277/277 tests (276 CinderCore + 1 CinderExpansion), 0 validatiefouten, contenthashes identiek aan Linux (core `f125cb6c…`, expanded `b4865cf5…`, lab `9a0230af…`). **Stap 9** (integratie: hervattingsharnas, inhoudelijke laadcontrole, opslaan na elke stap, statistieken en afsluiting, referentiefixture en golden bestanden, combinatiematrix INT-05 en exploittests, savegame v2 bevroren; F4-74..80; details per deelstap in [PHASE4_PLAN](docs/PHASE4_PLAN.md)) gereed: `Tools/ci.sh` groen op Linux, 346/346 tests. **macOS-run stap 9.5b (2026-12-03, `0424a85`):** `Tools/ci.sh` groen op je Mac: 346/346 tests (345 CinderCore + 1 CinderExpansion), 0 validatiefouten, contenthashes identiek aan Linux (core `f125cb6c…`, expanded `b4865cf5…`, lab `9a0230af…`); DT-12, DT-13 en INT-05 gelijk aan de committed golden bestanden. O-15 gesloten met (a). Daarna O-7 → F4-81 (`onLowHP` definitief, dubbele controle bij geneste schade verholpen) en O-6(a)–(d), (f) → F4-82..F4-86 met de volgorde van de rondestart (F4-66). **macOS-run `cff40cc` (2026-12-03):** `Tools/ci.sh` groen op je Mac: 356/356 tests (355 CinderCore + 1 CinderExpansion), 0 validatiefouten, contenthashes identiek aan Linux. **Stap 10** (simulator-basis, F4-87: `simulate-batch`, SIM-02, SIM-04 voorlopig, `sim_compare.py`): Linux 360/360; meetrapport `reports/sim-2026-12-03-5a587fb/` (rondeschade 7/7 binnen ±2 %, G5 gehaald, G3 deels, G4 niet gehaald; SIM-04 voorlopig, O-3 open tot Fase 5). **macOS-run `46b2dce` (2026-12-03):** `Tools/ci.sh` groen op je Mac: 360/360 tests (359 CinderCore + 1 CinderExpansion), 0 validatiefouten, contenthashes identiek aan Linux (core `f125cb6c…`, expanded `b4865cf5…`, lab `9a0230af…`). Nulmeting goedgekeurd (stap 10 afgerond); O-16 (G4, baasgevecht) en O-17 (G3, Asgeest) geopend als balansvragen, eerst onderzoek. Volgende: DECISION_LOG-audit en voorbereiding Fase 5 (Fase 5 zelf nog niet gestart). |
| **Gereed** | Tests groen; rapport met de gemeten rondeschade en het aantal rondes (BALANCING §13 van B → U/S, voor zover gemeten). |
| **Afgerond 2026-12-04** | Na stap 10: DECISION_LOG-audit verwerkt (v1.28, DL-01..DL-13); O-16-factoronderzoek (BALANCING §13.2, voorlopig besluit (c): baasbalans na Fase 5); F4-38..F4-46 aanvaard (issue 21 groep A); F4-88 `onKill` van een steen alleen bij de eigen slag (issue 9); F4-89 Laatste Wake bij alle dodelijke schade behalve statusschade (issue 8); F4-90 BalanceConfig-varianten via `with` (issue 23); voorbereiding Fase 5 (F5-01..F5-06). **Eindstand `ddd4e25`:** `Tools/ci.sh` groen op Linux, 367/367 tests; macOS groen voor alle gepushte commits t/m `ddd4e25` met dezelfde aantallen en identieke contenthashes (gemeld door de gebruiker op 2026-12-04). Later aanvaard: F4-47..F4-68 (issue 21 groepen B t/m G, DECISION_LOG v1.42). Open balansvragen O-3, O-16 en O-17 (issues 7, 18, 19) worden met echte runs in Fase 5 beslist. P1 (debug-CLI) is niet gebouwd en staat als issue 15 buiten de scope van Fase 5, tenzij anders besloten. |
| **P1 — Debug-CLI** | Een tekstinterface (`swift run cinder-cli`) om gevechten en later runs te spelen; toont traces. Geen Mac nodig. |

## Fase 5 — Bord en runstructuur 🟨 in uitvoering  (+ P2, P3 = vertical slice)
| Onderdeel | Inhoud |
|---|---|
| **Doel** | Een volledige run (`core`-profiel) van start tot afrekening. |
| **Deliverables** | BoardGenerator (gewogen vakjes, 50% verversing) · MovementResolver (passeren/landen, Poort) · TileResolver + alle CORE-vakjes (CATALOG §2) · events (keuzegraaf) · Smous, Nachtmarkt, gravure-dienst · minigames (Eenentwintig, Bouwveld, Fortuinrad) · resources (goud, drankjes, bakens, schaduwen) · RewardGenerator · **RunManager** + `legalActions()` · RunScore, RunStatistics · Stage 1–3 content (core). |
| **Systemen** | TECH §5.1, §7.1; GAME_DESIGN §3, §4, §8–§10 |
| **Afhankelijkheden** | Fase 4. |
| **Acceptatiecriteria** | 10.000 willekeurige runs (bot `random`) eindigen zonder crash en zonder illegale state · elke actie uit `legalActions()` slaagt · opslaan + laden na elke actie geeft een identiek vervolg · de goud-budgetten worden niet overschreden. |
| **Tests** | UT-BRD-01..08 · UT-RUN-01..08 · UT-ENC-01..08 · PT-04..06 · SV-09..12 · DT-04..06 · SIM-02 (volledige runs). |
| **Gereed** | Tests groen + de vertical slice is speelbaar op de Mac (P3). |
| **P2 — App-skelet** (Mac) | Xcode-project, GameSession, EventPlayer, Gevechtsscherm + Slagrij-editor (functioneel). **Plan:** [docs/P2_PLAN.md](docs/P2_PLAN.md) (F5-107: stappen P2-1..P2-7; sessielogica in het target `CinderSession`; `moveDie` als engine-substap P2-6a; NL en EN). Gestart 2026-12-10 met P2-1 (documentatie); P2-2 (`CinderSession`, F5-108) afgerond bij `b5d92b9` (700/700 op Linux en macOS); P2-3 (app-schil, F5-109): `SessionSetup` (`e6d1b48`), Xcode-project (`fb0d8f1`), app-schil (`c0b2d66`) afgerond: 711/711 op Linux en macOS, `xcodebuild` zonder compilerwaarschuwingen, UX-07 afgevinkt. |
| **P3 — Vertical slice** (Mac) | Hoofdmenu → Nieuwe Run → bord → gevechten → baas → Runoverzicht, voor Stage 1 in `core`. **Eerste speeltest: PLAY-01** (V-06). |
| **Plan** | [docs/PHASE5_PLAN.md](docs/PHASE5_PLAN.md) (stappen 5.1–5.11); besluiten F5-01..F5-52 in DECISION_LOG §3.3. |
| **Stand 2026-12-07** | **Stap 5.1** (BoardGenerator en MovementResolver, F5-13; `5d95512`) afgerond: 376/376 tests groen op Linux en macOS. **Stap 5.2** (RunManager, `legalActions()`, savegame v3, het bewaarde v2-origineel; F5-14..F5-17; `980daab`) afgerond: 397/397 tests groen op Linux en macOS. **Stap 5.3** (Poort, Stille Weg, Zegenschrijn, Bloedpad, Smeltkroes; gevechten via de RunManager; F5-18..F5-26; `49be5b9`) afgerond: 412/412 tests (411 CinderCore + 1 CinderExpansion) groen op Linux en macOS; de macOS-run gebeurde met `Tools/ci_fast.sh` bij `8527454`. Bij elke build waren de macOS-resultaten gelijk aan die van Linux (zelfde aantallen, 0 validatiefouten, identieke contenthashes). Huidige contenthashes: core `47ebd1837755d16e…`, expanded `651abe61567e63fa…`, lab `fc9becfd9551b8d7…`. **CI:** `Tools/ci_fast.sh` is sinds F5-27 de standaard-CI (412 tests in ~45 s op Linux, 44 s op de Mac); de oude referentie `Tools/ci.sh` is uitgefaseerd en verwijderd (F5-28, issue 26; `5ee57c6`, groen op Linux 412/412). F5-29 (issue 24): DT-10 gebruikt de `cinder-tool` uit de build van de tests; de CI bouwt geen aparte debug-`cinder-tool` meer (Linux warm 29 s). F5-30 (issue 25): `SaveV2FreezeTests` controleert alleen zijn eigen tijdelijke map. **macOS-run `eefb8b3` (gemeld 2026-12-07):** `Tools/ci_fast.sh` groen op je Mac: 412/412 tests (411 CinderCore + 1 CinderExpansion; DT-10 uitgevoerd en geslaagd met de `cinder-tool` uit `.build/out/Products/Release`), 0 validatiefouten, contenthashes identiek aan Linux; daarmee zijn ook `5ee57c6` (F5-28) en `7d754dc` (F5-29) op macOS gecontroleerd. Volgende: stap 5.4 (beloningen en drops): voorbereiding loopt, F5-31..F5-50 besloten (2026-12-07), 5.4-1 gereed, 5.4-2 gereed en goedgekeurd (F5-51; macOS groen bij `47f7d37`, contenthashes core `a1a022fb…`, expanded `ed8aa5cf…`, lab `25bfdc67…`), 5.4-3 gereed en goedgekeurd (F5-52), 5.4-4 gereed en goedgekeurd (F5-53), 5.4-5 gereed (F5-54; macOS groen bij `f6d0dbf`) met aanvulling F5-55 (macOS groen bij `f37d21b`, 452/452); 5.4-6 gereed en goedgekeurd (F5-56, F5-57; macOS groen bij `005885c`, 466/466); 5.4-7 (integratie, regressie en documentatie, F5-58) gereed; macOS groen bij `d818b96` (473/473, identieke contenthashes). **Stap 5.4 definitief goedgekeurd** (2026-12-07). **Stap 5.5** (Smous, Nachtmarkt, gravure-dienst): plan op hoofdlijnen akkoord, besluiten W1–W17 en de technische voorwaarden vastgelegd (F5-59..F5-67, PHASE5_PLAN §5.5); 5.5-1 (prijsregels, F5-68) goedgekeurd; 5.5-2 (stream-parameter, F5-69) goedgekeurd; 5.5-3 (ShopGenerator, F5-70) goedgekeurd; 5.5-4 (savegame: fase `shop` en `pendingShop`, F5-71) en 5.5-4a (issue #28, F5-72) gereed: 511/511 op Linux en macOS (`4d86305`, identieke contenthashes); issue #28 gesloten; 5.5-4b (issue #35, F5-73) gereed en goedgekeurd: 517/517 op Linux en macOS (`f6c2ad5`), #35 gesloten; 5.5-4c (issue #36, F5-74: `floor > floorsPerStage` incompatibel bij het laden) gereed: 524/524 op Linux en macOS (`d2864f5`), #36 gesloten; substap 5.5-4 afgerond; 5.5-5 (Smous en Nachtmarkt ready, F5-75) gereed en goedgekeurd: 526/526 op Linux en macOS (`2df623c`), nieuwe contenthashes identiek.; 5.5-6 (landen opent de winkel, winkelacties, F5-76) afgerond: 546/546 op Linux en macOS (`e1b5c36`); issue #27 opgelost bij `a00a610` (Linux en macOS groen); 5.5-7 (INT-SHOP-01..05, F5-77) gereed; **stap 5.5 definitief afgerond**: 551/551 op Linux en macOS (`75266f5`, identieke contenthashes). **Stap 5.6** (events) voorbereid (F5-78..F5-87; docs `e3769f1` op Linux en macOS groen); 5.6-1 (`EventCycle`, F5-88) gereed: 567/567 op Linux en macOS (`eb1a158`); 5.6-2 (`EventRules`, F5-89; issue #43 → F5-90, gesloten) gereed: 596/596 op Linux en macOS (`6b6e6d2`); 5.6-3 (savegame voor events, F5-91) gereed op Linux: 609/609. |

## Fase 6 — Content en builds 🟨 in uitvoering  (F6-1..F6-9; meting per item door de gebruiker)
| Onderdeel | Inhoud |
|---|---|
| **Doel** | Alle CORE-buildlagen, zodat de 13 archetypen (GAME_DESIGN §7.1) speelbaar zijn. |
| **Deliverables** | Zegeningen · relics (in-run effecten) · sub-uitrusting (bases, uniques, affixen, sets, vervloekt) · gezellen + vaardigheden · alle speciale CORE-stenen · synergieën (tags, conditionele mults). |
| **Systemen** | EffectResolver, RewardGenerator, StatModifierStack |
| **Afhankelijkheden** | Fase 5. |
| **Acceptatiecriteria** | Alle CORE-ID's uit de catalogus zitten in de packs en valideren · elk item heeft een golden test van zijn effect · geen item verandert de winstkans met > +15 procentpunt (eerste meting) · elk archetype is met de bot haalbaar. |
| **Tests** | CV-* op alle packs · UT-EFF-xx (één per effecttype) · EX-01..10 opnieuw · SIM-03, SIM-07 (eerste meting). |
| **Gereed** | CORE-content compleet; simulatierapport per archetype. |

## Fase 7 — Meta-progressie ⬜
| Onderdeel | Inhoud |
|---|---|
| **Doel** | Langetermijnvoortgang met een harde run/meta-scheiding. |
| **Deliverables** | Settlement (afrekening) · Training (5 × 20) · Smidse + Erfstenen (3 slots, erfgravures) · Taxateur (relics ☆1–3) · gezelniveaus · ontgrendelingen · Zuivere Run · Archief-schermen (P-spoor). |
| **Systemen** | TECH §7.4; GAME_DESIGN §11; BALANCING §9 |
| **Afhankelijkheden** | Fase 6 (relics en gezellen bestaan). |
| **Acceptatiecriteria** | Alleen Settlement muteert het profiel · de kosten en plafonds kloppen met BALANCING §9.3 · een corrupte run raakt het profiel niet · meta op het maximum ≈ +45% kracht (gemeten). |
| **Tests** | UT-PROG-01..08 · SV-13..16 · SIM-08. |
| **Gereed** | **CORE compleet.** Een CORE-baseline (seeds + uitkomsten) wordt bevroren als regressietest REG-01. |

## Fase 8 — Expanded-systemen ⬜
| Onderdeel | Inhoud |
|---|---|
| **Doel** | Het `expanded`-profiel: meer dobbelsteencontrole, variatie en uitdaging, zonder de CORE-regels te wijzigen. |
| **Deliverables** | X1 Padstenen · X2 Asgloed · X3 Wegrites · X4 Voortekensteen · diceControl · X5 elementen + statussen · X6 extra content (stenen, zegeningen, gear, events, vijanden, gezellen) · X7 resonantie · upgrades (Tekens, `upgrade.sixth_finger`) · Stage 4 (Asroos-tuin) · elites + affixen · baasvarianten · extra vakjes en events. |
| **Systemen** | CinderExpansion (TECH §3.2), alle `requires`-flags |
| **Afhankelijkheden** | Fase 7 (REG-01 bestaat). |
| **Acceptatiecriteria** | REG-01 blijft groen in `core` · elke flag is apart aan/uit te zetten · fallbacks werken · Asgloed-, lading- en resonantie-budgetten worden afgedwongen. |
| **Tests** | UT-EXP-xx per module · REG-01, REG-02 · EX-* uitgebreid · SIM-06, SIM-07. |
| **Gereed** | `expanded` is volledig speelbaar in de app; simulatierapport. |

## Fase 9 — Langetermijnprogressie ⬜  (+ P4)
| Onderdeel | Inhoud |
|---|---|
| **Doel** | Herspeelbaarheid voor lange tijd. |
| **Deliverables** | Asniveaus 0–10 · 30 prestaties · Codex + lore · dagelijkse seed (D34) · modifiers/uitdagingen · startopties · aanvullende buildopties (ontgrendelbare stenen en relics). |
| **Systemen** | CinderExpansion/Challenges, LongTerm; ProfileState |
| **Afhankelijkheden** | Fase 8. |
| **Acceptatiecriteria** | De dagelijkse seed is per datum identiek · elke prestatie is haalbaar (bot of scripted) · Asniveaus zijn cumulatief en correct. |
| **Tests** | UT-LT-01..08 · DT-07 · SIM-01, SIM-08 per Asniveau. |
| **Gereed** | Alle 18 contentcategorieën zitten in het spel. |
| **P4 — Presentatie** (Mac) | Dark-fantasy-identiteit: gloeiende stenen, animaties, deeltjes, audio, EN/NL-teksten, toegankelijkheid. |

## Fase 10 — Balans en releasevoorbereiding ⬜
| Onderdeel | Inhoud |
|---|---|
| **Doel** | Een release die stabiel en gebalanceerd is, met bewijs. |
| **Deliverables** | Volledige simulator (alle bots, rapporten) · balansanalyses en bijgestelde BALANCING (A/B → S) · exploittests · eindvalidatie van content · save-tests over alle schemaversies · UX-tests (XCUITest) · progressievalidatie · performance · README, CREDITS · evaluatie van E1–E8. |
| **Systemen** | Simulator, alle tests |
| **Afhankelijkheden** | Fase 9. |
| **Acceptatiecriteria** | Doelen G1–G10 (BALANCING §1) gehaald of bewust aangepast (met changelog) · O-3 besloten · geen open 🔴/🟠-bugs · 120 fps op het bord, < 2 s opstarten · offline geverifieerd (geen netwerk-entitlement). |
| **Tests** | Alle suites uit TEST_STRATEGY, inclusief SIM-01..08, PLAY-01..03, UX-01..06, PF-01..05. |
| **Gereed** | Releasekandidaat; alle waarden met minimaal status S of een gedocumenteerde reden. |

---

## Risico's
| Risico | Maatregel |
|---|---|
| Dobbelslag voelt te passief | beslispunten, Asgloed, duidelijke presentatie; vroege speltest (P3, PLAY-01); E1 als terugvaloptie |
| Balans rust op aannames | simulator-basis al in Fase 4; status per waarde; geen getal is "gevalideerd" zonder rapport |
| Geen Mac in de cloudsessie | Fase 2–4 en P1 draaien op Linux (Swift 6.0.3 aanwezig); macOS-run van de CI (sinds F5-27 `Tools/ci_fast.sh`) op je Mac; vanaf P2 je Mac koppelen of lokaal bouwen |
| Scope-groei | Expanded pas na REG-01 (Fase 7); nieuwe mechanieken alleen via DECISION_LOG (D38) |
| Bestanden niet bewaard | alles staat in de GitHub-repository `Cinderdice` |

## Volgende stap
Fase 5 — Bord en runstructuur, stap 5.5 (Smous, Nachtmarkt en de gravure-dienst) volgens [docs/PHASE5_PLAN.md](docs/PHASE5_PLAN.md), plan en besluiten vastgelegd (F5-59..F5-67); 5.5-1 goedgekeurd (F5-68); 5.5-2 goedgekeurd (F5-69); 5.5-3 goedgekeurd (F5-70); 5.5-4 gereed (F5-71); 5.5-4a gereed (F5-72, #28 gesloten), beide groen op Linux en macOS; 5.5-4b goedgekeurd (F5-73, #35 gesloten); 5.5-4c goedgekeurd (F5-74, #36 gesloten), 5.5-4 afgerond; 5.5-5 goedgekeurd (F5-75, Linux en macOS); 5.5-6 afgerond (F5-76: landen opent de winkel, winkelacties; Linux en macOS groen; issue #27 opgelost); 5.5-7 (integratie, regressie en documentatie, F5-77) gereed; **stap 5.5 definitief afgerond** (Linux en macOS groen bij `75266f5`). Stap 5.6 (events) voorbereid (F5-78..F5-87); 5.6-1 (`EventCycle`, F5-88) gereed (Linux en macOS groen bij `eb1a158`); 5.6-2 (`EventRules`, F5-89, F5-90) gereed (Linux en macOS groen bij `6b6e6d2`; issue #43 gesloten); 5.6-3 (savegame voor events, F5-91) gereed (Linux en macOS groen bij `9f9296c`); voorstel 5.6-4 beoordeeld (F5-92, issue #44 geopend); 5.6-4 (eventcontent, `scaling.thief`, CV-20; F5-93, issue #45) gereed (Linux en macOS groen bij `db37ccb`; issue #45 gesloten); issue #44, eerste stap (zes NL- en twee EN-teksten zonder ontwerpnotatie, F5-94) gereed (Linux en macOS groen bij `c35d15a`; #44 blijft open); 5.6-5 (events spelen: landen, selectie, eventacties, vervolg, vloek schrijven en aftellen; F5-95) afgerond (Linux en macOS groen bij `9e27c8a`, 632/632); 5.6-6 (Dief-gevecht, vloekeffect; F5-96) afgerond (Linux en macOS groen bij `eb981c8`, 639/639); 5.6-7 (INT-EVT-04/05, DT-05 voor events en documentatie; F5-97) afgerond (Linux en macOS groen bij `819eaca`, 642/642); stap 5.6 afgerond; 5.7 pas na je afzonderlijke toestemming. **Stand 2026-12-12:** 5.7 en 5.8 (duel) gereed; P2 met bord en arena; **stap 5.9** (baasovergang, einde van de run, afrekening, RunScore, opgeven, v2-kopie; F5-124) gebouwd, tests door de gebruiker. **Stap 5.11** (bot `random`, `simulate-runs`, CI-steekproef; F5-125) gebouwd; tijdmeting en release-run door de gebruiker. **Stap 5.8 rest** (Schaduw Groeit, DT-12 met het schaduwgevecht; F5-126) gebouwd, golden-bestanden opnieuw gemaakt met toestemming. **Stap 5.10** (content Stage 2–3: acht vijanden, twee stages, negen zegeningen; DT-12 met Stage 2 en 3; SIM-RUN-05; F5-127) gebouwd, golden-bestanden opnieuw gemaakt met toestemming. Daarmee zijn alle stappen van Fase 5 gebouwd; open blijven de tests en de tijdmeting door de gebruiker, de release-run van 10.000 runs, EX-03 en het Zevenster/Raaf-deel van EX-04 (content en bewegingstriggers nog stub) en de balansvragen O-3, O-16 en O-17. **Stand 2026-12-13:** release-run gedraaid (F5-133); O-17 en O-3 besloten (F5-134, F5-135); **bord- en runtriggers** (issue #54, F5-136) gebouwd: vijf zegeningen en twee talismannen ready, EX-03 en EX-04 volledig in de suite; de padeffecten van stenen volgen met issue #58. Bot `greedy` en een G4-meting met echte builds (F5-137, #18): 6,2 % runwinst, baas 3,2 rondes en 22 % winst; O-16 blijft open. Open: de tests door de gebruiker, macOS-CI (#56) en het besluit over O-16.
