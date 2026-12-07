# CINDERDICE — Test Strategy v1.75

Versie **1.7** · 2026-12-03. Beschrijft **wat** er getest wordt, **hoe**, en **welk bewijs** een
balanswaarde of systeem nodig heeft. Gerelateerd: [TECHNICAL_ARCHITECTURE](TECHNICAL_ARCHITECTURE.md) ·
[BALANCING](BALANCING.md) §0/§16 · [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) ·
[DECISION_LOG](DECISION_LOG.md) §6 (V-01..V-10).

> **Huidige stand (2026-12-03, na Fase 3):** CinderCore heeft **147 geautomatiseerde tests** (146 in
> `CinderCoreTests`, 1 in `CinderExpansionTests`; Swift 6.0.3 op Linux x86_64 en Swift 6.4.2 op macOS 26 arm64,
> `Tools/ci.sh`), alle geslaagd op beide platforms, met identieke contenthashes en golden worpen. Ze dekken RNG, canonieke JSON/SHA-256, contentvalidatie, BalanceConfig, savegame,
> persistence, integratie én nu de **dobbelsteensystemen** (steenmodel, Smeltkroes, Slagrij, RollPipeline,
> ComboDetector, wijzigers, TriggerBudget; zie §13). Er zijn nog **geen gevechts-, bord-, simulatie- of
> speeltestresultaten**. `combo_odds.py` is nu status **U** (de ComboDetector reproduceert de verdeling
> exact); `round_ev.py` blijft **B**.

---

## 1. Bewijsniveaus
| Code | Niveau | Bron | Wat het bewijst | Wat het **niet** bewijst |
|---|---|---|---|---|
| A | Theoretisch | ontwerp | de bedoeling | dat het werkt of leuk is |
| B | Analytisch | `Tools/*.py` | de verwachte waarde van een formule | het gedrag in een echte run (keuzes, sustain, triggers) |
| U | Unit-test | `swift test` | dat de code de formule exact implementeert | dat de formule goed gebalanceerd is |
| S | Simulatie | simulator-rapport | het effect op de uitkomsten van veel runs met bots | of mensen het leuk of begrijpelijk vinden |
| P | Speeltest | speeltestlogboek | beleving, begrijpelijkheid, tempo | statistische betrouwbaarheid |
**Regel:** een resultaat wordt alleen gerapporteerd met de echte uitvoer (commando, commit, datum).
Verzonnen of geschatte testresultaten zijn niet toegestaan; een niet-uitgevoerde test heet "niet
uitgevoerd".

---

## 2. Testpiramide en tooling
| Laag | Tool | Draait op | Wanneer |
|---|---|---|---|
| Content-validatie (CV) | XCTest + ContentValidator; `check_catalog_ids.py` | Linux + macOS | elke build |
| Unit/golden (UT) | XCTest (`swift test`) | Linux + macOS | elke build |
| Property (PT) | XCTest met een geseede generator (geen externe lib) | Linux + macOS | elke build (kort) / nachtelijk (lang) |
| Determinisme/replay (DT) | XCTest + replay-bestanden | Linux + macOS | elke build |
| Save/migratie (SV) | XCTest + fixtures | Linux + macOS | elke build |
| Exploit (EX) | XCTest-scenario's | Linux + macOS | elke build |
| Regressie (REG) | bevroren seeds + uitkomsten | Linux + macOS | elke build vanaf Fase 7 |
| Simulatie (SIM) | `swift run simulator` | Linux + macOS | handmatig / nachtelijk |
| UX (UX) | XCUITest + handmatige checklist | macOS | vanaf P2 |
| Performance (PF) | XCTest `measure`, Instruments | macOS | vanaf P2 |
| Speeltest (PLAY) | protocol + logboek | Mac | P3, Fase 8, Fase 10 |

---

## 3. Content-validatie (CV)
| ID | Controle | Fase |
|---|---|---|
| CV-01 | ID-formaat `<kind>.<snake>`; uniek over alle packs | 2 |
| CV-02 | Elke verwijzing (`unlock.ref`, vijandpool, baas, gearSet-stukken …) bestaat | 2 |
| CV-03 | Verplichte velden per kind (CATALOG §0.1) | 2 |
| CV-04 | Triggers, condities en effecten komen uit de gesloten vocabulaire (TECH §6) | 2 |
| CV-05 | Placeholders `{x}` ↔ sleutels in `balance` (beide kanten) | 2 |
| CV-06 | `requires` bevat alleen bestaande flags; effect met `requires` in een item zonder → `fallback` verplicht | 2 |
| CV-07 | Geen `core`-content met een EXPANSION-`requires`; lab-content alleen in de lab-pack | 2 |
| CV-08 | Tags alleen uit `tags.json`; resonantie-tags alleen op relics | 2 |
| CV-09 | Elke `die` heeft `identity`; **geen steen is strikt beter dan de Benen Steen** (elk vlak ≥ en ≥ 1 vlak > zonder nadeel → fout) (D22) | 3 |
| CV-10 | `contexts` ↔ triggers (bijv. `onCombo` vereist `combat`/`both`) | 3 |
| CV-11 | Lokalisatie EN + NL compleet voor alle sleutels (D17) | 2 |
| CV-12 | `deprecated.json`: elke oude ID heeft een bestaande fallback; geen ID uit v0.3/v1.0 verdwijnt (`--compare`) | 2 |
| CV-13 | Def-waarschuwing: vijand-Def > 60% van de gemiddelde held-slag op die verdieping (BALANCING §3.3) | 4 |
| CV-14 | Geen runbeloningsbron (drop- en beloningstabellen, vakjes, events, winkels, Tekens) verwijst naar een `relic.*` (D39) | 2 |
| CV-15 | Steenregels: vlakken (6, waarden binnen de plafonds), `pathFaces`, `rule`, `counters` (scope, plafond), slotkosten; `structure.startingDice`/`defaultPathDice` zijn bestaande heldstenen met de juiste context; argumenten van `dieValueAdd`, `setDieValue`, `dieCounterAdd` | 3 |
| CV-16 | Combinaties: context past bij de kind (`combo` = combat, `rite` = movement), geldig patroon, rang, getallen aanwezig; per profiel precies één terugval-rite en geen dubbele rangen | 3 |
| CV-17 | Gevechtsrecords: vijand (stats binnen de plafonds, ≥ `caps.enemyDiceMin` vijandstenen, traits/stages), baas (fase 1 zonder drempel, dalende `atHPPct`, `addDice`/`addStats`), `gearBase`/`gear` (slot, stats, archetype, ready basis, uniek effect), gezel (`balance.cooldown` ≥ 1, vaardigheid zonder budget) (F4-43..45); een baas vlucht nooit: `custom`-regel op een baas ∈ `BossRules.rules`, geen baas-`traits` (F4-77) | 4 |
| CV-18 | Argumenten van gevechtseffecten en -condities (gesloten sleutels, bereik, `{sleutel}`/`@pad` oplosbaar, ook in `fallback`); `custom` alleen boss/event/trait met de eigen ID; `subject: "opponent"` alleen bij triggers met één handelende kant (TECH §6.3, F4-21, F4-38..46) | 4 |
| CV-19 | **Sinds stap 5.4-2 (F5-48):** in elk profiel heeft elk gear-slot (wapen, schild, handschoenen, beenstukken) minstens één ready `gearBase`; anders weigert de validatie de content | 5 |

---

