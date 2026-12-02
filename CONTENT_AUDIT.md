# CINDERDICE — Game Design & Content Audit

Versie 1.0 · datum 2026-12-02 · object: GAME_DESIGN v0.2, CONTENT_CATALOG v0.2, BALANCING v0.2,
TECHNICAL_ARCHITECTURE v0.2. Resultaat: alle documenten bijgewerkt naar **v0.3**.

**Ernst:** 🔴 blokkerend (ontwerp inconsistent of niet te bouwen) · 🟠 hoog (balans, exploit of
ontbrekende regel) · 🟡 middel (ontbrekende data of onduidelijkheid) · ⚪ laag (naamgeving, opmaak).
**Status:** ✅ opgelost in v0.3 · ⏸ open (beslissing nodig) · 🧪 wordt pas bij tests gevalideerd.

---

## 1. Samenvatting

| Categorie | 🔴 | 🟠 | 🟡 | ⚪ | Totaal |
|---|---|---|---|---|---|
| 1. Gameplay-integriteit (dobbelstenen centraal) | 3 | 3 | 2 | 0 | 8 |
| 2. Contentconsistentie | 0 | 8 | 15 | 5 | 28 |
| 3. Dobbelsteenregels | 1 | 4 | 3 | 0 | 8 |
| 4. Combat en balans (incl. OP-combinaties) | 1 | 11 | 6 | 0 | 18 |
| 5. Resource-economie | 0 | 2 | 4 | 0 | 6 |
| 6. Contentprioriteiten | 0 | 2 | 2 | 0 | 4 |
| 8. Technische consequenties | 1 | 4 | 6 | 0 | 11 |
| **Totaal** | **6** | **34** | **38** | **5** | **83** |

**Kernconclusie.** In v0.2 waren dobbelstenen in CORE alleen een **bewegingsmiddel en een
trigger-bron**. Gevechten waren een continue stat-simulatie (0,05 s-stappen) waarin dobbelstenen geen
rol speelden. Combinaties bestonden alleen in de uitbreiding (X3), en de meeste content (zegeningen,
uitrusting, relics) bestond uit platte stat-bonussen. Daarmee was CORE in feite een **auto-battler-RPG
met een bordspel-schil**, precies wat de richtlijn verbiedt.

**Kernoplossing (beslissing D10):** **Dobbelslag**, een gevechtsmodel in rondes waarin **elke gegooide
gevechtsdobbelsteen een slag is**. De waarde bepaalt de kracht, de combinatie bepaalt de multiplier, en
de statistieken uit Heroll **wijzigen de dobbelsteenresultaten** in plaats van ze te vervangen. Gevechten
blijven automatisch, zoals in Heroll, maar de strategie zit in het bouwen en aanpassen van je
dobbelstenen. Zie GAME_DESIGN v0.3 §4–5.

> **Over de herkomst.** Dobbelslag is een **Cinderdice-ontwerp [X]**. In Heroll is het gevecht
> bevestigd automatisch en gebaseerd op statistieken. Eén minder betrouwbare bron zegt dat je dobbelstenen
> gebruikt "om aan te vallen, te verdedigen en te genezen". Dat is **niet** bevestigd [H?], en we
> presenteren Dobbelslag dus niet als Heroll-mechaniek. Het is wel bewust **CORE**, op jouw expliciete
> verzoek ("maak de dobbelstenen het belangrijkste strategische systeem").

---

## 2. Gameplay-integriteit

