# Fase 4 — Architectuur- en risicoaudit (voorstel)

Status: **goedgekeurd en verwerkt in [PHASE4_PLAN.md](PHASE4_PLAN.md) (§3.2 B-24..B-29, §4a, §5, §6.5, §7, §8)** · 2026-12-03.
Onderwerp: [PHASE4_PLAN.md](PHASE4_PLAN.md), getoetst aan de bestaande code van Fase 2–3
(`Persistence/`, `Random/`, `Foundation/JSONValue.swift`, `Model/RunState.swift`, `Dice/`, `Effects/`).
Er is geen code gewijzigd, geen content-ID en geen spelmechaniek aangepast.

Indeling van elke bevinding:
- **Fout:** iets in de bestaande code of in het plan dat aantoonbaar tot een verkeerde uitkomst leidt.
- **Risico:** kan misgaan als het plan niet wordt aangescherpt.
- **Verbetering:** niet nodig voor correctheid, wel voor robuustheid.

---

## 1. Samenvatting

Het plan is inhoudelijk goed, maar **nog niet veilig genoeg om te implementeren** voor savegame-integriteit en
deterministisch hervatten. De kern van het probleem:

1. Het plan legt het saveformaat v2 vast (stap 2) **vóór** bekend is welke gevechtsstate de latere stappen nodig hebben.
2. Het plan definieert **geen bewaarpunten en geen hervattingscontract**. Zonder die twee is "geen dubbele effecten, geen extra RNG-trekkingen" niet te garanderen of te testen.
3. Het plan zegt niets over **floating point in opgeslagen state** en `pow` in schaalformules. Dat zijn de twee plekken waar Linux en macOS uit elkaar kunnen lopen.
4. De bestaande laadcode behandelt een **migratiefout als corruptie**. Met de eerste productiemigratie (v1 → v2) wordt dat relevant.

Alle vier zijn op te lossen met aanpassingen aan het plan (§4–§6) zonder het ontwerp of de architectuur te veranderen.

---

## 2. Bevindingen, gerangschikt op ernst