## 4. Unit- en golden tests (UT)
Golden = een vaste invoer met een vaste, met de hand uit BALANCING berekende uitkomst.
| Groep | ID's | Inhoud | Fase |
|---|---|---|---|
| RNG | UT-RNG-01..04 | reproduceerbaarheid per seed; onafhankelijke streams (een winkel-reroll verschuift de gevechtsworpen niet); Codable-state; uniformiteit (χ², sanity) | 2 |
| Basis | UT-JSON-01..05, UT-SHA-01..02 | canonieke JSON (volgorde-onafhankelijk, getallen, strikte parser, Codable-brug); SHA-256 tegen NIST-vectoren en incrementeel; 05: `Double` en fixed point door de save-route, waarde binair gelijk en canonieke tekst vast op Linux en macOS (Fase 4) | 2, 4 |
| Config | UT-CFG-01..07 | BalanceConfig laadt alle BALANCING-keys; profieloverlay; `Ruleset.validate()`; 04: schaaltabel per Stage/verdieping zonder libm (R-3), golden gehele getallen op beide platforms (Fase 4); 05–07 varianten via `with` (F4-90): bereiken alle `@`-verwijzingen en de baasdrempel, worden gevalideerd, eigen hash ook in `RunState` | 2, 4 |
| Dobbelstenen | UT-DIE-01..12 | slots 3→4→5 (D19), reserve 3, Tweeling = 2 slots, gravure ≤ 3 en vlak ≤ 9, herschikken, smelten = 20 goud, Graveertekens max 3, Vuist bij 0 stenen; 11: vloek, tellers en hun plafond; 12: EXP-bewerkingen (beitel, inleg, snoeien) alleen met de flag | 3 |
| Pipeline | UT-PIPE-01..13 | volgorde van de 7 stappen; Spiegel (ook alleen-spiegels); Tweeling; Zandloper; held- vs vijand-wijzigers; clamp 0–9; ★ kiest max schade (gelijk → laagste); natuurlijk max na gravure, vóór stap 4–5; 10: reroll (`rerollable`); 11: Prismasteen; 12: contextvlakken (Bloedsteen); 13: vijandstenen en Lotsteen | 3 |
| Combo | UT-COMBO-01..09 | elke Slagrite voor 1–6 stenen (tabelgedreven); 0 telt mee; geen wrap-around; beste rite = max schade, gelijk → hoogste rang; mult alleen op scorende stenen; verdeling vs `combo_odds.py`: exact over alle 6ⁿ worpen, plus Monte Carlo via de pipeline (±0,5 pp bij 10⁵ worpen); 09: Wegrites (EXP) | 3 |
| Stats | UT-STAT-01..06 | volgorde TECH §5.3; `(b+Σplat)×(1+Σpct)×Πmul`; plafonds; archetype ×1,2/×0,8; `StatBreakdown` | 4 |
| Slag | UT-STR-01..14 | trefkans + clamp; natuurlijk max mist nooit en crit (D20); crit-plafond 75%, CritDMG ×3; mult-plafond ×6/×8; Def-bodem 25%; schild; afronding half-away-from-zero; min 1; lifesteal → heal-pool 15%; Echo/Counter zonder natuurlijke crit (D29); geen counter op counter; slag-effecten invouwen (13); StrikeEvaluator (14) | 4 |
| Gevecht | UT-CMB-01..12 | rondevolgorde; initiatief (gelijk → held); Echo-accumulator; beslispunt drankje < 40%; drankje tussen rondes; statussen; bazen-fasen; sudden death (config); einde bij kill; 11 `onLowHP(p)` volgens F4-81 (strikt, één keer per daling, dood-check eerst, alleen de kant die zakt, elke drempel afzonderlijk, opnieuw na genezing, geneste schade één keer op elke recursiediepte); 12 bevestigde interpretaties F4-82..F4-86 (Echo-keuze en `onEcho` zonder slot, `addEcho` buiten de accumulator en binnen het plafond, worp-slagmodifiers op alle eigen slagen en de Echo maar niet op counters, statusdood zonder `onKill`, gezel-cooldown r + N, volgorde van de rondestart F4-66) | 4 |
| Vijanden | UT-ENM-01..07 | schaalformules (BALANCING §7.1); encounterkinds; traits (Bloedzuiger, Woest, Gepantserd); vijand-crit (D20, F4-25); vijand ≥ 1 steen; stats vastgelegd bij de start (R-4); statussen Schroei/Ketenvloek en aftellen (07) | 4 |
| Bazen | UT-BOSS-01..06 | HP/ATK (D21, schaduwen); fase 2/3 en overgang volgende ronde (F4-22); elke CORE-baasregel; immuniteit (F4-19); baas-rites en crit 5% | 4 |
| Budget | UT-BUD-01..06 | elke scope reset correct (01, Fase 3); recursiediepte 1 (02, Fase 3); stat-winst 3/verdieping; goud 60/verdieping; Asgloed 3/verdieping; Laatste Wake 1/run | 3–4 |
| Effecten | UT-EFF-xx | één golden test per effecttype en per `custom(id)` | 4–6 |
| Bord | UT-BRD-01..08 | 2d6-verdeling; wrap-around; passeren vs landen; Poort = verdieping voltooid; verversing 50%; bakens ≤ 10, schaduwen ≤ 4/5 (D30) | 5 |
| Vakjes | UT-TILE-01..05 | 01 Poort: passeren vs landen (+15 goud alleen bij landen, geen triggergoud), drankjeslading tot de capaciteit, heal tot max HP, Slagrij +1 op verdieping 4/8; 02 Stille Weg en nog niet gebouwde vakjes doen niets; 03 Zegenschrijn 1 uit 3 (ready, niet in bezit, nooit een stub; minder als er minder zijn); 04 Smeltkroes (gratis gravure, herschikken, smelten, overslaan, limieten); 05 Bloedpad (Stage-vijand uniform uit stream `board`, gevecht via `CombatSession`, `finishCombat`) | 5 |
| Encounters | UT-ENC-01..08 | Eenentwintig (bust/stand/gelijk); Bouwveld; Fortuinrad; winkelinflatie +10%; Nachtmarkt ×1,5; events (keuzegraaf, kosten) | 5 |
| Beloningen | UT-RWD-01..12 | **stap 5.4; 01..05 op het niveau van de rekenregels geïmplementeerd in 5.4-1, 05/07/08/09 voor de gear-generatie in 5.4-2, 05/10 voor de steenopties in 5.4-3, 03/04/05/06/10 voor de generator in 5.4-4 (`RewardTests`), 05/06/11/12 in de RunManager in 5.4-6 (`RewardRunTests`), hele runs in 5.4-7 (INT-RWD-01..05, `RewardIntegrationTests`); 10 aangevuld met F5-56 (geen element-stenen tot en met Fase 8):** 01 goudformule: vaste tabel Stage 1–4 × verdieping 1–10 uit BALANCING §8.1, identiek op Linux en macOS (F5-36); 02 gevechtsgoud buiten het triggerbudget: `goldFromTriggersThisFloor` ongewijzigd, volledige beloning ook bij een vol budget, wel in `stats.goldEarned` (F5-35, regressie); 03 kansen gear 30 % en steen 10 % afzonderlijk en onafhankelijk (vaste seeds, χ²); 04 vaste trekvolgorde, geen detailtrekking zonder drop, alleen stream `rewards` verandert (F5-38); 05 reproduceerbaar: dezelfde state geeft dezelfde beloning; 06 `shadow`, `champion`, `elite` en `boss` geven niets en trekken niets (F5-37); 07 gear-generatie: slot uniform (25 %), basis uniform binnen het slot, vaste trekvolgorde, nooit een stub (Toren- en Kliefschild nooit) (F5-39); 08 gear-regels: vaste tabel (stat × zeldzaamheid × verdieping × Stage) met de halve duizendsten (40,5 → 41; 67,5 → 68), dolk zonder primaire regel, bonusregels zonder primaire en zonder dubbele stat, aantal per zeldzaamheid, archetypefactor niet in de regel en niet dubbel toegepast (F5-40); 09 legendarisch wordt zeldzaam, het Kroonzwaard dropt nooit, effectieve verdeling (F5-41); 10 steenpool (ready, held, `unlock: default`, ruleset), zeldzaamheid eerst omlaag en dan omhoog zonder extra trekking, geen dubbele opties, kleine en lege pool (F5-42, F5-50); 11 acties in fase `reward`: gear eerst, uitrusten bij leeg en bezet slot, weggooien, steen kiezen of overslaan, bij `noRoom` alleen overslaan (F5-43); 12 elke keuze apart opgeslagen: na een crash op elke `WriteStep` of hervatten wordt geen keuze herhaald (F5-43) | 5 |
| Winkel | UT-SHOP-01..12 | **stap 5.5 (F5-59..F5-68); 01..03 geïmplementeerd in 5.5-1 (`ShopTests`), 05 deels in 5.5-2 voor de generatoren (`RewardStreamTests`), 04/05/06 voor de ShopGenerator in 5.5-3 (`ShopGeneratorTests`), 07..12 in de run in 5.5-6 (`ShopRunTests`).** 01 vaste prijstabel: alle itemsoorten × k = 0..5 × Smous/Nachtmarkt, exacte rekenkunde, één afronding half weg van nul, geen `Double` (F5-61); 02 gravure n = 0..2 (30/45/68, ×1,5 in de Nachtmarkt) met inflatie, en de overloopbewaking; 03 rerollprijs 10, 15, 20, … zonder inflatie of marktfactor; 04 trekvolgorde van het aanbod en de reroll nagespeeld (stenen: zeldzaamheid, zoeken, index; gear: zeldzaamheid → slot → basis → bonusregels; F5-62); 05 alleen de stream `shop` verandert, dezelfde streamstand geeft hetzelfde aanbod; 06 Nachtmarkt-gear ongewoon+, geen element-stenen (F5-56), geen dubbele steen per aanbod, `die.soul` nooit; 07 Smous precies op verdieping 3/6/9 actief, anders Stille Weg; landen opent, passeren niet; elke landing een nieuw bezoek; 08 legale acties: te weinig goud, `noRoom`, volle drankjescapaciteit, één drankje per bezoek, gravurelimieten, verkocht, `leaveShop` altijd; 09 inflatie per aankoop (ook gravures), opnieuw bij een nieuw bezoek, reroll telt niet mee; 10 Nachtmarkt ×1,5 op alles en nooit een reroll; 11 elke actie één opgeslagen stap, crash op elke `WriteStep` verwerkt een aankoop nooit twee keer (F5-65); 12 een aankoop, gravure of vertrek trekt niets, een reroll alleen `shop`, alleen niet-verkochte plaatsen | 5 |
| Events | UT-EVT-01..15 | **stap 5.6 (F5-78..F5-90); 01..05 geïmplementeerd in 5.6-1 (`EventCycleTests`), 06..15 op uitkomstniveau in 5.6-2 (`EventRulesTests`, `EventStreamTests`); het Dief-gevecht en de Ketenvloek in een run volgen in 5.6-5/5.6-6.** 01 binnen een cyclus geen herhaling (elk toegestaan event precies één keer per cyclus, ook over meerdere cycli; `used`/`last` volgen de cyclus; de volgorde van de toegestane lijst doet er niet toe); 02 een nieuwe cyclus begint niet met het laatste event (`used` bevat daarna alleen het nieuwe event; twee events wisselen strikt af); 03 één toegestaan event herhaalt met precies één trekking uit `events` per keer, geen toegestaan event trekt niets en wijzigt niets; 04 een niet meer toegestaan event wordt overgeslagen, oude ID's in `used` beëindigen de cyclus niet en worden niet opgeschoond, een oude `last` sluit niets uit, een nieuw toegestaan event komt in de lopende cyclus (F5-88); 05 alleen `events` beweegt (de zes andere streams bit-identiek), dezelfde stand geeft hetzelfde event, de goede en de slechte cyclus zijn onafhankelijk, uniforme trekking (vaste seeds 0..<6000, χ² < 20,52 bij df 5 en < 18,47 bij df 4 voor de eerste trekking van een nieuwe cyclus). 06 HP en heling als percentage van max HP, half van nul af afgerond, verlies nooit onder 1 HP, eventgoud buiten het triggerbudget en in `goldEarned`; 07 legaliteit: goudkosten alleen met genoeg goud (geen gedeeltelijke betaling), een optie zonder mogelijk effect is niet legaal, een event zonder legale optie wordt niet getrokken en wijzigt de cyclus niet (F5-89 P4, F5-90; over 60 gevarieerde standen heeft elk trekbaar event in beide pools een legale keuze en elke legale keuze slaagt); 08 eenvoudige events; 09 Zingende Put en Verdorde Zegen (uniform); 10 Kaars in het Raam: twee zegens uit `events`; 11 Vergeten Graf (minstens ongewoon, eerlijke munt, vaste zeldzaamheid); 12 Oude Smid (zeldzaamheid +1 tot zeldzaam, 15 vlakparen per Slagrij-steen, gravure of overslaan alleen bij de limiet); 13 De Scheve Teerling: hoogste vlak, laagste index bij gelijkspel, alleen stenen die de vloek echt verlaagt, uniform (F5-90); 14 Ketenvloek en Dief op uitkomstniveau; 15 alleen `events` beweegt, alleen willekeurige keuzes trekken, dezelfde stand geeft hetzelfde resultaat, een mislukte keuze wijzigt niets, `rewards` bit-identiek (vastgelegde vingerafdruk) | 5 |
| Run | UT-RUN-01..08 | state machine; **UT-RUN-02: elke actie ∈ `legalActions()` slaagt, elke andere gooit**; afrekening; Runscore; statistieken | 5 |
| Meta | UT-PROG-01..08 | **UT-PROG-01: alleen Settlement muteert ProfileState**; trainingskosten 20×1,22ⁿ; Erfstenen; Taxateur-duplicaten → ster; gezelniveaus; Zuivere Run | 7 |
| Expansion | UT-EXP-xx | per module (X1–X9): flag uit = geen effect; fallback; budgetten; Wegrite-ladingen ≤ 3 | 8 |
| Langetermijn | UT-LT-01..08 | Asniveaus cumulatief; prestatie-voorwaarden; codex; dagelijkse seed (D34) | 9 |
| Lint | UT-LINT-01..03 | 01: geen numerieke literals in `Combat/`, `Effects/`, `Board/` (sinds Fase 5 stap 5.1) `Run/` (sinds stap 5.2) en `Rewards/` (sinds stap 5.4-1) en `Shop/` (sinds stap 5.5-1) buiten BalanceConfig (TR-7); 02: geen `for … in` over `Dictionary`/`Set` in `Combat/`, `Effects/` zonder `sorted` (heuristisch, TR-8); 03 (sinds stap 5.4-6, F5-33, F5-57; scant alle `Sources/`, met een tandentest): `RunState.finishCombat()` en `CombatSession.finish(savingTo:)` worden in `Sources/` alleen aangeroepen in `Combat/CombatFinish.swift`, `Run/RunManager.swift` en `Persistence/GoldenRecords.swift` | 4 |

---

## 5. Property-, determinisme- en savetests
### 5.1 Property (PT)
| ID | Eigenschap |
|---|---|
| PT-01 | Elke worp: definitieve waarde ∈ [0, 9]; aantal waarden = aantal slots |
| PT-02 | ComboDetector is onafhankelijk van de volgorde van de stenen |
| PT-03 | Gravure verhoogt nooit de waarde boven 9 en verlaagt nooit een waarde |
| PT-04 | Een run met een willekeurige legale actiereeks eindigt altijd (≤ N acties), zonder crash |
| PT-05 | Invarianten na elke actie: HP ≤ max HP, goud ≥ 0, slots ≤ max, Graveertekens ≤ 3, bakens ≤ 10 |
| PT-06 | Geen enkele stat overschrijdt zijn plafond na een willekeurige combinatie van content |
| PT-07 | Elk willekeurig gevecht (rij, build, vijand) eindigt binnen een begrensd aantal rondes |
| PT-08 | Na elk gevechtsevent de invarianten A1–A8 van TECH §5.2: RunState-invarianten (0 ≤ HP ≤ max HP, schild ≥ 0 …), passieve heal ≤ 15% per ronde, mult ≤ multCap, crit ≤ 75%, trefkans binnen [min, max], geen negatieve schade, counter alleen direct na een counterbare slag van de tegenstander en nooit op een counter, sudden-death-factor op elke slag en gezelschade, Echo ≤ 1 per ronde, drankje ≤ 1 per ronde en ladingen binnen [0, capaciteit], geen budget overschreden, Laatste Wake ≤ 1 per run. Een schending noemt eventindex, ronde, cursor, het event en de code met waarden |
| PT-09 | Opslaan en laden op een willekeurig bewaarpunt (ronde, beslispunt, einde) geeft een identiek vervolg |
| PT-10 | Willekeurig gegenereerde geldige v1-RunStates migreren naar v2, decoderen en voldoen aan de v2-invarianten |

### 5.2 Determinisme en replay (DT)
| ID | Test |
|---|---|
| DT-01 | Dezelfde seed + dezelfde acties ⇒ byte-identieke `RunState` |
| DT-02 | Een gevecht met dezelfde seed ⇒ identieke `[CombatEvent]` |
| DT-03 | Uitvoer identiek op Linux en macOS (golden replay) |
| DT-04 | Opslaan → laden → doorgaan ⇒ identiek aan zonder opslaan (na elke actie) |
| DT-05 | Een winkel-reroll verandert de volgende gevechtsworp niet (streams); op streamniveau in UT-RNG-02, op generatorniveau in 5.5-3 en in de run in 5.5-6 (`ShopRunTests`, F5-62, F5-76) |
| DT-06 | Replaybestanden van eerdere versies spelen af met de juiste contentHash (of geven een duidelijke fout) |
| DT-07 | Dagelijkse seed: dezelfde datum ⇒ dezelfde Stage, modifiers en seed |
| DT-08 | Dobbelstenen: dezelfde seed + state ⇒ dezelfde worpen; opslaan/laden ertussen verandert niets; golden worpen (Linux = macOS) |
| DT-09 | Hervatten = onafgebroken op elk bewaarpunt, via echte SaveManager-bytes en een nieuwe ContentDatabase: identieke events na het bewaarpunt, eind-`RunState`, alle 7 RNG-streams en budgetten; aantal events per trigger gelijk |
| DT-10 | Twee aparte processen (`cinder-tool simulate-combat --seed …`) geven byte-identieke uitvoer en eind-save. De `cinder-tool` komt uit dezelfde build als de tests (map van de testbundel, of `CINDER_TOOL`); ontbreekt hij, dan faalt de test (F5-29) |
| DT-11 | `advance(until: .end)` = herhaald `.nextDecision` met de automatische regel (F4-33) |
| DT-12 | Golden gevechten (normaal, schaduw, baas met fasen, verdieping 1/5/10, Stage 1–3) gelijk op Linux en macOS. Stap 9.5a: Stage 1 met vijf gevechten (besluit C); Stage 2–3, elites en het schaduwgevecht volgen zodra ze `ready` zijn (O-15 besloten met (a): het schaduwgevecht komt erbij zodra `enemy.shadow_warden` ready is, Fase 5). macOS-run stap 9.5b: DT-12, DT-13 en INT-05 gelijk aan de committed golden bestanden |
| DT-13 | Golden save-bytes van een vast gevecht, byte-identiek op Linux en macOS (stap 9.5a: `run_v2.json` laden → opslaan geeft dezelfde bytes, het recept schrijft dezelfde bytes, en het golden vervolg met SHA-256 per bewaarpunt) |

