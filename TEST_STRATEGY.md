# CINDERDICE — Test Strategy v1.1

Versie **1.1** · 2026-12-02. Beschrijft **wat** er getest wordt, **hoe**, en **welk bewijs** een
balanswaarde of systeem nodig heeft. Gerelateerd: [TECHNICAL_ARCHITECTURE](TECHNICAL_ARCHITECTURE.md) ·
[BALANCING](BALANCING.md) §0/§16 · [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) ·
[DECISION_LOG](DECISION_LOG.md) §6 (V-01..V-10).

> **Huidige stand (2026-12-02, na Fase 2):** CinderCore heeft **69 geautomatiseerde tests, alle geslaagd**
> (Swift 6.0.3 op Linux x86_64 en Swift 6.4.2 op macOS 26 arm64, `Tools/ci.sh`). Ze dekken RNG, canonieke JSON/SHA-256, contentvalidatie,
> BalanceConfig, het savegame-schema, persistence en integratie (zie §13). Er zijn nog **geen gameplay-,
> simulatie- of speeltestresultaten**: worpen, gevechten en het bord bestaan nog niet. Op macOS slagen de
> RNG-goldenwaarden die op Linux zijn vastgelegd, en de contenthashes zijn gelijk (eerste bewijs voor DT-03). De analytische scripts `combo_odds.py` en `round_ev.py` blijven status **B**.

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

---

## 4. Unit- en golden tests (UT)
Golden = een vaste invoer met een vaste, met de hand uit BALANCING berekende uitkomst.
| Groep | ID's | Inhoud | Fase |
|---|---|---|---|
| RNG | UT-RNG-01..04 | reproduceerbaarheid per seed; onafhankelijke streams (een winkel-reroll verschuift de gevechtsworpen niet); Codable-state; uniformiteit (χ², sanity) | 2 |
| Basis | UT-JSON-01..04, UT-SHA-01..02 | canonieke JSON (volgorde-onafhankelijk, getallen, strikte parser, Codable-brug); SHA-256 tegen NIST-vectoren en incrementeel | 2 |
| Config | UT-CFG-01..03 | BalanceConfig laadt alle BALANCING-keys; profieloverlay; `Ruleset.validate()` | 2 |
| Dobbelstenen | UT-DIE-01..10 | slots 3→4→5 (D19), reserve 3, Tweeling = 2 slots, gravure ≤ 3 en vlak ≤ 9, herschikken, smelten = 20 goud, Graveertekens max 3, Vuist bij 0 stenen | 3 |
| Pipeline | UT-PIPE-01..09 | volgorde van de 7 stappen; Spiegel (ook alleen-spiegels); Tweeling; Zandloper; held- vs vijand-wijzigers; clamp 0–9; ★ kiest max schade (gelijk → laagste); natuurlijk max na gravure, vóór stap 4–5 | 3 |
| Combo | UT-COMBO-01..08 | elke Slagrite voor 1–6 stenen (tabelgedreven); 0 telt mee; geen wrap-around; beste rite = max schade, gelijk → hoogste rang; mult alleen op scorende stenen; verdeling vs `combo_odds.py` (±0,5 pp bij 10⁶ worpen) | 3 |
| Stats | UT-STAT-01..06 | volgorde TECH §5.3; `(b+Σplat)×(1+Σpct)×Πmul`; plafonds; archetype ×1,2/×0,8; `StatBreakdown` | 4 |
| Slag | UT-STR-01..12 | trefkans + clamp; natuurlijk max mist nooit en crit (D20); crit-plafond 75%, CritDMG ×3; mult-plafond ×6/×8; Def-bodem 25%; schild; afronding half-away-from-zero; min 1; lifesteal → heal-pool 15%; Echo/Counter zonder natuurlijke crit (D29); geen counter op counter | 4 |
| Gevecht | UT-CMB-01..10 | rondevolgorde; initiatief (gelijk → held); Echo-accumulator; beslispunt drankje < 40%; drankje tussen rondes; statussen; bazen-fasen; sudden death (config); einde bij kill | 4 |
| Budget | UT-BUD-01..06 | elke scope reset correct; recursiediepte 1; stat-winst 3/verdieping; goud 60/verdieping; Asgloed 3/verdieping; Laatste Wake 1/run | 4 |
| Effecten | UT-EFF-xx | één golden test per effecttype en per `custom(id)` | 4–6 |
| Bord | UT-BRD-01..08 | 2d6-verdeling; wrap-around; passeren vs landen; Poort = verdieping voltooid; verversing 50%; bakens ≤ 10, schaduwen ≤ 4/5 (D30) | 5 |
| Encounters | UT-ENC-01..08 | Eenentwintig (bust/stand/gelijk); Bouwveld; Fortuinrad; winkelinflatie +10%; Nachtmarkt ×1,5; events (keuzegraaf, kosten) | 5 |
| Run | UT-RUN-01..08 | state machine; **UT-RUN-02: elke actie ∈ `legalActions()` slaagt, elke andere gooit**; afrekening; Runscore; statistieken | 5 |
| Meta | UT-PROG-01..08 | **UT-PROG-01: alleen Settlement muteert ProfileState**; trainingskosten 20×1,22ⁿ; Erfstenen; Taxateur-duplicaten → ster; gezelniveaus; Zuivere Run | 7 |
| Expansion | UT-EXP-xx | per module (X1–X9): flag uit = geen effect; fallback; budgetten; Wegrite-ladingen ≤ 3 | 8 |
| Langetermijn | UT-LT-01..08 | Asniveaus cumulatief; prestatie-voorwaarden; codex; dagelijkse seed (D34) | 9 |
| Lint | UT-LINT-01 | geen numerieke literals in `Combat/` en `Effects/` buiten BalanceConfig (TR-7) | 4 |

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

