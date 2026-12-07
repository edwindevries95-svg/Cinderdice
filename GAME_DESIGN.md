# CINDERDICE — Game Design v1.0

> **Dobbelstenen bepalen hoe je speelt. Stats versterken hoe goed je speelt.**
>
> Cinderdice is een uitgebreide dark-fantasy roguelite-RPG voor macOS waarin dobbelstenen het
> belangrijkste gameplay- en strategische systeem vormen. Het fundament is de gameplay van
> *Heroll: Dice Roguelike* (een rond bord, twee bewegingsdobbelstenen, vakjes, automatische gevechten,
> uitrusting, zegeningen, relics, gezellen, oplopende verdiepingen, bazen). Cinderdice bouwt daarop een
> eigen dobbelsteengevecht (Dobbelslag), combinaties (rites), dobbelsteenbouw en langetermijnprogressie.
> Eén samenhangend product, gefaseerd ontwikkeld.
> Persoonlijk gebruik · volledig offline · **geen** aankopen, advertenties, premium valuta of betaalde
> inhoud. Alles wordt verdiend door te spelen.

Versie **1.0** · 2026-12-02 · Status: **definitief ontwerp** (getallen voorlopig, zie BALANCING).
Documentenset: **GAME_DESIGN** (wat en waarom) · [CONTENT_CATALOG](CONTENT_CATALOG.md) (alle content) ·
[BALANCING](BALANCING.md) (formules en getallen) · [TECHNICAL_ARCHITECTURE](TECHNICAL_ARCHITECTURE.md) ·
[DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) · [DECISION_LOG](DECISION_LOG.md) ·
[TEST_STRATEGY](TEST_STRATEGY.md). Bij een conflict geldt: DECISION_LOG > GAME_DESIGN > CATALOG/BALANCING.

---

## 0. Labels, scope en profielen

**Herkomst** (wat komt uit Heroll?)
| Label | Betekenis |
|---|---|
| **[H]** | Heroll, geverifieerd (officiële tekst, wiki, of meerdere bronnen) |
| **[H?]** | Heroll, gerapporteerd (één of minder betrouwbare bron, of tegenstrijdige bronnen) |
| **[A]** | Het systeem bestaat in Heroll; de details zijn een aanname (onze invulling) |
| **[X]** | Cinderdice-ontwerp, **geen** Heroll |
| **[E]** | Experimenteel |

**Scope** (D16): de **releaseversie bevat CORE + EXPANSION**. De indeling bepaalt de *bouwvolgorde* en
de *stabiliteitseisen*, niet wat de speler krijgt.
| Scope | Betekenis | Profiel |
|---|---|---|
| **CORE** | De systemen die de Cinderdice-identiteit dragen; worden eerst gebouwd en zijn de regressiebaseline | `core` en `expanded` |
| **EXPANSION** | Verdiepende systemen en content; gebouwd zodra hun fundament stabiel is; onderdeel van de release | `expanded` |
| **EXPERIMENTAL** | Eerst los te testen; alleen in een debugbuild; mag CORE en EXPANSION nooit beïnvloeden | `lab` (bovenop `expanded`) |

**Ruleset-profielen:** `core` (de regels zonder EXPANSION: geen rerolls, 2 standaard Padstenen, max 5
slots, mult-plafond ×6) · `expanded` (release: alle EXPANSION-systemen, max 6 slots, mult-plafond ×8) ·
`lab` (debug). Spelers kiezen geen profiel (D16). Een speelbare "klassieke Heroll-modus" valt buiten de
eerste release (D40, lage prioriteit).

---

## 1. Onderzoek: wat weten we over Heroll?

**Twee titels:** *Heroll: Dice Roguelike* (mobiel, uitgever Percent / Crater Co.) en de pc-opvolger
*Heroll: IF* (OFFMOON, Steam, gepland voor Q1 2027, met een demo). Ze delen hetzelfde concept.
Cinderdice baseert zich op het gedeelde concept. Monetisatie-elementen van de mobiele versie worden
genegeerd.