### 5.3 Save en migratie (SV)
| ID | Test |
|---|---|
| SV-01 | Round-trip RunState, ProfileState, Settings |
| SV-02 | Checksum-fout ⇒ `.bak` geladen |
| SV-03 | `.bak` ook kapot ⇒ quarantaine + melding; het profiel blijft intact |
| SV-04 | Atomisch schrijven: onderbreking na `.tmp` laat het oude bestand intact |
| SV-05 | Nieuwere schemaversie ⇒ niet laden, niet overschrijven |
| SV-06 | Migratieketen v1 → huidig met fixtures van elke versie; vanaf stap 9.5b zijn de fixtures bevroren: hun SHA-256 staat vast in `SaveFixtures.frozen` en de generator overschrijft ze nooit, ook niet met `--force` (F4-80) |
| SV-07 | Verouderd ID ⇒ vervanger uit `deprecated.json`, gelogd; een run met een onbekend ID is incompatibel (stap 9.2) |
| SV-08 | Lege/ontbrekende bestanden ⇒ nieuw profiel zonder crash |
| SV-09 | Mid-combat opslaan na elke ronde |
| SV-10 | Laden mid-combat ⇒ identiek vervolg (RNG in CombatState) |
| SV-11 | `activeRunID`: een verdwenen run telt als opgegeven, nooit dubbel |
| SV-12 | Extensieblobs ontbreken ⇒ standaardstate |
| SV-13..16 | Profielmigraties: training, Erfstenen, relic-sterren, prestaties/codex |
| SV-17 | Aangepaste stenen (gravures, tellers per vlak, herschikking, beitel, inleg, vloek, Voortekenslot) overleven opslaan/laden; de dobbelsteenvelden zijn in v2 ongewijzigd (`run_v1` laadt met alleen de melding `migrated(1→2)`) |
| SV-18 | CombatState v2 met elk veld gevuld: opslaan → laden → opslaan geeft byte-identieke canonieke JSON |
| SV-19 | Migratie v1 → v2 golden: `run_v1.json` → vaste verwachte v2-JSON; puur (twee keer = zelfde uitvoer); geen v1-veld verdwijnt zonder vermelding |
| SV-20 | Crash bij elke `WriteStep` met een v1-primaire en een v2-save: daarna laadt óf de oude (gemigreerde) óf de nieuwe state |
| SV-21 | Kapotte migratiestap: checksum-geldige bestanden worden gekopieerd, niet verplaatst; melding `.incompatible`; na herstel laadt dezelfde save (P-1) |
| SV-22 | Invariantschending in CombatState (HP > max, onbekende cursor, schild < 0, budget boven max) ⇒ corrupt → `.bak` (stap 2: HP, cursor, schild, vijandstenen, negatieve budgettelling; "budget boven max" heeft de contentlimieten nodig en volgt met de effectmotor) |
| SV-23 | Andere `balanceHash` bij het laden ⇒ melding `balanceHashChanged`; laden toegestaan |
| SV-24 | Lege of afgekapte primaire save + geldige `.tmp` nieuwer dan `.bak` ⇒ `.tmp` geladen en gepromoveerd; ongeldige `.tmp` ⇒ `.bak`, `.tmp` verwijderd (P-3) |
| SV-25 | Schemavingerafdruk van `RunState` v2: elk veldpad met zijn JSON-soort (uit `run_v2.json` met elk veld gevuld) is gelijk aan `Fixtures/schema/run_v2_fields.txt`; een hernoemd, verwijderd, van type veranderd of toegevoegd veld faalt met de paden (F4-80). **Sinds stap 5.2 (F5-14):** `run_v2_fields.txt` is zelf vastgepind (SHA-256) en ongewijzigd; de huidige v3 heeft `run_v3_fields.txt`, dat alle regels van v2 bevat en alleen velden toevoegt die `v2ToV3Changes` noemt; tot het bevriezen in 5.11 mag v3 alleen groeien |
| SV-26 | Migratie v2 → v3 golden (F5-05, F5-16): `run_v2.json` → `saves/run_v2_migrated_v3.json`; puur; alleen `schemaVersion` verandert (bord, RNG en gevecht blijven); elk v3-veld staat in `v2ToV3Changes`; geen v2-veld verdwijnt; een payload met een v3-veld of een onbekende fase wordt geweigerd; de keten v1 → v3 werkt |
| SV-27 | Geen RNG bij migratie en laden; het bord komt uit de eerste stap (F5-10, F5-15, F5-16): RNG en bord zijn na laden en migreren gelijk aan het bestand; een nieuwe en een als v2 opgeslagen, gemigreerde run met dezelfde seed krijgen in `beginRun` hetzelfde bord, en dat staat na die ene stap als v3 op schijf; een gemigreerd v2-bord wordt bij `beginRun` vervangen met behoud van positie, bakens en schaduwen; een crash bij elke `WriteStep` van de eerste stap geeft bij herhalen exact hetzelfde bord |
| SV-28 | De v2-kopie (F5-08): na een geslaagde migratie bestaat `<naam>.v2` met exact de gelezen bytes, ook na meerdere saves; een bestaande kopie wordt nooit overschreven; een mislukte kopie (fout na elke `PreserveStep`) laat de load falen met `preservationFailed`, zonder halve kopie, en een volgende poging slaagt; een achtergebleven tijdelijk bestand wordt opgeruimd; een opslagfout bij elke `WriteStep` raakt de kopie niet; een kapotte migratie maakt geen kopie (P-1); de kopie wordt nooit geladen; een nieuwere versie (v4) wordt niet geladen en niet overschreven |
| SV-29 | v3-invarianten en contentcontrole: fase `movementPreview` ⇔ `pendingMove`; `shopIndex` wijst naar de Smous; positie binnen het bord; zonder bord positie 0; een verschoven hoek of een niet-vakje wordt inhoudelijk geweigerd en een RunManager neemt zo'n run niet aan; een mislukte save houdt de stap in het geheugen en `persist` slaat precies die state op zonder de stap te herhalen; een opgeslagen Zegenschrijn-keuze wordt niet tegen de huidige `blessingChoiceCount` gecontroleerd (F5-72, issue #28); een gewijzigde `boardSize` maakt een lopende run met een gegenereerd bord incompatibel met één eigen melding (F5-73, issue #35); een run met `floor > floorsPerStage` is incompatibel met één eigen melding, de laatste verdieping blijft speelbaar en een verhoging is toegestaan (F5-74, issue #36) |
| SV-30 | `pendingReward` en de fase `reward` (F5-31, F5-34, F5-54): opslaan en laden byte voor byte (load → save gelijk), laden trekt en berekent niets; afwezige velden blijven weg in de canonieke JSON (geen `pendingReward` buiten de fase, geen `gear` of `dieOptions` zonder aanbod, nooit goud); de trekvolgorde van de opties blijft; invarianten (fase ⇔ veld, lege beloning, lege, herhaalde of meer dan twee opties, herhaalde stat, regel ≤ 0, herhaalde affix); contentcontrole (onbekend, stub, verkeerde soort, mythisch, onbekende stat, primaire stat niet eerst, onbekende affix, vijand- en systeemsteen, ruleset), ook zonder BalanceConfig; een gewijzigde balans of contenthash: waarden blijven, alleen de melding; een aangeboden record dat stub werd: incompatibel (P-1), bestand blijft; manipulatie: gewijzigde bytes → `corrupt/`, gewijzigde waarden met geldige checksum → back-up geladen, primair bewaard; **sinds F5-55:** een onbekende sleutel in `pendingReward`, `gear` of `gear.lines[]` → incompatibel (P-1), de toegestane sleutels zijn precies de opgeslagen, `null` blijft afwezig, onbekende sleutels buiten `pendingReward` houden hun regels; legendarische uitrusting in de beloning geweigerd (ook zonder BalanceConfig), een gedragen legendarisch stuk niet |
| SV-31 | `pendingShop` en de fase `shop` (stap 5.5-4, F5-63, F5-65, F5-71; geïmplementeerd in `ShopSaveTests`): round trip byte voor byte en canonieke JSON; laden trekt en berekent niets; prijzen, aanbod, k, r, verkocht en factoren blijven bij een gewijzigde balans- of contenthash gelijk; P-1 voor records die niet meer ready zijn; invarianten (fase `shop` ⇔ `pendingShop`) en manipulatie; een onbekende sleutel (ook genest) → incompatibel; een v2-payload met `pendingShop` of fase `shop` wordt geweigerd |
| SV-32 | Fase `event`, `pendingEvent`, `eventCycles`, `curses` en de Dief (`thief`, `stolenGold`) (stap 5.6-3, F5-91; geïmplementeerd in `EventSaveTests`): round trip byte voor byte en canonieke JSON (geen lege pool, geen leeg veld, geen `stolenGold` buiten de Dief); de bestaande fixtures en golden-bestanden byte-identiek; invarianten rechtstreeks en via de SaveManager (back-up geladen, slechte primaire bewaard); contentcontrole met de regel van de uitvoerbare optie (V2: zonder legale optie incompatibel, nooit een andere keuze); strikte sleutels (V4); laden, migreren en valideren trekken en wijzigen niets; een crash bij elke schrijfstap laat een hele stand achter; de tijdelijke paden van `event` en `thief` |

---

## 6. Simulatie (SIM)
Simulator: TECH §12. Elk rapport bevat commit, BalanceConfig-hash, contentHash, profiel, bot, aantal
runs en seeds. Minimaal 10.000 runs per configuratie, tenzij anders vermeld; 95%-betrouwbaarheids-
intervallen worden gerapporteerd.
| ID | Vraag | Doel (BALANCING §1) | V |
|---|---|---|---|
| SIM-01 | Winstkans Stage 1 voor een nieuw profiel | G6: 20–35% | — |
| SIM-02 | Rondes per gevecht en HP-verlies; baasduur. **Gemeten** (stap 10, `reports/sim-2026-12-03-5a587fb/`, n = 10.000): rondeschade 7/7 binnen ±2 % van `round_ev.py`; G5 gehaald; G3 deels (Asgeest 1,74 rondes, O-17); G4 niet gehaald (baas 5,71 rondes, winst 14,5 %, O-16); BALANCING §13.1. Nulmeting goedgekeurd (gebruiker) | G3–G5: 2–4 / 7–12 rondes; 10–20% | V-03, V-05 |
| SIM-03 | Winstkans per archetype (13) | G8: 35–60%; geen > 1,3× gemiddelde | V-02 |
| SIM-04 | Sudden death (O-3, voorlopig besluit: aan, ronde 12 / baas 20, +15 %): (1) vergelijk **aan en uit** (en startronde 10/12/14) met dezelfde seeds; (2) hoe vaak sudden death bereikt wordt, **apart voor gewone vijanden en bazen**; (3) **welke builds** erdoor geraakt worden (per Slagrij en buildlaag, zoals de INT-05-matrix: defensief/sustain, counter, crit, Vuist); (4) het effect op winstkans, gevechtsduur en HP-verlies bij gewone vijanden en bij bazen; rapport met aanbevelingen. **Voorlopig gemeten** op gevechtsniveau (stap 10, F4-87 c, 20 herhalingen per INT-05-cel per profiel): gewone vijanden 12/20 tegenover uit 0,4 % (core) / 0,1 % (expanded) andere uitkomst, > 12 rondes 11,8 % / 8,4 % (boven het doel); bazen bereiken ronde 20 nooit. Definitief na Fase 5 | gevechten > 12 rondes < 5%; **uitkomst beslist O-3** | V-04 (O-3) |
| SIM-05 | Variantiedecompositie van de schade: dobbelstenen/rites/vlakken vs stats | G9: ≥ 50% | V-01 |
| SIM-06 | Economie: restgoud, Asgloed-gebruik, budget-hits | restgoud 10–20% | V-07 |
| SIM-07 | Winst-delta per item (met/zonder) en per resonantie | G10: ≤ +15 pp | V-08, V-10 |
| SIM-08 | Meta-curve: winstkans per aantal gespeelde runs; tijd tot max training | G7; geen grind | V-09 |

---

## 7. Exploittests (EX), één per OP-scenario (CONTENT_AUDIT §OP)
| ID | Scenario | Verwacht |
|---|---|---|
| EX-01 | OP-01: Kroon + Spiegel + Rouwkroon + Bloedcontract | mult ≤ ×6/×8 per slag |
| EX-02 | OP-02: Lifesteal + Regen + Kaarsmot + Moskelk tegen een baas | passieve heal ≤ 15% max HP per ronde |
| EX-03 | OP-03: Tweelingmunt + dubbels | ≤ 3 stat-stappen per verdieping |
| EX-04 | OP-04: Gouden Steen + Zevenster + Raaf | goud uit triggers ≤ 60 per verdieping; inflatie werkt. **Deels in 5.4 (F5-44):** runtest met de `onKill`-gouden steen: ≤ 60 per verdieping, reset per verdieping, gevechtsgoud niet in het budget maar wel in `stats.goldEarned`; Zevenster en padgoud (`onMovementRoll`) later |
| EX-05 | OP-05: crit-stapeling | crit ≤ 75%, CritDMG ≤ ×3 |
| EX-06 | OP-06: Counter-ketens | geen counter op een counter; ≤ 40% |
| EX-07 | OP-07: Laatste Wake + lage HP | 1× per run; Bloedsteen nooit onder 1 HP |
| EX-08 | OP-08: slots | ≤ 5/6; Tweeling = 2 |
| EX-09 | OP-09: Zielensteen farmen | ≤ +2 |
| EX-10 | OP-10: dobbelstenen van vijanden verwijderen | vijand ≥ 1 steen; bazen immuun |

## 8. Regressie (REG)
| ID | Test |
|---|---|
| REG-01 | CORE-baseline: 500 bevroren seeds in profiel `core` met bot `greedy` ⇒ identieke uitkomsten (bevroren aan het einde van Fase 7); wijziging alleen met een DECISION_LOG-verwijzing |
| REG-02 | `lab`-features uit ⇒ `expanded`-uitkomsten identiek; lab-pack laadt niet buiten `.lab` |

## 9. UX en performance
| ID | Test |
|---|---|
| UX-01 | XCUITest-smoke: elke knop op elk scherm leidt tot een geldige actie of navigatie (geen dode knoppen) |
| UX-02 | Een knop is actief ⇔ zijn actie staat in `legalActions()` |
| UX-03 | Sneltoetsen (GAME_DESIGN §15) |
| UX-04 | EN/NL: geen ontbrekende of afgekapte teksten bij 1100×720 |
| UX-05 | Reduce Motion, audio uit, snelheid 1×/2×/4×/direct |
| UX-06 | Uitleg: elke stat, worp en slag heeft een tooltip met de breakdown/trace |
| PF-01 | Bord en gevecht ≥ 120 fps op Apple Silicon (ProMotion), ≥ 60 fps minimum |
| PF-02 | Rite-evaluatie met 6 stenen en 2 ★ < 1 ms |
| PF-03 | Opstarten (incl. contentvalidatie in release) < 2 s |
| PF-04 | Autosave < 20 ms, niet op de main thread blokkerend |
| PF-05 | Simulator ≥ 1.000 runs per minuut (core, één kern) |