### 5.2 Determinisme en replay (DT)
| ID | Test |
|---|---|
| DT-01 | Dezelfde seed + dezelfde acties ⇒ byte-identieke `RunState` |
| DT-02 | Een gevecht met dezelfde seed ⇒ identieke `[CombatEvent]` |
| DT-03 | Uitvoer identiek op Linux en macOS (golden replay) |
| DT-04 | Opslaan → laden → doorgaan ⇒ identiek aan zonder opslaan (na elke actie) |
| DT-05 | Een winkel-reroll verandert de volgende gevechtsworp niet (streams) |
| DT-06 | Replaybestanden van eerdere versies spelen af met de juiste contentHash (of geven een duidelijke fout) |
| DT-07 | Dagelijkse seed: dezelfde datum ⇒ dezelfde Stage, modifiers en seed |

### 5.3 Save en migratie (SV)
| ID | Test |
|---|---|
| SV-01 | Round-trip RunState, ProfileState, Settings |
| SV-02 | Checksum-fout ⇒ `.bak` geladen |
| SV-03 | `.bak` ook kapot ⇒ quarantaine + melding; het profiel blijft intact |
| SV-04 | Atomisch schrijven: onderbreking na `.tmp` laat het oude bestand intact |
| SV-05 | Nieuwere schemaversie ⇒ niet laden, niet overschrijven |
| SV-06 | Migratieketen v1 → huidig met fixtures van elke versie |
| SV-07 | Onbekend ID ⇒ fallback uit `deprecated.json`, gelogd |
| SV-08 | Lege/ontbrekende bestanden ⇒ nieuw profiel zonder crash |
| SV-09 | Mid-combat opslaan na elke ronde |
| SV-10 | Laden mid-combat ⇒ identiek vervolg (RNG in CombatState) |
| SV-11 | `activeRunID`: een verdwenen run telt als opgegeven, nooit dubbel |
| SV-12 | Extensieblobs ontbreken ⇒ standaardstate |
| SV-13..16 | Profielmigraties: training, Erfstenen, relic-sterren, prestaties/codex |

---

## 6. Simulatie (SIM)
Simulator: TECH §12. Elk rapport bevat commit, BalanceConfig-hash, contentHash, profiel, bot, aantal
runs en seeds. Minimaal 10.000 runs per configuratie, tenzij anders vermeld; 95%-betrouwbaarheids-
intervallen worden gerapporteerd.
| ID | Vraag | Doel (BALANCING §1) | V |
|---|---|---|---|
| SIM-01 | Winstkans Stage 1 voor een nieuw profiel | G6: 20–35% | — |
| SIM-02 | Rondes per gevecht en HP-verlies; baasduur | G3–G5: 2–4 / 7–12 rondes; 10–20% | V-03, V-05 |
| SIM-03 | Winstkans per archetype (13) | G8: 35–60%; geen > 1,3× gemiddelde | V-02 |
| SIM-04 | Sudden death: hoe vaak, en het effect op de winst; vergelijk aan/uit en startronde 10/12/14 | gevechten > 12 rondes < 5%; **uitkomst beslist O-3** | V-04 (O-3) |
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
| EX-04 | OP-04: Gouden Steen + Zevenster + Raaf | goud uit triggers ≤ 60 per verdieping; inflatie werkt |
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

## 11. CI en definitie van groen
- Elke build: CV + UT + PT (kort) + DT + SV + INT + EX (+ REG vanaf Fase 7) op Linux en macOS.
- `Tools/ci.sh` voert dit nu uit voor wat bestaat (documentreferenties, ID-check, build, `swift test`,
  `cinder-tool validate` per profiel).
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

## 13. Status per test-ID (Fase 2)
Alleen wat werkelijk als test bestaat en geslaagd is (69/69 op Linux; 68/68 CinderCore op macOS, 2026-12-02). Alle andere ID's in dit
document zijn nog **ontwerp**.
| ID's | Status | Testbestand |
|---|---|---|
| UT-RNG-00..04, DT-05 (in UT-RNG-02), DT-07, golden streamreeks | ✅ geslaagd | `RNGTests` |
| UT-JSON-01..04, UT-SHA-01..02, ContentID-formaat | ✅ geslaagd | `FoundationTests` |
| CV-01..12, CV-14, LOAD, alle packs geldig, 387 ID's | ✅ geslaagd | `ContentTests` |
| UT-CFG-01..03, CapPolicy, merge | ✅ geslaagd | `RulesTests` |
| SV-01 (+ RunFactory, canonieke encoding) | ✅ geslaagd | `SaveSchemaTests` |
| SV-02..08, SV-12, invariant = corrupt | ✅ geslaagd | `PersistenceTests` |
| INT-01..03 | ✅ geslaagd | `IntegrationTests` |
| CV-13 | ⬜ Fase 4 (heeft de slagformule nodig) | — |
| SV-09..11, SV-13..16 | ⬜ Fase 4–5, 7 | — |
| DT-03 (deels) | 🟨 RNG-goldenwaarden en contenthashes gelijk op Linux x86_64 en macOS arm64; volledige replay volgt in Fase 5 | `RNGTests`, `ci.sh` |
| DT-01..02, DT-04, DT-06 | ⬜ Fase 4–5 (acties en replay) | — |