| ID | Ernst | Probleem | Oplossing | Status |
|---|---|---|---|---|
| GI-01 | 🔴 | Dobbelstenen hebben **geen invloed op gevechten** in CORE. Gevechten zijn 100% stats. | Dobbelslag: elke gevechtsdobbelsteen = een slag; schade = ATK × waarde ÷ 3,5. | ✅ |
| GI-02 | 🔴 | Combinaties bestaan alleen in de uitbreiding (X3) en dan alleen op 2 bewegingsdobbelstenen (beperkte combinaties). | **Slagrites** (combinaties op 3–5 gevechtsdobbelstenen) naar CORE. Wegrites (beweging) blijven EXPANSION. | ✅ |
| GI-03 | 🔴 | Er is geen dobbelsteen-progressie in CORE: de speler kan geen dobbelstenen verzamelen of verbeteren. Strategie = stats stapelen. | CORE krijgt de **Slagrij** (3–5 slots + 3 reserve), 8 CORE-dobbelstenen, de **Smeltkroes** (naar CORE) en vlakgravure in de winkel. | ✅ |
| GI-04 | 🟠 | Twee losse combinatiesystemen dreigen (X3 Worprites op beweging en E1 Rituele Slag) met overlappende namen en tabellen. | Eén **ComboDetector** met contexten (`movement`, `combat`) en één rite-taxonomie: *Slagrites* (CORE), *Wegrites* (EXP). E1 gebruikt dezelfde Slagrites. | ✅ |
| GI-05 | 🟠 | Statistieken en dobbelsteenresultaten hangen niet samen: Crit Rate, ATK Speed, enz. zijn los van de worp. | Koppeling vastgelegd (GAME_DESIGN §5.4): natuurlijke crit op het maximale vlak, ATK Speed → Echo van de hoogste dobbelsteen, Counter met je laagste dobbelsteen, Defense straft lage vlakken af, schildvlakken. | ✅ |
| GI-06 | 🟠 | 70% van de zegeningen, uitrusting en relics zijn platte stat-bonussen zonder dobbelsteenrelatie. | Ongeveer de helft herschreven naar dobbelsteenvoorwaarden (bijv. Dolk: natuurlijke crit op 5–6). Namen en ID's blijven behouden. Nieuwe dobbelsteencontent toegevoegd. | ✅ |
| GI-07 | 🟡 | Minigames (Gokkerskrocht, Fortuinrad) gebruiken generieke d6's; de dobbelsteenbuild doet er daar niet toe. | Gokkerskrocht trekt dobbelstenen **uit je Slagrij**; speciale dobbelstenen tellen mee (risico en beloning). Fortuinrad blijft een standaard-d6-tabel. | ✅ |
| GI-08 | 🟡 | Huisdieren staan los van de dobbelstenen. | De 3 CORE-gezellen herschreven met dobbelsteentriggers (bijv. Askraai pikt bij een Paar of beter). | ✅ |

### 2.1 Hoe dobbelsteenwaarden nu worden gebruikt (v0.3)

| Context | Dobbelstenen | Waarde betekent | Combinaties | Triggers |
|---|---|---|---|---|
| Bewegingsworp | 2 **Padstenen** (CORE: altijd 2× standaard d6, zoals Heroll) | som = aantal stappen | patroon (dubbel, som) → alleen triggers; Wegrites in EXP | `onMovementRoll`, `onDouble`, `onFaceRolled` |
| Gevecht | 3–5 **Slagstenen** (de Slagrij) | slagkracht | Slagrites → multiplier | `onCombatRoll`, `onCombo`, `onFaceRolled`, `onNaturalMax`, `onStrike` … |
| Gokkerskrocht | willekeurige Slagsteen uit je rij, per trekking | punten richting 21 | — | `onFaceRolled` (context `minigame`) |
| Bouwveld | 2 Padstenen | aantal bakens | — | `onMovementRoll` **niet** (een aparte worp) |
| Fortuinrad | 1 standaard d6 | uitkomst op de tabel | — | geen |

---

## 3. Contentconsistentie

