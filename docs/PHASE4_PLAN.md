# Fase 4 — Dobbelslag en CombatEngine: analyse en implementatieplan

Status: **voorstel, wacht op goedkeuring** · 2026-12-03 · er is nog niets geïmplementeerd.
Basis: GAME_DESIGN §5–§7, BALANCING §2–§4, §7, §11–§13, TECHNICAL_ARCHITECTURE §3, §5.2–§5.5, §6–§9,
CONTENT_CATALOG §3–§4, §7–§10, CONTENT_AUDIT (OP-01..10), DEVELOPMENT_ROADMAP Fase 4, TEST_STRATEGY §4–§7,
de code van Fase 2–3 (`Packages/CinderCore`).

Voorwaarde: Fase 3 is pas definitief afgerond na een groene macOS-run van de eindstand
(147 tests, contenthashes core `9c4b952a…`, expanded `068680ea…`, lab `66163ea4…`, golden worpen DT-08).

---

## 1. Uitgangspunten (bewaakt in elke stap)
- **Expanded is de primaire spelervaring (D16).** Elk Fase 4-systeem werkt in `core`, `expanded` en `lab`;
  EXP-gedrag komt via flags, `requires`/`fallback` en extension points, nooit via `if profile == …`.
- **Heroll-basis:** automatische gevechten op statistieken [H] (R14, R15), met Dobbelslag als invulling (D10, D18).
- **Dobbelstenen blijven het belangrijkste systeem:** elke slag is een Slagsteen; stats schalen de worp, ze vervangen hem niet (GAME_DESIGN §2.1).
- **Declaratieve content:** gedrag zit in content-effecten en de gesloten vocabulaire (TECH §6). `custom(id)` alleen voor bazen en events, met een golden test per id.
- **Deterministisch:** alle kansen uit `RunState.rng` (stream `combat`); vaste aantallen trekkingen per slag (zie B-12).
- **Bestaande ID's en saves:** geen ID verdwijnt (387, D36); RunState gaat naar schema v2 met een migratie die elke v1-save laadt.
- **Plafonds en beveiligingen uit de audit:** multCap ×6/×8, crit ≤ 75 %, CritDMG ≤ ×3, Evasion ≤ 50 %, Counter ≤ 40 % en geen counter op counter, heal-plafond 15 %, Def-bodem 25 %, recursiediepte 1, budgetten (BALANCING §12), vijand ≥ 1 steen, bazen immuun voor steenverwijdering.
- **Geen nieuwe mechanieken** zonder toets aan het ontwerp en een DECISION_LOG-besluit (D38). Waar content een mechaniek nodig heeft die de vocabulaire niet heeft, staat dat hieronder als open beslissing.

---

## 2. Analyse van de huidige stand

Legenda: ✅ gebouwd en getest · 📐 alleen ontwerp/schema · ⚠️ tegenstrijdig of onvolledig.