## 10. Speeltests (PLAY)
Protocol: vaste opdracht, notities per run (duur, begrip, momenten van verveling/frustratie, keuzes die
"vanzelf" gaan), een korte vragenlijst (1–5). Logboek: `reports/playtest-<datum>.md`.
| ID | Wanneer | Vraag | V |
|---|---|---|---|
| PLAY-01 | P3 (vertical slice) | Voelt Dobbelslag actief en begrijpelijk? Zijn rites en traces leesbaar? | V-06 |
| PLAY-02 | Fase 8 | Voegen Asgloed en Wegrites echte keuzes toe zonder het tempo te breken? | V-07 |
| PLAY-03 | Fase 10 | Runduur 25–40 min; meta-tempo zonder grind | G1, V-09 |

---

### 5.4 Integratie (INT)
| ID | Test |
|---|---|
| INT-01 | Expanded van begin tot eind: content laden + valideren → BalanceConfig → `RunFactory` → profiel/instellingen → opslaan → laden ⇒ identiek, zonder meldingen |
| INT-02 | Dezelfde keten voor core, expanded en lab; contenthash per profiel verschillend |
| INT-03 | Twee onafhankelijke ketens schrijven byte-identieke bestanden; de RNG van een geladen run loopt identiek door |
| INT-04 | Dobbelsteenketen per profiel: content → validatie → run → Smeltkroes/Slagrij → pipeline 1–7 → rite en events → opslaan → laden |
| INT-05 | Combinatiematrix: Slagrijen × buildlagen (zegeningen, relics, gear, gezel) × tegenstanders (Stage 1, CORE-bazen) × profiel `core`/`expanded`: invarianten per cel, golden uitkomst voor een deel |
| INT-06 | Run → gevecht → opslaan op een bewaarpunt → "herstart" (nieuwe SaveManager, ContentDatabase, BalanceConfig) → afmaken ⇒ identiek aan onafgebroken |
| INT-SHOP-01..05 | Stap 5.5-7 (F5-66, F5-77; `ShopIntegrationTests`): 01 hele runs met winkelstrategieën en een audit na elke stap (goud: verdiend − uitgegeven = verschil; uitgaven alleen in fase `shop`; `shop` trekt alleen bij openen en reroll); 02 onafgebroken = opgeslagen en hervat na elke stap, ook in fase `shop`; 03 crashes op elke `WriteStep` bij elke winkelstap; 04 RNG-reproduceerbaarheid; 05 onafhankelijkheid: een verschoven `shop`-stream met "alleen vertrekken" verandert niets anders, en `rewards` blijft bit-identiek; EX-04 en INT-RWD-01..05 blijven groen |

## 11. CI en definitie van groen
- Elke build: CV + UT + PT (kort) + DT + SV + INT + EX (+ REG vanaf Fase 7) op Linux en macOS.
- **CI: `Tools/ci_fast.sh`** (F5-27, goedgekeurd 2026-12-04; Linux en macOS groen, op de Mac 44 s). Sinds
  F5-28 is dit de **enige** CI: de oude referentie `Tools/ci.sh` (`swift test` in debug, één test tegelijk,
  ~12 minuten, telde overgeslagen tests als geslaagd) is uitgefaseerd en verwijderd.
- `Tools/ci_fast.sh` draait dezelfde tests en validaties in ongeveer een minuut:
  - één build van de tests in release (`-c release -Xswiftc -enable-testing`), daarna geen nieuwe build
    meer; DT-10 gebruikt de `cinder-tool` uit diezelfde build (F5-29);
  - **parallel per testklasse** (één werker per CPU-kern, de testbundel direct aangeroepen, een volledig
    XCTest-log per klasse); `SaveV2FreezeTests` daarna **serieel** (F5-27 optie A; sinds
    F5-30 controleert de test alleen zijn eigen tijdelijke map, de seriële ronde blijft tot een ander besluit);
  - **inventaris:** `swift test list` moet gelijk zijn aan de `func test…()`-declaraties per testtarget, en
    elke test uit de inventaris moet precies één keer geslaagd zijn. Een gefaalde, overgeslagen
    (`XCTSkip`), afgebroken, dubbele of niet-vermelde test maakt de CI rood (`Tools/ci_testcheck.py`, met
    een zelftest op synthetische Linux- en macOS-logs);
  - een unieke werkmap via `mktemp`; `CINDER_WRITE_GOLDEN` moet uit staan.
- **Bewijs van gelijkwaardigheid (F5-27, afgerond; het script is bij F5-28 verwijderd):** `Tools/ci_compare.sh [N]` draaide de oude
  `Tools/ci.sh` en N keer `Tools/ci_fast.sh` en vergeleek de uitkomst per test, de telling per target, de contentvalidatie met
  contenthashes, en een momentopname van de werkmap vooraf en achteraf (geen golden- of fixturebestand
  gewijzigd); de vergelijking was gelijk.
- Nachtelijk: PT (lang) en een SIM-smoke (1.000 runs, geen pass/fail, wel trendbewaking).
- **Groen** = alle tests geslaagd, geen nieuwe waarschuwingen van de ContentValidator, geen
  gewijzigde REG-uitkomsten zonder beslissing.
- Een faserapport (DEVELOPMENT_ROADMAP) bevat de echte testuitvoer en het aantal geslaagde/gefaalde tests.

## 12. Koppeling V → test
| V | Vraag (DECISION_LOG §6) | Tests |
|---|---|---|
| V-01 | dobbelsteenaandeel ≥ 50% | SIM-05 |
| V-02 | archetypen 35–60% | SIM-03 |
| V-03 | baasduur 7–12 rondes | SIM-02 |
| V-04 | sudden death (O-3) | SIM-04 |
| V-05 | HP-verlies f1 10–20% | SIM-02 |
| V-06 | Dobbelslag actief genoeg | PLAY-01 |
| V-07 | Asgloed schaars genoeg | SIM-06, PLAY-02 |
| V-08 | resonantie niet verplicht | SIM-07 |
| V-09 | geen grind | SIM-08, PLAY-03 |
| V-10 | geen item > +15 pp | SIM-07 |