| ID | Ernst | Content | Probleem | Oplossing | Status |
|---|---|---|---|---|---|
| CC-01 | 🟠 | Stages, vijanden, bazen, vakjes, events, gear, rites, upgrades | **Geen content-ID's** (alleen zegeningen, relics, gezellen en dobbelstenen hadden er een). | ID's toegekend volgens de ID-policy (CATALOG §0.2). | ✅ |
| CC-02 | 🟠 | Alle content | Velden `balance`, `unlock`, `tags` en `pack` ontbraken bij de meeste definities. | Elke tabel in v0.3 heeft kolommen voor zeldzaamheid, tags, pack, unlock en balanswaarden. | ✅ |
| CC-03 | 🟠 | `relic.void_eye` (Oog van de Leegte) | CORE-relic die bewegingscontrole geeft (waarde kiezen), terwijl CORE bewust geen worpcontrole heeft (R24). Tegenstrijdig. | Naar **EXPANSION** (vereist de flag `diceControl`). CORE-Talisman vervangen door `relic.chain_link` (+1 Slagslot). | ✅ |
| CC-04 | 🟠 | `enemy.extinguished_knight` (Gedoofde Ridder) | Beschrijving "Kill Recovery: heelt 20% bij jouw drankje" is tegenstrijdig: Kill Recovery gaat over kills, niet over drankjes. | Herschreven: *"Wanneer jij een drankje gebruikt, heelt hij 10% max HP."* Eigenschap hernoemd naar `trait.potion_leech`. | ✅ |
| CC-05 | 🟠 | Worprite *Slangenogen* (+1 Asgloed) | Afhankelijk van X2. Zonder die flag doet het effect niets. | Een `requires`-veld op elk effect, met een fallback-effect (+5% Evasion ×2) als X2 uit staat. | ✅ |
| CC-06 | 🟠 | `boss.pale_toll` (De Bleke Tollenaar) | "Elk drankje kost 5% max HP extra" is onduidelijk: kost het HP, of heelt het minder? | *"Drankjes helen 50% minder."* | ✅ |
| CC-07 | 🟡 | `bless.seven` en `relic.seven_star` | Beide triggeren op som 7 (verschillende beloningen). Dat is geen fout, maar wel overlap. | Bewust behouden als "Zeven-synergie"; tag `seven` toegevoegd; synergiebeperking per verdieping (§4). | ✅ |
| CC-08 | 🟡 | `bless.twins` en `relic.twin_coin` | Beide triggeren op een dubbel. | Behouden; tag `double`; beperking van max 3 triggers per verdieping op stat-winst. | ✅ |
| CC-09 | 🟡 | `bless.ember` "eerste aanval is altijd crit" | "Aanval" is in het rondemodel niet gedefinieerd. | *"De eerste slag van elk gevecht is een natuurlijke crit."* | ✅ |
| CC-10 | 🟡 | `gear.weapon.crown_sword` "elke 5e aanval ×3" | Telt een Echo of Counter mee? Telling over gevechten heen? | *"Elke 5e eigen slag (Echo inbegrepen, Counter niet) binnen een gevecht ×2."* Afgezwakt van ×3 naar ×2 (OP-01). | ✅ |
| CC-11 | 🟡 | `boss.extinguished_star` "elke 10 s een schild" | Een tijdseenheid, terwijl het rondemodel geen seconden kent. | *"Elke 3e ronde: schild = 10% max HP."* Alle "s"-cooldowns omgezet naar rondes. | ✅ |
| CC-12 | 🟡 | `enemy.bell_ringer` "om de 3 aanvallen ×2" | Hetzelfde tijd- en aanvalsprobleem. | *"Elke 3e ronde: alle slagen ×2 (telegrafeert de ronde ervoor)."* | ✅ |
| CC-13 | 🟡 | `pet.*` cooldowns "4 s / 8 s / 10 s" | Seconden. | Omgezet naar rondes (2/3/4). | ✅ |
| CC-14 | 🟡 | `die.blood` "+1 beweging, −2% HP, +10% ATK volgend gevecht" | Drie effecten in verschillende contexten; onduidelijk wanneer welk effect geldt. | Per context gesplitst (zie de dobbelsteenregels): Slag 3–8 voor 2% HP per worp; Pad (X1) +1 stap. "Volgend gevecht" vervalt. | ✅ |
| CC-15 | 🟡 | `die.gold` "+2 goud per pip" | Context onduidelijk; in een gevecht kun je goud farmen door gevechten te rekken. | Slag: bij een kill +goud = laatste waarde ×2 (max 1× per gevecht). Pad (X1): +1 goud per pip. | ✅ |
| CC-16 | 🟡 | `die.soul` "per elite-kill +1" | Telt een elite die door een gezel of counter wordt gedood mee? Wat als de dobbelsteen in reserve ligt? | *"Telt als deze dobbelsteen in de Slagrij staat bij een elite- of baas-kill (wie de kill ook maakt)."* | ✅ |
| CC-17 | 🟡 | `die.mirror` | De waarde van een "hoogste andere dobbelsteen" is onbepaald als er alleen spiegels zijn; in beweging geeft hij altijd een dubbel. | Resolutievolgorde gedefinieerd; alleen spiegels → gooi als d6. Alleen **Slag-context**. | ✅ |
| CC-18 | 🟡 | `bless.pilgrim` "+4 max HP per verdieping (permanent in de run)" | "Permanent" botst met de term "meta". | Termen vastgelegd: *run-blijvend* vs *permanent (meta)*. Woordenlijst toegevoegd (GAME_DESIGN §11). | ✅ |
| CC-19 | 🟡 | Vakje `tile.boss_shadow` | "Zwaar gevecht **of** baas-effect" is niet bepaald. | Altijd een gevecht tegen een *Schaduwwacht* (vijand +50%). Winst = de schaduw verdwijnt; ontwijken = de baas wordt sterker. | ✅ |
| CC-20 | ⚪ | Spelling | "Ijzeren" → **"IJzeren"**. | Gecorrigeerd. | ✅ |
| CC-21 | ⚪ | Naamgeving | "Smous" (winkel) en "Zwervende Handelaar": dicht bij elkaar. | Behouden; de beschrijvingen maken het verschil duidelijk. | ✅ |
| CC-22 | ⚪ | Gokkerskrocht | Bestaat als hoek en als zijvakje (dubbel). | Alleen als **hoek** in CORE; als zijvakje-variant in EXP. | ✅ |
| CC-23 | ⚪ | Labels | Sommige [H]-labels in de catalogus waren te stellig (bijv. permanente uitrusting). | Herbeoordeeld; permanente uitrusting [H?]. | ✅ |
| CC-24 | 🟠 | Dobbelstenen uit v0.1 | *Kroonsteen, Gezegende Steen, Tweelingstenen* stonden in v0.1, maar ontbraken zonder reden in v0.2. | Teruggezet (`die.crown`, `die.blessed`, `die.twin`). Niets verwijderd. | ✅ |
| CC-25 | ⚪ | Even/Oneven-combinaties uit v0.1 | Verdwenen in v0.2. | Teruggezet als EXPANSION-Slagrites. | ✅ |
| CC-26 | 🟡 | Events | Alleen namen; keuzes, kosten en uitkomsten ontbraken. | Per event de opties en waarden in de catalogus. | ✅ |
| CC-27 | 🟠 | Smidse (permanente uitrusting) vs Training | Beide geven permanente platte stats → **dubbele functie** (RE-03). | Smidse smeedt **Erfstenen** (permanente startdobbelstenen); permanente uitrusting [H?] naar EXPERIMENTAL (E7), niet verwijderd. | ✅ |
| CC-28 | 🟡 | Asvorst-schaduw "+5% HP per onverslagen schaduw" | Geen plafond. | Max +25% (5 schaduwen). | ✅ |