| Onderwerp | Code (Fase 2–3) | Ontwerp | Gat voor Fase 4 |
|---|---|---|---|
| **Schade per gevechtsdobbelsteen** | ✅ waarden per slot (pipeline 1–7), natuurlijk maximum, `comboValues` (Tweeling 2×) | 📐 BALANCING §3.2, TECH §5.5 (11 stappen) | StrikeResolver + `StrikeTrace`; per-steen-effecten (`modifyStrike` van Goud, Prisma, Vervloekt, Doorn `noStrike`) |
| **ComboDetector en Slagrites** | ✅ exact gelijk aan `combo_odds.py`; ★-keuze; `RollEvaluator`-protocol met de tijdelijke `SumEvaluator` | 📐 TECH §5.4: keuze op verwachte schade zonder RNG | Echte evaluator (F3-6). Het protocol krijgt alleen waarden mee, geen stenen: per-steen-mults (Goud ×0,75, Prisma ×0,5, Doorn 0) zijn niet zichtbaar → API-uitbreiding |
| **Crits en natuurlijke maxima** | ✅ `isNaturalMax` per steen (na gravure, vóór stap 4–5); Spiegel/★ zonder | 📐 D20 (iedereen), D29 (Echo/Counter niet natuurlijk) | Crit-kans met CapPolicy; crit-bereik (`critRangeAdd`: Rouwwolf, Dolk) is niet gedefinieerd t.o.v. "mist nooit" (B-4) |
| **ATK Speed, initiatief, Echo** | — | 📐 BALANCING §3.4; `caps.echoPerRound` = 1; `combat.echoMultiplierEchoDie` | Accumulator per zijde in CombatState; Echosteen ("in plaats van de hoogste"); Loden Steen −0,1 per steen |
| **Defense, Accuracy, Evasion, schilden** | — | 📐 trefkans-formule, platte Def met 25 %-bodem, schildvlak = waarde × 2 | Schild-timing ⚠️ (B-13); schild en Def voor statusschade (B-10) |
| **Counter-aanvallen** | — | 📐 laagste steen, plafond 40 %, geen counter op counter; Kliefschild/Spiegelzegel: hoogste steen | Wanneer een counter-kans ontstaat (raak/mis, op Echo) en welke steen "laagste" is (B-5) |
| **Vijandstenen en -effecten** | ✅ `rollEnemy` met `die.enemy.*`; stap-5-wijzigers van de tegenstander (F3-17) | 📐 schaal f/s (BALANCING §7.1), vijand-crit 0 % / ×1,5 (D20) | EnemyFactory (schaal, encounterkind), traits als effecten; **vijand-crit-sleutels ontbreken in BalanceConfig**; 22 van 25 vijanden en 22 van 24 traits zijn `stub` |
| **TriggerBudget en recursie** | ✅ scopes, recursiediepte, events stap 7 (alleen gemeld) | 📐 BALANCING §12 | Budget opslaan in RunState (nu los, `RunCounters.perFloor/perRun` worden niet gebruikt); resourcebudgetten (goud 60/verdieping, stat-stap 3/verdieping/bron) zijn geen effectbudgetten maar plafonds per resource |
| **Baasfasen en baasregels** | — | 📐 fase 2 ≤ 50 %, fase 3 ≤ 20 % vanaf Asniveau 6; regels per baas (CATALOG §4) | **Geen baasschema** (alle 8 bazen `stub` met alleen `design`); "elke 3e ronde" en "+1 steen" zijn niet in de vocabulaire (B-17) |
| **Zegeningen, relics, uitrusting, gezellen** | ✅ alleen loadout-data: `blessings`, `gear` (defID, rarity, affixes), `metaSnapshot.relics` (★), `metaSnapshot.pet` | 📐 TECH §5.3 volgorde; alle 38 zegeningen, 36 relics, 18 gear, 6 gezellen `stub` | StatModifierStack + EffectResolver; **GearInstance bewaart geen statwaarden** (hangen af van de verdieping van de drop); **HeroState heeft geen plek voor run-blijvende stat-winst** (Pelgrim +4 max HP, Tweelingmunt, Hongerig Zwaard) |
| **Opslag en herstel van CombatState** | ⚠️ `CombatState` v1 = 8 velden (geen vijandstenen, statussen, accumulators, fase, cooldowns, beslispunt); `RollResult` is niet Codable | 📐 TECH §7.3, SV-09/10 | Schema v2 + eerste productiemigratie; worpen Codable maken |

**Conclusie:** de dobbelsteenkant (Fase 3) is gereed om op te bouwen. Wat ontbreekt is het hele
gevechtsdeel; daarnaast zijn er drie schemagaten (CombatState, run-blijvende stats, gear-statwaarden),
een paar vocabulairegaten en ontwerpvragen (§3).

---

## 3. Ontwerptegenstrijdigheden en ontbrekende beslissingen

Elk punt krijgt na je keuze een nummer **F4-n** in DECISION_LOG §3.1 (zoals F3-1..17).
**[U]** = jouw ontwerpbeslissing nodig. **[T]** = technische invulling; ik volg de aanbeveling tenzij je bezwaar hebt.

