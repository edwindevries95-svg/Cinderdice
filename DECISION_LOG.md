# CINDERDICE — Decision Log v1.5

Datum: 2026-12-03 (v1.1: O-4 en O-5 besloten; v1.2: T9–T11 uit Fase 2; v1.3: F3-1..F3-17 en T12–T13 uit Fase 3; v1.4: F4-1..F4-37 voor Fase 4; v1.5: F4-38..F4-46, schema uit Fase 4-stap 1; v1.6: F4-47..F4-48, savegame v2 uit Fase 4-stap 2; v1.7: F4-49..F4-52, StatModifierStack uit Fase 4-stap 3; v1.8: F4-53..F4-57, EffectResolver uit Fase 4-stap 4; v1.9: F4-58..F4-60, StrikeResolver uit Fase 4-stap 5; v1.10: F4-61..F4-63, EnemyFactory en statussen uit Fase 4-stap 6; v1.11: F4-64..F4-68, CombatEngine uit Fase 4-stap 7; v1.12: F4-64..F4-68 herzien met bronnen, O-6 en O-7; v1.13: F4-69..F4-73, BossRules uit Fase 4-stap 8; v1.14: F4-74, inhoudelijke laadcontrole uit Fase 4-stap 9.2; v1.15: F4-75, opslaan na elke stap uit Fase 4-stap 9.3; v1.16: F4-76 en O-14, statistieken en afsluiting uit Fase 4-stap 9.4; v1.17: F4-76 bevestigd, O-14 gesloten → F4-77; v1.18: F4-78 en O-15, referentiefixture en golden bestanden uit Fase 4-stap 9.5a; v1.19: F4-79, combinatiematrix INT-05 en exploittests uit Fase 4-stap 9.5; v1.20: voorlopig balansbesluit O-3). Dit is de **enige bron** voor ontwerpbesluiten, aannames en open beslissingen.
Andere documenten verwijzen hiernaar met het nummer (Dxx, Axx, Oxx, Txx, Vxx).

Gerelateerd: [GAME_DESIGN](GAME_DESIGN.md) · [CONTENT_CATALOG](CONTENT_CATALOG.md) ·
[BALANCING](BALANCING.md) · [TECHNICAL_ARCHITECTURE](TECHNICAL_ARCHITECTURE.md) ·
[DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) · [TEST_STRATEGY](TEST_STRATEGY.md) ·
[CONTENT_AUDIT](CONTENT_AUDIT.md) (historisch, v1.0)

**Vijf soorten vermeldingen** (zoals gevraagd):
| Soort | Prefix | Betekenis |
|---|---|---|
| Vaststaand ontwerpbesluit | **D** | Geldt; alleen te wijzigen met een nieuw besluit dat het vorige expliciet vervangt |
| Aanname | **A** | Werkhypothese; geldt tot een test of besluit iets anders bepaalt |
| Open beslissing | **O** | Wacht op de product owner (jij) |
| Technische aanbeveling | **T** | Technische keuze; kan door de lead developer worden herzien met motivatie |
| Pas door testen vast te stellen | **V** | Validatievraag; gekoppeld aan een test in TEST_STRATEGY |

---

## 1. Integrale analyse (v0.3 → v1.0)

### 1.1 Wat definitief behouden blijft
- Het **Heroll-fundament**: een rond bord, 2 Padstenen (som = stappen), Heroll-vakjestypen, verdiepingen
  met oplopende moeilijkheid, een baas na de laatste verdieping, automatische gevechten, de
  Heroll-statistieken, sub-uitrusting (4 slots), zegeningen, relics (meta, 4 types), gezellen,
  stat-training, de winkel elke 3 verdiepingen en de Nachtmarkt zonder reroll.
- Alle content en content-ID's uit v0.3 (213 concrete ID's). **Geen ID gemigreerd.**
- De architectuurprincipes: CinderCore zonder UI, deterministische RNG-streams, data-gedreven content,
  een event-gedreven presentatie, een versieerd opslagformaat (JSON + envelope), een extension-mechanisme.
- Alle maatregelen uit de audit (OP-01 t/m OP-10, plafonds, budgets, recursiediepte 1).

### 1.2 Wat door de audit is gewijzigd (bevestigd als besluit)
Dobbelslag in CORE (D10), Slagrites in CORE met één ComboDetector (D11), Slagrij, reserve, Smeltkroes en
gravure in CORE (D12), Erfstenen in plaats van permanente uitrusting (D13), platte Defense per slag en
Speed → Echo (D14), `relic.void_eye` naar EXPANSION, tijdgebaseerd gevecht naar EXPERIMENTAL (E8),
stabiele ID's voor alle content.
**Gecontroleerd tegen de documentinhoud (v0.3):** alle zes blokkerende punten (GI-01/02/03, DR-01, CB-01,
TC-01) zijn daadwerkelijk in de documenten verwerkt. **Restpunten** die de audit niet volledig had
opgelost, staan in 1.5 (inconsistenties) en worden hieronder besloten.

### 1.3 Wat de Expanded-keuze toevoegt
- Eén productvisie: de releaseversie bevat CORE én EXPANSION (D16). CORE/EXPANSION/EXPERIMENTAL is een
  **ontwikkel- en stabiliteitsindeling**, geen productindeling.
- Volledig uitgewerkte EXPANSION-content in plaats van placeholders: extra dobbelstenen (7 nieuw),
  zegeningen (12 nieuw), relics (16 nieuw), vijanden (10), Stage 4 met baas en variant, sets en vervloekte
  items, events (10), prestaties (30), lore (10), startopties (6), modifiers (3 nieuw), dagelijkse seed.
- Ruleset-**profielen** `core` en `expanded` (D16). De max van 6 Slagslots en het multiplierplafond ×8
  gelden in het releaseprofiel `expanded`.

### 1.4 Wat nog ontbrak (en nu is toegevoegd)
| # | Ontbrekend in v0.3 | Opgelost in v1.0 |
|---|---|---|
| M-01 | Geen manier om in een run van 3 naar 5 Slagslots te groeien (alleen via één relic) | **Slagrij-groei** op verdieping 4 en 8 (D19) |
| M-02 | Runscore-formule verdwenen in v0.3 | Hersteld (GAME_DESIGN §9.3) |
| M-03 | Statistiekenlijst verdwenen in v0.3 | Hersteld (GAME_DESIGN §9.4) |
| M-04 | "Stat-stap" (Tweelingmunt) ongedefinieerd | Tabel in BALANCING §4.4 |
| M-05 | Bazen zonder Def/Evasion/Speed/crit | Volledige statregels (CATALOG §4) |
| M-06 | Bakens: goudwaarde, levensduur en maximum ontbraken | D30 |
| M-07 | `unlock: milestone` zonder verwijzing | Mijlpalen = prestatie-ID's (D27) |
| M-08 | Tekens (upgrades) zonder bron | D24 |
| M-09 | "+1 gravure"-beloningen zonder resource | **Graveertekens** (D23) |
| M-10 | Vijand-natuurlijke-crit niet gedefinieerd | D20 |
| M-11 | Echo/Counter: natuurlijke crit en triggers onduidelijk | D29 |
| M-12 | Heal-plafond: welke heals tellen mee? | D28 |
| M-13 | Resonantie (X7) zonder regels | D33 + BALANCING §10 |
| M-14 | Dagelijkse seed zonder regels | D34 |
| M-15 | Geen presentatie-/UI-spoor in de door jou voorgestelde fasering | D32 (parallel P-spoor) |
| M-16 | Codex en prestaties zonder content | CATALOG §16–17 |
| M-17 | Vijanddobbelstenen als inline-data in plaats van content | `die.enemy.*` (D25) |

### 1.5 Tegenstrijdigheden en ontwerpfouten die in v1.0 zijn opgelost
| # | Tegenstrijdigheid | Besluit |
|---|---|---|
| C-01 | Gezegende Steen en Kroonsteen hadden dezelfde vlakwaarden als Benen Steen plus een bonus → **strikt beter**, in strijd met "voor- én nadelen" | D22: lagere waarden |
| C-02 | Sintel-, Vorst- en Stormsteen idem | D22 |
| C-03 | Zielensteen: start gelijk aan Benen en groeit → strikt beter | D22: vlakken 0–5 |
| C-04 | `relic.chain_link` (+1 slot permanent) is altijd de beste Talisman → dominante keuze | D19: wordt "begin met de groei van verdieping 4" |
| C-05 | Board max 4 schaduwen vs bonus tot 5 schaduwen | D30 + CATALOG: board max 4, event kan er 1 extra toevoegen (totaal 5) |
| C-06 | v0.3-regel "CORE ×6, EXP ×8" in één product | D16: het profiel bepaalt het plafond; release = `expanded` (×8) |
| C-07 | Opdracht noemt "Relics" onder run-progressie, ontwerp heeft relics als meta-items (Heroll-wiki) | **O-4** (open), met een aanbeveling |
| C-08 | D15 (baas ×6 HP) klopt niet meer na M-01 (meer slots → meer schade) | D21: baas ×8 HP |
| C-09 | Asgloed was een "bewuste afwijking van Heroll" (R24), en is in de Expanded-release standaard aan | D31: geaccepteerd en gedocumenteerd |
| C-10 | `D1` noemde uitbreidingen "schakelbaar voor de speler" | D16: flags zijn technisch (ontwikkeling/test); speleropties zijn beperkt (D16) |

---

## 2. Vaststaande ontwerpbesluiten (D)