## 13. Status per test-ID (Fase 3)
Alleen wat werkelijk als test bestaat en geslaagd is: Fase 2 69/69 op Linux x86_64 en macOS arm64 (2026-12-02);
Fase 3 147/147 op Linux x86_64 en macOS arm64 (2026-12-03). Alle andere ID's in dit
document zijn nog **ontwerp**.
| ID's | Status | Testbestand |
|---|---|---|
| UT-RNG-00..04, DT-05 (in UT-RNG-02), DT-07, golden streamreeks | ✅ geslaagd | `RNGTests` |
| UT-JSON-01..04, UT-SHA-01..02, ContentID-formaat | ✅ geslaagd | `FoundationTests` |
| CV-01..12, CV-14, LOAD, alle packs geldig, 387 ID's | ✅ geslaagd | `ContentTests` |
| UT-CFG-01..03, 05..07 (F4-90), CapPolicy, merge | ✅ geslaagd | `RulesTests` |
| CV-17, CV-18, UT-CFG-01 (gevechtssleutels `enemy.*`, `suddenDeath.mode`), referentieset en CORE-traits/-bazen `ready` | ✅ geslaagd (Fase 4 stap 1) | `CombatSchemaTests` |
| SV-01 (+ RunFactory, canonieke encoding) | ✅ geslaagd | `SaveSchemaTests` |
| SV-02..08, SV-12, invariant = corrupt | ✅ geslaagd | `PersistenceTests` |
| INT-01..03 | ✅ geslaagd | `IntegrationTests` |
| CV-15, CV-16, dobbelsteencontent `ready`, lint: geen content-ID's in `Dice/` | ✅ geslaagd | `DiceSchemaTests`, `DiceContentTests` |
| UT-DIE-01..03, 08..10 | ✅ geslaagd | `DiceLoadoutTests` |
| UT-DIE-04..07, 11..12 | ✅ geslaagd | `CrucibleTests` |
| UT-PIPE-01..04, 06, 08..10, 12..13 | ✅ geslaagd | `RollPipelineTests` |
| UT-COMBO-01..09, UT-PIPE-07, 11 | ✅ geslaagd | `ComboDetectorTests` |
| UT-PIPE-05, UT-BUD-01..02 | ✅ geslaagd | `DiceModifierTests` |
| PT-01..03 | ✅ geslaagd | `DicePropertyTests` |
| SV-17, DT-08, INT-04 | ✅ geslaagd (Linux en macOS; golden worpen gelijk; SV-17 aangepast aan v2 in Fase 4 stap 2) | `DiceIntegrationTests` |
| UT-STAT-01..06 (01 basis en laagvolgorde, 02 formule en afronding, 03 bodems en plafonds via CapPolicy, 04 archetype, 05 bronnen: relic-sterren, gezel, zegeningen, wat niet telt, 06 vijand en TimedModifiers), UT-LINT-01..02 | ✅ geslaagd (Fase 4 stap 3, Linux en macOS); lint loopt in elke volgende stap mee | `StatStackTests`, `LintTests` |
| DT-09..11, hervattingscontract, scenariobouwer, harnas faalt bij state buiten RunState | ✅ geslaagd (Fase 4 stap 2a met het proefgevecht; sinds stap 7 met de echte regels: `CombatEngine` in audit-modus, Linux); DT-09 blijft de acceptatie van elke volgende stap | `CombatResumeTests`, `ResumeHarness`, `CombatEngineTests` |
| SV-18..24, PT-10, UT-JSON-05, P-2-stapvolgorde | ✅ geslaagd (Fase 4 stap 2, Linux en macOS; SV-22 zonder "budget boven max") | `SaveV2Tests` |
| UT-EFF-01..17 (01 elke afhandeling + `notYet`, 02 luisteraarvolgorde, 03 condities, 04 statAdd getriggerd, 05 statMul voorwaardelijk passief, 06 heal, 07 addShield + recursie, 08 selfDamage, 09 gainGold, 10 dieCounterAdd, 11 applyStatus, 12 removeEnemyDie, 13 surviveLethal, 14 slag-effecten, 15 dealDamage, 16 custom, 17 run-effecten), UT-BUD-03, UT-BUD-04, UT-BUD-06 | ✅ geslaagd (Fase 4 stap 4, Linux en macOS) | `EffectResolverTests` |
| UT-STR-01..14 (01 trefkans, 02 natuurlijk max, 03 crit-bereik, 04 crit-plafonds, 05 multCap, 06 Def-bodem, 07 schild, 08 afronding, 09 min 1 en 0-slag, 10 lifesteal, 11 Echo/Counter, 12 counter-kans, trekkingen en run, 13 slag-effecten, 14 StrikeEvaluator) | ✅ geslaagd (Fase 4 stap 5, Linux en macOS) | `StrikeResolverTests` |
| UT-ENM-01..07 (01 schaal, 02 encounterkinds, 03 traits, 04 vijand-crit, 05 ≥ 1 steen, 06 vastgelegd bij de start, 07 statussen), UT-CFG-04 | ✅ geslaagd (Fase 4 stap 6, Linux en macOS) | `EnemyFactoryTests` |
| UT-BUD-05 | ⬜ Fase 4 stap 9 (Asgloed: alleen flag uit) | — |
| UT-CMB-01..10 (01 rondevolgorde en trekvolgorde, 02 initiatief + Ketenvloek, 03 Echo-accumulator, 04 Tweeling/Doorn/Vuist, 05 counters, 06 drankje-beslispunt, 07 Schroei/Kilte, 08 sudden death, 09 kill stopt de rest, 10 Laatste Wake en gelijktijdige dood), PT-07 (80 willekeurige gevechten eindigen; langste 34 rondes), PT-08 (audit na elk event), DT-09/DT-11 op gevarieerde echte gevechten, extra: determinisme, triggers (Asraaf, Grafhond, Gouden Steen), slagvolgorde en vijand zonder slag, heal-plafond | ✅ geslaagd (Fase 4 stap 7, Linux + macOS) | `CombatEngineTests` |
| Stap 10 simulator (F4-87): `cinder-tool simulate-batch` speelt SIM-02 en SIM-04 buiten de testsuite; `SimulatorTests` borgt dezelfde uitkomst bij dezelfde seeds (rondeschade en gevechten), meetgevechten die nooit worden afgebroken (×1000 HP, 20 volledige rondes, geen sudden-death-factor), varianten alleen in het geheugen (vier verschillende configuratiehashes, de huidige gelijk aan de geladen, `balance.json` ongewijzigd) en de intervalmethoden (normale benadering, Wilson met referentiewaarden) | ✅ geslaagd (Linux) | `SimulatorTests` |
| UT-CMB-12 O-6(a)–(d), (f) bevestigd (F4-82..F4-86): `onEcho` vuurt zonder slot (elke luisterende steen per Echo), `addEcho` bij snelheid 1,0 en 2,0 precies één Echo per ronde terwijl de accumulator ongebruikt oploopt, een worp-`bonusDamage` op elke geraakte gewone slag en Echo maar niet op counters, een statusdood (Schroei) zonder `onKill`, Grafhond elke 3 rondes vanaf ronde 1, volgorde van de rondestart (F4-66: `onCombatStart` en geplande effecten vóór de Regen, cooldown na de statusticks; mutatie gevangen); daarnaast de bestaande tests voor de Echo-keuze en de Grafhond; **F4-88** (O-6(g)): een counter-kill en een gezel-kill vuren geen `onKill` van een steen, een Echo-kill alleen dat van de bronsteen; **F4-89** (O-6(e)): Laatste Wake redt één keer tegen dodelijke effectschade van de vijand en tegen `rerollCost`, niet tegen een dodelijke Schroei-tick | ✅ geslaagd (Linux) | `CombatEngineTests.test_O6*` |
| UT-CMB-11 `onLowHP(p)` definitief (O-7 → F4-81): HP-orakel over vijf seeds met regen (precies één vuur per daling, opnieuw na genezing), dodelijke daling vuurt niets, drempels 50 %/25 % in één statustick en een gelijke drempel twee keer (één controle), `subject: opponent` alleen bij de daling van de tegenstander, geneste `dealDamage` bij `onHit` één antwoord per daling op recursiediepte 1, 2 en 3 (mutatie: de oude slag-check vuurt twee keer) | ✅ geslaagd (Linux) | `CombatEngineTests.test_O7_*` |
| Aanvullende controle stap 7: worp-triggers in één fase per regel (Aambeeld, Doornsteen); Echo bij gelijke waarden (eerste hoogste slaande steen), zonder slaande stenen (geen Echo, Vuist-counter), een counter die doodt (`onKill`), een Echo die doodt, volgorde Echo/counter/slagen; `onLowHP` (slag, statustick strikt, zelfschade onderdrukt); drankje buiten het plafond, tot max HP, Drankzuiger onder het plafond, opslaan/laden op en na het beslispunt zonder dubbel drinken; één gevecht achter elkaar onderbroken op elk bewaarpunt = onafgebroken (events, RunState, RNG, budgetten); sudden death op gewoon/Echo/counter/gezel, niet op zelfschade; een audit-schending lokaliseert de fout | ✅ geslaagd (Fase 4 stap 7, Linux + macOS) | `CombatEngineTests`, `ResumeHarness.chained` |
| UT-BOSS-01..06 (01 initialisatie, 02 drempel inclusief en overgang bij de volgende rondestart, 03 elke CORE-baasregel: Tollenaar-drankje en `rerollCost`, Moeder der Ketenen met Echo en counters, Gedoofde Ster, 04 generieke fase 3, 05 immuniteit met de Grafhond, 06 baas-rite en crit 5 %); extra: meerdere drempels in één ronde in volgorde, een baas die sterft wisselt niet van fase, geen reset bij een overgang, `onBossStart` één keer, sudden death vanaf ronde 20, afsluiting winst/verlies, PT-07/08 met willekeurige baasgevechten, DT-09 (hervatten en ketens) op de drie bazen; UT-EFF-12 bijgewerkt (F4-72) | ✅ geslaagd (Fase 4 stap 8, Linux en macOS) | `BossRulesTests`, `EffectResolverTests` |
| Stap 9.1 harnas: DT-09 vergelijkt na hervatten op **elk** volgend bewaarpunt (events per stap en de hele `RunState` veldgewijs, met pad en beide waarden), laadt met een nieuwe `ContentDatabase` én `BalanceConfig` (INT-06-deel), eist byte-identiek heropslaan en toetst elke optie van elk beslispunt na laden (`verifyDecisions`); dekkingsscenario's bewijzen eerst dat het kenmerk in een bewaarpunt staat: baas met wachtende fase, fase 2 en 3, geplande effecten (ook bij een baas), statussen en modifiers, Echo, counters, gezelschade en cooldown, drankjes (beide opties, Tollenaar), sudden death, Laatste Wake, budgetten, winst/verlies/vluchten | ✅ geslaagd (Fase 4 stap 9.1, Linux en macOS) | `ResumeHarness`, `ResumeCoverageTests` |
| Stap 9.2 inhoudelijke laadcontrole (F4-74): elke ontbrekende of onbekende RNG-stream, baasfase/wachtende fase/stenen/fasemodifiers inconsistent (A9), budget boven max, in een andere scope of zonder gebudgetteerd effect, resourcetellers boven hun plafond, onbekende of niet-`ready` content, verkeerde soort, onbekend gepland pad of bron, onbekende status of stat, ander contentprofiel ⇒ incompatibel, primaire save blijft ongewijzigd, kopie met reden, `.bak` ongewijzigd geladen en exact doorgespeeld; een incompatibele, nieuwere `.tmp` wordt niet gepromoveerd (blijft staan, kopie, `.bak` geladen); zonder `.bak` blijft de actieve sessie ongemoeid; elk door de engine gemaakt bewaarpunt slaagt voor de controle; SV-22 "budget boven max" afgerond | ✅ geslaagd (Fase 4 stap 9.2, Linux en macOS) | `SaveContentCheckTests`, `SaveSchemaTests`, `PersistenceTests` |
| Stap 9.3 opslaan na elke stap (F4-75): met opslaan gespeeld = onafgebroken, na elke stap is het bestand de sessietoestand; mislukte opslag bij elke `WriteStep` ⇒ `SaveFailed` met events en cursor, nooit als succes, sessie geldig, volgende opslag schrijft alles; `persist` herhaalt; `advance` stopt bij de eerste mislukte opslag; crash bij elke `WriteStep` van elke opslag midden in een gevecht (baas met twee overgangen en geplande effecten, gevecht met drankjes) ⇒ herstel via primair of `.tmp`, vervolg identiek; beschadigde primaire save (afgekapt, bit-flip, leeg) ⇒ `.bak`, vervolg identiek; crash na drinken ⇒ beslispunt weer open, één keer gedronken; 48 gelijktijdige saves van één bestand ⇒ geen fout, geldige primaire en `.bak` (zonder slot faalt de test) | ✅ geslaagd (Fase 4 stap 9.3, Linux en macOS) | `AutosaveTests` |
| Stap 9.4 statistieken en afsluiting (F4-76): overwinning telt `combatsWon`, `highestStrike` (uit de events nagerekend) en `goldEarned` (= goudtoename) en gaat naar `.awaitingRoll`; verlies → `.defeat` zonder winst; vluchten → `.awaitingRoll`, nooit een winst; baas verslagen → `.victory`; vluchtende baas geweigerd (O-14); `finishCombat` idempotent, weigert een lopend gevecht; hervatten op elk bewaarpunt → dezelfde afgesloten run; crash bij elke `WriteStep` van de afsluiting ⇒ afgesloten gevecht of afgesloten run, nooit half, statistieken één keer; crash bij het opslaan van de laatste ronde ⇒ winst één keer geteld; mislukte afsluit-save ⇒ `SaveFailed`, herhaalbaar; half afgesloten save ⇒ ongeldig, `.bak`; save met een vluchtende baas ⇒ geweigerd, `.bak` (F4-77); CV-17 weigert een vluchtregel op een baas | ✅ geslaagd (Fase 4 stap 9.4 en F4-77, Linux en macOS) | `RunFinishTests` |
| Stap 9.5a referentiefixture en golden bestanden (F4-78): `run_v2.json` is een lopende baasrun die met een verse SaveManager, ContentDatabase en BalanceConfig zonder meldingen laadt; elk opgeslagen veld gevuld of een uitzondering met reden (opnemende encoder), uitzonderingen in een kopie gevuld en byte-identiek heen en terug; DT-13 (laden → opslaan = dezelfde bytes; recept = dezelfde bytes); golden vervolg met "drink" en "skip"; beide keuzes exact hervat (elk bewaarpunt, elke optie, keten); DT-12 vijf gevechten; gewijzigde hash of toestand expliciet gemeld; niets naast de fixtures geschreven, tijdelijke mappen opgeruimd; PT-09 (12 gevechten uit een seed-generator, willekeurig bewaarpunt); SV-06 uitgebreid (elke fixture met verse objecten, `run_v1` → v2 = SV-19-golden via de SaveManager, daarna zonder migratie) | ✅ geslaagd (Fase 4 stap 9.5a, Linux) | `SaveV2FreezeTests` |
| INT-05 combinatiematrix (F4-79): 5 Slagrijen × 6 buildlagen × 7 tegenstanders × `core`/`expanded` = 420 gevechten, elk twee keer gespeeld in auditmodus met gelijke eventreeksen en eindstaten; alle 420 cellen gelijk aan `golden/int05_matrix.json` (sinds F4-88; daarvoor 419 en 1 cel uitgesloten wegens O-6(g)), geen uitsluiting meer (O-6(e) → F4-89); golden en uitgesloten disjunct en samen alle cellen; steekproef van 12 cellen hervat op elk bewaarpunt (DT-09); geen open vraag meer (een dodelijke statustick met ongebruikte Laatste Wake is geen open vraag), de vroegere O-6(g)-cel 324 is golden; een gewijzigde hash of uitkomst wordt expliciet gemeld | ✅ geslaagd (Linux) | `CombinationMatrixTests` |
| EX-01, 02, 05, 06, 07, 09, 10 (F4-79): mult ≤ ×6/×8 (rauw tot ×11/×14), passieve heal ≤ 15 % per ronde (plafond geraakt), crit ≤ 75 % en CritDMG ≤ ×3, geen counter op counter en ≤ 40 %, Laatste Wake 1× per run over twee gevechten en een save, zelfschade nooit onder 1 HP, Zielensteen ≤ +2 over zes baaskills en een save, vijand ≥ 1 steen en bazen immuun; stubs via de stat-testhook; met de grens weggehaald faalt elke test | ✅ geslaagd (Linux) | `ExploitTests` |
| Stap 9.5b savegame v2 bevroren (F4-80): SV-06 alle vijf fixtures byte-identiek aan hun pin (bron en bundel), geen fixture zonder pin; `make-fixtures` met `--force` op elke naam verandert geen byte en meldt de weigering; een gewijzigd of ontbrekend bevroren bestand wordt gemeld en niet geschreven; niet-bevroren bestanden houden de `--force`-regel. SV-25 vingerafdruk gelijk (291 paden); hernoemd/verwijderd/van type veranderd/toegevoegd veld gedetecteerd, ook met een echte hernoeming en weglating in `RunState` (handmatig, teruggezet) | ✅ geslaagd (Linux) | `SaveV2FrozenTests` |
| UT-BRD-01..07 (Fase 5 stap 5.1): 01 bewegingsworp 2d6 (χ², alleen stream `movement`), 02 wrap-around, 03 passeren vs landen, 04 Poort = verdieping voltooid en de laatste Poort stopt de beweging, ook bij een exacte landing (F5-03, F5-12), 05 verversing per vakje 50 % (F5-13), 06 hoeken en gewogen zijvakjes plus foutscenario's (onbekend vakje, geen vierkant, kapotte indeling), 07 Smous uniform over 20 zijvakjes, nooit een hoek, blijft staan (F5-01); determinisme; UT-LINT ook over `Board/`. Bakens en schaduwen (UT-BRD-08) volgen in stap 5.7 en 5.8 | ✅ geslaagd (Linux en macOS) | `BoardTests`, `LintTests` |
| UT-RUN-01/02, DT-01/04 op het bord, SV-25..SV-29 (Fase 5 stap 5.2, F5-14..F5-17): toestandsmachine `beginRun` → `rollMovement` → `confirmMovement`, Poort onder de laatste verdieping (verdieping +1, `floorsCleared` +1, budgetten per verdieping leeg, verversing), de laatste Poort zonder legale actie tot 5.9; UT-RUN-02 over 12 seeds tot de laatste Poort (elke legale actie slaagt, elke andere gooit `illegalAction` zonder wijziging); DT-01 byte-identiek; DT-04 opslaan en laden na elke actie met verse objecten identiek; SV-26..29 zoals in §5, met de foutscenario's 1–7 van PHASE5_PLAN 5.2. Bestaande v2-tests omgezet naar v3 (zie F5-17); golden opnieuw gemaakt met uitkomstvergelijking | ✅ geslaagd (Linux en macOS) | `RunManagerTests`, `SaveV2FrozenTests`, `SaveV2FreezeTests` |
| UT-TILE-01..05, SV-09/10 op het bord (Fase 5 stap 5.3, F5-18..F5-26): de vijf vakjes uit CATALOG §2 met hun exacte effect; een gevecht op het bord na elke actie opgeslagen en met verse objecten geladen geeft een identiek vervolg; UT-RUN-02 met keuze- en gevechtsacties over 12 seeds (elke run eindigt bij de laatste Poort of met een verloren gevecht; minstens één run loopt van verdieping 1 t/m 9 tot de laatste Poort); foutscenario's: `SaveFailed` bij `finishCombat` bij elke `WriteStep` (opnieuw opslaan geeft dezelfde run, de stap wordt niet herhaald), crash bij elke `WriteStep` tijdens de landing op een Bloedpad (herhalen geeft hetzelfde gevecht), bordacties tijdens een gevecht geven `illegalAction`, een Zegenschrijn met te weinig ready zegeningen; keuze-invarianten en contentcontrole | ✅ geslaagd (Linux) | `BoardTileTests`, `RunManagerTests` |
| UT-RWD-01..05 op het niveau van de rekenregels (Fase 5 stap 5.4-1, F5-35, F5-36, F5-38): 01 goudtabel Stage 1–4 × verdieping 1–10 uit BALANCING §8.1 (core en expanded, incl. 29,5025 → 30); 02 gevechtsgoud naar `hero.gold` en `stats.goldEarned`, `goldFromTriggersThisFloor` ongewijzigd, ook bij een vol budget; 03 gear 30 % en steen 10 % onafhankelijk (χ², 10⁵ trekkingen); 04 vaste volgorde (gear-kans, steenkans; zeldzaamheid één `weightedIndex`), rij per verdieping, verdeling per rij (χ²), gewicht 0 nooit; 05 dezelfde state geeft dezelfde reeks; overal verandert alleen stream `rewards` | ✅ geslaagd (Linux en macOS bij `5e3e4ba`, 418/418) | `RewardTests` |
| CV-19, UT-RWD-05/07/08/09 voor de gear-generatie (Fase 5 stap 5.4-2, F5-39..F5-41, F5-47, F5-48): CV-19 met ontbrekende, stub- en volledige slots en de drie echte profielen; 07 trekvolgorde nagespeeld (zeldzaamheid, slot, basis, bonusregels; ook bij één kandidaat), alleen `rewards`, slots elk 25 % en bases uniform per slot (χ²), nooit Toren- of Kliefschild; 08 tabel van 576 regelwaarden (9 stats × 4 zeldzaamheden × Stage 1–4 × verdieping 1, 5, 9, 10; onafhankelijk berekend), halve duizendsten 41/68, primaire regel eerst, bonus zonder primaire en dubbele stat, aantal per zeldzaamheid, dolk zonder primaire regel, archetype één keer en alleen in de stack; 09 legendarisch wordt zeldzaam (10/35/55 %, χ²), nooit een uniek item; 05 dezelfde state geeft dezelfde gear | ✅ geslaagd (Linux en macOS bij `47f7d37`, 426/426; golden-tests DT-12, DT-13, INT-05 met de nieuwe hashes groen) | `RewardTests`, `CombatSchemaTests` |
| UT-RWD-05/10 voor de steenopties (Fase 5 stap 5.4-3, F5-42, F5-47, F5-50): 10 pool = ready held-stenen met `unlock: default` en het ruleset (core 7, expanded 15, zonder `elements` 12; sinds F5-56 expanded ook met `elements` 12; padstenen erin, Kroon/Kompas/Ster/Ziel/Tweeling/Echo niet); zoekvolgorde per zeldzaamheid; trekvolgorde nagespeeld over 2000 drops (twee verschillende opties, alleen `rewards`, beide padstenen aangeboden); zeldzaamheid van de eerste optie volgt de verdieping (χ², legendarisch → zeldzaam); lege zeldzaamheden eerst omlaag, dan omhoog (synthetische pools), één steen of een lege pool laat opties vervallen zonder extra trekking (exact geteld); 05 dezelfde state geeft dezelfde opties | ✅ geslaagd (Linux; goedgekeurd 2026-12-07: per optie altijd eerst de zeldzaamheidstrekking, alleen de indextrekking vervalt zonder kandidaat, F5-52) | `RewardTests` |
| UT-RWD-03/04/05/06/10 voor de RewardGenerator (Fase 5 stap 5.4-4, F5-37, F5-38, F5-53): 04 de volledige trekvolgorde nagespeeld op een kopie van de stream (gear-kans, steenkans, gear-details alleen na een gear-drop, steenopties alleen na een steendrop), 3000 beloningen per profiel (core en expanded), verdieping 1–10, goud uit de tabel van BALANCING §8.1, alle vier combinaties van drops komen voor; alleen `rewards` verandert, de rest van de run blijft gelijk (geen goud toegekend); 06 `shadow`, `champion`, `elite` en `boss` geven `nil` en laten de hele run ongewijzigd (ook met een ongeldige Stage), `normal` trekt; een Stage die niet ready is, is een fout zonder trekking; 03 gear- en steendrop onafhankelijk (2×2-tabel tegen de producten van de kansen, χ², 40 000 beloningen), beide in één gevecht mogelijk; 05 dezelfde state geeft dezelfde beloningen en dezelfde streams, een kopie van de state dezelfde beloning; 10 lege pool, één steen en alleen zeldzaam via de generator: een kleinere pool geeft minder opties, en het aantal trekkingen is exact geteld (per optie altijd de zeldzaamheid, alleen de indextrekking vervalt) | ✅ geslaagd (Linux; goedgekeurd 2026-12-07; **open:** de generator ook op Stage 2–4 testen zodra die ready zijn, F5-53) | `RewardTests` |
| SV-25, SV-26, SV-30 voor `pendingReward` (Fase 5 stap 5.4-5, F5-31, F5-34, F5-54): SV-25 `run_v3_fields.txt` met twaalf nieuwe regels `pendingReward…` (niets verwijderd), `pendingReward` in de veld-dekking; SV-26 `pendingReward` in `v2ToV3Changes`, een v2-payload met `pendingReward` of fase `reward` geweigerd, `run_v2_migrated_v3.json` byte-identiek (SHA vastgepind) en de migratie geeft exact die bytes; SV-30 zoals in §5 (10 tests); het huidige gedrag bij een onbekende sleutel in `pendingReward` (genegeerd, niet bewaard) vastgelegd, beslissing open | ✅ geslaagd (Linux en macOS bij `f6d0dbf`, 449/449) | `RewardSaveTests`, `SaveV2FrozenTests`, `SaveV2FreezeTests`, `RunManagerTests` |
| SV-30 voor F5-55 (beoordeling 5.4-5): onbekende sleutels `gold`, `gear.bonus`, `gear.lines[0].crit` → decodeerfout en via de SaveManager incompatibel (back-up geladen, primair bewaard, kopie in `corrupt/`); toegestane sleutels = opgeslagen sleutels; `null` = afwezig; een niet-object geweigerd; onbekende sleutels in de run en in `hero.gear` ongewijzigd; legendarisch geweigerd (contentcontrole en via de SaveManager), gewoon/ongewoon/zeldzaam geldig, gedragen legendarisch stuk niet geraakt (13 tests in `RewardSaveTests`) | ✅ geslaagd (Linux en macOS bij `f37d21b`, 452/452) | `RewardSaveTests` |
| UT-RWD-05/06/10/11/12, UT-LINT-03, EX-04 (deels) en de regressies voor de RunManager (Fase 5 stap 5.4-6, F5-56, F5-57): 11 `finishCombat` bij een gewonnen `normal`-gevecht nagespeeld (basisfunctie, generator, goud) over 300 stream-standen, alle vier dropcombinaties, alleen `rewards` trekt, goud buiten het triggerbudget en in `goldEarned`; gear eerst (stenen- en bordacties illegaal, run ongewijzigd); uitrusten bij een leeg en een bezet slot (het oude stuk verdwijnt), weggooien, steen nemen (via `DiceLoadout.acquire`, herkomst `run`) of overslaan, alleen gear, bij `noRoom` alleen overslaan; geen keuze trekt. 06 strikte bewaking in de run: verlies, vlucht en `shadow`/`champion`/`elite` geven alleen `combatFinished`, geen goud en geen trekking (de baas kan vóór stap 5.9 niet op het bord staan; gedekt door de generator). 12 opslaan en hervatten na elke stap geeft dezelfde events en run; een crash op elke `WriteStep` van `finishCombat`, `discardGear` en `takeDie`: op schijf de stap ervoor of erna, herhalen geeft exact hetzelfde, een afgehandelde keuze wordt niet opnieuw aangeboden. 05 dezelfde seed geeft hetzelfde gevecht, dezelfde beloning en keuzes. 10 (F5-56) een gerichte test op de content: geen aangeboden steen of vlak met een Fase 8-effect, niet-gebouwde status of `elementOn`/`emberGte`; plus een runtest in expanded (met `elements`) die elke aangeboden steen neemt en doorspeelt. Met de regel tijdelijk uitgezet faalt die runtest met "status frozen is built in Fase 8" (issue #31 gereproduceerd). EX-04 deels (F5-44): Gouden Steen in de Slagrij, trigger-goud ≤ 60 per verdieping, gevechtsgoud niet in het budget maar wel in `goldEarned`, reset bij een nieuwe verdieping. UT-LINT-03. Regressies aangepast: UT-TILE-05, de SaveFailed-test bij `finishCombat`, SV-30 (`legalActions` in fase `reward`) | ✅ geslaagd (Linux en macOS, `005885c`) | `RewardRunTests`, `RewardTests`, `BoardTileTests`, `RewardSaveTests` |
| INT-RWD-01..05, EX-04 (deels) en UT-RUN-02 voor de integratie van 5.4 (Fase 5 stap 5.4-7, F5-49, F5-58): 01 hele runs (12 seeds × 3 keuzestrategieën) met een audit na elke stap: wie uit welke stream trekt (`finishCombat` alleen `rewards` en alleen bij een gewonnen `normal`-gevecht; keuzes niets; verder alleen de Zegenschrijn uit `rewards`, F5-18), goudherkomst en `goldEarned`, trigger-goud ≤ 60 en reset per verdieping, fase `reward` ⇔ `pendingReward`, geldige run; dropfrequenties binnen 4 σ; alle vier keuzes gemaakt. 02 onafgebroken = opgeslagen en hervat na elke stap (drie strategieën, twee seeds; verse SaveManager, content en balans). 03 een crash op elke `WriteStep` bij elke beloningsstap van hele runs (elke schrijfstap minstens 3×) eindigt als de onafgebroken run. 04 dezelfde seed byte-identiek, andere seed anders. 05 een verschoven `rewards`-stream laat met geweigerde keuzes alle andere streams en de run verder gelijk. EX-04 deels over hele runs met de Gouden Steen en met een vol budget. UT-RUN-02 met de beloningsacties. Tanden: met tijdelijk dubbel gevechtsgoud falen alle zeven nieuwe tests | ✅ geslaagd (Linux en macOS, `d818b96`) | `RewardIntegrationTests`, `RunManagerTests` |
| UT-SHOP-01..03 en UT-LINT-01/02 voor de prijsregels (Fase 5 stap 5.5-1, F5-61, F5-67, F5-68): 01 factoren uit de balans voor core, expanded en lab (alleen de marktfactor verschilt), basisprijzen (catalogusprijs per steen, Benen 25 en IJzer 40, gear 30/50/90/160, drankje 35; fouten bij ontbrekende prijs), de vaste prijstabel voor elke basis × k = 0..5 × Smous/Nachtmarkt (onafhankelijk berekend met exacte breuken), dekking van elke aanbiedbare steen en zeldzaamheid, geen `Double`/`Float`/afronding met drijvende komma in `Shop/`; 02 gravure n = 0..2 × k = 0..5 (30/45/68, Nachtmarkt 45/68/101), exacte breuken en afronding half weg van nul (67,5 · 74,25 · 101,25 · 111,375 · 121,5 · −2,5), overloop = onbetaalbaar in elke stap (basis, inflatieterm, product, gravuregroei, absurde factoren) en monotoon in k en n; 03 reroll 10/15/20/25/30/35 zonder marktfactor of inflatie, overloop in 5 × r en 10 + 5 × r. Mutatiecontrole: met afronding naar beneden falen de tabeltests | ✅ geslaagd | `ShopTests`, `LintTests` |
| UT-SHOP-05 (deel) voor de stream-parameter (Fase 5 stap 5.5-2, F5-62, F5-69): de standaardstream is bit-identiek (vingerafdruk `803f989f…` van 2400 regels resultaat + alle zeven streamstanden, genomen vóór de refactor bij `d8cab47`; core en expanded, 5 seeds); met `shop` verandert alleen `shop` en verder niets aan de run (`drawRarity`, `make`, `lines`, `options` met en zonder pool); vanuit gelijke stand geven `shop` en `rewards` hetzelfde resultaat en dezelfde eindstand; expliciet `rewards` = standaard. UT-RWD-01..12 en INT-RWD-01..05 ongewijzigd groen. Mutatiecontroles: één trekking vast op `rewards` (338 fouten), standaard `shop` (1366 fouten, ook UT-RWD-04/10) | ✅ geslaagd | `RewardStreamTests` |
| UT-SHOP-04/05/06 en DT-05 voor de ShopGenerator (Fase 5 stap 5.5-3, F5-59, F5-62, F5-70): 04 het openen onafhankelijk nagespeeld op een kopie van `shop` (core en expanded, 6 seeds, verdieping 1–10, beide soorten: stenen dan gear, exacte eindstand van de stream), de reroll nagespeeld voor alle 32 combinaties van verkocht (alleen onverkochte plaatsen, stenen eerst, verkochte uitgesloten; verkochte plaatsen, drankje en factoren ongewijzigd); 05 openen en rerollen veranderen alleen `shop` en verder niets aan de run; alles verkocht trekt niets; een Nachtmarkt-reroll en een onbekende Stage zijn fouten zonder trekking en zonder wijziging; reproduceerbaar per seed; 06 aantallen (2/3 stenen, 3 gear), drankje alleen bij de Smous, geen dubbele steen (ook na rerolls met verkochte), alleen stenen uit de drop-pool, nooit `die.soul` of een element-steen, catalogusprijs en `gearPrice` van de uiteindelijke zeldzaamheid, nooit legendarisch, Nachtmarkt-gear alleen ongewoon/zeldzaam (de Smous biedt ook gewoon), ophoging zonder nieuwe zeldzaamheidstrekking, lege plaats bij een reroll opnieuw getrokken, `count`/`exclude` met vervallen plaatsen achteraan; DT-05: na openen en vijf rerolls zijn de volgende worpen van `combat`, `movement` en de andere streams gelijk. Mutatiecontroles: stream `rewards` (2192 fouten), verkochte niet uitgesloten (150), geen ophoging (316) | ✅ geslaagd | `ShopGeneratorTests` |
| SV-25, SV-26, SV-31 voor `pendingShop` (Fase 5 stap 5.5-4, F5-63, F5-71): SV-25 `run_v3_fields.txt` met 33 nieuwe regels `pendingShop…` (niets verwijderd), `pendingShop` in de veld-dekking; SV-26 `pendingShop` in `v2ToV3Changes`, een v2-payload met `pendingShop` of fase `shop` geweigerd, `run_v2_migrated_v3.json` byte-identiek (SHA vastgepind); SV-31: een bezoek uit `ShopGenerator.open` is geldig (beide soorten, 4 seeds); round trip byte voor byte, load → save gelijk, laden trekt niets, hervatten in fase `shop` geeft nog geen actie; canonieke JSON (geen `pendingShop` buiten de fase, een lege plaats zonder `die`, volgorde bewaard, deterministisch); balans- en contenthashwijziging houden de waarden; niet meer ready (gear, steen, ook verkocht) → incompatibel, bestand bewaard; 29 invariantgevallen en 12 contentgevallen (ook zonder BalanceConfig); legendarisch geweigerd; gewijzigde bytes → corrupt, gewijzigde waarden met geldige checksum → back-up geladen en primair bewaard; onbekende sleutels op elk niveau (bezoek, factoren, steen-, gear-plaats, gear, gearregel) → incompatibel met pad, meerdere sleutels in vaste volgorde; toegestane sleutels = opgeslagen sleutels, `null` = afwezig, ontbrekende sleutel of onbekende soort → fout; onbekende sleutels elders ongewijzigd; een crash bij elke schrijfstap (openen, kopen, verlaten) laat de oude of de nieuwe staat, niets in quarantaine (15 tests) | ✅ geslaagd (Linux en macOS bij `4d86305`, 511/511) | `ShopSaveTests`, `SaveV2FrozenTests`, `SaveV2FreezeTests`, `RunManagerTests` |
| SV-29 voor issue #28 (Fase 5 stap 5.5-4a, F5-72): een keuze met 3 opties laadt onder `blessingChoiceCount` 2 en 1 als opgeslagen (primair, alleen de balansmelding) en hervat met dezelfde acties; leeg, dubbel, stub, al in bezit, verkeerd vakje en buiten de fase worden onder die balans nog geweigerd; een nieuwe keuze heeft precies `blessingChoiceCount` opties; een geldige keuze met 4 opties wordt niet geweigerd. Vóór de wijziging faalde de test ("3 blessing options > 2") | ✅ geslaagd (Linux en macOS bij `4d86305`, 511/511) | `BoardTileTests` |
| SV-29 voor issue #35 (Fase 5 stap 5.5-4b, F5-73): bij `boardSize` 20, 28 en 32 geeft een run met een bord van 24 vakjes uitsluitend de melding van F5-73 (geen algemene validatiefout), is het laden incompatibel en weigeren `RunManager(run:)` en `resume`; primair en back-up blijven byte voor byte behouden, de kopieën in `corrupt/` hebben dezelfde bytes en elk een reden, en met de oorspronkelijke balans laadt de save ongewijzigd; bij dezelfde grootte geen melding (load → save gelijk) en `tileWeights`/`sideTileRefreshPct` weigeren niets; de bestaande validatie (hoek, dubbele Smous, geen vakje) geeft ongewijzigd haar melding; een v2-bord wordt niet geweigerd (F5-16); een nieuwe run krijgt een geldig bord van de nieuwe grootte. Vóór de wijziging en met de controle uitgeschakeld: 4 tests falen (19 asserties) | ✅ geslaagd (Linux en macOS bij `f6c2ad5`, 517/517) | `BoardSizeChangeTests` |
| SV-29 voor issue #36 (Fase 5 stap 5.5-4c, F5-74): verdieping 9/10 bij `floorsPerStage` 8, 10 bij 9 en 3 bij 2, opgeslagen in `awaitingRoll` en `movementPreview`: uitsluitend de melding van F5-74, laden incompatibel (één reden), `RunManager(run:)` en `resume` weigeren; primair en back-up byte voor byte behouden, kopieën in `corrupt/` met dezelfde bytes en elk een reden, met de oorspronkelijke balans ongewijzigd geladen; een run op de nieuwe laatste verdieping (8, 5) laadt als opgeslagen en heeft na de worp een legale actie; een verhoging naar 12 laat verdieping 10 door naar 11; verdiepingen op of onder de laatste weigeren niets en laden trekt niets; de bevroren v2-run (verdieping 10) wordt bij 8 en 9 geweigerd (bestand bewaard) en laadt bij 10 en 12; samen met een gewijzigde `boardSize` beide meldingen apart. Mutaties: zonder de controle falen 4 tests (38 asserties); `>=` laat 6 nieuwe en 6 bestaande tests falen | ✅ geslaagd (Linux en macOS bij `d2864f5`, 524/524) | `FloorsPerStageChangeTests` |
| CV-11, UT-TILE-02 en de golden bestanden voor de winkelvakjes (Fase 5 stap 5.5-5, F5-75): `tile.shop` en `tile.night_market` ready in core, expanded en lab, met de goedgekeurde Engelse teksten exact en de Nederlandse ongewijzigd; landen op de Smous (verdieping 1 en 3) en de Nachtmarkt verandert niets dan de zet zelf (geen winkel, geen trekking; acties volgen in 5.5-6); ready-aantallen core 77, ready-vakjes bijgewerkt; DT-12, DT-13 en INT-05 opnieuw gemaakt met alleen hashverschillen (uitkomsten en event-SHA's gelijk). Mutaties: de Smous weer `stub` of een andere Engelse tekst laat CombatSchemaTests en ShopContentTests falen | ✅ geslaagd (Linux en macOS bij `2df623c`, 526/526) | `ShopContentTests`, `ContentPackTests`, `CombatSchemaTests`, golden-tests |
| UT-SHOP-07..12, DT-05 in de run, SV-31 en UT-RUN-02 voor de winkel in de run (Fase 5 stap 5.5-6, F5-59..F5-65, F5-67, F5-76): 07 de Smous opent op precies verdieping 3/6/9 en is daarbuiten Stille Weg (niets getrokken), de Nachtmarkt op verdieping 1–10; het bezoek is exact het aanbod van `ShopGenerator.open` op een kopie, alleen `shop` verandert, k = r = 0; passeren opent niets en trekt niets uit `shop`; elke landing is een nieuw bezoek (nieuw aanbod, k = 0). 08 `legalActions()` gelijk aan een onafhankelijk berekende lijst (2 soorten × 3 seeds × goud 0/9/10/30/45/80/2000; zonder goud alleen `leaveShop`; alle zes acties komen voor), elke andere actie gooit `illegalAction` zonder wijziging; precies de prijs is genoeg, één goud minder niet; `noRoom`; drankje alleen bij de Smous, één per bezoek, niet bij volle capaciteit; gravurelimieten (3 per steen, vlak 9); verkocht niet meer te koop; reroll niet legaal als alles verkocht is (F5-76), wel met een lege plaats; de `Crucible`-bron `shop` alleen in fase `shop` en in fase `shop` niets anders; wat elke aankoop doet (plaatsing door `DiceLoadout.acquire`, herkomst `run`; gear direct uitgerust; +1 lading; +1 gravure; goud eraf, `goldEarned` ongewijzigd; vertrekken). 09 betaalde prijzen 30, 10, 39, 36, 59, 15, 20, 126 (inflatie per aankoop ook voor gravures, reroll 10/15/20 telt niet). 10 Nachtmarkt ×1,5 op stenen, gear en gravures, nooit een reroll (45/75/38/122 uit de tabel). 11 elke actie één opgeslagen stap (verse SaveManager laadt exact de vastgelegde run); crash op elke `WriteStep` bij elk van zeven acties: hervatten en afmaken geeft de onafgebroken run, nooit twee keer betaald; onafgebroken = opgeslagen en hervat met verse content en balans na elke stap. 12 aankoop, gravure en vertrek trekken niets; de reroll trekt precies wat de generator trekt, alleen `shop`, verkochte plaatsen blijven. DT-05 in de run: na vijf rerolls en vertrek zijn alle andere streams, de volgende bewegingsworp en de gevechtstrekkingen gelijk. SV-31: een bezoek in het formaat van 5.5-4 (verkocht, k = 4, r = 2) laadt ongewijzigd en speelt verder met zijn opgeslagen waarden; na een balanswijziging blijven de prijzen die van het bezoek. Gewone beweging: hele runs met een bot die meteen vertrekt; alleen een landing op de actieve Smous of de Nachtmarkt opent iets en alleen dan verandert `shop`. Aangepast: de audit van INT-RWD-01..05/EX-04 (uitgaven alleen in fase `shop`, goud = start + verdiend − uitgegeven), UT-RUN-02 met de winkelacties, SV-31 (hervatten biedt de acties van het bezoek), UT-TILE-02 (alleen de inactieve Smous). Mutatiecontroles: Smous altijd actief (50 fouten in 3 tests), gear telt niet voor de inflatie (28 in 12), reroll telt als aankoop (6 in 4), reroll ook als alles verkocht (4), drankje gratis (3 in 1), reroll trekt ook uit `combat` (10 in 5, ook de audit van INT-RWD) | ✅ geslaagd (Linux en macOS bij `e1b5c36`, 546/546; opnieuw bij `a00a610`) | `ShopRunTests`, `ShopContentTests`, `ShopSaveTests`, `RewardIntegrationTests`, `RunManagerTests` |
| INT-SHOP-01..05 voor de winkel in hele runs (Fase 5 stap 5.5-7, F5-77): strategieën `leave`, `buyer`, `reroller`, `mixed` (B1) met een eigen audit na elke stap (B2), onafhankelijk van de implementatie: prijzen met een eigen gehele formule uit de ruwe opgeslagen factoren, de factoren van een nieuw bezoek tegen de ruwe balanswaarden, catalogusprijzen van de stenen en `gearPrice` per zeldzaamheid; elke winkelstap op de toestand vóór en na (goud precies −prijs, nieuwe steen met herkomst `run`, gear direct uitgerust, +1 lading, +1 gravure op het vlak, verkocht, k + 1; reroll: prijs 10 + 5 × r, r + 1, k gelijk, verkochte plaatsen gelijk, alleen `shop`; vertrek gratis); legaliteit tegen de onafhankelijke prijzen; buiten de winkel geen uitgaven en `shop` alleen bij een opening, die precies op de Smous op 3/6/9 of de Nachtmarkt plaatsvindt (uit vakje en verdieping); goud = start + verdiend − uitgegeven per run. 01 48 runs (12 seeds × 4): alle zes acties gespeeld, beide soorten bezocht, de Smous alleen op 3/6/9, elke aankoopsoort exact betaald en geen enkele gratis (betaald en gratis apart geteld). 02 onafgebroken = opgeslagen en hervat (verse SaveManager, opnieuw geladen content en balans) na elke stap, ook midden in een bezoek, 2 seeds × 4. 03 twee hele runs met een crash bij elke winkelstap (openen, aankoop, reroll, vertrek), roterend over alle vier `WriteStep`s: op schijf staat precies de stap ervóór (niet duurzaam, opnieuw toegepast) of erna (duurzaam, niet opnieuw); goud, `shop`-stream en k na herstel gelijk aan één toepassing; beide komen voor; eindstand = onafgebroken run. 04 dezelfde seed en strategie byte-identiek, andere seed anders. 05 vier runs met een verschoven `shop`-stream en `leave`, in lockstep: na **elke** stap alle andere streams (board, movement, combat, rewards, events, minigame) en de held gelijk, events gelijk op het aanbod na, eindstand gelijk op `shop` na, `rewards` bit-identiek; elk aanbod verschilt. EX-04, INT-RWD-01..05 en UT-SHOP-01..12 ongewijzigd groen. Mutatiecontroles (alleen tegen `ShopIntegrationTests`): (a) drankje gratis: 4 fouten in 01 (betaald/gratis-telling en goudvergelijking); (b) reroll trekt ook uit `rewards`: 27 in 01–04 (niet in 05: `leave` rerolt nooit); (c) een stap na een mislukte save nog eens verwerkt: 2 in 03; (d) Smous altijd actief: 81 in 01, 02, 04; (e) aanbod opnieuw getrokken bij het laden: 61 in 02 en een afgebroken testproces | ✅ geslaagd (Linux en macOS bij `75266f5`, 551/551) | `ShopIntegrationTests` |
| UT-EVT-01..05 en UT-LINT-01/02 voor de eventselectie (Fase 5 stap 5.6-1, F5-04, F5-47, F5-88): `EventCycleTests` (16 tests) over 300 seeds per eigenschap; uniformiteit met vaste seeds; mutaties M1 (uitsluiting van `last` weg), M2 (gekozen event niet in `used`), M3 (stream `rewards`), M4 (geen trekking bij één kandidaat), M5 (cyclus één trekking te vroeg teruggezet), M6 (oude ID's in `used` beëindigen de cyclus) gevangen; `Events/` in UT-LINT-01/02 | ✅ Linux | `EventCycleTests`, `LintTests` |
| UT-EVT-06..15 voor de eventregels (Fase 5 stap 5.6-2, F5-79..F5-83, F5-89, F5-90): `EventRulesTests` (28 tests) en `EventStreamTests` (vingerafdruk van `rewards` vóór de wijziging vastgelegd); mutaties M1 (HP-ondergrens weg), M2 (afronding omlaag; eerst niet gevangen omdat de standaard max HP geen halve waarden geeft, daarna gevangen met een `balance.with`-variant van max HP 55/25/33), M3 (onbetaalbare optie legaal), M4 (Verdorde Zegen A zonder zegen legaal), M5 (effect trekt uit `rewards`), M6 (Oude Smid boven zeldzaam), M7 (gelijkspel naar de hoogste index), M8 (P4-filter weg), M9 (standaardstream van `blessingOptions` gewijzigd), M10 (eventgoud in het triggerbudget), M11 (filter op verlaagbare stenen weg) gevangen | ✅ Linux | `EventRulesTests`, `EventStreamTests` |
| SV-32, SV-25, SV-26 voor de events (Fase 5 stap 5.6-3, F5-91): `EventSaveTests` (13 tests); `run_v3_fields.txt` met 21 nieuwe regels (niets verwijderd); de vier paden in `v2ToV3Changes` en zes nieuwe weigeringen; de veld-dekking vult de nieuwe velden; mutaties M1–M15 gevangen (sleutelcontrole weg; fase ⇔ `pendingEvent` weg; `thief` ⇔ `stolenGold` weg; `last` ∈ `used` weg; v2-weigering van de velden weg; lege `eventCycles` geschreven; regel "geen spec" weg; regel "geen legale optie" weg; bereik van `floorsLeft` verruimd; vakje/pool-controle weg; gravure-node bij elk event; tijdelijke Dief-blokkade in `legalActions` weg; `EnemyFactory` bouwt `thief` als gewoon gevecht; v2-weigering van `thief` weg; ready-controle van het event weg), elke herstelling byte voor byte gecontroleerd | ✅ Linux | `EventSaveTests`, `SaveV2FrozenTests`, `SaveV2FreezeTests`, `RunManagerTests` |
| PT-06, DT-02, INT-06 (los) | ⬜ Fase 4 (ontwerp; INT-06 is deels gedekt door DT-09 en de INT-05-steekproef) | — |
| CV-13 | ⬜ Fase 4 (heeft de slagformule nodig) | — |
| SV-09..10 | 🟨 op het bord geslaagd (stap 5.3); de rest van de run volgt | `BoardTileTests` |
| SV-11, SV-13..16 | ⬜ Fase 4–5, 7 | — |
| DT-03 (deels) | 🟨 RNG-goldenwaarden en contenthashes gelijk op Linux x86_64 en macOS arm64 en golden dobbelsteenworpen (DT-08, Fase 3) gelijk; volledige replay volgt in Fase 5 | `RNGTests`, `ci_fast.sh` |
| DT-01..02, DT-04, DT-06 | 🟨 DT-01 en DT-04 op het bord (stap 5.2); de rest volgt met de volledige run (Fase 5) | `RunManagerTests` |

## 14. Wijzigingshistorie
| Versie | Datum | Wijziging |
|---|---|---|
| v1.1 | 2026-12-02 | Fase 2: §13 status, INT-01..03 |
| v1.7 | 2026-12-03 | Fase 4 stap 3: UT-STAT-01..06, UT-LINT-01..02 geslaagd |
| v1.8 | 2026-12-03 | Fase 4 stap 4: UT-EFF-01..17, UT-BUD-03, 04, 06 geslaagd |
| v1.9 | 2026-12-03 | Fase 4 stap 5: UT-STR-01..14 geslaagd |
| v1.10 | 2026-12-03 | Fase 4 stap 6: UT-ENM-01..07, UT-CFG-04 geslaagd |
| v1.11 | 2026-12-03 | Fase 4 stap 7: UT-CMB-01..10, PT-07, PT-08 geslaagd; DT-09..11 met de echte regels |
| v1.12 | 2026-12-03 | Fase 4 stap 7, aanvullende controle: PT-08 uitgewerkt tot A1–A8 met lokaliseerbare melding; elf extra engine-tests en de ketenhervatting |
| v1.13 | 2026-12-03 | Fase 4 stap 8: UT-BOSS-01..06 geslaagd; PT-08 met A9 |
| v1.75 | 2026-12-07 | Stap 5.6-2 op macOS groen bij `6b6e6d2`; stap 5.6-3: SV-32 gedefinieerd en geslaagd (`EventSaveTests`), SV-25 en SV-26 uitgebreid |
| v1.74 | 2026-12-07 | Stap 5.6-2: UT-EVT-06..15 geslaagd op uitkomstniveau (`EventRulesTests`, `EventStreamTests`); issue #43 (F5-90) |
| v1.73 | 2026-12-07 | Stap 5.6-1: UT-EVT-01..15 gedefinieerd; UT-EVT-01..05 geslaagd (`EventCycleTests`, 16 tests); UT-LINT-01/02 ook over `Events/` |
| v1.72 | 2026-12-07 | Stap 5.5-7 geslaagd op macOS bij `75266f5` (551/551, identieke contenthashes, geen compilerwaarschuwingen); stap 5.5 afgerond |
| v1.71 | 2026-12-07 | Stap 5.5-7: INT-SHOP-01..05 geslaagd (`ShopIntegrationTests`, 5 tests, eigen audit) |
| v1.70 | 2026-12-07 | Stap 5.5-6 geslaagd op macOS bij `e1b5c36` (546/546); issue #27 opgelost bij `a00a610`: de testbuild zonder compilerwaarschuwing, Linux en macOS 546/546 |
| v1.69 | 2026-12-07 | Stap 5.5-6: UT-SHOP-07..12, DT-05 in de run, SV-31 en UT-RUN-02 met de winkelacties (`ShopRunTests`, 20 tests); audit van `RewardIntegrationTests` aangepast |
| v1.68 | 2026-12-07 | Stap 5.5-5 geslaagd op macOS bij `2df623c` (526/526, identieke contenthashes) |
| v1.67 | 2026-12-07 | Stap 5.5-5: CV-11 en UT-TILE-02 voor de winkelvakjes (`ShopContentTests`); golden opnieuw na uitkomstvergelijking |
| v1.66 | 2026-12-07 | SV-29 voor issue #36 geslaagd op macOS bij `d2864f5` (524/524) |
| v1.65 | 2026-12-07 | Stap 5.5-4c: SV-29 uitgebreid voor issue #36 (F5-74, `FloorsPerStageChangeTests`) |
| v1.64 | 2026-12-07 | SV-29 voor issue #35 geslaagd op macOS bij `f6c2ad5` (517/517) |
| v1.63 | 2026-12-07 | Stap 5.5-4b: SV-29 uitgebreid voor issue #35 (F5-73, `BoardSizeChangeTests`) |
| v1.62 | 2026-12-07 | SV-25/26/29/31 voor 5.5-4 en 5.5-4a geslaagd op macOS bij `4d86305` (511/511) |
| v1.61 | 2026-12-07 | Stap 5.5-4a: SV-29 uitgebreid voor issue #28 (F5-72) |
| v1.60 | 2026-12-07 | Stap 5.5-4: SV-31 geslaagd; SV-25/SV-26 uitgebreid met `pendingShop` |
| v1.59 | 2026-12-07 | Stap 5.5-3: UT-SHOP-04/05/06 en DT-05 op generatorniveau (`ShopGeneratorTests`) |
| v1.58 | 2026-12-07 | Stap 5.5-2: UT-SHOP-05 (deel) voor de stream-parameter; vingerafdruk van de beloningstrekking vastgepind |
| v1.57 | 2026-12-07 | Stap 5.5-1: UT-SHOP-01..03 geslaagd; UT-LINT-01/02 ook over `Shop/` |
| v1.56 | 2026-12-07 | Stap 5.5 gepland: UT-SHOP-01..12, SV-31, INT-SHOP-01..05 gedefinieerd; DT-05 uitgebreid naar generator en run (F5-59..F5-66); nog niet geïmplementeerd |
| v1.55 | 2026-12-07 | Stap 5.4-7 op macOS groen (`d818b96`, 473/473); stap 5.4 definitief goedgekeurd |
| v1.54 | 2026-12-07 | Stap 5.4-7: INT-RWD-01..05 en EX-04 (deels) over hele runs; UT-RUN-02 met de beloningsacties |
| v1.53 | 2026-12-07 | Stap 5.4-6 op macOS groen (`005885c`, 466/466) |
| v1.52 | 2026-12-07 | Stap 5.4-6: UT-RWD-05/06/11/12, UT-LINT-03, EX-04 (deels) in de RunManager; UT-RWD-10 aangevuld met F5-56 (issue #31) |
| v1.51 | 2026-12-07 | F5-55 op macOS groen (`f37d21b`) |
| v1.50 | 2026-12-07 | F5-55: SV-30 uitgebreid (onbekende sleutels in `pendingReward`, geen legendarische uitrusting); 5.4-5 op macOS groen |
| v1.49 | 2026-12-07 | Stap 5.4-5: SV-30 gedefinieerd en geslaagd; SV-25/SV-26 uitgebreid met `pendingReward` |
| v1.48 | 2026-12-07 | 5.4-4 goedgekeurd; generatortest op Stage 2–4 als open punt (F5-53) |
| v1.47 | 2026-12-07 | Stap 5.4-4: UT-RWD-03/04/05/06/10 voor de RewardGenerator geïmplementeerd |
| v1.46 | 2026-12-07 | 5.4-3 goedgekeurd; trekkingen per vervallen optie expliciet (F5-52) |
| v1.45 | 2026-12-07 | Stap 5.4-3: UT-RWD-05/10 voor de steenopties geïmplementeerd |
| v1.44 | 2026-12-07 | 5.4-2 op macOS groen (`47f7d37`) |
| v1.43 | 2026-12-07 | Stap 5.4-2: CV-19 en UT-RWD-05/07/08/09 (gear) geïmplementeerd |
| v1.42 | 2026-12-07 | UT-RWD-10 aangevuld (F5-50); 5.4-1 ook op macOS groen |
| v1.41 | 2026-12-07 | Stap 5.4-1: UT-RWD-01..05 op het niveau van de rekenregels geïmplementeerd; UT-LINT-01/02 ook over `Rewards/` |
| v1.40 | 2026-12-07 | CV-19 gedefinieerd (gepland, F5-48) |
| v1.39 | 2026-12-07 | UT-RWD-07..12 gedefinieerd (gepland, F5-39..F5-43); EX-04 deels voor 5.4 omschreven (F5-44) |
| v1.38 | 2026-12-07 | UT-RWD-01..06 gedefinieerd (gepland voor stap 5.4, F5-35..F5-38; nog niet geïmplementeerd) |
| v1.37 | 2026-12-07 | UT-LINT-03 gedefinieerd (gepland voor stap 5.4, F5-33; nog niet geïmplementeerd) |
| v1.36 | 2026-12-04 | §11: `SaveV2FreezeTests` controleert alleen zijn eigen tijdelijke map (F5-30); seriële ronde blijft |
| v1.35 | 2026-12-04 | DT-10 en §11: `cinder-tool` uit de build van de tests, falen in plaats van overslaan (F5-29) |
| v1.34 | 2026-12-04 | §11: F5-28, `Tools/ci.sh` en `Tools/ci_compare.sh` uitgefaseerd; `Tools/ci_fast.sh` is de enige CI |
| v1.33 | 2026-12-04 | §11: `Tools/ci_fast.sh` (F5-27: release-tests, parallel per klasse, inventariscontrole) is de standaard-CI; `Tools/ci.sh` blijft referentie; bewijs via `Tools/ci_compare.sh` |
| v1.32 | 2026-12-04 | Fase 5 stap 5.3: UT-TILE-01..05 gedefinieerd en geslaagd; SV-09/10 op het bord; UT-RUN-02 met keuze- en gevechtsacties |
| v1.31 | 2026-12-04 | Fase 5 stap 5.2: SV-26..SV-29 gedefinieerd en geslaagd; SV-25 met `run_v3_fields.txt`; UT-RUN-01/02, DT-01/04 op het bord; UT-LINT ook over `Run/` |
| v1.30 | 2026-12-04 | Fase 5 stap 5.1: UT-BRD-01..07 geslaagd; UT-LINT ook over `Board/` |
| v1.29 | 2026-12-04 | F4-90 (issue 23): UT-CFG-05..07 voor varianten van BalanceConfig; vijf bestaande wijzigplekken (simulator, CombatEngineTests ×3, DiceContentTests) via `with` |
| v1.28 | 2026-12-04 | F4-89 (O-6(e)): Laatste Wake bij effect-, gezel- en baasregelschade, niet bij statusschade (UT-CMB-12, drie tests); INT-05 zonder uitgesloten cellen |
| v1.27 | 2026-12-04 | F4-88 (O-6(g)): `onKill` van stenen alleen bij de eigen slag; counter-test aangepast, gezel-test nieuw (UT-CMB-12); INT-05 met 420 golden cellen |
| v1.26 | 2026-12-03 | Stap 10: resultaten SIM-02 (gemeten) en SIM-04 (voorlopig) uit `reports/sim-2026-12-03-5a587fb/` |
| v1.25 | 2026-12-03 | Stap 10: simulator-tests (F4-87); SIM-02/SIM-04 via `simulate-batch` |
| v1.24 | 2026-12-03 | UT-CMB-12: O-6(a)–(d), (f) bevestigd volgens F4-82..F4-86 |
| v1.23 | 2026-12-03 | UT-CMB-11: `onLowHP(p)` definitief volgens F4-81 (O-7 gesloten) |
| v1.22 | 2026-12-03 | DT-12: O-15 besloten met (a); macOS-run stap 9.5b vastgelegd (346/346, golden gelijk) |
| v1.21 | 2026-12-03 | Fase 4 stap 9.5b: SV-25 (schemavingerafdruk), SV-06 bevroren fixtures (F4-80) |
| v1.20 | 2026-12-03 | SIM-04 uitgebreid volgens het voorlopige O-3-besluit (aan/uit, frequentie per vijandsoort, geraakte builds, effect bij vijanden en bazen) |
| v1.19 | 2026-12-03 | Fase 4 stap 9.5 (deelstap): INT-05 (420 gevechten, golden zonder open ontwerpvragen), EX-01, 02, 05, 06, 07, 09, 10 (F4-79) |
| v1.18 | 2026-12-03 | Fase 4 stap 9.5a: PT-09, DT-12 (vijf gevechten), DT-13, velddekking van de referentiefixture, SV-06 uitgebreid |
| v1.17 | 2026-12-03 | F4-77: CV-17 en laadcontrole tegen een vluchtende baas |
| v1.16 | 2026-12-03 | Fase 4 stap 9.4: statistieken en afsluiting, crashes tijdens de afsluiting |
| v1.15 | 2026-12-03 | Fase 4 stap 9.3: opslaan na elke stap, crash- en corruptietests midden in een gevecht |
| v1.14 | 2026-12-03 | Fase 4 stap 9.1 (harnas) en 9.2 (inhoudelijke laadcontrole); SV-07 aangepast, SV-22 afgerond |
| v1.6 | 2026-12-03 | Fase 4 stap 2a: DT-09..11 geslaagd met het proefgevecht |
| v1.5 | 2026-12-03 | Fase 4 stap 2: SV-18..24, PT-10, UT-JSON-05 geslaagd; SV-17 aangepast aan v2; SV-22 "budget boven max" naar de effectmotor |
| v1.4 | 2026-12-03 | Fase 4 stap 1: CV-17, CV-18 (+ status) |
| v1.3 | 2026-12-03 | Fase 4 stap 0: UT-ENM-01..06, UT-BOSS-01..06, UT-LINT-02, UT-JSON-05, UT-CFG-04, PT-07..10, DT-09..13, SV-18..24, INT-05..06 (ontwerp) |
| v1.2 | 2026-12-03 | Fase 3 (Linux + macOS 147/147): CV-15/16, UT-DIE-11..12, UT-PIPE-10..13, UT-COMBO-09, DT-08, SV-17, INT-04; UT-BUD-01..02 naar Fase 3; §13 status |