### 3.1 Tegenstrijdigheden tussen documenten
| # | Waar | Tegenstrijdigheid | Voorstel |
|---|---|---|---|
| C-1 | GAME_DESIGN §6.1 ↔ BALANCING §3.6 | schild vervalt "aan rondestart" ↔ "aan het einde van de ronde" | vervalt aan het **einde** van de ronde, na `onRoundEnd`; `relic.ward_seal` houdt max 20 % max HP vast [T] |
| C-2 | CONTENT_AUDIT OP-01 ↔ CATALOG §5.1/§7 | Kroonvlak "×1,5 additief" ↔ "+0,5 mult" | +0,5 additief (catalogus is leidend); de vraag op wie het geldt is B-6 |
| C-3 | TECH §7.3 ↔ code | `CombatState.rng` ↔ de RNG staat in `RunState.rng` (stream `combat`) | code behouden, TECH aanpassen [T] |
| C-4 | ROADMAP Fase 4 acceptatie ↔ `round_ev.py` | "≤ 2 % van `round_ev.py`" terwijl het script niet afrondt en geen min-1-regel kent; bij vijandslagen (ATK 5 tegen Def 1, ≈ 1–2 schade per slag) geeft afronding tientallen procenten verschil | `round_ev.py --rounding` toevoegen (afronden half-away-from-zero, min 1); vergelijken tegen die variant [T] |
| C-5 | `RollEvaluator.swift` | verwijst naar "BALANCING §2.2" | moet §3.2 zijn [T] |
| C-6 | BALANCING §3.5 / D28 | heal-plafond "per ronde" zonder kant | geldt voor **beide** kanten (ook Regen/Lifesteal van vijanden en bazen) [U] |