| # | Besluit | Reden | Bron | Status |
|---|---|---|---|---|
| D1 | Heroll is het fundament; Cinderdice-systemen zijn technisch gescheiden (aparte modules, flags). *Verfijnd door D16: flags zijn geen spelersmodi.* | Richtlijn | v0.2 | geldt (verfijnd) |
| D2 | ~~Gevechten in CORE puur op statistieken~~ | — | v0.2 | **vervangen door D10** |
| D3 | Geen rerolls in het CORE-profiel (Heroll R24). Rerolls via Asgloed (X2) | Trouw + RNG-kritiek | v0.2 | geldt; zie D31 |
| D4 | ~~Combinaties alleen via Worprites~~ | — | v0.2 | **vervangen door D11** |
| D5 | Relics zijn meta-items (4 types: Kroon, Zegel, Kelk, Talisman), verkregen via de Taxateur (kies 1 uit 3); duplicaat → ☆ | Heroll-wiki; geen loot-box | v0.2 | geldt; bevestigd en aangescherpt door D39 |
| D6 | Stat-training (Heroll) met plafonds; optie Zuivere Run | Trouw + strategie | v0.2 | geldt |
| D7 | Zegeningen: kies 1 uit 3 (Ruleset `blessingChoiceCount`) | Diepte | v0.2 | geldt |
| D8 | Opslag: JSON + Codable + envelope; geen SwiftData | Migraties, testbaarheid | v0.2 | geldt |
| D9 | → zie D17 | | v0.2 | gesloten |
| **D10** | **Dobbelslag** is het CORE-gevechtsmodel: automatische rondes, elke Slagsteen = een slag, schade = ATK × waarde ÷ 3,5 | Dobbelstenen centraal | audit GI-01; **bevestigd O-2** | geldt |
| **D11** | **Slagrites** in CORE; één ComboDetector met contexten (`combat`, `movement`); Wegrites = EXPANSION | Audit GI-02/04 | audit | geldt |
| **D12** | Slagrij (start 3, max 5 / 6) + reserve (max 3), Smeltkroes, gravure en dobbelsteenprogressie in CORE | Audit GI-03 | audit | geldt |
| D13 | Smidse smeedt **Erfstenen**; permanente meta-uitrusting → EXPERIMENTAL (E7) | Overlap met training | audit CC-27 | geldt |
| D14 | Platte Defense per slag (25%-bodem); ATK Speed = initiatief + Echo-accumulator; centrale plafonds (CapPolicy) en budgets (TriggerBudget) | Audit CB-02/04, OP-* | audit | geldt |
| D15 | ~~Baas ×6 HP / ×1,2 ATK~~ | — | audit | **vervangen door D21** |
| **D16** | **Expanded is de productvisie.** Release = Ruleset-profiel `expanded` (alle EXPANSION-systemen aan). Profiel `core` bestaat als ontwikkel- en regressiebaseline. CORE/EXPANSION/EXPERIMENTAL = **implementatievolgorde en stabiliteitsniveau**, niet "na release". Speleropties zijn beperkt tot: Zuivere Run, Asniveau, dagelijkse seed, snelheid en presentatie-instellingen. EXPERIMENTAL is alleen zichtbaar in een debugbuild. | Keuze Expanded (jouw opdracht §1, §6) | v1.0 | geldt |
| **D17** | Talen: **Engels en Nederlands** (String Catalog), vanaf de eerste UI | **O-1 beslist** | v1.0 | geldt |
| **D18** | Dobbelslag in CORE is **definitief** | **O-2 beslist** | v1.0 | geldt |
| **D19** | **Slagrij-groei:** iedere run start met 3 Slagslots, +1 bij het bereiken van verdieping 4 en +1 bij verdieping 8 (CORE-max 5). `relic.chain_link` laat de eerste groei direct bij de start ingaan (start 4, max blijft 5). Een 6e slot alleen via `upgrade.sixth_finger` (EXPANSION). | M-01, C-04: de combinatietabel voor 4–5 stenen moet ook zonder relic bereikbaar zijn; de relic mag niet dominant zijn | v1.0 | geldt |
| **D20** | **Natuurlijk maximum = crit voor alle strijders** (ook vijanden). Vijanden hebben standaard Crit Rate 0% en Crit DMG ×1,5 | Symmetrie, leesbaarheid (M-10) | v1.0 | geldt |
| **D21** | Baas: HP = gemiddelde vijand-HP(f10) × **8**, ATK × 1,2 (+ schaduwbonus) | Herberekend na D19 (BALANCING §13) | v1.0 | geldt; **V-03** |
| **D22** | **Elke dobbelsteen heeft een voordeel én een nadeel.** Vlakwaarden aangepast (ID's ongewijzigd): `die.blessed`, `die.crown`, `die.ember`, `die.frost`, `die.storm`, `die.soul` | C-01/02/03 | v1.0 | geldt |
| **D23** | Nieuwe run-resource **Graveertekens** (max 3): een gratis gravure, op elk moment buiten een gevecht te gebruiken | M-09: vervangt de ad-hoc "+1 gravure"-beloningen; geen extra modale keuzes op het bord | v1.0 | geldt |
| **D24** | Tekens (`upgrade.*`) komen uit: de Smeltkroes (EXPANSION-optie "Teken": kies 1 uit 3), baasbeloningen (kies 1 uit 3) en duelreeks 2 | M-08 | v1.0 | geldt |
| **D25** | Vijand- en systeemdobbelstenen zijn content (`die.enemy.*`, `die.system.*`), met dezelfde pipeline | M-17: één taxonomie | v1.0 | geldt |
| **D26** | "Erfsteen" is een **herkomst** (`origin: heirloom`) van een Slagsteen, geen dobbelsteentype | Eén taxonomie | v1.0 | geldt |
| **D27** | `unlock: milestone(x)` verwijst altijd naar een prestatie-ID (`ach.*`) | M-07 | v1.0 | geldt |
| **D28** | Het heal-plafond (15% max HP per ronde) geldt voor **passieve heal** in een gevecht: Lifesteal, Regen en triggered heals (bijv. Kaarsmot-passief, Sintelkelk). Uitgezonderd: drankjes, gezelvaardigheden, Kill Recovery, en heals buiten gevechten | M-12 | v1.0 | geldt |
| **D29** | Echo- en counterslagen zijn **geen worpen**: geen natuurlijke crit, geen `onFaceRolled`/`onCombatRoll`, geen rite-mult (uitzondering: `bless.echoing`); Crit Rate geldt wel. Echo telt voor `onStrike`, counter niet | M-11 | v1.0 | geldt |
| **D30** | Bakens blijven de hele run op hun vakje (ook bij het verversen van vakjes); passeren = 5 × stageFactor goud per baken; max 10 bakens op het bord; +25 runscore per gebouwd baken | M-06, C-05 | v1.0 | geldt |
| **D31** | Asgloed (rerolls) is in de releaseversie standaard aan. Dit is een **bewuste afwijking van Heroll** (R24) die de belangrijkste spelerskritiek oplost; schaars gehouden (max 2–4) | C-09; jouw opdracht §4 | v1.0 | geldt; V-07 |
| **D32** | Ontwikkelvolgorde volgens jouw voorstel, met twee motiveerde wijzigingen: (1) een **parallel presentatiespoor** (P1–P4), omdat de fasering anders pas na Fase 9 een speelbare app oplevert; (2) een **eerste speelbare verticale slice** aan het einde van Fase 5 | M-15; "elke fase een stabiele, testbare applicatie" | v1.0 | geldt |
| **D33** | **Resonantie**: 2 of 4 gelijke resonantie-tags over de uitgeruste relics geven een kleine bonus (BALANCING §10); alleen tags uit een vaste lijst | M-13 | v1.0 | geldt; V-08 |
| **D34** | **Dagelijkse seed**: datum (lokale tijd, YYYYMMDD) → seed; vaste Stage-rotatie; 2 modifiers; Zuivere Run verplicht; alleen lokale geschiedenis (offline, geen ranglijst online) | M-14 | v1.0 | geldt |
| **D35** | `ROADMAP.md` is vervangen door `DEVELOPMENT_ROADMAP.md` | Gevraagde oplevering | v1.0 | geldt |
| **D36** | Content-ID's uit v0.3 blijven ongewijzigd. Inhoudelijke wijzigingen (✎) zijn toegestaan zolang het ID dezelfde *rol* houdt | ID-policy | v1.0 | geldt |
| **D37** | Er komen **geen nieuwe valuta** bij behalve wat in het resource-register staat (GAME_DESIGN §10) | Economie | v1.0 | geldt |
| **D39** | **Relics komen uitsluitend uit meta-progressie** (O-4 → optie a). Relics worden verkregen via de Taxateur met Relikwiescherven, gekozen in de relic-loadout (4 slots) en bij de runstart bevroren in `metaSnapshot`. Tijdens een run zijn ze actief, maar geen enkele runbron (drop, vakje, event, winkel, beloning, Teken) geeft een relic. Scherven die je in een run verdient, worden alleen via de afrekening uitbetaald | O-4; scheiding run/meta; geen vijfde overlappend run-systeem | v1.1 | geldt |
| **D40** | **Klassieke Heroll-modus** (een speelbare variant met de regels van profiel `core` of zonder Dobbelslag) valt **buiten de eerste release**; lage prioriteit, backlog na release. Profiel `core` blijft een interne regressie- en ontwikkelbaseline, en `lab.classic_time_combat` (E8) blijft een vergelijkingsexperiment | O-5; D16 | v1.1 | geldt |
| **D38** | Ontwerptoets voor nieuwe content: *"Verandert dit hoe ik over mijn dobbelstenen beslis?"* Is het antwoord nee, dan moet het item een duidelijke andere rol hebben (sustain, economie, bord) en mag het niet de belangrijkste schadebron zijn | Filosofie | v1.0 | geldt |

---

## 3. Aannames (A)
| # | Aanname | Gevolg als die niet klopt |
|---|---|---|
| A1 | Bord van 24 vakjes, 10 verdiepingen per Stage | Ruleset-config aanpassen |
| A2 | Runduur 25–40 min bij 1× | Verdiepingen of bordgrootte aanpassen |
| A3 | Een automatisch gevecht met beslispunten voelt niet te passief | E1 (Rituele Slag) of meer beslispunten |
| A4 | De Heroll-statistieken (R15) zijn bruikbaar binnen Dobbelslag zonder extra stats | Een stat toevoegen of schrappen (nieuw D-besluit) |
| A5 | Alle getallen in BALANCING (status A) | Tuning via de simulator |
| A6 | De Taxateur zonder gokgevoel (kies 1 uit 3) is motiverend genoeg | Een pity-systeem of een andere verdeling |
| A7 | 3 Stages + 1 EXP-Stage zijn genoeg voor de herspeelbaarheid (samen met Asniveaus en de dagelijkse seed) | Een extra Stage (content) |
| A8 | Wildcard-evaluatie (≤ 6² combinaties per ronde) is snel genoeg | De engine cachet per worp |
| A9 | De resultaten van het Heroll-onderzoek ([H]/[H?]) zijn juist | Een correctie in GAME_DESIGN §1; ontwerp alleen aanpassen bij [H] |

### 3.1 Fase 3-besluiten (F3)
Regels die het ontwerp open liet en die de dobbelsteensystemen nodig hadden. Ze gelden als aanname:
een wijziging is een nieuw besluit plus een aangepaste test. Toelichting en tests: [docs/PHASE3_PLAN.md](docs/PHASE3_PLAN.md).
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

### 3.2 Fase 4-besluiten (F4)
Goedgekeurd op 2026-12-03 (alle aanbevelingen uit [docs/PHASE4_PLAN.md](docs/PHASE4_PLAN.md) §3 en de audit
[docs/PHASE4_AUDIT.md](docs/PHASE4_AUDIT.md)). Kolom "Plan" = het punt in het plan. Geen van deze besluiten voegt een
spelersmechaniek toe of wijzigt een content-ID; een wijziging is een nieuw besluit plus een aangepaste test.
| # | Plan | Vraag | Besluit |
|---|---|---|---|
| F4-1 | C-1 | Wanneer een schild vervalt | aan het **einde** van de ronde, na `onRoundEnd`; `relic.ward_seal` houdt max 20 % max HP vast (BALANCING §3.6) |
| F4-2 | C-3 | Waar de gevechts-RNG staat | in `RunState.rng`, stream `combat` (niet in `CombatState`) |
| F4-3 | C-4 | Vergelijking met `round_ev.py` | tegen een variant `--rounding` (afronden half-away-from-zero, min 1 bij waarde ≥ 1) |
| F4-4 | C-6 | Heal-plafond per kant | het plafond van 15 % max HP per ronde (D28) geldt voor **beide** kanten, ook voor Regen en Lifesteal van vijanden en bazen |
| F4-5 | B-1 | Content in Fase 4 | een referentieset ready: `bless.sun`, `bless.stone`, `bless.anvil`, `bless.pairs`, `bless.ember`, `relic.splinter_one`, `relic.thorn_seal`, `relic.cup_moss`, `relic.last_stand`, `relic.mourning_crown`, `gearBase.axe`, `gearBase.dagger`, `gearBase.hammer`, `gear.weapon.toll_crown_sword`, `pet.ash_raven`, `pet.grave_hound`; de rest blijft Fase 6 |
| F4-6 | B-2 | Bazen in Fase 4 | baasframework + alle drie CORE-bazen (`boss.pale_toll`, `boss.mother_of_chains`, `boss.extinguished_star`); de vijanden van Stage 2–3 blijven Fase 5 |
| F4-7 | B-3 | EXP-gevechtssystemen | volgens de roadmap in Fase 8; Fase 4 levert alleen schema en extension points (cursor `afterRoll`, generieke statussen); EXP-content met `requires` gebruikt zijn `fallback` |
| F4-8 | B-4 | Crit-bereik (`critRangeAdd`) | een waarde ≥ natuurlijk max − n is een crit; "mist nooit" en `onNaturalMax` blijven alleen voor het echte natuurlijke maximum (D20) |
| F4-9 | B-5 | Counter | kans bij **elke ontvangen slag** (raak of mis), ook op een Echo, nooit op een counter, alleen als de verdediger leeft; waarde = laagste definitieve waarde van de eigen **slaande** stenen deze ronde (Doornsteen niet, Vuist = 1); Kliefschild/Spiegelzegel: hoogste |
| F4-10 | B-6 | Kroonvlak +0,5 | telt additief in de rite-mult van **alle scorende stenen**, onder multCap; meerdere kronen tellen op |
| F4-11 | B-7 | Sudden death | **lineair**: factor 1 + `stepPct` × (ronde − startronde + 1), na multCap; op alle slagen (incl. Echo, Counter) en gezelschade; niet op statusschade en zelfschade. O-3 blijft open (SIM-04) |
| F4-12 | B-8 | Zelfschade | `selfDamage` brengt nooit onder 1 HP (geldt voor elke bron); schade door een vijand- of baasregel is vijandschade en kan wel doden |
| F4-13 | B-9 | Gelijktijdige dood | binnen een slag: schade → lifesteal (heal-plafond) → dood-check doel (Laatste Wake) → alleen als het doel leeft: reflectie/doornen → dood-check aanvaller; wie eerst op 0 staat, verliest |
| F4-14 | B-10 | Statusschade (Schroei) | per stapel `damage` × (1 + `traitPerFloor` × (f − 1)); negeert Def; een vastgehouden schild absorbeert; telt niet voor sudden death |
| F4-15 | B-11 | Rite- en ★-keuze in Fase 4 | verwachte **ruwe** schade vóór Def, crit en treffen, mét per-steen-mults (Goud ×0,75, Prisma ×0,5, Doorn 0) en `comboMultAdd`; deterministisch, zonder RNG (opvolger van F3-6) |
| F4-16 | B-12 | RNG per slag | vaste trekkingen per slag in vaste volgorde: treffen, crit, daarna de counter-kans van de verdediger; ook als een natuurlijk maximum de uitkomst al vastlegt |
| F4-17 | B-13 | Schildvlak | schild = definitieve waarde × `combat.shieldFaceMultiplier` (× 1,5 met Torenschild), in stap 7, geldig tot het rondeeinde; de steen slaat gewoon |
| F4-18 | B-14 | 0-slagen | een 0-slag is een slag (treffen, crit, `onStrike`, counter-kans) met 0 schade (`bless.zero`, EXP: ATK × 0,5) |
| F4-19 | B-15 | Steen verwijderen bij een baas | alle baasstenen −1 (min 1) in die ronde, gelijk aan Bevroren-op-baas |
| F4-20 | B-16 | Gezelschade | geen slag: geen treffen/crit, Def met bodem en schild gelden, telt voor sudden death, geen `onStrike` en geen counter |
| F4-21 | B-17 | Vocabulaire-uitbreiding (TECH §6) | conditie `roundEvery {n, offset}`; optioneel veld `subject: "opponent"` op een effect (trigger van de tegenstander); bazen krijgen een fase-schema `phases: [{atHPPct, dice, stats, effects}]`; `custom(id)` voor de drankjesregel van `boss.pale_toll` en voor `trait.flee`. Geen nieuw spelersmechaniek |
| F4-22 | B-18 | Baasfase-overgang | HP-drempel na elke schade gecontroleerd; de nieuwe fase gaat in aan het **begin van de volgende ronde** (opgeslagen als wachtende fase); meerdere drempels in één ronde → in volgorde |
| F4-23 | B-19 | Lifesteal-grondslag | schade aan HP ná schild, begrensd op de resterende HP van het doel |
| F4-24 | B-20 | Opslag | RunState schema v2 met migratie v1 → v2 en de inventaris van PHASE4_PLAN §4a (zie F4-34..37) |
| F4-25 | B-21 | Vijand-crit | BalanceConfig `enemy.critRate` 0 en `enemy.critDmg` 1,5 (D20); bazen `scaling.boss.critRate` 0,05 |
| F4-26 | B-22 | `trait.chill` | status `curse_slow` (Speed −0,2) voor 2 rondes; stapelt niet, ververst |
| F4-27 | B-23 | Echo-accumulator | start op 0 per gevecht; het overschot boven 1 blijft binnen het gevecht staan; max 1 Echo per kant per ronde |
| F4-28 | B-24 | Cooldowns van gezellen | elk gevecht begint met de vaardigheid klaar; de cooldown loopt alleen binnen een gevecht |
| F4-29 | B-25 | Statussen na een gevecht | Schroei en Ketenvloek vervallen aan het einde van het gevecht; alleen statussen met een expliciete overdracht (Keten, EXP) gaan mee |
| F4-30 | B-26 | Looptijden | in rondes, afgeteld aan het einde van elke ronde na `onRoundEnd`; "deze ronde" = 1, "tot het einde van de volgende ronde" = 2 |
| F4-31 | B-27 | Max HP verandert in een gevecht | HP blijft gelijk, maar nooit boven het nieuwe maximum; een stijging geeft geen HP erbij |
| F4-32 | B-28 | Gevechtsafsluiting | `onKill` → goud (budget) → Kill Recovery → tellers Ziel/As (`onCombatEnd`) → statussen opruimen → statistieken → bewaarpunt `ended` |
| F4-33 | B-29 | Automatische beslissing (direct, bots) | drankje als HP < `Settings.decisionHPThreshold` en er een lading is; `advance(until: .end)` gebruikt precies die regel |
| F4-34 | audit | Bewaarpunten en hervattingscontract | opslaan alleen op `roundStart(n)`, `decision(kind)` (Fase 4: `potion`; `afterRoll` voor Fase 8) en `ended(outcome)`; alles vóór de cursor is toegepast, niets erna; laden voert niets uit en trekt niets (TECH §5.2) |
| F4-35 | audit | Determinismeregels R-1..R-6 | alle vervolg-relevante state in `RunState`; opgeslagen gevechtswaarden als gehele getallen (duizendsten); geen libm in gameplay; afgeleide stats vastgelegd bij de gevechtsstart; geordende iteratie; identiek vervolg alleen bij gelijke content- en balanshash (TECH §5.2, §9) |
| F4-36 | audit | Persistence P-1..P-3 | compatibiliteitsfouten (migratie, decodering, invariant) bij een checksum-geldige save → melding `.incompatible` en kopie naar `corrupt/` i.p.v. verplaatsen; `fsync` vóór het hernoemen; een geldige, nieuwere `.tmp` wordt geladen en gepromoveerd (TECH §9) |
| F4-37 | audit | Schemabeleid | v2 in ontwikkeling tot het einde van Fase 4-stap 9, daarna bevroren (`run_v2.json`); een nieuw veld met standaardwaarde via `normalize` = geen nieuwe versie; verwijderen, hernoemen of betekenis wijzigen = nieuwe versie + migratie |

**Schema-uitwerking in Fase 4-stap 1 (F4-38..F4-46).** Vocabulaire en schema voor bestaande catalogusitems; geen
nieuw spelersmechaniek. Getoetst aan de catalogus en F4-1..F4-37; ter bevestiging voorgelegd in het rapport van stap 1 en
zonder bezwaar aanvaard (stap 2).
| # | Plan | Vraag | Besluit |
|---|---|---|---|
| F4-38 | stap 1 | `statAdd` en `statMul` | `statAdd {stat, amount, perPip?}` = platte waarde (Σplat); `statMul {stat, amount}` = +amount in Σpct (`bless.sun` +8 % ATK); alleen met `stacking: "multiplicative"` (vereist een conditie, BALANCING §11 regel 2) wordt het × (1 + amount) in Πmul (TECH §5.3) |
| F4-39 | stap 1 | `modifyStrike` | gesloten sleutels `mult`, `add`, `crit`, `noStrike`, `echoValueMult`; `crit: "force"` = gegarandeerde crit (kan missen), `crit: "natural"` = mist niet en crit zoals een natuurlijk maximum, maar vuurt geen `onNaturalMax` (`bless.ember`, F4-8) |
| F4-40 | stap 1 | Elke n-de slag (`gear.weapon.toll_crown_sword`) | nieuwe CORE-conditie `strikeEvery {n ≥ 2}`: waar op de n-de, 2n-de … eigen slag in dit gevecht; Echo telt mee, Counter niet, een 0-slag telt (F4-18), een niet-slaande steen niet. Alleen vocabulaire voor een bestaand catalogusitem |
| F4-41 | stap 1 | Gezelschade (`pet.ash_raven`) | nieuw CORE-effect `dealDamage {atkMult}`: schade buiten een slag, met de regels van F4-20 (geen treffen/crit, Def met bodem en schild gelden, telt voor sudden death, geen `onStrike`/counter) |
| F4-42 | stap 1 | Laatste Wake (`relic.last_stand`) | nieuw CORE-effect `surviveLethal {hp}` op trigger `onDamageTaken`, uitgevoerd bij de dood-check van F4-13; begrensd door het eigen budget (`perRun` 1) én `budgets.lastWakePerRun` over alle bronnen |
| F4-43 | stap 1 | Gezelschema | `pet: {role, ability}` met `role` ∈ damage/control/heal/counter/dice/element; `ability` is één effectregel die alleen vuurt als de vaardigheid klaar is en daarna `balance.cooldown` rondes wacht (geen `budget`); passieven in `effects`. Geen unlock-regel = nooit standaard ontgrendeld (`pet.grave_hound`: `reachFloor(5)` bestaat nog niet als unlock-type; Fase 7) |
| F4-44 | stap 1 | Baasschema | `boss: {stats {def, evasion, speed}, dice, phases}`; HP/ATK komen uit D21. `phases[0]` = fase 1 (zonder drempel); latere fasen hebben `atHPPct` (dalend; standaard `@scaling.boss.phase2AtHPPct`), `addDice`, `addStats` (def/evasion/speed) en `effects`. Fase-effecten gelden **alleen in hun fase** (`effects` op het record: het hele gevecht); `addDice`/`addStats` blijven vanaf de overgang. De generieke fase 3 (Asniveau ≥ 6) houdt de effecten van de laatste contentfase |
| F4-45 | stap 1 | Gearschema | `gearBase: {slot, primary?, archetype? {strong?, weak?}}` (slot weapon/shield/gloves/boots; archetype volgens BALANCING §4.3); een afweging die geen ×0,8 is, is een effect (Hamer: Accuracy −10). `gear: {base}` voor benoemde stukken; slot, primaire regel en archetype komen van de basis |
| F4-46 | stap 1 | Overige argumenten en contentlezing | `removeEnemyDie {count, when: thisRound|nextRound}`; `applyStatus {status, stacks?, rounds?}` treft altijd de tegenstander; `custom {id = eigen ID, rule?, getallen}` alleen op bazen, events en traits; `subject: "opponent"` alleen bij triggers met één handelende kant (`onCombatRoll`/`onEnemyRoll` zijn al kant-absoluut: Moeder der Ketenen gebruikt `onCombatRoll`). Lezing: Kilte = `onHit` → `curse_slow` 2 rondes; Klokslag = `onStrike` + `roundEvery {3, 0}` ×2 (multiplicatief); Vluchter = `custom` aan het rondeeinde van ronde 4; Drankzuiger en de drankjesregel van de Tollenaar = `onPotionUsed` van de held; Gedoofde Ster fase 1 = `healPct` 3 % per rondestart (onder het heal-plafond, F4-4) |

## 4. Open beslissingen (O)
| # | Vraag | Opties | Aanbeveling | Status |
|---|---|---|---|---|
| O-1 | Talen | EN / NL / beide | beide | **gesloten → D17** |
| O-2 | Dobbelslag in CORE | ja / nee | ja | **gesloten → D18** |
| O-3 | Sudden death vanaf gevechtsronde 12 (baas 20) | waarden aanpassen / ander mechanisme | huidige waarden, evalueren met de simulator | **open (balansvraag)**, wordt beslist met **SIM-04** (V-04). **Voorlopig gebruikersbesluit (na stap 9.5, GitHub-issue 7):** de huidige instellingen blijven: sudden death aan, gewone gevechten vanaf ronde 12, baasgevechten vanaf ronde 20, +15 % schade per ronde (lineair, F4-11), alles als `BalanceConfig`-instelling (`suddenDeath`). Dit is **geen** bevestiging dat de waarden optimaal zijn; implementatie en balanswaarden blijven ongewijzigd. SIM-04 vergelijkt aan en uit, meet hoe vaak sudden death bereikt wordt, welke builds erdoor geraakt worden en het effect bij gewone vijanden en bij bazen; daarna volgen rapport en aanbeveling en de definitieve keuze. Tot dan blijft O-3 open |
| O-4 | Relics: alleen meta (Heroll-wiki, D5), of ook relics die je **tijdens** een run vindt? Je opdracht noemt relics zowel onder run- als onder meta-progressie | (a) alleen meta: relics worden per run bevroren (huidig); (b) meta + "Verdwaalde Relics" in de run (een 5e tijdelijk slot) | **(a)** | **gesloten → D39** (a) |
| O-5 | Een speleroptie "Klassieke Heroll-regels" (profiel `core` als spelmodus)? | ja / nee | nee voor v1.0 (D16); eventueel na release | **gesloten → D40** (buiten de eerste release, lage prioriteit) |
| O-6 | Interpretaties van de CombatEngine (stap 7) die de documenten niet uitdrukkelijk dragen | per punt: (a) Echo met de hoogste **slaande** steen, gelijk → de eerste in de worp; `onStrike` op dat slot, `onEcho` zonder slot; (b) `addEcho` = een extra Echo buiten de accumulator, binnen `caps.echoPerRound`; (c) slagmodifiers uit worp-events gelden voor alle eigen slagen van die ronde; (d) een statusdood heeft geen doder: geen `onKill`; (e) Laatste Wake bij **effectschade** (`dealDamage`, gezel): `onDamageTaken` zit één niveau dieper en wordt door de recursiegrens onderdrukt, dus Laatste Wake redt niet tegen gezelschade; (f) gezel-cooldown: klaar in ronde r + N (F4-67); (g) `onKill` van een steen hoort bij zijn eigen slot: een kill door een Echo telt voor de steen waarvan de Echo de waarde nam, een kill door een counter of gezel (geen slot) laat **elke** steen met `onKill` vuren (bv. twee Gouden Stenen betalen allebei) | zoals gebouwd, behalve (e) en (g): daar is een ontwerpkeuze nodig (Laatste Wake geldt "bij elke dodelijke schade"? `onKill` van stenen alleen bij een slag van die steen?) | **open**: (a)–(d), (f) ter bevestiging; (e) en (g) ontwerpvraag. **Afhankelijkheden (stap 8):** de CORE-bazen gebruiken (e) en (g) niet; de bestaande afhandeling blijft. Stap 9 en toekomstige baascontent: (e) beslist of Laatste Wake redt tegen baasregelschade die als effect binnenkomt (`rerollCost` raakt de held één niveau dieper, zoals gezelschade) en tegen `dealDamage` van baasfasen; (g) beslist welke stenen `onKill` vuren als een baas door een counter, gezel of effect sterft. Een baasrecord met zulke effecten moet wachten op het besluit |
| O-7 | `onLowHP(p)` staat in de triggervocabulaire (TECH §6.1) maar heeft nergens semantiek en geen ready content | (a) niet vuren tot er content is; (b) vuren bij het **zakken** onder p: van ≥ p naar < p max HP, strikt in duizendsten zoals `hpBelowPct`, één keer per daling, na de dood-check, voor de kant die zakt, voor elke drempel die een luisteraar gebruikt; bronnen: slag- en effectschade (op het niveau van `onDamageTaken`), statusticks, HP-verlies binnen een effect (één niveau dieper, dus door de recursiegrens onderdrukt); (c) vuren zolang HP < p (elke keer na schade) | **(b)**, voorlopig zo gebouwd (stap 7) zodat een bestaande trigger niet wordt overgeslagen | **open**: te bevestigen vóór er `onLowHP`-content komt |
| O-14 | Wat betekent het voor de run als een **baas** vlucht (`fled` in een baasgevecht)? | (a) een fout, de content mag het niet toelaten (contentvalidatie); (b) de run gaat terug naar het bord; (c) de run eindigt zonder winst | (a) | **gesloten → F4-77** (a), gebruikersbesluit na stap 9.4 |
| O-15 | Het schaduwgevecht van DT-12 kan in Fase 4 niet gespeeld worden: `enemy.shadow_warden` blijft volgens F4-61 een stub tot het bord schaduwen plaatst (Fase 5), en de laadcontrole (F4-74, ook in `CombatSession.init`) weigert een gevecht tegen een stub | (a) het schaduwgevecht aan DT-12 toevoegen zodra het record `ready` wordt (Fase 5), net als Stage 2–3 en elites (besluit C); (b) de laadcontrole laat `EnemyFactory.shadowID` toe bij een `shadow`-gevecht | (a): geen codewijziging, F4-61 en F4-74 blijven zoals ze zijn | **open** (gevonden in stap 9.5a); DT-12 heeft voorlopig vijf gevechten |

## 5. Technische aanbevelingen (T)
| # | Aanbeveling |
|---|---|
| T1 | Swift 6, macOS 14+, arm64; geen externe dependencies |
| T2 | Xoshiro256** met benoemde streams; nooit `SystemRandomNumberGenerator` in gameplaycode |
| T3 | Content in JSON-packs onder `CinderCore/Content/Packs/{core,expansion,lab}`; ContentValidator als test én bij het opstarten |
| T4 | Alle gameplayformules als pure functies met golden tests |
| T5 | Save-migraties als genummerde, geteste stappen; fixtures van elke schemaversie bewaren |
| T6 | Rekenen met `Double` en één vaste afronding per slag (*round half away from zero* = `.toNearestOrAwayFromZero`, vast in BalanceConfig) om platformverschillen te vermijden |
| T7 | De simulator als Swift-CLI die de echte CinderCore gebruikt (geen herimplementatie) |
| T8 | CI: `swift test` op Linux voor CinderCore; `xcodebuild test` op macOS voor de app |
| T9 | Alle getallen in BalanceConfig, niet in de Ruleset; de Ruleset bevat alleen profiel, flags, lab-features, Asniveau, Zuivere Run en dagelijkse run (Fase 2, TECH §3.1) |
| T10 | Content-records hebben `status` `stub`/`ready`; alleen `ready` komt in gameplaypools. Alle 387 ID's bestaan als record vanaf Fase 2 (D36) |
| T11 | Saves: canonieke JSON, checksum over de payload, 64-bitwaarden als hex-strings, seed als seedcode; schema's beginnen op v1 met een lege productie-migratieketen |
| T12 | `die.gold` (core) krijgt unlock `default`: de catalogus noemt `ach.gold_hoard`, maar dat is EXP-content en een core-record mag er niet naar verwijzen (CV-07). Herzien zodra er een core-prestatie bestaat |
| T13 | `die.soul` heeft prijs 0 (`balance.price`): hij is alleen een drop (CONTENT_CATALOG §5) en komt nooit in een winkel |

## 6. Pas door testen vast te stellen (V)
| # | Vraag | Test (TEST_STRATEGY) |
|---|---|---|
| V-01 | Komt ≥ 50% van de schadevariatie tussen builds uit dobbelstenen, rites en vlakken? | SIM-05 |
| V-02 | Zitten alle archetypen binnen 35–60% winstkans? | SIM-03 |
| V-03 | Duurt een baasgevecht 7–12 rondes met een gemiddelde build? | SIM-02 |
| V-04 | Is sudden death vanaf ronde 12 nodig, en is hij goed afgesteld? | SIM-04 |
| V-05 | HP-verlies per normaal gevecht op verdieping 1: 10–20%? | SIM-02 |
| V-06 | Voelt Dobbelslag actief genoeg? | PLAY-01 |
| V-07 | Is Asgloed (max 2–4) schaars genoeg om strategisch te blijven? | SIM-06, PLAY-02 |
| V-08 | Is resonantie geen verplichte keuze? | SIM-07 |
| V-09 | Is de meta-progressie geen grind (≈ 26 winsten voor één gemaximaliseerde stat)? | SIM-08, PLAY-03 |
| V-10 | Geen item met winst-delta > +15 procentpunt | SIM-07 |

**Savegame v2 in Fase 4-stap 2 (F4-47..F4-48).** Alleen persistence; geen spelregel.
| # | Plan | Vraag | Besluit |
|---|---|---|---|
| F4-47 | stap 2 | Migratie van een v1-gevecht | Een v1-save met een lopend gevecht (`combat` ≠ null) is **niet** te migreren: v1 kende geen gevechtsmotor, dus cursor, vastgelegde stats en kanten ontbreken. De migratie faalt; volgens P-1 blijft het bestand staan (kopie in `corrupt/` met reden) en valt het laden terug op `.bak`. In de praktijk komt dit niet voor: v1 (Fase 2–3) kon geen gevecht starten |
| F4-48 | stap 2 | Ongebruikte v1-tellers | `counters.perFloor` en `counters.perRun` (in v1 altijd leeg) gaan naar de ene `TriggerBudget` als `"perFloor|<sleutel>"` / `"perRun|<sleutel>"`; v2 heeft daarnaast `counters.resources` (goud uit triggers en stat-stappen per verdieping, Laatste Wake) en `hero.statGainsMilli`; gear krijgt concrete `lines` in duizendsten (R-2). Elke wijziging staat in `RunMigrations.v1ToV2Changes` (SV-19) |

**StatModifierStack in Fase 4-stap 3 (F4-49..F4-52).** Lezing van TECH §5.3 en BALANCING §2–§4 voor de code; geen
nieuwe spelregel. Ter bevestiging voorgelegd in het rapport van stap 3.
| # | Plan | Vraag | Besluit |
|---|---|---|---|
| F4-49 | stap 3 | Wat telt mee in de vastgelegde stats (R-4) | alleen **onvoorwaardelijke `passive`** regels `statAdd` (zonder `perPip`), `statMul` en `critRangeAdd` van `ready` records waarvan de `requires`-vlaggen in de ruleset staan. Voorwaardelijke passives (Rouwkroon onder 50 % HP), `perPip` en getriggerde regels worden in het gevecht uitgerekend (EffectResolver); de breakdown noemt overgeslagen statregels met de reden |
| F4-50 | stap 3 | Lagen en bronnen | basis (BALANCING §2; vijand: content + `enemy.critRate/critDmg`) → **archetype** = de `archetype` van de basis van elk gedragen gearstuk (slotvolgorde), als factor in Πmul → **meta** = training (`meta.trainingRelative`: ATK en max HP relatief in Σpct, de rest plat; uit in een Zuivere Run; Erfstenen geven geen stats) → **relics** in loadout-volgorde, bedrag × `rarity.relicStarMult[★−1]` (crit-bereik afgerond) → **gear** per slot: gerolde regels (plat), dan de effecten van de basis, dan die van het benoemde stuk → **zegeningen** (volgorde van verkrijgen) → **run-winst** (`statGainsMilli`, plat) → **Tekens** → **gezel** (passives; het niveaubonus volgt met de meta in Fase 7) → extensies (nog geen) → vijandtraits |
| F4-51 | stap 3 | Eenheden, afronding en grenzen | Σplat in de eenheid van de stat (crit +3 % = +0,03, ook voor percentagestats); `statMul` = Σpct; `stacking: multiplicative` = ×(1 + bedrag). Max HP half van nul af naar een geheel getal, de rest in duizendsten (R-2). Grenzen alleen in CapPolicy: de plafonds van §2 en de bodems `caps.statFloors` (kolom Min). Crit-bereik: geheel, zonder plafond |
| F4-52 | stap 3 | Stats tijdens het gevecht | effectief = `(vastgelegd + Σplat) × (1 + Σpct) × Πmul` van de opgeslagen `TimedModifier`s (lijstvolgorde), daarna opnieuw de grenzen; een relatieve modifier werkt dus op de vastgelegde waarde, niet op de basis |

**EffectResolver in Fase 4-stap 4 (F4-53..F4-57).** Lezing van TECH §6 en BALANCING §11–§12 voor de code; geen
nieuwe spelregel. Ter bevestiging voorgelegd in het rapport van stap 4.
| # | Plan | Vraag | Besluit |
|---|---|---|---|
| F4-53 | stap 4 | Volgorde van de luisteraars | held: relics (loadout-volgorde) → gear (slotvolgorde; eerst de basis, dan het benoemde stuk) → zegeningen → Tekens → gezel-passives → stenen van de Slagrij (slotvolgorde; na elke steen zijn gerolde speciale vlak) → vijand: traits → baasrecord → effecten van de huidige baasfase. Alleen `ready` records luisteren. `pet.ability` luistert niet mee: de engine vuurt die via `fireAbility` als de vaardigheid klaar is en houdt de cooldown bij (F4-43) |
| F4-54 | stap 4 | Sterren bij getriggerde effecten | een relic-effect wordt geschaald met `rarity.relicStarMult[★−1]` (zoals de passieven, F4-50): bedragen × schaal; `modifyStrike.mult` als `1 + (mult − 1) × schaal`. Al het andere heeft schaal 1 |
| F4-55 | stap 4 | Betekenis van de condities | `valueIs`/`faceIs`/`dieIs`/`dieTag`: de waarde van het event, anders de steen van het slot van het event, anders de eigen steen van de luisteraar; `rollIs` en `comboAtLeast` (rang): de laatste worp van de eigen kant; `hpBelowPct`/`hpAbovePct` strikt, in duizendsten; `roundEvery {n, offset}`: ronde ≥ offset en (ronde − offset) deelbaar door n; `strikeEvery {n}`: slagen van de eigen kant > 0 en deelbaar door n; `tagCount`: relics, gear, zegeningen, Tekens en stenen; `chance`, `statUp` en een willekeurig vlak trekken uit de stream van de context (in een gevecht `combat`). `riteIs` volgt in Fase 5 en `elementOn`/`emberGte` in Fase 8; die gooien `notYet` |
| F4-56 | stap 4 | Afhandeling en vuren | elk vocabulaire-effect heeft precies één afhandeling: **toestand** (direct op de run), **slag** (getallen voor de StrikeResolver, stap 5), **engine** (`custom`, stap 7–8), **steen** (RollPipeline, Fase 3) of **later** (gooit `notYet` met de fase). Volgorde per luisteraar: hoort het event (trigger, param, kant, slot) → flags/`fallback` → afhandeling → conditie → kan het effect nu iets doen (Laatste Wake alleen op 0 HP) → budget → handler. Wat niets kan doen, gebruikt geen budget. Een getriggerde `statAdd`/`statMul` wordt een `TimedModifier` voor `rounds` (standaard de huidige ronde); buiten een gevecht doet die niets. Voorwaardelijke passieven (F4-49) worden telkens opnieuw bepaald (`activePassives`), niet vastgelegd. Gevolg-events krijgen diepte + 1; op de grens worden ze gelogd en niet gevuurd |
| F4-57 | stap 4 | Bedragen en grenzen | afronding naar gehele getallen half van nul af; `perPip` (statAdd): × de waarde van de eigen steen; `gainGold.perLastValue`: × de laatste waarde van de eigen steen, `perPip`: idem (buiten een steen: de som van de worp); goud via het plafond van 60/verdieping. `heal`/`healPct` onder het passieve heal-plafond van de ronde (D28, F4-4) en nooit boven max HP. `selfDamage` nooit onder 1 HP (`minHP`, F4-12). `applyStatus` op de tegenstander, stapels tot `maxStacks`, rondes vernieuwd naar het maximum; alleen CORE-statussen (de rest Fase 8). `statUp`: één stat uit `statStep.amounts` in `StatKey`-volgorde die niet aan zijn plafond zit, getrokken uit de stream, max `budgets.statGainPerFloor` per bron per verdieping. `surviveLethal`: naast het effectbudget ook `budgets.lastWakePerRun`. `removeEnemyDie`: bazen immuun, nooit onder `caps.enemyDiceMin`, `when: nextRound` als `ScheduledEffect` |

**StrikeResolver in Fase 4-stap 5 (F4-58..F4-60).** Lezing van TECH §5.5 en BALANCING §3.2–3.4 voor de code; geen
nieuwe spelregel. Ter bevestiging voorgelegd in het rapport van stap 5.
| # | Plan | Vraag | Besluit |
|---|---|---|---|
| F4-58 | stap 5 | Slag-effecten en afronding | `modifyStrike.mult` telt altijd in Πmul (Goud ×0,75, Prisma ×0,5, Tolkroon ×2); `modifyStrike.add` en `bonusDamage` zijn platte bonussen ná de crit-factor (niet gecrit), 0 bij een 0-slag; `comboMultAdd` en kroonvlakken tellen in Σadd en alleen voor **scorende** stenen (ze verhogen de rite-mult; F4-10); `echoValueMult` alleen op een Echo, hoogste telt (`highestOnly`); `crit: natural` wint van `force`. De sudden-death-factor vermenigvuldigt de hele schade vóór Def (incl. platte bonussen). Na Def wordt **één keer** afgerond (half van nul af), dan min 1 bij waarde ≥ 1, en daarna neemt het schild **hele punten** op (TECH §5.5 stap 7 en 8 omgedraaid; zelfde uitkomst, maar een volledig opgevangen slag doet 0 aan HP). Accuracy telt in procentpunten (`Units.percentPoints`) |
| F4-59 | stap 5 | StrikeEvaluator (F4-15) | per roll gebouwd (`forRoll`): per combinatiewaarde de eigen `modifyStrike`-regels van de steen (onvoorwaardelijk of `valueIs`; `noStrike` = 0), `comboMultAdd` op `onCombo(rite)` van de luisteraars van die kant (met sterren) en kroonvlakken met `comboAtLeast`; andere condities worden niet voorspeld. Per steen geldt multCap. Het `RollEvaluator`-protocol hoeft daarvoor niet uitgebreid te worden |
| F4-60 | stap 5 | Trekkingen en bijhouden | elke gewone slag en Echo trekt altijd drie getallen uit `combat` (treffen, crit, counter), ook als de uitkomst al vastligt of de verdediger sterft (dan geen counter); een Counter trekt er twee; Doornsteen en `direct` geen. `counters.strikes` telt gewone slagen en Echo's (ook 0-slagen), geen Counter, `direct` of Doornsteen; `damageTakenThisRound` = HP + schild. `direct` (`dealDamage`): geen min 1 en geen lifesteal. Eventvolgorde: `onStrike`, `onNaturalMax`, `onMiss` \| `onHit`, `onCrit`, `onShieldBroken`, `onDamageTaken`, `onKill`, `onCounter`; de engine vuurt ze (stap 7) |

**EnemyFactory en statussen in Fase 4-stap 6 (F4-61..F4-63).** Lezing van BALANCING §3.7, §7 en CATALOG §3.1 voor de
code; geen nieuwe spelregel. Ter bevestiging voorgelegd in het rapport van stap 6.
| # | Plan | Vraag | Besluit |
|---|---|---|---|
| F4-61 | stap 6 | Schaduwwacht en Kampioen | de catalogusregels als BalanceConfig (`scaling.shadow`, `scaling.champion`); de records blijven stub tot het bord ze plaatst (Fase 5). **Schaduwwacht:** gemiddelde HP/ATK/Def van de `ready` Stage-pool (vlaggen van het profiel) × `statMult`, Def = gem. half van nul af + `defAdd`, daarna gewoon geschaald per verdieping; Eva, Speed en stenen uit de sleutel; geen traits; ID `enemy.shadow_warden`. **Kampioen:** een gegeven Stage-vijand (de trekking doet het bord) × `statMult` op HP en ATK vóór de verdiepingsschaal, Def/Eva/Speed/traits gelijk, `extraDice` kopieën van zijn laatste steen; ID van de basisvijand |
| F4-62 | stap 6 | Schaal en vastleggen | vijand-HP half van nul af naar een geheel getal, ATK in duizendsten (R-2, R-4); `stageFactor^exponent` één keer per Stage als tabel in duizendsten via een breuk p/q (0,8 = 4/5) met herhaald vermenigvuldigen en bisectie (R-3, `Numerics`). Baas (D21): pool-gemiddelde op de baasverdieping (`structure.floorsPerStage`), los van de verdieping van het gevecht; Def, Eva, Speed en stenen uit het baasrecord (niet per verdieping geschaald); crit `scaling.boss.critRate`; schaduwen begrensd op `caps.shadowsTotalMax`. Regen uit traits × `traitFactor`; andere traits niet. `CombatScenario` gebruikt de factory (verdieping 1: zelfde waarden als voorheen) |
| F4-63 | stap 6 | Statussen | Schroei tikt aan het rondebegin, held eerst: stapels × `damage` × trait-factor van de verdieping, één keer afgerond, alleen het **vastgehouden** schild vangt op (het rondeschild niet), kan doden. Ketenvloek = een platte Speed-modifier zolang hij loopt. Aan het rondeeinde tellen statussen en `TimedModifier`s (met looptijd) af en verdwijnen op 0; zonder looptijd blijven ze het hele gevecht. Aan het einde van het gevecht vervallen Schroei en Ketenvloek |

**CombatEngine in Fase 4-stap 7 (F4-64..F4-68).** Lezing van GAME_DESIGN §6.1, TECH §5.2/§5.4 en BALANCING §3.4–§3.8 voor
de code; geen nieuw spelmechaniek. Ter bevestiging voorgelegd in het rapport van stap 7.
| # | Plan | Vraag | Besluit |
|---|---|---|---|
| F4-64 | stap 7 (herzien v1.12) | Slagvolgorde, Echo en counter | **Gedragen door de docs:** slagen om en om vanaf de initiatiefkant, de kant met meer slagen slaat de rest achter elkaar [GD §6.1 punt 5–6]; een Tweeling slaat twee keer, de Vuist één keer [F4-40, BAL §3.1]; de Echo volgt na de eigen laatste slag [GD §6.1 punt 7] met de waarde van de hoogste steen, riteMult 1, geen natuurlijke crit [BAL §3.2, D29], max 1 per kant per ronde [BAL §3.4, §12, F4-27]; de Echo vuurt `onStrike`, een counter niet [D29]; counter: kans bij elke ontvangen slag of Echo, nooit op een counter, alleen als de verdediger leeft, waarde = laagste **slaande** steen (Vuist 1) [F4-9]; een steen die niet slaat (Doornsteen) vuurt geen `onStrike` en trekt niets [F4-60]. **Interpretatie, ter bevestiging in O-6:** de volgorde binnen een kant is de worpvolgorde; de Echo neemt de hoogste *slaande* steen (gelijk → de eerste in de worp) en `onStrike` hoort bij dat slot; `onEcho` vuurt zonder slot; zonder slaande steen geen Echo (de accumulator blijft staan); `addEcho` geeft een Echo buiten de accumulator, binnen `caps.echoPerRound` |
| F4-65 | stap 7 (herzien v1.12) | Triggermomenten | **Gedragen:** de worp-events van pipeline-stap 7 [TECH §5.4] na de worpen [GD §6.1 punt 2–3]; waardewijzigers van `onCombatRoll`/`onEnemyRoll` horen bij pipeline-stap 4–5 en effecten van die triggers bij stap 7: twee fasen, elke effectregel draait in precies één ervan [TECH §5.4, F3-17, F4-56]; `onStrike` vóór de afhandeling, de trace-events daarna in volgorde [F4-60]; Laatste Wake op `onDamageTaken`, vóór de dood-check [F4-42, F4-13]; `onKill` alleen als het doel daarna nog op 0 staat [F4-13, F4-32]; `dealDamage` is gezelschade buiten een slag [F4-20, F4-41]; recursiediepte 1: wat een getriggerd effect veroorzaakt, vuurt niet (wel gelogd) [BAL §12]; Schroei vuurt `onDamageTaken` [F4-63]. **Implementatie, geen nieuwe regel:** de worp van de vorige ronde telt niet mee bij de wijzigers van deze ronde (`lastRolls` wordt bij de worp gewist). **Interpretatie, in O-6:** slagmodifiers uit worp-events (`comboMultAdd` alleen scorende stenen [F4-10, F4-58]; andere) gelden voor alle eigen slagen van die ronde. `onLowHP`: zie O-7. `onBossStart`: zie F4-73 |
| F4-66 | stap 7 (herzien v1.12) | Volgorde rondestart en -einde, dood-check | **Gedragen:** rondestart = Regen, statusticks, cooldowns −1 [GD §6.1 punt 1]; Echo-accumulator aan het begin van elke ronde [BAL §3.4]; passieve heal onder het plafond, voor beide kanten [D28, F4-4]; rondeeinde = `onRoundEnd`, schilden vervallen, beslispunt drankje als HP < drempel [GD §6.1 punt 8, F4-1]; het drankje: 30 % max HP, 1 per ronde, tussen rondes [BAL §3.5], **buiten** het heal-plafond (alleen Lifesteal, Regen en getriggerde heals vallen eronder [BAL §3.5, D28]); de automatische keuze drinkt bij HP < drempel en een lading [F4-33]; `onPotionUsed` daarna (Drankzuiger, onder het plafond van de vijand). **Eén dood-check voor elke schadebron** (slag, Echo, counter, gezel- en effectschade, statustick, zelfschade, geplande effecten): eerst de trace-events met `onDamageTaken` (Laatste Wake), dan de dood-check (doel eerst, F4-13), dan `onKill` van de doder als die er is [F4-13, F4-32, F4-42], daarna pas een counter. **Interpretatie, in O-6:** `onCombatStart` en geplande effecten vóór de Regen; de gezel-cooldown na de statusticks; een statusdood heeft geen doder en dus geen `onKill` |
| F4-67 | stap 7 (herzien v1.12) | Gezel-cooldown | **Gedragen:** elk gevecht begint met de vaardigheid klaar [F4-28]; na het vuren wacht de vaardigheid `balance.cooldown` rondes [F4-43]; de catalogus noemt de waarde "cooldown in rondes" (Asraaf 2, Grafhond 3) [CC gezellen]; cooldowns −1 bij de rondestart [GD §6.1 punt 1]. **Interpretatie, in O-6:** "wacht N rondes" is gelezen als *weer klaar in ronde r + N* (Asraaf kan in ronde 1, 3, 5 … vuren); de andere lezing (N volle rondes overslaan, klaar in r + N + 1) is even goed verdedigbaar |
| F4-68 | stap 7 (herzien v1.12) | Afsluiting en vluchten | **Gedragen:** een kill stopt de resterende slagen [GD §6.1]; afsluiting `onKill` → goud (budget) → Kill Recovery → `onCombatEnd` → statussen → `ended` [F4-32]; Kill Recovery buiten het heal-plafond, max 25 % [BAL §3.5]; wie eerst op 0 staat verliest, de held op 0 kan niet winnen [F4-13]; `trait.flee` en de drankjesregel van `boss.pale_toll` zijn `custom` [F4-21]. **Implementatie:** `trait.flee` geeft `fled` aan het einde van ronde `round` (geen `onKill`, geen Kill Recovery); `custom`-regels van bazen gaan naar BossRules (stap 8, F4-70, F4-73); statistieken volgen met de run (Fase 5) |
| F4-69 | stap 8 | Baasfase: markeren en overgaan | **Gedragen:** de drempel wordt na elke schade gecontroleerd, de fase gaat in aan het begin van de volgende ronde, meerdere drempels in volgorde [F4-22]; fase-effecten alleen in hun fase, `addDice`/`addStats` blijven, de generieke fase 3 houdt de effecten van de laatste contentfase en geeft `phase3ATKBonus` ATK [F4-44, BAL §7.4]. **Besluit (gebruiker, stap 8):** de controle zit in de ene dood-check (na elke schadebron) en zet `enemy.pendingPhase` op de hoogste bereikte fase, alleen als de baas leeft; een dode baas wisselt nooit van fase (ook niet als de drempel in dezelfde ronde gepasseerd werd). De overgang is de **eerste** stap na `roundStarted`, vóór geplande effecten, Regen, statusticks en `onRoundStart`, één fase per keer met een event `bossPhase` per fase. Statussen, schilden, modifiers en de Echo-accumulator blijven **onveranderd**; de fase-stats zijn `TimedModifier`s zonder einde (bron = baas), extra stenen krijgen een nieuwe iid. Audit A9 (TECH §5.2) |
| F4-70 | stap 8 | Tollenaar: drankjes helen minder | **Gedragen:** "drankjes helen 50 % minder" (fase 1) [CC §4, BAL §3.5], een `custom`-regel [F4-21]. **Besluit (gebruiker, keuze a):** de multiplier wordt **vóór** de heal gelezen (`whole(maxHP × potionHealPct × mult)`), het drankje-event toont het echte bedrag; de regel op `onPotionUsed` doet daarna niets meer (geen correctie achteraf). Zelfde tweefasenprincipe als waardewijzigers bij een worp [F4-65] |
| F4-71 | stap 8 | Drempel inclusief | **Besluit (gebruiker):** fase k gaat in bij HP ≤ drempel, exact in duizendsten: HP × 1000 ≤ drempel‰ × max HP (Tollenaar 1022: 511 wel, 512 niet) |
| F4-72 | stap 8 | Immuniteit voor steenverlies | **Gedragen:** F4-19. **Besluit (gebruiker):** de verwijdering wordt gewoon gepland (`when: nextRound`); bij uitvoering verliest de baas niets maar zijn worp in **die** ronde krijgt −1 op elke steen (min 1), als waardewijziging door de tegenstander (pipeline-stap 5, na de eigen wijzigers, met trace). Vast −1, ook bij meerdere verwijderingen in één ronde (F4-19 noemt geen stapeling). Leeft binnen één ronde: niets in de savegame |
| F4-73 | stap 8 | `onBossStart` en `rerollCost` | **Besluit (gebruiker):** `onBossStart` vuurt precies één keer, in ronde 1, direct na `onCombatStart` (en de dood-check daarvan), alleen in baasgevechten. De Tollenaar-regel `rerollCost` (EXP, `requires: [emberRerolls]`, 3 % max HP per Asgloed-herworp, baasschade die kan doden [F4-12]) is gebouwd en apart getest, maar vuurt pas als `onReroll` bestaat (Asgloed-herworpen, Fase 8). Gedoofde Ster `roundEvery {n:3}` telt op de **gevechtsronde** (3, 6, 9 …) |
| F4-74 | stap 9.2 | Inhoudelijke laadcontrole | **Gedragen:** P-1 (F4-36), R-1 en R-6 (F4-35), A9 (F4-69); gebruikersbesluiten O-12 (stap 9): ontbrekende contentreferenties, ongeldige baasfasen en incompatibele gegevens leiden nooit stilzwijgend tot een afwijkend gevecht. **Besluit:** een save wordt na het decoderen getoetst aan de geladen content en balans (profiel, content-ID's bestaan en zijn `ready`, geplande effectpaden, statussen, budgetten ≤ max in hun scope, resourceplafonds, A9 inclusief stenen in volgorde en permanente fasemodifiers); alle zeven RNG-streams zijn verplicht. Schending ⇒ incompatibel (P-1) → `.bak`; nooit repareren of normaliseren. Gevolg voor SV-07: een **onbekend** ID (niet in `deprecated.json`) wordt nog steeds bewaard en gemeld door de remapper, maar een run die ernaar verwijst laadt niet meer; een verouderd ID wordt vervangen zoals voorheen. Een nieuwe RNG-stream in een latere versie komt met een migratie |
| F4-75 | stap 9.3 | Opslaan na elke vastgelegde stap | **Gedragen:** F4-34 (bewaarpunten), P-1..P-3 (F4-36), gebruikersbesluiten O-10 en O-11 (stap 9). **Besluit:** `CombatSession.step/decide/advance(…, savingTo:)`: regelstap op een kopie → vastleggen → atomisch opslaan → pas dan de events teruggeven. Een mislukte opslag gooit `SaveFailed` (met de events en de cursor) en wordt nooit als succes teruggegeven; de vastgelegde stap blijft in de sessie (`hasUnsavedState`), de volgende opslag (`persist` of de volgende opslaande stap) schrijft de hele actuele toestand; `advance` stopt bij de eerste mislukte opslag. Een crash vóór een voltooide opslag laat het vorige bewaarpunt op schijf; vandaar wordt dezelfde stap met dezelfde trekkingen opnieuw gespeeld, dus niets wordt dubbel toegepast. **Eén seriële schrijver per savebestand** binnen het proces (slot per pad in `SaveManager.save`); andere bestanden wachten niet. **Bekend risico (niet opgelost, buiten scope):** het slot werkt binnen één proces; twee processen (bv. twee app-instanties) die hetzelfde savebestand schrijven worden niet tegengehouden. **O-11 (gedocumenteerd gevolg):** wordt de app onverwacht afgesloten tussen een keuze (bv. drinken) en de volgende geslaagde opslag, dan staat het beslispunt weer open en kan de keuze opnieuw gemaakt worden; er is bewust geen write-ahead-veld |
| F4-76 | stap 9.4 | Statistieken en afsluiting van een gevecht | **Gedragen:** O-9 (gebruikersbesluit stap 9), GD §3 (een run is één Stage: 10 verdiepingen, dan de baas; het einde is overwinning of nederlaag), GD §9.2–9.4, F4-34, F4-68 (vluchten: geen beloning). **Besluit:** (1) `RunStatistics` worden binnen de regelstappen bijgewerkt en horen dus bij het bewaarpunt van die stap: `combatsWon` +1 in de afsluiting van een **overwinning** (nooit bij vluchten of verlies); `goldEarned` += het toegekende goud waar `gainGold` het geeft; `highestStrike` = de grootste schade van één slag van de held (schild + HP, zonder overkill; normale slag, Echo en Counter; gezel- en andere directe schade tellen niet). `floorsCleared` en de afrekening naar het profiel zijn Fase 5. (2) `RunState.finishCombat()` vanaf `ended`: verlies → `.defeat`; overwinning op de baas → `.victory`; overwinning op elke andere vijand of een gevluchte vijand → `.awaitingRoll`. `combat = nil` en de fase in één wijziging; geen statistiek; idempotent (zonder gevecht verandert er niets); weigert een lopend gevecht. (3) `CombatSession.finish(savingTo:)` slaat de afgesloten run atomisch op en verandert de sessie niet: een mislukte opslag gooit `SaveFailed` en kan herhaald worden; na een crash staat het afgesloten gevecht of de afgesloten run op schijf, nooit iets ertussen. (4) Laadcontrole: `combat` buiten fase `combat` en een negatieve statistiek zijn ongeldig (half afgesloten run → `.bak`). Savegame v2 ongewijzigd. **Bevestigd door de gebruiker** (na stap 9.4), inclusief de definitie van `highestStrike`: de hoogste daadwerkelijke schade van één slag van de held, inclusief schade aan schilden, exclusief overkill en gezelschade. Een vluchtende baas: F4-77 |
| F4-77 | O-14 (na stap 9.4) | Een baas vlucht nooit | **Gedragen:** gebruikersbesluit O-14 (a); F4-21 (`custom` alleen met de eigen record-ID); F4-68 (`trait.flee` is een trait van gewone vijanden). **Besluit:** baasvluchten worden via contentvalidatie verboden; er komt geen vluchtmechaniek voor bazen. CV-17: een `custom`-regel op een baas moet een bekende baasregel zijn (`BossRules.rules`: `potionHeal`, `rerollCost`), dus geen vluchtregel; een baas heeft geen `traits` (onbekend veld, CV-03), dus geen `trait.flee`. Laadcontrole (F4-74): een baasgevecht met `trait.flee` is een inhoudelijke fout (→ `.bak`; een `CombatSession` weigert het). `finishCombat` weigert `fled` bij een baas als vangnet (`bossFled`) en verandert dan niets; er is geen runfase voor |
| F4-78 | stap 9.5a | Referentiefixture v2, golden bestanden en hun bescherming | **Gedragen:** gebruikersbesluiten A–D en voorwaarden 1–5 (stap 9.5), F4-34, F4-37, R-6, SV-06. **Besluit:** (1) `run_v2.json` is een lopende baasrun, gemaakt door `SaveFixtures.bossRunV2`: een held op verdieping 10 met alle runvelden gevuld (gear met regels, zegeningen, gegraveerde, hervormde en ingelegde stenen, Zielsteen met tellers, runwinst ATK +8 / HP +200 / Def +4 / Speed +0,05, meta met training, Erfsteen, twee relics en de Grafhond, bord met bakens en twee schaduwen; dat zijn gegevens die een run verzamelt, geen balansuitspraak), daarna de Tollenaar op ascension 6, met de echte regels gespeeld tot het eerste drankje-beslispunt waarop de baas in fase 2 is en fase 3 al wacht, met geplande effecten, budgetten en rites van beide kanten (seed `01GE-Y43R-ZE01-S`, de eerste in vaste volgorde). (2) **Eén ingreep (besluit D):** bij het begin van het gevecht een tijdelijke stat-wijziging (ATK +10 % voor 9 rondes, bron de Kroonsteen met zijn `iid`), omdat geen ready content een tijdelijke wijziging over een rondeeinde vasthoudt; zonder die ingreep zou het formaat van `roundsLeft` en `EffectSource.iid` niet in het bevroren bestand staan. (3) **Velddekking:** een opnemende encoder toetst dat elk opgeslagen veld gevuld is; de 20 velden die leeg blijven staan met reden in `SaveV2FreezeTests.exceptions` (o.a. geen statussen en traits in een baasgevecht, ★-gat, Vuist, geen affixen/Tekens/archetype/startoptie, extensies vóór Fase 8) en worden in een kopie gevuld en byte-identiek heen en terug gecontroleerd. (4) **Golden bestanden** in `Fixtures/golden/`: `run_v2_continuation.json` (vervolg van de fixture met "drink" en met "skip") en `dt12_fights.json` (normaal verdieping 1 en 5, champion verdieping 5, baas verdieping 10 op ascension 0 en 6; elk de eerste seed in vaste volgorde die ≥ 3 rondes duurt, resp. fase 2 of 3 bereikt); per bewaarpunt de SHA-256 van de opgeslagen bytes en van de events, en de afgesloten run. (5) **Bescherming (besluit A, voorwaarden 1–2):** `make-fixtures` overschrijft een bestaande fixture alleen als hij na `--force` bij naam genoemd wordt en meldt dan de oude en nieuwe hash; `make-golden` meldt een afwijking en overschrijft alleen met `--force`, met een registratie hier. Een golden test meldt een gewijzigde content- of balanshash expliciet. Tests lezen alleen kopieën uit de testbundel en schrijven in tijdelijke mappen. (6) Volgorde (besluit B): 9.5a → INT-05 en EX-* → 9.5b bevriezen. (7) DT-12 alleen Stage 1 (besluit C); Stage 2–3, elites en het schaduwgevecht (O-15) volgen. |
| F4-79 | stap 9.5 (INT-05, EX) | Combinatiematrix, exploittests en de vervanging van stubs | **Gedragen:** gebruikersbesluiten 1–3 na de inspectie van de deelstap (stap 9.5), F4-74, F4-78, PHASE4_PLAN §6.2, TEST_STRATEGY §7, CONTENT_AUDIT §OP. **Besluit:** (1) **INT-05** speelt 5 Slagrijen (Benen ×3 · Gebroken + Kroon + Spiegel · Gezegend + Goud + Bloed · Tweeling · Vuist) × 6 buildlagen (geen · zegeningen Zon/Aambeeld/Paren/Sintel · relics Splinter van Eén/Doornzegel/Laatste Wake/Rouwkroon · gear · gezel · alles samen) × 7 tegenstanders (Asgeest, Ketenknecht, Grafkruiper, Rouwwolf op verdieping 5; Tollenaar, Moeder der Ketenen, Gedoofde Ster op verdieping 10 met de runwinst van `midRunHero`) × de profielen `core` en `expanded`: 420 gevechten, `GoldenMatrix` in `Persistence/GoldenMatrix.swift`, seed `0x1205_0000 + celnummer`. Eén wapenslot: Bijl, Dolk en Hamer zijn de ready gear-bases (`gearBase.axe/dagger/hammer`), Kroonzwaard het ready gearstuk; het wapen volgt de rij (rij mod 4). Eén gezel: Askraai of Grafhond volgt de tegenstander (index mod 2). In `core` is de Tweelingsteen (expansion) niet geladen: die rij valt terug op de CORE-startsteen. (2) Elke cel wordt **twee keer** gespeeld in auditmodus (PT-08 na elk event) en de volledige eventreeksen en eindstaten moeten gelijk zijn. (3) **Golden:** `golden/int05_matrix.json` (via `cinder-tool make-golden`, dezelfde bescherming als F4-78: hashcontrole per profiel, alleen `--force` overschrijft, een reden in dit log) bevat de uitkomst (rondes, HP, aantal events, SHA-256 van de events en van de eindtoestand) van elke cel die **geen** open ontwerpvraag raakt. (4) **Uitgesloten van golden** (gebruikersbesluit 3; ze worden wel onder audit getest en staan met reden in het golden bestand): een cel waarin de vijand sterft door een Echo, counter of directe/gezelschade van de held terwijl een steen in de rij `onKill` heeft (**O-6(g)**, issue 9), en een cel waarin de held verliest door schade die geen slag, Echo of counter van de vijand is terwijl Laatste Wake nog ongebruikt is (**O-6(e)**, issue 8). Resultaat: 1 cel uitgesloten (`expanded blessed+gold+blood pet grave_crawler`, kill door gezelschade met de Gouden Steen), 419 golden; een O-6(e)-pad kwam in de matrix niet voor (de detectie is apart getest). Een test bewijst dat golden en uitgesloten disjunct zijn en samen alle 420 cellen dekken. (5) **EX-01, 02, 05, 06, 07, 09, 10** (`ExploitTests`): elk scenario bewijst eerst dat het tegen zijn grens duwt, daarna de grens. **Stubs vervangen door dezelfde stat via de bestaande testhook** (de bevroren `CombatStats` van held of vijand bij `EnemyFactory.start`), zonder content of productiecode te wijzigen (gebruikersbesluit 1): Bloedcontract (EXP, ‘alle schade ×1,4’) → ATK ×1,4 (EX-01); Bloedkelk/Bloedzuiger → Lifesteal 25 % en Kaarsmot → extra Regen (EX-02); Zegen van de Wolf en Wolfstand → crit rate 200 % en CritDMG ×10 (EX-05); Kliefschild en Spiegelslang (`trait.riposte`) → counter 200 % aan beide kanten (EX-06); IJs (EXP) heeft geen statequivalent en valt buiten EX-10. Andere testgegevens: Kroonstenen met zes kroonvlakken (`faceOverrides`, een runveld) en een vijand met ×50 HP zodat het Kroonzwaard zijn vijfde slag haalt (EX-01). (6) **EX-07** gebruikt alleen slagschade (O-6(e) blijft open): Laatste Wake redt één keer, ook over twee gevechten van één run met opslaan en laden ertussen; daarna meldt hij ‘budget used up’ en de held sterft. **EX-09:** elites zijn Fase 8 (EnemyFactory gooit `notYet`) en een run heeft één baas (O-9); de test herhaalt daarom de baas van dezelfde run en zet de afgesloten run tussen de kills terug op het bord (alleen `phase`). Het plafond zit in `Crucible.addCounter`, niet in de runloop. Een kill telt alleen als bewijs als de Zielensteen zelf slaat (O-6(g)). (7) **Tanden:** met de grens tijdelijk weggehaald faalt de bijbehorende test (multCap, crit rate, CritDMG, counter, heal-plafond, Laatste Wake-budget samen met de A8-audit, zelfschade min 1 HP, soulMax, vijand ≥ 1 steen, baasimmuniteit); de code is telkens teruggezet. **Gevolg:** geen productiecode van het spel gewijzigd; nieuw is alleen gereedschap (`GoldenMatrix`, `make-golden` schrijft ook `int05_matrix.json`). De matrix bereikt multCap zelf niet (EX-01 bewijst die grens). Testduur: INT-05 ≈ 70 s, EX ≈ 4 s op Linux (debug). Issues 8 en 9 blijven open. |

## 7. Wijzigingshistorie
| Versie | Datum | Wijziging |
|---|---|---|
| v0.2 | 2026-12-02 | D1–D9 |
| v0.3 | 2026-12-02 | D10–D15 (audit 1.0) |
| v1.7 | 2026-12-03 | Fase 4 stap 3: F4-49..F4-52 (StatModifierStack) |
| v1.8 | 2026-12-03 | Fase 4 stap 4: F4-53..F4-57 (EffectResolver) |
| v1.9 | 2026-12-03 | Fase 4 stap 5: F4-58..F4-60 (StrikeResolver) |
| v1.10 | 2026-12-03 | Fase 4 stap 6: F4-61..F4-63 (EnemyFactory, statussen) |
| v1.20 | 2026-12-03 | O-3 voorlopig besluit van de gebruiker: huidige sudden-death-instellingen behouden (aan, ronde 12 / baas 20, +15 %, BalanceConfig); evaluatie in SIM-04 uitgebreid; O-3 blijft open (issue 7) |
| v1.19 | 2026-12-03 | Fase 4 stap 9.5 (deelstap INT-05 en EX): F4-79 (combinatiematrix, exploittests, vervanging van stubs, golden zonder open ontwerpvragen) |
| v1.18 | 2026-12-03 | Fase 4 stap 9.5a: F4-78 (referentiefixture v2, golden bestanden, bescherming tegen overschrijven), O-15 open (schaduwgevecht) |
| v1.17 | 2026-12-03 | Gebruikersbesluiten na stap 9.4: F4-76 bevestigd (definitie `highestStrike`); O-14 gesloten → F4-77 (een baas vlucht nooit: CV-17 en laadcontrole) |
| v1.16 | 2026-12-03 | Fase 4 stap 9.4: F4-76 (statistieken binnen de regelstappen, idempotente afsluiting), O-14 open (vluchtende baas); F4-75 aangevuld met het meerprocesrisico |
| v1.15 | 2026-12-03 | Fase 4 stap 9.3: F4-75 (opslaan na elke vastgelegde stap, mislukte opslag, seriële schrijver, O-11 gedocumenteerd) |
| v1.14 | 2026-12-03 | Fase 4 stap 9.2: F4-74 (inhoudelijke laadcontrole, strikte RNG-streams) |
| v1.13 | 2026-12-03 | Fase 4 stap 8: F4-69..F4-73 (BossRules, baasfasen); O-6(e)/(g) met afhankelijkheden voor stap 9 |
| v1.12 | 2026-12-03 | Fase 4 stap 7, aanvullende controle: F4-64..F4-68 herzien met de bron per regel; ongedragen interpretaties naar O-6, `onLowHP` naar O-7 |
| v1.11 | 2026-12-03 | Fase 4 stap 7: F4-64..F4-68 (CombatEngine) |
| v1.6 | 2026-12-03 | Fase 4 stap 2: F4-47..F4-48 (migratie v1 → v2); F4-38..46 aanvaard |
| v1.5 | 2026-12-03 | Fase 4 stap 1: F4-38..F4-46 (schema voor gevechtseffecten, bazen, gear, gezellen) |
| v1.4 | 2026-12-03 | Fase 4 stap 0: §3.2 F4-1..F4-37 (ontwerpvragen, determinisme, bewaarpunten, persistence) |
| v1.3 | 2026-12-03 | Fase 3: §3.1 F3-1..F3-17; T12 (unlock `die.gold`), T13 (prijs `die.soul`) |
| v1.2 | 2026-12-02 | Fase 2: T9–T11 (BalanceConfig als enige bron voor getallen, stub/ready, saveformaat) |
| v1.1 | 2026-12-02 | O-4 → D39 (relics alleen meta) · O-5 → D40 (klassieke modus buiten de eerste release) · O-3 blijft open, beslissing via SIM-04 |
| v1.0 | 2026-12-02 | Analyse §1; D16–D38; A, O, T, V; D15 vervangen door D21. Controle: `check_catalog_ids.py --compare docs/history/CONTENT_CATALOG_v0.3.md` → 387 concrete ID's, 0 duplicaten, 0 ongedefinieerde verwijzingen, 0 ontbrekende v0.3-ID's (208). `ROADMAP.md` → `docs/history/ROADMAP_v0.3.md` (D35) |