**ID-uniciteit:** na toekenning zijn alle **213 concrete ID's** (plus 7 placeholders zoals `relic.exp_*` voor toekomstige content) gecontroleerd met `Tools/check_catalog_ids.py`:
**0 duplicaten**. Stabiliteitsregels staan in CATALOG §0.2. In Fase 2 wordt dit automatisch afgedwongen
door `ContentValidator`.

---

## 4. Dobbelsteenregels

| ID | Ernst | Probleem | Oplossing | Status |
|---|---|---|---|---|
| DR-01 | 🔴 | Voor geen enkele speciale dobbelsteen was vastgelegd **wanneer** hij wordt gegooid, of hij vastgehouden of opnieuw gegooid kan worden, en hoe hij wordt opgeslagen. | Volledige regelkaart per dobbelsteen (CATALOG §9.2) plus algemene regels (GAME_DESIGN §4). | ✅ |
| DR-02 | 🟠 | De volgorde van resolutie bij interacties (spiegel, joker, kroon, vlak-modifiers) was niet gedefinieerd. | Een vaste worp-pipeline in 7 stappen (GAME_DESIGN §4.4). | ✅ |
| DR-03 | 🟠 | Joker/Sterrensteen-wildcard: wie kiest de waarde in een automatisch gevecht? | De engine kiest deterministisch de waarde die de **rondeschade maximaliseert**; bij gelijkspel de laagste waarde. Brute force ≤ 6^k (k ≤ 2 wildcards in de rij). | ✅ |
| DR-04 | 🟠 | Een dobbelsteen in meerdere contexten (beweging én gevecht) maakt Windloper strikt beter dan Benen Steen in gevechten. | Context-veld per dobbelsteen: `path`, `combat` of `both`. Windloper en Pelgrim zijn `path`-only. | ✅ |
| DR-05 | 🟠 | Vlakwaarden: bereik en maximum na upgrades onbekend; 0-vlakken? | Waarden 0–9; gravure max +3 per dobbelsteen; maximaal vlak 9; 0 = slag zonder schade (triggert wel). | ✅ |
| DR-06 | 🟡 | Vasthouden en opnieuw gooien: niet gedefinieerd per modus. | CORE: geen van beide (auto). X2: rerolls. E1: vasthouden en rerollen. Per dobbelsteen een vlag `rerollable` (Vervloekte Steen: nee). | ✅ |
| DR-07 | 🟡 | De savegame-representatie van aangepaste dobbelstenen was onbekend. | `DieInstance`-schema (TECH §6.1). | ✅ |
| DR-08 | 🟡 | Vijanden hebben geen dobbelstenen, terwijl het spel draait om dobbelstenen. | Vijanden krijgen een eigen dobbelsteenset (`enemyDice`) in de content. | ✅ |