### 3.2 Ontbrekende beslissingen
| # | Vraag | Opties | Aanbeveling |
|---|---|---|---|
| B-1 [U] | **Scope inhoud:** zegeningen, relics, gear en gezellen staan in Fase 6. Zonder ready-content zijn interacties niet echt te testen. | (a) alleen testfixtures; (b) een **referentieset** van ± 16 CORE-items ready (één per effecttype); (c) alle CORE-items | **(b)**: `bless.sun` (statMul), `bless.stone` (statAdd), `bless.anvil` (stap 4), `bless.pairs` (comboMultAdd), `bless.ember` (eerste slag crit), `relic.splinter_one` (bonusDamage), `relic.thorn_seal` (counter), `relic.cup_moss` (regen), `relic.last_stand` (1/run), `relic.mourning_crown` (hpBelowPct), `gearBase.axe`/`dagger`/`hammer` + `gear.weapon.toll_crown_sword`, `pet.ash_raven`, `pet.grave_hound`. De rest blijft Fase 6 |
| B-2 [U] | **Scope bazen:** roadmap zegt "bazen van Stage 1" (= alleen `boss.pale_toll`). | (a) alleen Tollenaar; (b) baasframework + **alle drie CORE-bazen** (Tollenaar, Moeder der Ketenen, Gedoofde Ster) | **(b)**: ze testen drie verschillende mechanieken (heal-straf, stap-5-wijziger, periodiek schild/extra steen); de vijanden van Stage 2–3 blijven Fase 5 |
| B-3 [U] | **EXP in Fase 4:** elementen/statussen Brand-Bevroren-Keten-Schaduw, Asgloed-beslispunt, elites/affixen, EXP-bazen staan in Fase 8. | (a) roadmap volgen, alleen extension points en schema; (b) naar voren halen | **(a)**: CombatState v2 en het beslispuntmodel ondersteunen ze al (geen tweede migratie); EXP-content met `requires` krijgt zijn `fallback` of wordt overgeslagen, zoals in Fase 3 |
| B-4 [U] | **Crit-bereik** (`critRangeAdd`: Rouwwolf, Dolk): een waarde ≥ max − 1 is crit. Mist die ook nooit, en vuurt `onNaturalMax`? | (a) alleen crit; (b) volledig natuurlijk maximum | **(a)**: alleen crit; "mist nooit" en `onNaturalMax` blijven voor het echte maximum (D20 blijft zuiver) |
| B-5 [U] | **Counter:** wanneer en met welke steen? | kans per ontvangen slag (raak of mis?), ook op Echo? laagste van welke stenen? | kans bij **elke ontvangen slag, raak of mis**, ook op Echo, nooit op een counter, alleen als de verdediger leeft; waarde = laagste definitieve waarde van de eigen **slaande** stenen deze ronde (Doornsteen niet; Vuist = 1) |
| B-6 [U] | **Kroonvlak +0,5:** op de hele rite of alleen op de Kroonsteen? | (a) alle scorende stenen; (b) alleen de eigen slag | **(a)**, additief in de rite-mult en onder multCap; meerdere kronen tellen op |
| B-7 [U] | **Sudden death** "+15 % per ronde, cumulatief": lineair (1 + 0,15·n) of samengesteld (1,15ⁿ)? Op welke schade? | | **lineair**, na multCap, op alle slagen (incl. Echo, Counter, gezelschade); niet op statusschade en zelfschade. Blijft O-3 (SIM-04) |
| B-8 [U] | **Zelfschade dodelijk?** Bloedsteen: nooit onder 1 HP (OP-07). Vloekvlak (5 %), `bless.blood`, Bloedcontract (EXP) zeggen niets. | (a) alleen Bloedsteen min 1; (b) alle `selfDamage` min 1 | **(b)**: zelfschade doodt nooit; schade door een vijand- of baasregel (Asroosmoeder) is vijandschade en kan wel doden |
| B-9 [U] | **Gelijktijdige dood** (Doornen/reflectie, Bloedcontract). | | volgorde binnen een slag: schade → lifesteal (heal-plafond) → dood-check doel (Laatste Wake) → alleen als het doel leeft: reflectie/doornen → dood-check aanvaller. Wie eerst op 0 staat, verliest |
| B-10 [U] | **Statusschade** (Schroei): per stapel? Def en schild? Verdiepingsschaal? | | per stapel `2 × (1 + 0,15·(f−1))`, negeert Def, wordt door een (vastgehouden) schild geabsorbeerd, telt niet voor sudden death |
| B-11 [U] | **Rite-keuze en ★ in Fase 4** (opvolger F3-6) | (a) verwachte ruwe schade vóór Def/crit/treffen, met per-steen-mults; (b) volledige verwachte schade incl. Def, trefkans en crit-kans | **(a)**: deterministisch, sluit aan op `round_ev.py` en `combo_odds.py`; (b) maakt de keuze tegen pantser beter maar onvoorspelbaarder en wijkt af van de B-cijfers |
| B-12 [T] | **RNG-volgorde per slag** | trekken alleen als nodig, of altijd | **altijd** vast: treffen, crit, (counter-kans bij de verdediger) — ook als een natuurlijk maximum de uitkomst al vastlegt (zoals F3-12) |
| B-13 [T] | Schildvlak | | schild = definitieve waarde × `shieldFaceMultiplier` (× 1,5 met Torenschild), in stap 7, geldig tot het rondeeinde; de steen slaat gewoon |
| B-14 [T] | 0-slagen | | een 0-slag is een slag (treffen/crit/`onStrike`/counter-kans), schade 0 (`bless.zero` EXP: ATK × 0,5) |
| B-15 [U] | **Steen verwijderen bij een baas** (Grafhond, Bevroren): "−1 waarde, min 1" — welke steen? | hoogste / alle | **alle** baasstenen −1 (min 1) in die ronde, gelijk aan Bevroren-op-baas (BALANCING §3.7) |
| B-16 [U] | **Gezelschade** (Askraai: 60 % ATK) | slag of niet? | geen slag: geen treffen/crit, Def met bodem en schild gelden, telt voor sudden death, geen `onStrike`/counter |
| B-17 [U] | **Vocabulaire-uitbreiding** (TECH §6.6, D38): nodig voor CORE-content | | conditie **`roundEvery {n, offset}`** (Klokkenluider, Gedoofde Ster; EXP: Kaarsgeest, Hovenier, `gearSet.bellwarden`); veld **`subject: "opponent"`** op een effect voor triggers van de tegenstander ("jouw drankje", "jouw Paar"); bazen krijgen een **fase-schema** (`phases: [{atHPPct, dice, stats, effects}]`) in plaats van effecten; `custom(id)` voor de Tollenaar-drankjesregel en `trait.flee`. Geen nieuw spelersmechaniek |
| B-18 [U] | **Baasfase-overgang:** wanneer? | direct na de slag / volgende ronde | HP-drempel na elke schade gecontroleerd; de nieuwe fase gaat in **aan het begin van de volgende ronde** (stenen, Speed, regels); meerdere drempels in één ronde → in volgorde |
| B-19 [T] | Lifesteal-grondslag | | schade aan HP ná schild, begrensd op de resterende HP van het doel (geen overkill) |
| B-20 [T] | Opslag | | RunState **schema v2** + migratie v1→v2 (eerste productiestap van de keten): CombatState v2, Codable worpen, `hero.runStatBonuses`, gear-statregels als concrete waarden bij de drop, één `TriggerBudget` in RunState (vervangt de ongebruikte `perFloor`/`perRun`). De v1-fixture blijft laden (SV-06) |
| B-21 [T] | Vijand-crit in BalanceConfig | | `enemy.critRate` 0, `enemy.critDmg` 1,5 (D20); bazen `scaling.boss.critRate` 0,05 (bestaat) |
| B-22 [T] | `trait.chill` | | status `curse_slow` (Speed −0,2) voor 2 rondes, stapelt niet (verversen) |
| B-23 [T] | Echo-accumulator | | start op 0 per gevecht, overschot boven 1 blijft binnen het gevecht staan, max 1 Echo per zijde per ronde |