| # | Ernst | Soort | Bevinding | Bewijs |
|---|---|---|---|---|
| A-1 | **Hoog** | Risico (plan) | **Geen bewaarpunten en geen hervattingscontract.** Het plan zegt "opslaan na elke ronde en op een beslispunt", maar niet in welke deelstap van de ronde de state staat, welke effecten al zijn toegepast en waar `advance` na het laden verdergaat. Zonder een expliciete cursor kan een hervatting stap 7 van de pipeline opnieuw uitvoeren: Bloedsteen-zelfschade, schildvlak, `onCombatRoll`-triggers en budgetten dubbel. | PHASE4_PLAN stap 7 en 9; TECH §5.2 noemt alleen "opslaan kan na elke ronde" |
| A-2 | **Hoog** | Risico (plan) | **Schema v2 wordt in stap 2 vastgelegd, vóór stap 3–8.** De benodigde velden komen pas later aan het licht: tijdelijke modificatoren met een looptijd, geplande effecten "volgende ronde", fase-overgang "volgende ronde", Kroonzwaard-slagteller, Waakschild-vlag, drankje-per-ronde. Dat leidt tot een v3-migratie binnen dezelfde fase, of tot state die alleen in het geheugen staat. | §3 hieronder (inventaris) |
| A-3 | **Hoog** | Risico (plan) | **Floating point in opgeslagen state.** CombatState v2 bevat volgens het plan `Double`s (Echo-accumulator, sudden-death-factor, tijdelijke %-bonussen). De waarde blijft binair gelijk, maar de JSON-tekst komt uit Foundation's `JSONEncoder` (`JSONValue.encode`). Dat is op Linux (swift-corelibs-foundation) en macOS een andere implementatie. Op Linux gemeten: `1.0` → `1`, `2.5e-7` → `2.5e-07`. Byte-identieke saves tussen platforms zijn niet bewezen; tot nu toe vergelijken alleen de contenthashes, niet de save-bytes. | `JSONValue.encode` → `JSONEncoder().encode`; meting op Linux |
| A-4 | **Hoog** | Risico (plan) | **`pow` met een gebroken exponent in de schaalformules** (`stageFactor^0,8`, `^0,6`, gear `(1+0,12·(f−1))`, `1,22^n`). `pow` komt uit libm: glibc op Linux, Apple libm op macOS. Die mogen in de laatste bit verschillen. Na `× ATK × waarde / 3,5` en afronden half-away-from-zero kan dat bij een grenswaarde (x,5) een ander geheel getal opleveren, dus een andere golden test (DT-03). | BALANCING §6, §7.1, §7.4, §9.3 |
| A-5 | **Middel-hoog** | Fout (bestaande code) | **Een migratiefout wordt behandeld als corruptie.** `SaveManager.load` vangt alleen `SaveManager.Error` apart af. Een `MigrationRegistry.Error`, een decodeerfout of een invariantfout gaat naar de algemene `catch` en wordt in **quarantaine** gezet, eerst de primaire save en dan de `.bak`. Een programmeerfout in de migratie v1 → v2 verplaatst daardoor een volledig geldige save (met correcte checksum) naar `corrupt/`. De app begint dan opnieuw. De bytes zijn niet weg, maar er is geen automatisch herstelpad, ook niet als een volgende appversie de migratie repareert. | `SaveManager.load`, `catch { … quarantine … }` |
| A-6 | **Middel** | Risico (plan) | **Iteratievolgorde van dictionaries.** Swift seedt `Hasher` per proces. Elke `for … in dictionary` die RNG trekt, `Double`s optelt of events uitzendt, geeft per proces een andere volgorde. In de Fase 3-code is dat nu onschuldig (alleen sommen van gehele getallen). In de testcode trekken PT-01 en PT-03 RNG in een lus over `counters`; dat werkt alleen omdat elke steen maximaal één teller heeft. Fase 4 krijgt veel meer `[String: …]`-state (stats, budgetten, statussen). Een test binnen één proces vindt zo'n fout nooit. | `DicePropertyTests.swift` r. 34, 109; TECH TR-2 |
| A-7 | **Middel** | Risico (bestaande code) | **Geen `fsync`.** `save()` schrijft `.tmp` met `Data.write` en hernoemt. Bij een **appcrash** is dat veilig: de kernel heeft de data. Bij **stroomuitval of een kernel panic** kan APFS de hernoeming bewaren terwijl de inhoud nog niet op schijf staat (leeg bestand). De `.bak` vangt dat op, maar alleen als die zelf al gesynchroniseerd was. | `SaveManager.save` |
| A-8 | **Middel** | Verbetering (bestaande code) | **`.tmp` wordt bij het laden genegeerd.** Een crash tussen "vorige → `.bak`" en "`.tmp` → primair" laat een volledige, geldige nieuwste save in `.tmp` achter. Het laden neemt de oudere `.bak`. Er gaat één bewaarpunt verloren, maar de state blijft consistent. | `SaveManager.load` kijkt alleen naar primair en `.bak` |
| A-9 | **Middel** | Risico (plan) | **`balanceHash` wordt bij het laden niet vergeleken.** Alleen een andere `contentHash` geeft een melding. Hervatten levert alleen een identiek vervolg op met dezelfde content en dezelfde BalanceConfig. Na een appupdate met nieuwe balanswaarden rekent een geladen gevecht anders verder, zonder melding. | `SaveManager.decode`, `Note` |
| A-10 | **Middel** | Risico (plan) | **Afgeleide waarden die bij het laden opnieuw worden berekend.** Als vijandstats (HP-max, ATK, Def), gear-stats of de StatModifierStack na het laden opnieuw worden afgeleid, hangt het vervolg af van de BalanceConfig van dát moment en van libm (A-4). Het plan zegt niet welke waarden bij de start van een gevecht worden vastgelegd. | PHASE4_PLAN stap 2, 6 |
| A-11 | **Middel** | Risico (plan) | **Ontwerpvragen die het plan niet noemt maar die wel opgeslagen moeten worden:** (a) cooldowns van gezellen over gevechten heen; (b) wat er met statussen gebeurt aan het einde van een gevecht (Schroei, Ketenvloek; Keten EXP gaat wél mee); (c) wanneer "tot het einde van de volgende ronde" afloopt; (d) wat er met HP gebeurt als max HP midden in een gevecht verandert; (e) de volgorde van gevechtsafsluiting (Kill Recovery, goud bij een kill, groei As/Ziel, statistieken) en welk bewaarpunt daarbij hoort. | §5 |
| A-12 | **Laag-middel** | Risico (plan) | **Twee manieren om vooruit te gaan** (`advance(until: .nextDecision)` en `.end`, snelheid "direct") worden niet aan elkaar gelijk getest. Een verschil in automatische beslissingen of een extra trekking bij "direct" valt niet op. | PHASE4_PLAN stap 7 |
| A-13 | **Laag** | Fout (tests) | `DiceIntegrationTests` (SV-17) eist `RunState.currentSchemaVersion == 1`. Dat moet in stap 2 bewust worden aangepast, met een v1-fixture die blijft laden. | `DiceIntegrationTests.swift` r. 89 |
| A-14 | **Laag** | Verbetering (plan) | Volgorde in het plan: `round_ev.py --rounding` staat in stap 10, maar is nodig om de golden waarden van stap 5 te maken; UT-LINT-01 hoort vanaf stap 3 te lopen; er ontbreekt een scenariobouwer (held + vijand zonder volledige run) die stap 5–10 gebruiken. | PHASE4_PLAN §5 |
| A-15 | **Laag** | Verbetering | Een save is één bestand per run; profiel en run zijn gescheiden documenten. In Fase 4 schrijft niets het profiel (Settlement is Fase 7), dus een dubbele uitbetaling via run + profiel kan nog niet. Dit blijft wel een aandachtspunt voor SV-11 (Fase 5). | TECH §7.4, §9 |