---

## 5. Combat en balans

### 5.1 Statistieken

| ID | Ernst | Probleem | Oplossing | Status |
|---|---|---|---|---|
| CB-01 | 🔴 | Het gevechtsmodel (continue tijdstappen) kan dobbelsteenresultaten niet zinvol verwerken. | Rondemodel (Dobbelslag); formules in BALANCING §2. | ✅ |
| CB-02 | 🟠 | Defense met %-reductie maakt het aantal slagen irrelevant: er is geen afweging tussen veel kleine en weinig grote slagen. | **Platte Defense per slag** met een bodem van 25%: lage vlakken worden zwaar afgestraft, hoge vlakken minder. Een dobbelsteenbeslissing. | ✅ |
| CB-03 | 🟠 | Crit Rate zonder plafond, gecombineerd met natuurlijke crits. | Totale crit-kans per slag max 75%; Crit DMG max ×3,0. | ✅ |
| CB-04 | 🟠 | ATK Speed is betekenisloos in een rondemodel. | ATK Speed = **initiatief** + **Echo-accumulator**: per ronde +(speed − 1,0); bij ≥ 1 een Echo-slag met de hoogste dobbelsteen. Bereik 0,5–2,0. | ✅ |
| CB-05 | 🟠 | Evasion-stacking (Nevelzegel + Zegen van de Nevel + Beukelaar + Schaduwtreden) ≈ 30–40%, oneindig te stapelen. | Plafond 50%; Accuracy telt ertegenin; natuurlijke maximale vlakken missen nooit. | ✅ |
| CB-06 | 🟡 | Counter: kan een counter een counter uitlokken? | Nee. Counter-slagen triggeren geen counters, Echo's of `onCombatRoll`. Plafond 40%. | ✅ |
| CB-07 | 🟡 | HP Regen per seconde is in een rondemodel ongedefinieerd. | Regen = HP aan het begin van elke ronde. | ✅ |
| CB-08 | 🟡 | Er was geen timer of sudden death in rondes. | Vanaf ronde 12: +15% schade per ronde voor beide partijen (baas vanaf ronde 20). | ✅ |

### 5.2 Mogelijke overpowered combinaties (OP)