---

## 4. Scope

**In Fase 4:** StatModifierStack · EffectResolver (CORE-vocabulaire voor gevechten) · TriggerBudget in de
runstate · StrikeResolver + `StrikeTrace` · StrikeEvaluator (vervangt `SumEvaluator`) · EnemyFactory +
vijandstenen + traits · statussen Schroei en Ketenvloek · CombatEngine (rondes, initiatief, Echo, counters,
schilden, heal-plafond, drankjes-beslispunt, sudden death) · BossRules (fasen) + CORE-bazen (B-2) ·
CombatState v2 + migratie · simulator-basis (`cinder-tool simulate-combat`) · P1 debug-CLI (optioneel, zie stap 10).

**Niet in Fase 4:** bord, tegels, encounters en beloningen (Fase 5; alleen de haken: `onKill`-goud binnen
budget, Kill Recovery, tellers van Ziel/As) · overige zegeningen/relics/gear/gezellen (Fase 6) · Settlement
(Fase 7) · EXP-modules X1–X9 (Fase 8; B-3) · de app (P2).

---

## 5. Implementatiestappen

Elke stap: eigen commit na groene `Tools/ci.sh`, rapport met gewijzigde bestanden, nieuwe tests, echte
testuitvoer, afwijkingen en risico's.

| Stap | Inhoud | Afhankelijk van | Deliverables | Tests | Acceptatie |
|---|---|---|---|---|---|
| **0** | Fase 3 afsluiten; besluiten F4-n vastleggen | macOS-run; jouw keuzes uit §3 | DECISION_LOG §3.1 (F4-n), TECH §6 (vocabulaire), §7.3 (CombatState v2), BALANCING (nieuwe sleutels), TEST_STRATEGY (nieuwe ID's §7) | `check_doc_refs.py` | docs consistent; 387 ID's |
| **1** | **Schema en content-basis**: BalanceConfig-sleutels (vijand-crit, statusschaal, sudden-death-modus); vocabulaire (`roundEvery`, `subject`); baasschema met fasen; argumentvalidatie van gevechtseffecten (`modifyStrike`, `bonusDamage`, `addShield`, `selfDamage`, `applyStatus`, `statAdd`/`statMul`, `critRangeAdd`, `comboMultAdd`, `removeEnemyDie`, `heal`/`healPct`, `gainGold`); Stage 1-vijanden + traits + CORE-bazen + referentieset ready (EN + NL) | stap 0 | `Content/CombatSchema.swift`, `ContentValidator` (CV-17 baas, CV-18 gevechtseffecten), packs, loc, `balance.json` | CV-17/18 met kapotte fixtures; ready-tellingen | 0 fouten in alle profielen; 387 ID's; bestaande 147 tests groen |
| **2** | **Savegame v2**: CombatState v2 (vijandinstantie, stenen, HP, schild, statussen, fase, accumulators, cooldowns gezel, laatste worpen, beslispunt, slagteller), Codable worp-types, `hero.runStatBonuses`, gear-statregels, TriggerBudget in RunState; migratie v1→v2 | stap 1 | `Model/RunState.swift`, `Model/CombatState.swift`, `Persistence/Migrations`, fixture `run_v2.json` | SV-06 (v1 → v2), SV-18 (CombatState round-trip), DT-08 opnieuw | elke v1-save laadt zonder meldingen; v2 round-trip byte-identiek |
| **3** | **StatModifierStack + CapPolicy**: basis → archetype → meta → relics (★) → gear → zegeningen → Tekens → gezel → extensies → baas/vloek → plafonds; `StatBreakdown` | stap 2 | `Combat/StatModifierStack.swift`, `Combat/StatBreakdown.swift` | UT-STAT-01..06 | elke stat = formule TECH §5.3; plafonds alleen via CapPolicy |
| **4** | **EffectResolver + condities + budgetten**: handlers per CORE-gevechtseffect; run-condities (`hpBelowPct`, `isBoss`, `floorGte`, `comboAtLeast`, `roundEvery` …) in een `EffectContext`; `subject`; recursiediepte; resourceplafonds (goud 60/verdieping, stat-stap 3/verdieping/bron, Laatste Wake 1/run) | stap 3 | `Effects/EffectResolver.swift`, `Effects/EffectContext.swift`, `Effects/ResourceBudget.swift` | UT-EFF-xx (één per effect), UT-BUD-03, 04, 06 | elk effect uit de vocabulaire heeft een handler of gooit expliciet "Fase 8" |
| **5** | **StrikeResolver + StrikeEvaluator**: 11 stappen van TECH §5.5, `StrikeTrace`; evaluator voor rite en ★ (B-11) via het uitgebreide `RollEvaluator`-protocol | stap 4 | `Combat/StrikeResolver.swift`, `Combat/StrikeTrace.swift`, `Combat/StrikeEvaluator.swift` | UT-STR-01..12 (golden, met de hand uit BALANCING §3.2–3.4) | elke formule exact; afronding één keer per slag |
| **6** | **EnemyFactory + statussen**: schaal per verdieping/Stage, encounterkinds (normaal, schaduw, kampioen, baas; elite = Fase 8), vijandstenen, traits als effecten; Schroei, Ketenvloek | stap 5 | `Combat/EnemyFactory.swift`, `Combat/StatusSystem.swift` | UT-ENM-01..06 | vijandstats = BALANCING §7.1/§7.4 exact; vijand ≥ 1 steen |
| **7** | **CombatEngine**: rondes volgens GAME_DESIGN §6.1, initiatief, slagen om en om (Tweeling = 2 slagen, Doorn slaat niet), Echo, counters, schilden, heal-plafond, beslispunt drankje, sudden death, `[CombatEvent]`, `advance(until:)` | stap 6 | `Combat/CombatEngine.swift`, `Combat/CombatEvent.swift` | UT-CMB-01..10, PT-07, PT-08 | elk gevecht eindigt; invarianten na elk event |
| **8** | **BossRules**: fasen (B-18), CORE-baasregels (Tollenaar, Moeder der Ketenen, Gedoofde Ster; B-2), baas-rites en crit 5 %, immuniteit (B-15) | stap 7 | `Combat/BossRules.swift`, baascontent | UT-BOSS-01..06 | fase-overgangen deterministisch en zichtbaar in de trace |
| **9** | **Integratie**: gevecht starten/afsluiten vanuit RunState (Kill Recovery, `onKill`-goud, tellers Ziel/As, statistieken), opslaan na elke ronde en op een beslispunt, combinatiematrix, exploittests | stap 8 | `Combat/CombatSession.swift`, tests | SV-09, SV-10, DT-02, DT-03 (golden gevecht), EX-01, 02, 05, 06, 07, 09, 10, UT-BUD-05 (alleen flag uit), INT-05, PT-09 | opslaan → laden → doorgaan = identiek; elk OP-scenario begrensd |
| **10** | **Simulator-basis en rapport**: `cinder-tool simulate-combat` (batch, seeds, CSV/markdown), `round_ev.py --rounding`, SIM-02 (alleen gevechten), BALANCING §3/§13 B → U/S; P1 debug-CLI als de tijd het toelaat (anders begin Fase 5) | stap 9 | `CinderTool`, `Tools/round_ev.py`, `reports/sim-…md`, docs | SIM-02 (gevechten), vergelijking §13 | gemeten rondeschade ≤ 2 % van `round_ev.py --rounding` per scenario; `ci.sh` groen op Linux + Mac |

Volgorde: strikt 0 → 10; stap 3 en 6 kunnen deels parallel, maar worden apart gecommit.

---

## 6. Teststrategie Fase 4

### 6.1 Unit en golden
| Groep | ID's | Inhoud |
|---|---|---|
| Stats | UT-STAT-01..06 | volgorde §5.3; `(b+Σplat)×(1+Σpct)×Πmul`; plafonds; archetype ×1,2/×0,8; relic-sterren; `StatBreakdown` |
| Slag | UT-STR-01..12 | trefkans + clamp; natuurlijk max mist nooit en crit; crit-bereik (B-4); crit-plafond; CritDMG ×3; multCap ×6/×8; Def-bodem; schild; afronding; min 1; lifesteal; Echo/Counter zonder natuurlijke crit |
| Gevecht | UT-CMB-01..10 | rondevolgorde; initiatief; Echo-accumulator; Tweeling/Doorn/Vuist; counters (B-5); drankje-beslispunt; Schroei/Ketenvloek; sudden death (B-7); kill stopt de rest; gelijktijdige dood (B-9) |
| Budget | UT-BUD-03..06 | stat-stap 3/verdieping/bron; goud 60/verdieping; Asgloed (alleen: flag uit = niets); Laatste Wake 1/run |
| Effecten | UT-EFF-xx | één golden test per effecttype en per `custom(id)` |
| Vijanden (nieuw) | UT-ENM-01..06 | schaalformules; encounterkinds; traits (Bloedzuiger, Woest, Gepantserd); vijand-crit (D20); vijand ≥ 1 steen |
| Bazen (nieuw) | UT-BOSS-01..06 | HP/ATK (D21, schaduwen); fase 2/3; elke CORE-baasregel; immuniteit; baas-rites |
| Lint | UT-LINT-01 | geen numerieke literals in `Combat/` en `Effects/` |

### 6.2 Combinaties (niet alleen losse formules)
**INT-05 — combinatiematrix** (vaste seeds, per cel invarianten + een golden uitkomst voor een deel van de cellen):
- Slagrij: Benen ×3 · Gebroken + Kroon + Spiegel · Gezegend + Goud + Bloed · Tweeling (EXP) · Vuist (0 stenen)
- Buildlaag: geen · zegeningen (Zon, Aambeeld, Paren, Sintel) · relics (Splinter van Eén, Doornzegel, Laatste Wake, Rouwkroon) · gear (Bijl, Dolk, Hamer, Kroonzwaard) · gezel (Askraai, Grafhond) · alles samen
- Tegenstander: Asgeest (Evasion) · Ketenknecht (Def) · Grafkruiper (Lifesteal) · Rouwwolf (crit-bereik) · Tollenaar · Moeder der Ketenen · Gedoofde Ster
- Profiel: `core` en `expanded` (EXP-content met `requires` krijgt zijn fallback)

### 6.3 Property-tests (nieuw)
| ID | Eigenschap |
|---|---|
| PT-06 | geen stat boven zijn plafond na een willekeurige combinatie van content (bestaat in TEST_STRATEGY) |
| PT-07 | elk willekeurig gevecht (willekeurige rij, build en vijand) eindigt binnen een begrensd aantal rondes |
| PT-08 | na elk event: 0 ≤ HP ≤ max HP, schild ≥ 0, mult ≤ multCap, crit ≤ 75 %, passieve heal ≤ 15 % per ronde, geen counter op counter, budgetten niet overschreden |
| PT-09 | opslaan en laden op een willekeurige rondegrens geeft een identiek vervolg |

### 6.4 Determinisme, saves, exploits, simulatie
- **DT-02** zelfde seed ⇒ identieke `[CombatEvent]`; **DT-03** golden gevecht, Linux = macOS.
- **SV-06** migratie v1 → v2; **SV-09/10** opslaan na elke ronde en laden ⇒ identiek vervolg; **SV-18** (nieuw) CombatState v2 round-trip met elk veld gevuld.
- **EX-01, 02, 05, 06, 07, 09, 10** in Fase 4; EX-03 (bewegingsdubbel) en EX-04 (volledige goudketen) in Fase 5; EX-08 is in Fase 3 al gedekt.
- **SIM-02 (gevechten)**: per scenario van BALANCING §13 ≥ 10.000 gevechten; rondeschade, rondes, HP-verlies met 95 %-interval; vergelijking met `round_ev.py --rounding`.

Nieuwe ID's (UT-ENM, UT-BOSS, PT-07..09, SV-18, INT-05) komen pas na je akkoord in TEST_STRATEGY (stap 0).

---

## 7. Risicoanalyse
| Risico | Kans | Gevolg | Maatregel |
|---|---|---|---|
| Ontwerpvragen (§3) worden tijdens de bouw "even" ingevuld | hoog | verborgen ontwerpwijzigingen | alles vooraf als F4-n vastleggen; nieuwe vragen → stoppen en melden |
| Schemamigratie v1 → v2 breekt saves | middel | verlies van runs | fixture-tests, migratie als pure functie op JSON, v1-fixture blijft in de suite |
| RNG-volgorde verandert door een kleine codewijziging | middel | golden tests en replays breken | vaste trekkingen per slag (B-12); golden gevecht als vroege waarschuwing |
| Afwijking van `round_ev.py` door afronding | hoog (vijandslagen) | acceptatie faalt zonder echte fout | `--rounding` (C-4); afwijkingen rapporteren, niet wegtunen |
| Effectvocabulaire groeit | middel | `custom` wordt een achterdeur | `custom` alleen voor bazen/events met golden test; vocabulaire alleen via TECH §6.6 |
| Content-scope groeit (referentieset → alles) | middel | Fase 4 loopt uit | referentieset vast (B-1); de rest blijft Fase 6 |
| Performance van rite/★-evaluatie met de echte evaluator | laag | trage simulaties | ≤ 36 evaluaties per worp (TR-4); simulator meet gevechten/s |
| Ketens van triggers | laag | oneindige lussen | recursiediepte 1 + budgetten; PT-08 |
| Linux groen, macOS niet (`@available`, floating point) | laag | DT-03 faalt | Mac-run na elke stap met golden waarden |

---

## 8. Definitie van gereed (Fase 4)
1. Alle stappen 0–10 gecommit; `Tools/ci.sh` groen op **Linux én macOS**, met het aantal geslaagde tests in het rapport.
2. Alle tests uit §6 bestaan en slagen; geen test is overgeslagen zonder vermelding.
3. Elke formule van BALANCING §3 heeft een golden test (status A/B → **U**); de §13-scenario's zijn gemeten (→ U/S) met een rapport in `reports/`.
4. Alle plafonds en budgetten uit BALANCING §12 worden afgedwongen (EX-tests voor Fase 4 groen).
5. Opslaan en laden na elke ronde geeft een identiek vervolg; elke v1-save laadt.
6. 387 ID's; 0 validatiefouten in `core`, `expanded`, `lab`; geen content-ID's of numerieke literals in de gevechtscode.
7. Documentatie bijgewerkt (TECH, BALANCING, DECISION_LOG, TEST_STRATEGY §13, ROADMAP, dit plan met een resultaatsectie), met een duidelijke scheiding tussen gebouwd/getest en alleen ontwerp.