**Wat al goed is** (geen actie nodig, wel behouden in v2):
- Atomisch schrijven: `.tmp` → vorige naar `.bak` → `.tmp` naar primair, met foutinjectie per stap (SV-04).
- Checksum over de **canonieke** payload: onafhankelijk van opmaak en dus van de encoder-tekst.
- `.bak`-fallback, quarantaine zonder overschrijven, nieuwere schema's worden niet geladen en niet overschreven.
- De RNG is volledig integer (xoshiro256**, Lemire). `nextDouble` is exact (53 bits × 2⁻⁵³). De state staat als hex in de save, de streams worden gesorteerd opgeslagen.
- `ContentDatabase.all/ready` sorteert op ID. Packs, bestanden en loc worden gesorteerd geladen; de contenthash is gelijk op beide platforms (gemeten).
- De migratieketen is per kind en per versie, als pure functies op JSON. Profiel en Settings blijven v1 terwijl Run naar v2 gaat.

---

## 3. Antwoorden op de auditvragen

### 3.1 Savegame-integriteit
- **Een volledige run op elk relevant moment opslaan en herstellen?** Buiten gevechten: ja, want Fase 2–3 slaan alles in één `RunState` op. In een gevecht: **pas als A-1 en A-2 zijn opgelost.** Fase 4 kent na aanpassing drie bewaarpunten (§4.1). Opslaan midden in een slag is niet nodig en wordt uitgesloten.
- **Alle gegevens om een gevecht exact te reconstrueren?** Nog niet. Hieronder de inventaris: elk item moet in de save, of aantoonbaar afleidbaar zijn uit opgeslagen state + content + BalanceConfig.