| ID | Ernst | Combinatie | Risico | Maatregel | Status |
|---|---|---|---|---|---|
| OP-01 | 🟠 | Kroonsteen (×) + Spiegelsteen (kopieert een 6) + Rouwkroon + Bloedcontract (EXP) | Multiplicatieve stapeling → one-shots, ook bij bazen. | **Multiplier-plafond ×8 per slag** (CORE ×6); Kroonsteen ×1,5 **additief** binnen de rite-mult; Kroonzwaard ×3 → ×2. | ✅ 🧪 |
| OP-02 | 🟠 | Lifesteal + Regen + Kill Recovery + Kaarsmot + Moskelk | Onsterfelijk in lange gevechten (baas). | Lifesteal max 25%; **heal-plafond per ronde 15% max HP** voor Lifesteal + Regen samen (drankje en KR uitgezonderd); sudden death. | ✅ 🧪 |
| OP-03 | 🟠 | Tweelingmunt + Spiegelsteen als Padsteen (X1) | Altijd een dubbel → elke beurt een stat erbij (oneindig schalen). | Spiegelsteen is Slag-only; stat-winst-triggers max 3 per verdieping. | ✅ |
| OP-04 | 🟠 | Gouden Steen + Zevenster + Zegen van de Raaf + Bakens | Goud-sneeuwbal → winkel leegkopen. | Winkelprijzen +10% per aankoop per bezoek; Gouden Steen max 1× per gevecht; goud-winst uit triggers max 60 per verdieping. | ✅ 🧪 |
| OP-05 | 🟠 | Dolk (crit 5–6) + Zegen van de Wolf + Wolfstand + Kroonsteen | 75% crit × ×3 = ×2,5 gemiddeld. | Plafonds (CB-03) + OP-01. Het verwachte maximum is ≈ ×2,1; acceptabel als build-beloning. | 🧪 |
| OP-06 | 🟠 | Counter + Doornzegel + Kliefschild + Spiegelslang-gedrag | Counter-ketens. | CB-06 (geen ketens, plafond 40%). | ✅ |
| OP-07 | 🟠 | Laatste Wake + Rouwkroon + Bloedsteen | Expres op lage HP blijven. | Laatste Wake 1× per run; Bloedsteen kan niet onder 1 HP brengen; Rouwkroon +40% → +30%. | ✅ |
| OP-08 | 🟡 | Kettingschakel (+1 slot) + Zesde Vinger (EXP) + Tweelingstenen | Snel 6 slots → Asvloed vaak. | Max 5 slots in CORE, 6 in EXP; Tweelingstenen tellen als 2 slots. | ✅ |
| OP-09 | 🟡 | Zielensteen + elitefarmen | Oneindig schalen. | Max +2 (v0.2), behouden. | ✅ |
| OP-10 | 🟡 | Grafhond (−1 vijandelijke dobbelsteen) + IJs (EXP) | Een baas met 0 dobbelstenen doet geen schade. | Vijanden houden altijd minimaal 1 dobbelsteen; bazen zijn immuun voor het verwijderen van dobbelstenen (wel −1 vlakwaarde). | ✅ |

---

## 6. Resource-economie

| ID | Ernst | Probleem | Oplossing | Status |
|---|---|---|---|---|
| RE-01 | 🟠 | Geen volledige resource-lijst; de functie van "punten" (bakens) was onduidelijk. | Resource-register (GAME_DESIGN §8): 4 run-resources, 2 meta-valuta, 3 EXP-resources. Bakens zijn **objecten**, geen valuta. Ze geven goud en score. | ✅ |
| RE-02 | 🟠 | Run- en meta-progressie liepen door elkaar (bijv. "permanent in de run"). | Een harde scheiding: niets uit een run blijft bewaard, behalve de **afrekening aan het einde** (Sintels en scherven volgens een formule) en statistieken/ontgrendelingen. | ✅ |
| RE-03 | 🟡 | Smidse en Training overlappen (permanente stats). | Zie CC-27. | ✅ |
| RE-04 | 🟡 | Goudputten waren onduidelijk; risico op goud zonder bestemming laat in de run. | Goudputten: Smous, Nachtmarkt, Smeltkroes, gravure, Gokkerskrocht-inzet, events. Het verwachte goudoverschot aan het eind is ~10–20%. | 🧪 |
| RE-05 | 🟡 | Asgloed (X2) en drankjesladingen overlappen met de upgrade "Ruil". | De Ruil-upgrade blijft (bewuste afweging); de resources hebben verschillende functies (worpcontrole vs heal). | ✅ |
| RE-06 | 🟡 | Rite-ladingen (X3) hebben geen plafond en geen vervaltermijn. | Max 3 ladingen; ze vervallen na het eerstvolgende gevecht. | ✅ |

---

## 7. Contentprioriteiten

| ID | Ernst | Probleem | Oplossing | Status |
|---|---|---|---|---|
| CP-01 | 🟠 | CORE was te licht op dobbelsteencontent en te zwaar op stat-content. | CORE: 8 dobbelstenen, 9 Slagrites, Smeltkroes, gravure, dobbelsteen-relics en -zegeningen. | ✅ |
| CP-02 | 🟠 | De regel "CORE bevat geen [X]" botst met de expliciete opdracht om dobbelstenen centraal te stellen. | Regel aangepast: CORE bevat geen [X], **tenzij expliciet goedgekeurd** en vastgelegd in het beslissingslog (D10–D12). | ✅ |
| CP-03 | 🟡 | Er was geen prioriteit binnen EXPANSION. | EXP-pakketten genummerd volgens de roadmapfases 6–9. | ✅ |
| CP-04 | 🟡 | Content die van categorie wisselt, raakte zoek. | Kolom "Δ" in de catalogus: ↑ naar CORE, ↓ naar EXP/EXPERIMENTAL, ⟲ teruggezet. | ✅ |