**Beperkingen van het onderzoek:** de store-pagina's konden niet direct worden opgehaald vanwege de
netwerkbeperkingen van de ontwikkelomgeving. De informatie komt uit zoekresultaten (fragmenten van de
officiële pagina's), de fandomwiki (Tiles, Relics, Equipment), communitygidsen (MrGuider), reviews
(MiniReview, TapTap, Google Play) en Steam-community. **Er is geen beeld- of videomateriaal bekeken.**
Gameplay-video's of screenshots van jou kunnen onzekerheden oplossen.

### 1.1 Geverifieerde en gerapporteerde mechanieken

| # | Mechaniek | Wat bekend is | Label |
|---|---|---|---|
| R1 | Beweging | Elke beurt gooi je **twee dobbelstenen**; de som is het aantal vakjes dat de held vooruit loopt. | [H] |
| R2 | Bord | Een **rondlopend (vierkant) bord**; de held loopt rondes ("loops"). *Heroll: IF*: "circle an ever-changing board". | [H] |
| R3 | Moeilijkheid | Elke voltooide ronde maakt de volgende ronde moeilijker en levert betere uitrusting op. | [H] |
| R4 | Baas | Je loopt een aantal rondes; daarna volgt de baas. Vakjes die door de baas zijn beïnvloed, kunnen een run beëindigen. | [H] / [H?] |
| R5 | Vakjestypen | Vijand, Goed Event, Slecht Event, Baas-event, Hoek, Zegen, Leeg (wiki). | [H] |
| R6 | Vijandvakje | Een gevecht; overwinning kan zelfs legendarische sub-uitrusting opleveren. | [H] |
| R7 | Zegenvakje | Geeft de held een willekeurige zegen. Zegeningen ook via landen op of kopen van vakjes. | [H] / [H?] |
| R8 | Dice Battle | Gooi om zo dicht mogelijk bij 21 te komen zonder eroverheen te gaan. | [H] |
| R9 | Dicereel | Kans op drankjes, gewone sub-uitrusting, goede eventvakjes, zegeningen. | [H] |
| R10 | Hoek: huizenbouw | Gooi 2 dobbelstenen en bouw zoveel huizen in de volgende rij; punten per gebouwd huis. | [H] |
| R11 | Hoek: zwarte markt | Een winkel met hogere prijzen dan normaal; geen reroll. | [H] |
| R12 | Winkel | Verschijnt elke 3 verdiepingen; normale winkel met reroll. | [H] |
| R13 | Hoek: "Lucky Shot" | Bestaat (latere update), maar de werking is onbekend. | [H?], **niet implementeren als Heroll** |
| R14 | Gevecht | Op statistieken gebaseerd, **automatisch** (*auto battler*). Een bron noemt het "turn-based". | [H] / [H?] |
| R15 | Statistieken | Hoofdstats: **ATK, Max HP, Accuracy, Defense**. Secundair: **HP-regeneratie, Lifesteal, ATK Speed, Counter ATK, Kill Recovery, Crit Rate, Evasion**. Crit is sterker dan Accuracy. | [H] (gids + wiki) |
| R16 | Wapenarchetypen | Bijv. speer: minder ATK, meer aanvalssnelheid; bijl: andersom. Versterkte stats ×1,2, verzwakte stats ×0,8 (HP/Evasion ×1,1 / ×0,9). | [H] (wiki) |
| R17 | Uitrusting | **Sub-uitrusting** in de run (wapen, schild, handschoenen, beenstukken) en **permanente uitrusting** buiten de run (wapen, schild, helm, harnas); één per type. Bronnen spreken elkaar deels tegen. | [H?] |
| R18 | Drankjes | Een **drankknop** tijdens gevechten (handmatig); capaciteit en herstel zijn te verbeteren. | [H] / [H?] |
| R19 | Relics | Passieve buffs; **één per type, 4 types**; zeldzaamheden Common t/m Mythic ☆☆☆; verkregen met **Relic Shards** bij een **Relic Appraiser**. Voorbeelden: relics die triggeren op worpen (bijv. een dubbel → willekeurige stat omhoog; elke 1 → extra schade). | [H] (wiki) / [H?] (voorbeelden) |
| R20 | Huisdieren | Verzamelen en trainen; ze vechten mee of genezen; elke vaardigheid heeft een cooldown plus passieve effecten. | [H] |
| R21 | Duels | Een reeks gewonnen duels levert sterke beloningen op. | [H?] |
| R22 | Stages / dungeons | Relics werken "in Stages or Dungeons": er zijn meerdere spelmodi of gebieden. | [H?] |
| R23 | Meta-progressie | Idle-RPG-progressie: permanente basisstats verhogen (scrolls, goud, "points"). In het origineel deels aan aankopen gekoppeld. | [H] (de monetisatie laten we weg) |
| R24 | Dobbelsteencontrole | Je kunt **niet** rerollen, zelfs niet 1 van de 2 dobbelstenen. Spelers noemen het spel "te RNG". | [H] (Steam-community) |
| R25 | Snelheid | Versnellen bestaat (in het origineel achter een betaalmuur). | [H] (bij ons gratis) |

### 1.2 Onbekend: invulling als [A] (configureerbaar)
Bordgrootte · aantal verdiepingen per stage · gevechtsformules · inhoud van events en zegeningen ·
werking van "vakjes kopen" · baasmechanieken · exacte prijzen · drop-tabellen · huispunten ·
welke stage-structuur · pet-vaardigheden. Alle getallen staan in `BALANCING.md` en in data, niet in code.

### 1.3 Bewust weggelaten uit Heroll
Advertenties, aankopen, betaalde versnelling, gekochte scrolls of goud, kisten tegen betaling,
energie- of wachttijden. Waar Heroll iets via een betaalmuur aanbiedt (bijv. versnellen), krijgt de speler
het in Cinderdice gewoon.

---

## 2. Visie en ontwerpfilosofie

> *"Elke worp leidt je verder over de Asring, en elke ronde wordt hij donkerder."*

Je bent een naamloze **Dobbelaar** die de **Asring** bewandelt: een vervloekte cirkel rond een gedoofde
ster. Elke verdieping wordt de ring gevaarlijker; aan het einde wacht een **Asvorst**.

### 2.1 De hoofdregel
**Dobbelstenen bepalen hoe je speelt. Stats versterken hoe goed je speelt.**
- Elke belangrijke uitkomst komt uit een worp: waar je landt, hoe hard je slaat, welke combinatie je
  maakt en welke effecten afgaan.
- Statistieken **wijzigen** dobbelsteenresultaten (schaal, bodem, crit, trefkans, extra slagen). Ze
  **vervangen** ze nooit.
- De optimale strategie mag nooit "één stat stapelen" zijn. Platte stats hebben afnemende meeromzet
  via plafonds en via de Defense-formule, en elk archetype heeft een dobbelsteenkern (§7).

### 2.2 Pijlers (in volgorde van prioriteit)
1. **Dobbelstenen centraal:** keuzes over welke stenen je gebruikt, verbetert, opstelt en reserveert.
2. **Herkenbaar Heroll:** het bord, de verdiepingen, automatische gevechten, het item-ecosysteem.
3. **Builds met echte identiteit:** verschillende dobbelsteencombinaties leiden tot verschillende
   speelstijlen, met sterktes én zwaktes.
4. **Risico en beloning:** regelmatig kiezen tussen zekerheid en een gok (§8).
5. **Leesbaarheid:** elke worp, rite en slag is uitlegbaar (worp-trace, slag-trace, gevechtslog).
6. **Respect voor je tijd:** gratis snelheidsregeling; runs van 25–40 minuten; altijd te hervatten.

### 2.3 De beslissingen die de speler steeds neemt
| Vraag | Waar |
|---|---|
| Welke dobbelstenen gebruik ik? | drops, winkels, baasbeloningen (§5.6) |
| Welke verbeter ik, en hoe? | Smeltkroes, gravure, Graveertekens, Tekens (§5.7) |
| Welke staan in mijn Slagrij, welke in reserve? | Slagrij-editor, Slagrij-groei op verdieping 4 en 8 (§5.2) |
| Op welke combinaties speel ik in? | vlakken graveren richting paren of straten (§5.5) |
| Welke relics, zegeningen en gear versterken dat? | keuzes van 1 uit 3 (§7) |
| Wanneer neem ik risico? | Gokkerskrocht, Onheil-keuzes, risicostenen, Duelkring, Vervloekte Schrijn (§8) |
| Wat besteed ik nu, wat bewaar ik? | goud, Asgloed, drankjes, Graveertekens (§10) |
| (EXP) Stuur ik mijn worp bij? | Asgloed, Padstenen, Wegrites (§4.4) |

---

## 3. Kernlus en runstructuur

```
PROFIEL ─► NIEUWE RUN: kies Stage · gezel · (startoptie) · (Asniveau) · relic-loadout (meta)
RUN = 1 Stage = 10 verdiepingen + baas                                    [H] structuur, [A] aantallen
 └─ Verdieping (één ronde over het bord, 24 vakjes)                        [H]
     └─ Beurt
         1. Bewegingsworp (2 Padstenen; EXP: + Voortekensteen)             [H] / X1 X4
         2. (EXP) Asgloed: Padsteen opnieuw gooien                         X2
         3. Lopen → passeer-effecten (Poort, bakens)                       [H]
         4. Landingsvakje → encounter (gevecht · event · winkel · zegen · minigame · Smeltkroes)
         5. Beloning / keuze → Slagrij-editor beschikbaar
     └─ De Poort passeren → verdieping +1, drankjeslading +1, heal 10%     [H] concept, [A] waarden
     └─ Verdieping 4 en 8: Slagrij +1 slot                                 [X] D19
     └─ Elke 3e verdieping: Smous actief                                   [H]
     └─ Vanaf verdieping 5: Asvorst-schaduwen                              [H] type, [A] regel
 └─ Na verdieping 10: baasgevecht (2 fasen; Asniveau 6+: 3)
 └─ Einde: overwinning of nederlaag → afrekening (§9) → profiel
```
Stages worden in volgorde ontgrendeld (CATALOG §1). Een run is altijd één Stage.

---

## 4. Bord en beweging

### 4.1 Het bord
- Vierkant, **24 vakjes**: 4 hoeken, 5 zijvakjes per zijde (Ruleset `boardSize`) [H] vorm / [A] grootte.
- **Hoeken:** de Poort (0), het Bouwveld (6), de Nachtmarkt (12), de Gokkerskrocht (18).
- **Zijvakjes:** gewogen trekking per Stage (BALANCING §8.3). Bij elke nieuwe verdieping wordt 50% van
  de niet-vaste zijvakjes opnieuw getrokken ("ever-changing board" [H]). Bakens en schaduwen blijven
  staan.
- Vakjeseffecten: CATALOG §2. **Passeren** en **landen** zijn verschillende triggers.

### 4.2 De bewegingsworp
- **CORE [H]:** 2 Padstenen (standaard d6), som = stappen. Geen spelersinvloed (Heroll R24).
- Bewegingspatronen zijn triggers: `double`, `sumEq(n)`, `sumGte/Lte`, `contains(v)`. Relics, zegeningen,
  gear en gezellen reageren hierop (zoals Heroll-relics op worpen reageren [H]/[H?]).
- **Bewegingspreview:** na de worp, vóór het bevestigen, laat de UI het landingsvakje zien. In EXP ook
  de alternatieven na een reroll, met kansen.

### 4.3 Minigame-worpen
| Minigame | Dobbelstenen | Telt als bewegingsworp? |
|---|---|---|
| Gokkerskrocht (Eenentwintig) | per trek een willekeurige Slagsteen uit je **Slagrij** (vlakken, gravures en speciale waarden tellen) | nee (context `minigame`) |
| Bouwveld | een aparte worp van je 2 **Padstenen** | nee |
| Fortuinrad | 1 **Lotsteen** (`die.system.fate`, standaard d6) | nee |
| Geest in de Gokkerskrocht | Lotstenen | nee |

### 4.4 EXPANSION: meer bewegingscontrole
| Systeem | Regel |
|---|---|
| **X1 Padstenen** | Dobbelstenen met context `path` of `both` mogen in de 2 Padslots. Wisselen kan buiten gevechten. |
| **X2 Asgloed** | 1 Asgloed = één Padsteen opnieuw gooien vóór het bevestigen (herhaalbaar zolang er Asgloed is). Ook in gevechten (§6.5). |
| **X3 Wegrites** | Bewegingspatronen geven ladingen voor het volgende gevecht (CATALOG §6.2); max 3; vervallen na dat gevecht. |
| **X4 Voortekensteen** | Een 3e Padslot (het Voortekenslot), vrijgespeeld via een prestatie of relic: de steen telt **niet** voor de beweging, alleen voor patronen en rites. |
| **diceControl** | Effecten die een Padsteen-waarde kiezen of ±1 aanpassen (`relic.void_eye`, `relic.compass_rose`, `die.compass`); met eigen budgetten. |

---

## 5. Het dobbelsteensysteem

### 5.1 Taxonomie (één terminologie, D25/D26)
| Term | Definitie | ID / veld |
|---|---|---|
| **Dobbelsteen** | een contentdefinitie met 6 vlakken | `die.*` |
| **Vlak** | waarde 0–9 + optioneel speciaal vlak | `face.*` |
| **Context** | waar een steen geplaatst mag worden: `path`, `combat` of `both` | `contexts` |
| **Padsteen** | een steen in een Padslot (2) | locatie `.path(i)` |
| **Voortekensteen** | een steen in het Voortekenslot (EXP, max 1); hij mag `path` of `both` zijn | locatie `.omen` |
| **Slagsteen** | een steen in de Slagrij (3–5; 6 in EXP) | locatie `.row(i)` |
| **Reservesteen** | een steen in de reserve (max 3); doet niets | locatie `.reserve(i)` |
| **Vijandsteen** | een steen van een vijand (content, geen instantie in de held-inventaris) | `die.enemy.*` |
| **Lotsteen** | een systeemsteen voor bordminigames | `die.system.*` |
| **Erfsteen** | een Slagsteen met herkomst `heirloom` (permanent, meta) | `origin: heirloom` |
| **Dobbelsteeninstantie** | een concrete steen in een run, met gravures en tellers | `DieInstance` |

### 5.2 Slots en de Slagrij
| | Start | Groei | Max (`core`) | Max (`expanded`) |
|---|---|---|---|---|
| Padslots | 2 | — | 2 | 2 (+1 Voortekenslot) |
| Slagrij | 3 | +1 op verdieping 4, +1 op verdieping 8 (D19) | 5 | 6 (`upgrade.sixth_finger`) |
| Reserve | 3 | — | 3 | 3 |
- Wisselen tussen rij, reserve en Padslots: altijd **buiten** gevechten, gratis.
- **Slotkosten:** de meeste stenen 1; `die.twin` 2.
- Een lege Slagslot is toegestaan (maar zonde). Heeft de held 0 Slagstenen, dan slaat hij met een
  "Vuist": een vaste waarde van 1 (dit voorkomt een softlock).
- Een steen in een Padslot kan niet tegelijk in de Slagrij staan.

### 5.3 De worp-pipeline (voor elke context, vaste volgorde)
1. **Gooien:** per steen een uniform vlak (RNG-stream van de context: `movement`, `combat`, `minigame`).
2. **Basiswaarde:** vlakwaarde + gravures + steen-tellers (bijv. Zielensteen, Assteen).
3. **Afgeleide waarden:** Spiegelsteen (hoogste basiswaarde van de andere stenen), Tweelingstenen
   (gedeelde waarde), Zandloper (ronde-correctie).
4. **Held-wijzigers** (volgorde: TECH §5.3): bijv. `bless.anvil` (1 → 2), `gear.gloves.dice_gloves`.
5. **Vijand- en baas-wijzigers:** bijv. Zesloze Koning (6 → 0), Moeder der Ketenen (hoogste → 1),
   `trait.affix_cursed` (6 → 5). Ondergrens 0, bovengrens 9.
6. **Wildcards (★):** de engine kiest de waarde 1–6 die de rondeschade maximaliseert (gelijk → laagste).
7. **Definitief:** combinatiedetectie → triggers (`onFaceRolled`, `onNaturalMax`, `onCombo` …).

**Natuurlijk maximum:** het hoogste vlak van de steen na gravure, gemeten vóór stap 4–5. Een gerolde
natuurlijke max = **crit** en mist nooit (geldt voor iedereen, D20). Spiegel, wildcard, Echo en Counter
hebben geen natuurlijk maximum (D29).

### 5.4 Vasthouden en opnieuw gooien
| | Padstenen | Slagstenen |
|---|---|---|
| Profiel `core` | nooit | nooit |
| Profiel `expanded` (X2) | 1 Asgloed per steen, vóór het bevestigen | 1 Asgloed per steen, max 1× per gevechtsronde, op het beslispunt "na de worp" (optioneel aan te zetten) |
| E1 Rituele Slag (lab) | — | vasthouden + 2 gratis rerolls per ronde |
`rerollable: false` blokkeert elke reroll (bijv. `die.cursed`). Een reroll vuurt `onReroll` en opnieuw
`onFaceRolled` voor die steen. Budgetten voorkomen ketens.

### 5.5 Combinaties: één detector, twee contexten (D11)
- **Slagrites (CORE):** op de Slagrij; de beste rite geldt; de multiplier geldt alleen voor de
  **scorende** stenen. Tabel: CATALOG §6.1; kansen: BALANCING §5.
- **Bewegingspatronen (CORE):** alleen triggers.
- **Wegrites (EXP):** bewegingspatronen → ladingen (CATALOG §6.2).
- Bazen gebruiken ook Slagrites; normale vijanden niet (BALANCING §7).
- **Regels:** 0 telt mee voor gelijken en straten · geen wrap-around (6-0 is geen opvolging) · ★ kiest
  zijn waarde vóór de detectie · Tweelingstenen tellen als 2 stenen · bij gelijke schade wint de hoogste
  rang.

### 5.6 Dobbelstenen verkrijgen
| Bron | Wat | Scope |
|---|---|---|
| Startrij | 3 × Benen Steen, of je Erfstenen | CORE |
| Normaal gevecht | 10%: kies 1 uit 2 (zeldzaamheid per verdieping, BALANCING §8.1; F5-42) | CORE |
| Schaduwwacht | 25%: kies 1 uit 2 | CORE |
| Smous / Nachtmarkt | 2 / 3 stenen in het aanbod | CORE |
| Duelkring | reeks 3+: zeldzame steen | CORE |
| Baas | kies 1 uit 3 (zeldzaam+) | CORE |
| Events | o.a. Vergeten Graf | CORE |
| Elitekamp, Zwervende Handelaar, eventketens | — | EXP |

Bij een beloning na een gevecht (F5-43): eerst de gear (uitrusten, ook in plaats van het huidige item, dat verdwijnt; of
weggooien), dan de steen (één kiezen of overslaan; automatisch geplaatst; is er geen plek, dan alleen overslaan). Een
steen vervangen hoort bij de Slagrij-editor, niet bij de beloning.

### 5.7 Dobbelstenen verbeteren en aanpassen
| Bewerking | Effect | Bron | Plafond |
|---|---|---|---|
| **Gravure** | een vlak +1 | Smeltkroes (gratis), Smous (goud), Graveerteken, events | +3 per steen; vlak max 9 |
| **Herschikken** | twee vlakken van één steen wisselen (incl. speciaal vlak) | Smeltkroes, Oude Smid | — |
| **Smelten** | een steen vernietigen → 20 goud | Smeltkroes | — |
| **Vlakbeitel** (EXP) | vlak → speciaal vlak (uit de ontgrendelde lijst) | Teken | 1 speciaal vlak per steen extra |
| **Elementinleg** (EXP) | element op een vlak | Teken | 1 per steen |
| **Snoeien** (EXP) | steen vernietigen → +1 Graveerteken | Teken | — |
| **Vloek** | een vlak −1 (bijv. De Scheve Teerling) | Onheil | ondergrens 0 |
Gravure maakt een steen niet alleen sterker: hij **verschuift combinaties**. Een 5 die een 6 wordt, maakt
paren met je andere 6-en, maar breekt de straat 3-4-5. Dat is de kern van de combinatie- en
straatbuilds.

### 5.8 Identiteit van dobbelstenen
Elke steen heeft een **rol**, een **voordeel** en een **nadeel** (D22). Volledige tabel: CATALOG §5.3.
Ontwerpregels:
1. Geen steen is in alle situaties beter dan de Benen Steen.
2. Elke steen verandert minstens één beslissing: plaatsing, rite-keuze, gravure of risico.
3. Speciale vlakken hebben een lagere waarde dan het gemiddelde, of zijn het maximum met een kost.
4. Stenen die schalen (Ziel, As, Zandloper) beginnen zwakker.

---

## 6. Dobbelslag: het gevecht (D10, D18) — CORE [X], als invulling van het Heroll-auto-gevecht

**Herkomst:** in Heroll is het gevecht automatisch en gebaseerd op statistieken [H]. Hoe dobbelstenen
daar een rol spelen, is niet geverifieerd [H?]. Dobbelslag is ons eigen ontwerp.

### 6.1 Verloop van een ronde
1. **Rondestart:** Regen, statusticks, cooldowns −1, Wegrite-
   ladingen (ronde 1) worden toegepast.
2. **Worpen:** held en vijand gooien hun stenen (pipeline §5.3). Beide worpen zijn zichtbaar.
3. **Rite:** de beste Slagrite van de held (en van de baas).
4. **(EXP) Beslispunt "na de worp":** Asgloed-reroll, als de optie aan staat.
5. **Initiatief:** hoogste ATK Speed begint; bij gelijkspel de held.
6. **Slagen om en om** in slotvolgorde (A1, B1, A2, B2 …); een kant met meer stenen slaat de rest achter
   elkaar.
7. **Echo-slagen** (uit de Speed-accumulator) na de eigen laatste slag.
8. **Rondeeinde:** dood-check, `onRoundEnd`, schilden vervallen, beslispunt "drankje" als HP < drempel (40%).

Details die de regels hierboven precies maken (counters, gelijktijdige dood, schildvlakken, fase-overgang van
bazen, statussen na een gevecht): DECISION_LOG §3.2 (F4-1..F4-33).

Een gevecht eindigt bij 0 HP van een van beiden. Doodt een slag de vijand, dan stoppen de resterende
slagen (overkill telt alleen voor `onKill` en EXP-bliksem). **Sudden death:** vanaf ronde 12 (baas 20)
+15% schade per ronde voor beide kanten, lineair opgeteld (F4-11; O-3, V-04; open, beslist met SIM-04).

### 6.2 Slag (StrikeResolver; formules in BALANCING §3)
`trefkans → crit (natuurlijk of kans) → ATK × waarde ÷ 3,5 × mult (plafond) × CritDMG → Defense (25%-bodem)
→ schild → schade → lifesteal → on-hit-triggers → counter-kans van de verdediger`.

### 6.3 Hoe statistieken en dobbelstenen samenwerken
| Stat [H] | Koppeling met de worp | Build-betekenis |
|---|---|---|
| ATK | schaalt elke slag | maakt alle stenen beter, maar meer stenen vermenigvuldigen ATK vaker |
| ATK Speed | initiatief + **Echo** (een extra slag met je hoogste steen) | hoge stenen worden waardevoller |
| Crit Rate | kans per slag; natuurlijke maxima altijd crit | breedte (veel stenen) × kans |
| Crit DMG | × bij crit | stenen met veel maximumvlakken (Gebroken, Lood) |
| Defense | platte vermindering per ontvangen slag | sterk tegen vijanden met veel kleine slagen |
| Accuracy / Evasion | trefkans per slag; natuurlijke maxima missen nooit | ontwijkende vijanden → breedte of hoge stenen |
| Lifesteal | % van de toegebrachte slagschade | combineert met grote rites |
| HP Regen | heal aan rondestart | lange gevechten |
| Counter ATK | tegenslag met je **laagste** steen | lage stenen krijgen een functie |
| Kill Recovery | heal bij een kill | tempo-builds |
**Vijanden:** hebben dezelfde stats en eigen stenen; normale vijanden gebruiken geen rites.

### 6.4 Beslispunten en bediening
Het gevecht is automatisch [H]. De speler kan: pauzeren (Spatie), een drankje nemen (`Q`, tussen
rondes), de snelheid kiezen (1×/2×/4×/direct), en (EXP) Asgloed gebruiken. Een drankje is een actie
tussen rondes, geen onderbreking midden in een slag.

### 6.5 Vijanden en bazen
- Normaal 2 stenen · Schaduwwacht/Elite 3 · Baas 3–4 (+1 in een latere fase bij sommige bazen).
- Bazen: 2 fasen (fase 2 bij ≤ 50% HP); Asniveau 6+: fase 3 bij ≤ 20%. Elke baas heeft een **regel**
  die één archetype afstraft en een ander beloont (CATALOG §4).
- Bazen zijn immuun voor het verwijderen van stenen (wel −1 waarde, min 1).

---

## 7. Buildsystemen

| Systeem | Scope | Herkomst | Rol in de dobbelsteenbuild |
|---|---|---|---|
| **Zegeningen** (run) | CORE+EXP | [H] systeem, [A]/[X] inhoud | stat-bonussen en dobbelsteenvoorwaarden; kies 1 uit 3 |
| **Sub-uitrusting** (run, 4 slots) | CORE+EXP | [H] | het wapenarchetype bepaalt de steenrelatie; unieken reageren op rites; EXP: sets, affixen, vervloekt |
| **Relics** (meta, 4 slots) | CORE+EXP | [H] systeem | **alleen via meta** (Taxateur, D39); actief in de run, maar nooit als run-loot; Talisman = worp-triggers; resonantie (EXP); per run bevroren (D5) |
| **Gezellen** (1 actief) | CORE+EXP | [H] | vaardigheden op rites, waarden of patronen |
| **Tekens** (run) | EXP | [X] | dobbelsteen- en ritemodificaties (D24) |
| **Smeltkroes** | CORE | [X] | dobbelsteenbewerking op het bord |

### 7.1 Archetypen
Elk archetype heeft een **dobbelsteenkern**, een **stat-ondersteuning**, een **zwakte** en een **baas**
die het afstraft. Balans: BALANCING §11.

| Archetype | Dobbelsteenkern | Ondersteuning | Zwakte | Afgestraft door |
|---|---|---|---|---|
| **Combinatie** (paren, viering) | Spiegel, Tweeling, Kroon; graveren naar gelijke waarden | Zegen der Paren, Zwaard, Asscepter | lage piekwaarden | Gravin Spiegelzee |
| **Straat** | gevarieerde stenen, Prisma; graveren naar opeenvolgende waarden | Ladder, Prismascherf | kwetsbaar voor waarde-wijzigers | Moeder der Ketenen |
| **Hoge waarden** | IJzer, Bloed, Lood; veel gravure | Bijl, Klokhamer | weinig combinaties; Lood = traag | Zesloze Koning |
| **Breedte / lage waarden** | veel stenen, 1-en | Aambeeld, Splinter van Eén, Hamer, Kaarsmot | Defense | Ketenknecht-types, Bleke Tollenaar |
| **Crit** | Gebroken, Lood (veel maxima) | Dolk, Wolfstand, Zuigersgreep | Evasion-vijanden | Hemelvlinder; Gedoofde Ster (schilden) |
| **Snelheid / Echo** | Echosteen, hoge stenen | Speer, Zijden, Galmende Zegen | Lood; Wiergeest | Moeder der Ketenen |
| **Risico** | Gebroken, Bloed, Vervloekt | Rouwkroon, Bloedcontract, Bloedeed | variantie | Bleke Tollenaar |
| **Verdediging / Counter** | Gezegend, Doorn | Kliefschild, Doornzegel, Wachtzegel | lage schade | Gedoofde Ster |
| **Bord / economie** | Goud, Windloper (Pad) | Talismannen, Bouwveld | zwakkere gevechten | sudden death |
| **Element** (EXP) | Sintel, Vorst, Storm | elementzegeningen, Holle Ketel | korte gevechten | — |
| **Controle / reroll** (EXP) | Ster, Kompas, Asgloed | Asgloedkelk, Windroos | lage piek | Bleke Tollenaar |
| **Rite / voorteken** (EXP) | Voortekensteen, Vervloekt | Slangenleer, Kroon van Asvloed | complexiteit | Het Ongerolde |
| **Schaal / lange gevechten** (EXP) | Zandloper, Ziel, As | Geduldszegen, Zandloperkroon | zwak begin | — |

---

## 8. Risico en beloning
| Mechaniek | Risico | Beloning |
|---|---|---|
| Gokkerskrocht | de inzet verliezen; Slagrij-samenstelling bepaalt de kansen | ×2 / ×3 inzet + een kleine beloning |
| Onheil-events | HP of goud | keuze tussen kwaden; soms een uitweg |
| Duelkring | HP (stopt op 1 HP), geen drankjes | oplopende reeksbeloning |
| Asvorst-schaduw | een zwaar gevecht | een scherf; de baas wordt niet sterker |
| Risicostenen | 0-slagen, HP-kosten, vloekvlakken | hoge piekwaarden en maxima |
| Rouwkroon / Bloedcontract | lage HP / HP per slag | schade en snelheid |
| Vervloekte Schrijn (EXP) | een vloek (modifier) | 3 scherven |
| Vervloekte items (EXP) | een nadeel | een sterk effect |
| Asniveaus en modifiers (EXP) | moeilijkheid | meer Sintels en ontgrendelingen |

---

## 9. Einde van een run

### 9.1 Afrekening (het enige dat de run verlaat)
Sintels en Relikwiescherven volgens BALANCING §9.2 · statistieken · prestaties · Codex-ontdekkingen ·
ontgrendelingen. **Niets anders** (geen goud, items of stenen).

### 9.2 Game Over en Runoverzicht
Toont: doodsoorzaak (laatste slag-trace), build (stenen met gravures, relics, gear, zegeningen, gezel),
de "slag van de run" (hoogste schade, met trace), beste rite, verdiende meta-valuta, nieuwe
ontgrendelingen en prestaties.

### 9.3 Runscore (meting, geen valuta)
`score = verdiepingen × 100 + kills × 10 + bakens × 25 + baas × 1000 + ⌊resterende HP% × 2⌋ +
hoogste slag ÷ 10` (afgerond). × (1 + 0,1 × Asniveau). Dagelijkse seed: een aparte lokale lijst.

### 9.4 Statistieken
Runs (totaal, gewonnen, per Stage en Asniveau) · hoogste score · beste run · totale speeltijd ·
hoogste slag · aantal keer per Slagrite · meest gebruikte stenen (per steen-ID, rondes in de Slagrij) ·
meest succesvolle stenen, relics en archetypen (winstkans per tag-dominant build) · verslagen bazen ·
dubbels gegooid · goud verdiend en uitgegeven · gravures · Gokkerskrocht-resultaten.

---

## 10. Resource-register (D37: geen andere valuta)

| Resource | Soort | Scope | Functie | Bronnen | Putten | Grens | Invloed op progressie |
|---|---|---|---|---|---|---|---|
| **HP** | run | CORE | overleven; inzet bij risico | Poort, drankjes, sustain | schade, risico | max HP | verlies = einde van de run |
| **Goud** | run-valuta | CORE [H] | kopen en bewerken | gevechten, bakens, events, triggers | Smous, Nachtmarkt, gravure, Gokkerskrocht, events | triggerbudget 60 per verdieping; inflatie | build-opbouw in de run |
| **Drankjesladingen** | verbruik | CORE [H] | noodheal in een gevecht | Poort (+1), Fortuinrad, events, Smous | gebruik | capaciteit 2–4 | overleven bij bazen |
| **Graveertekens** | verbruik | CORE (D23) | gratis gravure buiten gevechten | Pelgrimszolen, Zingende Put, Poortzegen, Snoeien | gravure | max 3 | dobbelsteenverbetering |
| **Bakens** | bordobject | CORE [H] (huizen) | goud bij passeren + score | Bouwveld | — | max 10 (D30) | economie |
| **Asgloed** | run | EXP (D31) | worpcontrole (rerolls) | Stille Weg, Slangenogen, relics, Asbeker | rerolls | max 2 (basis) – 4 | consistentie |
| **Wegrite-ladingen** | run | EXP | voorbereiding op het volgende gevecht | bewegingspatronen | het volgende gevecht | max 3 (6 met een relic); vervallen na 1 gevecht | gevechtsvoorbereiding |
| **Sintels** | meta-valuta | CORE [H] ("points") | permanente groei | afrekening | Training, Erfstenen, gezellen, startopties | — (getrapte kosten) | langetermijnkracht |
| **Relikwiescherven** | meta-valuta | CORE [H] | relics | afrekening (schaduwen, bazen) | Taxateur | — | relic-collectie |
| Runscore | meting | CORE | statistiek | — | — | — | — |

**Scheidingsregels:** (1) Een run-resource gaat nooit naar het profiel; alleen de afrekening.
(2) Meta-items (relics, Erfstenen, training, gezelniveau) worden bij de runstart **bevroren** in
`metaSnapshot`. (2b) Relics komen **uitsluitend** uit meta-progressie: geen drop, vakje, event, winkel of
beloning in een run geeft een relic (D39). Scherven die je in een run verdient, worden pas bij de
afrekening uitbetaald. (3) Er is geen omzetting tussen goud en meta-valuta. (4) Elke trigger die een resource
genereert, heeft een budget (BALANCING §12).

---

## 11. Meta-progressie

| Systeem | Scope | Herkomst | Kern | Details |
|---|---|---|---|---|
| **Training** | CORE | [H] | 5 stats × 20 niveaus, Sintels, plafonds | BALANCING §9 |
| **Smidse → Erfstenen** | CORE | [X] (D13) | 3 Erfsteen-slots; een type kiezen uit de ontgrendelde pool; tot +2 gravures per steen | CATALOG §13 |
| **Taxateur → Relics** | CORE | [H] | kies 1 uit 3 uit de ontgrendelde pool; ☆1–3 | CATALOG §9 |
| **Gezellen** | CORE | [H] | ontgrendelen; niveau 1–10 | CATALOG §10 |
| **Ontgrendelingen** | CORE+EXP | [H?]/[X] | Stages, content-pools, startopties | CATALOG §14 |
| **Startopties** | EXP | [X] | kies 1 bij de start | CATALOG §15 |
| **Asniveaus** | EXP | [X] | per Stage 0–10 | BALANCING §14 |
| **Prestaties** | EXP | [X] | 30; ontgrendelen content (D27) | CATALOG §16 |
| **Codex** | EXP | [X] | ontdekte content + lore | CATALOG §17 |
| **Dagelijkse seed** | EXP | [X] | D34 | CATALOG §18 |
| **Zuivere Run** | CORE | [X] | Training uit (relics, Erfstenen en gezellen blijven; Asniveau 10: ook de Erfsteen-gravures uit) | — |

---

## 12. Expanded-systemen (overzicht)
| Flag | Systeem | Bouwfase | Afhankelijk van |
|---|---|---|---|
| `pathDice` | X1 Padstenen | 8 | Dice (3), Board (5) |
| `emberRerolls` | X2 Asgloed | 8 | RollPipeline (3), beslispunten (4) |
| `wayRites` | X3 Wegrites | 8 | ComboDetector (3) |
| `omenDie` | X4 Voortekensteen | 8 | X1, X3 |
| `elements` | X5 Elementen | 8 | statussysteem (4) |
| `extraContent` | X6 dobbelstenen, zegeningen, gear, events, vijanden, gezellen | 8 | Content (2), EffectResolver (4) |
| `resonance` | X7 relic-resonantie | 8 | relics (6) |
| `ascension` + `challenges` | X8 Asniveaus, elites, baasvarianten, modifiers, Stage 4 | 8–9 | Run (5) |
| `longTerm` | X9 prestaties, codex, startopties, dagelijkse seed | 9 | Progression (7) |
| `diceControl` | Kompas, Windroos, Oog van de Leegte | 8 | X1 |
| `upgrades` | Tekens | 8 | Smeltkroes (5) |

## 13. Experimenteel [E] (alleen profiel `lab`)
| # | Systeem | Evaluatiecriterium om naar EXPANSION te gaan |
|---|---|---|
| E1 | Rituele Slag (handmatig vasthouden en rerollen in gevechten) | speeltest: meer plezier zonder dat de runduur > 50 min wordt |
| E2 | Routekeuze op het bord | strategische winst zonder dat de Heroll-ring verdwijnt |
| E3 | Vakjes kopen (bezit) | eerst verificatie van het Heroll-gedrag [H?] |
| E4 | Echte 3D-dobbelstenen | 120 fps en leesbaarheid |
| E5 | Endless-modus | geen balansbreuk in de simulator |
| E6 | "Lucky Shot"-hoek | eerst verificatie van het Heroll-gedrag |
| E7 | Permanente meta-uitrusting | alleen als het niet overlapt met training |
| E8 | Klassiek tijd-auto-gevecht (v0.2) | alleen ter vergelijking; komt niet in de release |

---

## 14. Wereld en toon
Stages: *De Grafvelden* · *Het Verdronken Klooster* · *De Sterkrater* · (EXP) *De Asroos-tuin*.
Lore in korte flavor-teksten (1–2 zinnen) en in de Codex (CATALOG §17); de lore onderbreekt de gameplay
nooit. Toon: melancholisch, mysterieus, af en toe droog-humoristisch. Alle namen, teksten, personages,
vijanden, bazen en art zijn origineel; alleen mechanieken zijn inspiratie.

## 15. Schermen en UX
| # | Scherm | Scope |
|---|---|---|
| 1 | Hoofdmenu (Doorgaan, Nieuwe Run, Dagelijkse Seed, Archief, Codex, Statistieken, Instellingen, Afsluiten) | CORE / EXP |
| 2 | Nieuwe Run (Stage, gezel, Asniveau, startoptie, Zuivere Run, relic-loadout) | CORE / EXP |
| 3 | Run hervatten | CORE |
| 4 | Bord + HUD (Padstenen, HP, goud, drankjes, Graveertekens, Asgloed, verdieping, slots) | CORE |
| 5 | Gevecht (beide worpen, rite-label, slag-trace, gevechtslog, beslispunten, snelheid) | CORE |
| 6 | Keuzescherm (zegen, drop, event, Teken) | CORE |
| 7 | Winkel / Nachtmarkt (incl. gravure-dienst) | CORE |
| 8 | **Slagrij-editor** (rij, reserve, Padslots, vlakken, Graveertekens, Smeltkroes-acties) | CORE |
| 9 | Archief (Training, Smidse, Taxateur, Gezellen, Startopties) | CORE / EXP |
| 10 | Collecties: Dobbelstenen, Relics (Codex) | CORE |
| 11 | Codex: lore, vijanden, prestaties | EXP |
| 12 | Statistieken | CORE |
| 13 | Instellingen (taal EN/NL, audio, animaties, snelheid, beslisdrempel, reduce motion) | CORE |
| 14 | Game Over · Runoverzicht | CORE |
Sneltoetsen: Spatie (gooien/doorgaan/pauze) · `Q` (drankje) · `R` (EXP: Asgloed) · `F` (snelheid) ·
`D` (Slagrij-editor) · 1/2/3 (keuze) · Esc (pauzemenu) · ⌘N · ⌘,.
**Regel:** een knop is alleen actief als de bijbehorende actie in `legalActions()` staat (TECH §5.1).

## 16. Audio en presentatie
Dark-fantasy met **gloeiende dobbelstenen als visueel middelpunt** (een gloed per zeldzaamheid en
speciaal vlak). Donkere steen, kaarslicht, asdeeltjes, accenten in goud, paars, karmijn en blauw,
elegante typografie; helderheid gaat vóór effecten. Geluiden zijn gekoppeld aan events (rite-toonhoogte
stijgt met de rang). Origineel of CC0 (`CREDITS.md`). Instellingen om audio en animaties uit te zetten of
te verminderen.

## 17. Woordenlijst
| Term | Betekenis |
|---|---|
| Verdieping | één ronde over het bord |
| Gevechtsronde | één cyclus van worp en slagen |
| Slag | één aanval met de waarde van één Slagsteen |
| Echo | extra slag uit ATK Speed (hoogste steen; geen worp) |
| Counter | tegenslag met de laagste steen (geen worp) |
| Natuurlijk maximum | het hoogste vlak van een steen na gravure, echt gegooid |
| Scorende stenen | de stenen die de gekozen Slagrite vormen |
| Beslispunt | een pauzemoment in een automatisch gevecht |
| Run-blijvend | geldt tot het einde van de run |
| Permanent | meta; blijft tussen runs |
| Profiel | Ruleset-bundel `core` / `expanded` / `lab` |
| Budget | maximum aantal keer dat een trigger per scope mag afgaan |

## 18. Beslissingen
Alle besluiten, aannames en open punten: [DECISION_LOG](DECISION_LOG.md). Belangrijkste:
D10/D18 Dobbelslag · D11 rites · D12 Slagrij · D16 Expanded als productvisie · D19 Slagrij-groei ·
D22 dobbelsteenidentiteit · D31 Asgloed · D39 relics alleen meta · D40 klassieke modus buiten de eerste release · O-3 sudden death (open, SIM-04).

---

## 19. Bronnen
- [Heroll : Dice Roguelike — App Store](https://apps.apple.com/us/app/heroll-dice-roguelike/id6737821799)
- [Heroll : Dice Roguelike — Google Play](https://play.google.com/store/apps/details?id=com.percent.aos.rollinghero&hl=en)
- [Heroll: IF — Steam](https://store.steampowered.com/app/4838670/Heroll_IF/) · [Steam Community](https://steamcommunity.com/app/4838670)
- [Heroll Wiki — Tiles](https://heroll.fandom.com/wiki/Tiles) · [Relics](https://heroll.fandom.com/wiki/Relics) · [Equipment](https://heroll.fandom.com/wiki/Equipment)
- [MrGuider — Heroll battle guide](https://www.mrguider.org/guide/heroll-roguelike-rpg-battle-guide-and-tips/) · [MrGuider — pets guide](https://www.mrguider.org/guide/heroll-pets-guide-and-tips-for-beginners/)
- [MiniReview](https://minireview.io/role-playing/heroll-roguelike-rpg) · [TapTap reviews](https://www.taptap.io/app/33808346/review)
- [iofreeonline — Heroll info](https://www.iofreeonline.com/IOS/game/Heroll-Dice-Roguelike.html) · [APKMody (minder betrouwbaar)](https://apkmody.com/games/heroll-dice-roguelike)
- [YouTube — Heroll: IF](https://www.youtube.com/watch?v=nvF4IkUKROs) · [YouTube — "Monopoly with combat"](https://www.youtube.com/watch?v=USighIFbCvE)