| Gegeven | Waar (voorstel v2) | Nu |
|---|---|---|
| RNG-streams (alle 7) | `RunState.rng` (al zo) | ✅ |
| Cursor: ronde + deelstap + wie aan zet is | `CombatState.cursor` | ❌ |
| Vijand: ID, encounterkind, vastgelegde stats (max HP, ATK, Def, Eva, Speed, crit), HP, stenen (met tijdelijke iid's), traits | `CombatState.enemy` | deels (ID, HP) |
| Baas: fase, wachtende fase-overgang | `CombatState.enemy.phase`, `.pendingPhase` | ❌ |
| Schild per kant, vastgehouden schild (Wachtzegel) | `CombatState.sides[*].shield` | deels (twee Ints) |
| Heal deze ronde per kant (plafond) | `CombatState.sides[*].healedThisRound` | alleen held |
| Echo-accumulator per kant | `CombatState.sides[*].echoAcc` (fixed point, A-3) | ❌ |
| Statussen per kant (stapels, rondes) | `CombatState.sides[*].statuses` (held: ook `HeroState.statuses` na het gevecht, §5) | ❌ / held deels |
| Tijdelijke modificatoren (Bloedzegen +5 %/stapel, Ketenvloek, Woest …) met looptijd | `CombatState.sides[*].modifiers: [TimedModifier]` | ❌ |
| Geplande effecten ("volgende ronde −1 steen", Bevroren, Waakschild +4) | `CombatState.scheduled: [ScheduledEffect]` | ❌ |
| TriggerBudget (perStrike … perRun) | één `TriggerBudget` in `RunState` | ❌ (de `RunCounters.perFloor/perRun` worden niet gebruikt) |
| Resourceplafonds: goud uit triggers per verdieping, stat-stap per bron per verdieping, Laatste Wake per run | `RunState.counters` (via TriggerBudget of een aparte teller) | ❌ |
| Gezel: cooldown, "direct klaar"-vlag | `CombatState.pet` (+ `RunState` als cooldowns doorlopen, §5) | ❌ |
| Tellers per gevecht: eigen slagen (Kroonzwaard), schade ontvangen deze ronde (Waakschild), drankje deze ronde | `CombatState.sides[*].counters` | ❌ |
| Laatste worpen + gekozen rite (voor Counter "laagste steen deze ronde", de UI en het EXP-beslispunt) | `CombatState.lastRolls` (Codable worp-types) | ❌ (`RollResult` is niet Codable) |
| Beslispunt (soort, opties) | `CombatState.pendingDecision` | ❌ |
| Held: HP, drankjes, run-blijvende stat-winst, gear-statregels | `HeroState` | HP/drankjes ✅; de rest ❌ |
| `RunPhase` tijdens een gevecht/beslispunt | `RunState.phase` | alleen `combat` |

- **Verborgen geheugen-state?** Er bestaat nog geen gevechtscode, dus nu ook geen verborgen state. Het plan moet het wél verbieden. Voorstel **R-1:** elke waarde die het vervolg van een gevecht beïnvloedt, staat in `RunState` of is een pure functie van `RunState` + content + BalanceConfig. Caches mogen, maar worden na het laden opnieuw opgebouwd en door DT-09 gecontroleerd.

### 3.2 Crash recovery
- **Werken atomisch opslaan, checksum, `.bak` en quarantaine nog met v2?** Ja. Ze zijn schema-onafhankelijk (de envelope en checksum werken op JSON) en de migratie gebeurt alleen in het geheugen. Na het eerste opslaan in v2 is de primaire save v2 en de `.bak` de laatste v1. Is de v2-save kapot, dan laadt de `.bak` via de migratie.
- **Crash tijdens opslaan?** Na elke deelstap is er een geldige primaire save of `.bak` (SV-04). Uitzonderingen: stroomuitval zonder `fsync` (A-7) en het verlies van het nieuwste bewaarpunt in `.tmp` (A-8). Geen van beide geeft een inconsistente state.
- **Crash tijdens een migratie?** Onschuldig: de migratie schrijft niets. Het risico zit in een **fout** in de migratie (A-5): die zet nu geldige saves in quarantaine.
- **Een beschadigde save herstellen zonder de originele data te verliezen?** De bytes blijven bewaard (verplaatsen naar `corrupt/` overschrijft nooit). Er is alleen geen pad om ze terug te halen. Voorstel in §4.3.

### 3.3 Deterministisch hervatten
- **Opslaan → afsluiten → laden → doorgaan = onafgebroken spelen?** Ja, mits: bewaarpunten en een hervattingscontract (§4.1), de inventaris van §3.1, vastgelegde afgeleide waarden (A-10) en dezelfde content- en balanshash (A-9).
- **Geen dubbele effecten:** wordt geborgd door het contract "alles tot en met de cursor is toegepast, niets daarna", plus DT-09 (vergelijking van events en budgetten).
- **Geen extra RNG-trekkingen:** laden trekt nooit. DT-09 vergelijkt de RNG-state van alle 7 streams na afloop.
- **Ook midden in een gevecht en op een beslispunt:** ja, als het beslispunt een eigen cursorwaarde is (§4.1) en de beslissing zelf een actie is die alleen via `apply` wordt verwerkt.

### 3.4 Platformonafhankelijkheid
| Onderdeel | Oordeel |
|---|---|
| RNG | ✅ deterministisch (integer, eigen algoritmen, geen `Int.random`) |
| Checksums (SHA-256 over canonieke JSON) | ✅ onafhankelijk van de encoder-tekst |
| Canonieke JSON-tekst van `Double` | ⚠️ waarschijnlijk gelijk (beide gebruiken Swift's kortste representatie in `canonicalString`), maar de route via `JSONEncoder` verschilt per platform en is niet getest (A-3) |
| Rekenkundige `Double`-bewerkingen (+ − × ÷) | ✅ IEEE-754 correct afgerond, mits dezelfde volgorde en geen contractie tot FMA (Swift doet dat standaard niet) |
| `pow`, `exp`, `log` (libm) | ❌ niet gegarandeerd gelijk (A-4) |
| Iteratievolgorde van `Dictionary`/`Set` | ❌ per proces anders (A-6), ook op hetzelfde platform |
| Stringsortering (sleutels, ID's) | ✅ ID's en sleutels zijn ASCII; sorteren is in de standaardbibliotheek |

**Risico op afwijkende golden tests:** reëel voor schaalformules met `pow` en voor elk resultaat dat een `Double`-som over een dictionary is. Voorstel §4.2.

### 3.5 Architectuur en volgorde
Zie §6: één nieuwe stap (2a: state-inventaris en hervattingscontract), een uitgestelde bevriezing van v2,
eerder `round_ev.py --rounding` en UT-LINT-01, en een scenariobouwer. De ontwerpbesluiten B-1..B-23 uit het plan zijn
concreet genoeg. De vijf vragen van A-11 ontbreken nog (§5).

---

## 4. Voorgestelde aanpassingen aan het Fase 4-plan

### 4.1 Bewaarpunten en hervattingscontract (A-1)
- **Bewaarpunten in een gevecht** (`CombatState.cursor`):
  1. `roundStart(n)`: vóór het rondebegin van ronde n (niets van ronde n toegepast);
  2. `decision(kind)`: een beslispunt, met alles ervoor toegepast. In Fase 4 alleen `potion`, aan het rondeeinde na `onRoundEnd`. Het EXP-beslispunt "na de worp" krijgt nu al een cursorwaarde (`afterRoll`), maar wordt pas in Fase 8 gebruikt;
  3. `ended(outcome)`: het gevecht is beslist, de afsluiting (§5e) is toegepast, en de run staat weer buiten het gevecht.
- **Contract:** bij elk bewaarpunt is elk effect vóór de cursor volledig toegepast (state, budgetten, RNG) en geen enkel effect erna. `advance` gaat altijd verder vanaf de cursor. Laden voert nooit iets uit.
- Opslaan midden in een slag of tussen worp en slagen is **niet** toegestaan. `RunManager` (Fase 5) en de app slaan alleen op deze punten op. In Fase 4 dwingt `CombatSession` dat af.

### 4.2 Determinismeregels (A-3, A-4, A-6, A-10)
- **R-2 Fixed point in opgeslagen state:** opgeslagen gevechtswaarden zijn gehele getallen. Percentages en Speed in duizendsten (`speedMilli`, `echoAccMilli`, `pctMilli`). Doubles bestaan alleen binnen één berekening, met de afrondingsplekken van BALANCING (één keer per slag, T6). Dit verandert geen waarde uit BALANCING: alle huidige waarden zijn exact in duizendsten.
- **R-3 Geen libm in de gameplay:** gehele exponenten (`1,22^n`, `1,3^n`, `1,4^n`) via herhaald vermenigvuldigen in een vaste volgorde. Gebroken exponenten (`stageFactor^0,8`, `^0,6`) worden **één keer per Stage** berekend en als tabel getest (UT-CFG-04, golden op beide platforms). Alternatief: als afgeleide tabel in BalanceConfig (data, geen mechaniekwijziging).
- **R-4 Vastleggen bij de gevechtsstart:** vijandstats, baasstats en held-max-HP aan het begin van het gevecht als gehele getallen in `CombatState`. Wat tijdens het gevecht verandert, verloopt via `TimedModifier`s, die ook zijn opgeslagen.
- **R-5 Geordende iteratie:** in `Combat/` en `Effects/` geen iteratie over `Dictionary`/`Set` die trekt, optelt of uitzendt. Sorteer altijd op sleutel, of gebruik arrays. Wordt bewaakt door DT-10 (twee processen) en een lint (UT-LINT-02, heuristisch).
- **R-6 `balanceHash` en `contentHash`:** een nieuwe melding `balanceHashChanged`. In TEST_STRATEGY en TECH §9 komt de garantie "identiek vervolg alleen bij gelijke content- en balanshash".

### 4.3 Robuustheid van de persistence (A-5, A-7, A-8)
Dit zijn kleine wijzigingen aan Fase 2-code, voorgesteld als onderdeel van stap 2. Je goedkeuring is nodig, omdat ze bestaande code raken.
- **P-1 Foutklassen bij het laden:** een integriteitsfout (geen JSON, verkeerd formaat, checksum) blijft quarantaine. Een **compatibiliteitsfout** bij een save met een geldige checksum (migratie, decodering, invariant) wordt als `.incompatible` apart gemeld en de bestanden worden **gekopieerd** naar `corrupt/` met een `reason`-bestand. De fallback naar `.bak` blijft gelijk. Een latere appversie kan een gekopieerde, checksum-geldige save opnieuw proberen (herstelpad).
- **P-2 `fsync`:** `.tmp` synchroniseren vóór het hernoemen (`FileHandle.synchronize()`), en daarna de map.
- **P-3 `.tmp` meenemen bij het laden:** is de primaire save afwezig of kapot, en is `.tmp` geldig (checksum) en nieuwer (`savedAt`) dan de `.bak`, dan wordt `.tmp` gebruikt en gepromoveerd. Anders wordt hij verwijderd.

### 4.4 Schema v2: bevriezen aan het einde (A-2)
- Stap 2 maakt de **migratiemachinerie** en een **eerste v2** met de volledige inventaris van §3.1, in generieke containers (`TimedModifier`, `ScheduledEffect`, `counters` per kant).
- v2 blijft "in ontwikkeling" tot stap 9. Wijzigingen binnen Fase 4 vragen geen v3: er bestaan buiten de repository geen v2-saves, want er is nog geen app.
- Aan het einde van stap 9 wordt `run_v2.json` bevroren (SV-06). Vanaf dan vraagt elke structurele wijziging een migratie.
- Vastgelegd beleid: een nieuw veld met een standaardwaarde via `normalize` vraagt **geen** nieuwe versie. Een veld verwijderen, hernoemen of van betekenis veranderen vraagt dat wél.

---

## 5. Ontbrekende ontwerpbeslissingen (aanvulling op PHASE4_PLAN §3)

| # | Vraag | Aanbeveling | Soort |
|---|---|---|---|
| B-24 | Cooldowns van gezellen over gevechten heen (A-11a) | elk gevecht begint met de vaardigheid klaar; de cooldown loopt alleen binnen een gevecht | [U] |
| B-25 | Statussen aan het einde van een gevecht (A-11b) | Schroei en Ketenvloek vervallen aan het einde van het gevecht; alleen statussen met een expliciete overdracht (Keten, EXP) gaan mee via `HeroState`/`RunState` | [U] |
| B-26 | "Tot het einde van de volgende ronde" (A-11c) | looptijd in rondes, afgeteld aan het einde van elke ronde na `onRoundEnd`; "deze ronde" = 1, "tot het einde van de volgende" = 2 | [T] |
| B-27 | Max HP verandert midden in een gevecht (A-11d) | HP blijft gelijk, maar nooit boven het nieuwe maximum; bij een stijging komt er geen HP bij | [U] |
| B-28 | Volgorde van de gevechtsafsluiting (A-11e) | `onKill` → goud (budget) → Kill Recovery → tellers Ziel/As (`onCombatEnd`) → statussen opruimen → statistieken → cursor `ended`; alles in één bewaarpunt | [T] |
| B-29 | Automatische beslissing bij "direct"/bot | dezelfde regel als de standaard van Settings (drankje als HP < `decisionHPThreshold` en er een lading is); `advance(until: .end)` gebruikt precies die regel | [T] |

---

## 6. Aangepaste en ontbrekende implementatiestappen

| Stap | Wijziging ten opzichte van PHASE4_PLAN |
|---|---|
| 0 | + regels R-1..R-6 en het hervattingscontract in TECH §5.2/§9; + B-24..B-29 in DECISION_LOG |
| 1 | ongewijzigd |
| **2** | migratiemachinerie + P-1..P-3 (na je akkoord) + eerste v2 (volledige inventaris §3.1, fixed point) + Codable worp-types; v2 **nog niet bevroren**; SV-17 aanpassen (A-13) |
| **2a (nieuw)** | **Hervattingsframework**: `CombatCursor`, `CombatSession.save/resume`, een harnas "speel onafgebroken ↔ speel met opslaan/laden op elk bewaarpunt" (voor DT-09/DT-11), cross-procestest (DT-10), scenariobouwer (held + vijand zonder volledige run). Wordt eerst met een triviaal gevecht getest en daarna door elke volgende stap hergebruikt |
| 3 | + UT-LINT-01 en UT-LINT-02 lopen vanaf hier |
| 4 | ongewijzigd |
| 5 | + `round_ev.py --rounding` (verplaatst van stap 10) om de golden waarden te maken |
| 6 | + R-3 (geen libm, tabel per Stage) en R-4 (vastleggen bij de start); UT-CFG-04 |
| 7 | + DT-09/DT-11 als acceptatie van deze stap (niet pas in stap 9) |
| 8 | + fase-overgang "volgende ronde" als opgeslagen `pendingPhase`; DT-09 met baasgevechten |
| 9 | + bevriezen van `run_v2.json`; SV-19..24; INT-06 |
| 10 | ongewijzigd, behalve dat `--rounding` al bestaat |

---

## 7. Aanvullende tests

Nieuwe ID's komen pas na je akkoord in TEST_STRATEGY (stap 0).

| ID | Test | Acceptatie |
|---|---|---|
| **SV-18** | CombatState v2 round-trip met elk veld gevuld (al in het plan) | byte-identieke canonieke JSON na opslaan → laden → opslaan |
| **SV-19** | Migratie v1 → v2 golden: `run_v1.json` → verwachte v2-JSON | byte-identiek met een vaste verwachte fixture; de migratie is puur (twee keer = zelfde uitvoer); geen v1-veld verdwijnt zonder vermelding |
| **SV-20** | Crash bij elke `WriteStep` met een v1-primaire save en een v2-save | daarna laadt altijd óf de oude (gemigreerde) óf de nieuwe state, nooit niets en nooit een mengvorm |
| **SV-21** | Kapotte migratiestap (testregistry die gooit) | bestanden met een geldige checksum blijven waar ze zijn of worden gekopieerd, niet verplaatst; melding `.incompatible`; na het herstellen van de migratie laadt dezelfde save (P-1) |
| **SV-22** | Invariantschending in CombatState (HP > max, onbekende cursor, schild < 0, budget boven max) | telt als corrupt → `.bak`; de reden staat in de melding |
| **SV-23** | Andere `balanceHash` bij het laden | melding `balanceHashChanged`; laden toegestaan |
| **SV-24** | Lege of afgekapte primaire save, en een geldige `.tmp` nieuwer dan `.bak` | laadt `.tmp` en promoveert hem (P-3); is `.tmp` ongeldig, dan `.bak` en wordt `.tmp` verwijderd |
| **DT-09** | Hervatten = onafgebroken, op **elk** bewaarpunt (`roundStart`, `decision`, `ended`), via echte bytes van SaveManager en een nieuwe ContentDatabase | identieke `[CombatEvent]` na het bewaarpunt, identieke eind-`RunState`, identieke state van alle 7 RNG-streams, identieke budgetten; aantal events per trigger gelijk (geen dubbele uitvoering) |
| **DT-10** | Twee aparte processen (`cinder-tool simulate-combat --seed …`) | byte-identieke uitvoer en eind-save; ook met verschillende hash-seeds per proces |
| **DT-11** | `advance(until: .end)` = herhaald `advance(until: .nextDecision)` met de automatische regel (B-29) | identieke events en eindstate |
| **DT-12** | Golden gevechten op beide platforms: normaal, schaduw, baas met fasen, schaal op verdieping 1/5/10 en Stage 1–3 | dezelfde waarden op Linux en macOS (onderdeel van DT-03) |
| **DT-13** | Golden save-bytes: een v2-save met fixed-pointwaarden uit een vast gevecht | byte-identiek op Linux en macOS |
| **PT-09** | Opslaan/laden op een willekeurig bewaarpunt, inclusief beslispunten (in het plan alleen "rondegrens") | identiek vervolg |
| **PT-10** | Willekeurig gegenereerde geldige v1-RunStates migreren | elke uitkomst decodeert en voldoet aan de v2-invarianten |
| **UT-JSON-05** | `Double` en fixed point door de save-route (`JSONValue.encode` → canonieke tekst → decode), willekeurige waarden | waarde binair gelijk; canonieke tekst vast (golden voor een vaste set, ook op macOS) |
| **UT-CFG-04** | Schaaltabel per Stage/verdieping (R-3) | golden gehele getallen; gelijk op beide platforms |
| **UT-LINT-02** | Geen `for … in` over `Dictionary`/`Set` in `Combat/`, `Effects/` zonder `sorted` (heuristisch) | 0 treffers; uitzonderingen alleen met een commentaarmarkering |
| **INT-06** | Volledige keten: run → gevecht → opslaan op een bewaarpunt → "herstart" (nieuwe SaveManager, nieuwe ContentDatabase, nieuwe BalanceConfig) → afmaken | identiek aan onafgebroken |

---

## 8. Definitieve aanbeveling

**Fase 4 is veilig om te implementeren nadat het plan op deze punten is aangepast:**
1. Bewaarpunten en hervattingscontract (§4.1) + stap 2a.
2. Determinismeregels R-1..R-6 (§4.2).
3. Schema v2 pas aan het einde van stap 9 bevriezen (§4.4).
4. De beslissingen B-24..B-29 (§5) en de [U]-punten B-1..B-18 uit PHASE4_PLAN.
5. Je akkoord op de kleine wijzigingen aan de Fase 2-persistence (P-1..P-3). Zonder P-1 blijft A-5 een risico bij de eerste productiemigratie.

Geen van de aanpassingen verandert een spelmechaniek, een content-ID of een bestaand ontwerpbesluit. P-1..P-3
veranderen alleen het gedrag bij fouten in de bestaande persistence, en alleen na je toestemming.

Na je goedkeuring verwerk ik dit voorstel in PHASE4_PLAN (en in stap 0 in TECH, DECISION_LOG en TEST_STRATEGY), en
commit ik pas daarna.