**Verplaatsingen:** ↑ CORE: Smeltkroes, Slagrites, Slagrij, 8 dobbelstenen. ↓ EXPANSION: `relic.void_eye`.
↓ EXPERIMENTAL: permanente meta-uitrusting (E7), tijdgebaseerde gevechtssimulatie (E8 "Klassiek
auto-gevecht", voor wie het oude model wil vergelijken). ⟲ Teruggezet: Kroonsteen, Gezegende Steen,
Tweelingstenen, Even/Oneven-rites. **Verwijderd: niets.**

---

## 8. Technische consequenties

| ID | Ernst | Ontbrekend in TECH v0.2 | Toevoeging in v0.3 | Status |
|---|---|---|---|---|
| TC-01 | 🔴 | `CombatSimulator` met tijdstappen past niet bij het rondemodel. | `CombatEngine` (rondes) + `StrikeResolver`. De tijdsimulatie verhuist naar EXPERIMENTAL (E8). | ✅ |
| TC-02 | 🟠 | Geen dobbelsteenmodel (`DieDefinition`, `FaceDefinition`, `DieInstance`). | Toegevoegd met het save-schema. | ✅ |
| TC-03 | 🟠 | `ComboDetector` alleen in EXP. | Naar CORE (`Dice/ComboDetector`), contextgevoelig. | ✅ |
| TC-04 | 🟠 | Geen `RollPipeline` (resolutievolgorde). | Toegevoegd (7 stappen). | ✅ |
| TC-05 | 🟠 | Geen trigger-limieten of recursiebeperking. | `TriggerBudget` (per slag, ronde, verdieping, run) + recursiediepte 1. | ✅ |
| TC-06 | 🟡 | Ontbrekende triggers. | `onCombatRoll`, `onCombo`, `onFaceRolled` (CORE), `onNaturalMax`, `onStrike`, `onEcho`, `onCounter`, `onRoundStart/End`, `onShieldBroken`, `onEnemyRoll`, `onFloorStart`, `onShopEnter`, `onDieUpgraded`. | ✅ |
| TC-07 | 🟡 | Ontbrekende effecten. | `addShield`, `modifyStrike`, `modifyFace` (CORE), `setDieValue`, `addEcho`, `removeEnemyDie`, `dieValueAdd`, `critRangeAdd`, `comboMultAdd`. | ✅ |
| TC-08 | 🟡 | Ontbrekende state-variabelen. | `CombatState` (ronde, accumulators, schilden, budgets), `hero.diceRow`/`diceReserve`, `floorCounters`, `combatCounters`, `runCounters`. | ✅ |
| TC-09 | 🟡 | Er was geen `CapPolicy` (plafonds centraal). | Toegevoegd; plafonds uit BalanceConfig. | ✅ |
| TC-10 | 🟡 | `ContentValidator` controleerde geen `requires`-afhankelijkheden of contexten. | Uitgebreid. | ✅ |
| TC-11 | 🟡 | Er was geen dobbelsteenmodel voor vijanden. | `EnemyDefinition.dice`. | ✅ |

---

## 9. Validatiestatus
**Geen enkele balanswaarde is door tests gevalideerd**: er bestaat nog geen code. Alle getallen in
BALANCING v0.3 hebben de status **Aanname**. Waar het kon, is een waarde onderbouwd met een
**analytische controle** (kansberekening of verwachtingswaarde), gemarkeerd als *Berekend*. Validatie
gebeurt in Fase 2 (unit-tests van de formules) en Fase 10 (simulator).

## 10. Open beslissingen
| # | Vraag | Voorstel |
|---|---|---|
| O-1 | Speltaal (D9) | Engels + Nederlands |
| O-2 | Dobbelslag in CORE (D10): akkoord? | Ja, het is de kern van de "dobbelstenen centraal"-eis |
| O-3 | Sudden death vanaf ronde 12 | Akkoord, maar evalueren met de simulator |
