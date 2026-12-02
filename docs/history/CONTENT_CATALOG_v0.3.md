# CINDERDICE — Content Catalog

Versie **0.3** (na CONTENT_AUDIT 1.0). Alle content is declaratief (`CinderCore/Content/Packs/`).
Alle getallen zijn **aannames** (zie BALANCING); geen enkele waarde is al door tests gevalideerd.

**Herkomst:** [H] Heroll-concept, geverifieerd · [H?] Heroll, gerapporteerd · [A] eigen invulling van een
Heroll-systeem · [X] Cinderdice-uitbreiding · [E] experimenteel.
**Pack:** `core` · `exp` · `lab` (experimenteel). **Δ:** ↑ naar CORE · ↓ naar EXP/LAB · ⟲ teruggezet uit
v0.1 · ✎ inhoud gewijzigd na de audit (ID ongewijzigd) · ✚ nieuw.

---

## 0. Schema en ID-policy

### 0.1 Definitieschema
```jsonc
{
  "id": "die.crown",                  // verplicht · uniek · stabiel
  "pack": "core",                     // verplicht
  "kind": "die",                      // verplicht: stage|tile|enemy|boss|trait|die|face|combo|rite|blessing|gear|gearBase|relic|pet|event|upgrade|metaNode|ascension|modifier
  "origin": "X",                      // verplicht: H | H? | A | X | E
  "name": "loc:die.crown.name",       // verplicht
  "description": "loc:die.crown.desc",// verplicht; placeholders {x} gevuld uit "balance"
  "flavor": "loc:die.crown.flavor",   // optioneel
  "rarity": "rare",                   // verplicht voor items: common|uncommon|rare|legendary|mythic
  "tags": ["mult","combo"],           // verplicht (mag leeg zijn bij tiles en stages)
  "requires": [],                     // feature-flags, bijv. ["x2"]; validator weigert onvervulde afhankelijkheden
  "effects": [ { "trigger": "...", "condition": {...}, "effect": {...},
                 "budget": "perRound", "stacking": "additive", "fallback": {...} } ],
  "balance": { /* alle getallen die de effects of description gebruiken */ "weight": 1.0, "price": 120 },
  "unlock": { "type": "default" },    // default | winStage | reachFloor | milestone | ascension | discover
  // kind-specifiek: "faces", "contexts", "rerollable", "slotCost" (dobbelstenen), "dice" (vijanden) …
}
```
**Validatieregels (ContentValidator):** alle verplichte velden aanwezig · elk `{x}` in de beschrijving
bestaat in `balance` · elke trigger, conditie en elk effect is bekend · elke `requires` verwijst naar een
bestaande flag · een effect met `requires` heeft een `fallback` of het item zelf heeft dezelfde `requires` ·
`contexts` passen bij de gebruikte triggers · geen duplicaat-ID's over alle packs · gelokaliseerde sleutels
bestaan in alle talen.

### 0.2 ID-policy
1. Formaat: `<kind>.<snake_name>` (subnamespaces toegestaan: `gear.weapon.dagger`).
2. ID's zijn **Engels**, los van de weergavenaam. Een hernoemde weergavenaam verandert het ID **niet**.
3. Een ID wordt **nooit hergebruikt**. Verwijderde content komt in `deprecated.json` met een fallback-ID
   (voor oude saves).
4. ID's veranderen niet bij een verschuiving tussen packs (core ↔ exp).

---

## 1. Stages

| ID | Naam | Pack | Herkomst | Vijandpool | Baas (CORE) | Baasvariant (EXP) | Unlock |
|---|---|---|---|---|---|---|---|
| stage.gravefields | De Grafvelden | core | [H?]/[A] | ash_wraith, grave_crawler, mourning_wolf, chain_knight | boss.pale_toll | boss.sixless_king | default |
| stage.drowned_abbey | Het Verdronken Klooster | core | [H?]/[A] | lanternless_monk, weir_ghost, bell_ringer, mirror_serpent | boss.mother_of_chains | boss.countess_mirrorsea | winStage(gravefields) |
| stage.star_crater | De Sterkrater | core | [H?]/[A] | cinder_witch, crater_colossus, sky_moth, extinguished_knight | boss.extinguished_star | boss.the_unrolled | winStage(drowned_abbey) |
| stage.ashrose_garden | De Asroos-tuin | exp | [X] | 4 nieuwe (Fase 8) | Fase 8 | — | ascension(3) |

---

## 2. Vakjes

| ID | Naam | Pack | Herkomst | Plaats | Effect (exact) | Balans |
|---|---|---|---|---|---|---|
| tile.gate | De Poort | core | [H] | hoek 0 | Passeren: verdieping +1, +1 drankjeslading, heal 10% max HP. Landen: idem + 15 goud. | heal 10%, goud 15 |
| tile.builder_field | Het Bouwveld | core | [H] | hoek 6 | Landen: gooi 2 Padstenen (aparte worp, geen `onMovementRoll`); plaats ⌊som/2⌋ bakens op de volgende zijde (max 5, één per vakje). | ÷2, max 5 |
| tile.night_market | De Nachtmarkt | core | [H] | hoek 12 | Winkel: alleen ongewoon+, prijzen ×1,5, **geen reroll**. | ×1,5 |
| tile.gamblers_crypt | Gokkerskrocht | core | [H] regel / [X] dobbelstenen | hoek 18 | Eenentwintig: inzet 0/20/40 goud. Elke "trek" gooit een willekeurige dobbelsteen uit je Slagrij (vlakwaarden tellen, 0 telt als 0). Stop wanneer je wilt. >21 = bust. De geest trekt d6's tot ≥17. Winst = inzet ×2 + een kleine beloning; precies 21 = ×3. | geest ≥17 |
| tile.blood_path | Bloedpad | core | [H] | zijde | Gevecht met een normale vijand uit de Stage-pool. | — |
| tile.omen | Voorteken | core | [H] type | zijde | Een willekeurig goed event (§7). | — |
| tile.doom | Onheil | core | [H] type | zijde | Een willekeurig slecht event (§7). | — |
| tile.blessing_shrine | Zegenschrijn | core | [H] | zijde | Kies 1 uit `blessingChoiceCount` (standaard 3) zegeningen. | 3 |
| tile.quiet_road | Stille Weg | core | [H] | zijde | Niets. *(X2: +1 Asgloed.)* | — |
| tile.fortune_wheel | Fortuinrad | core | [H] | zijde | Gooi 1 standaard d6: 1 = 10 goud · 2 = drankjeslading · 3 = gewone gear · 4 = zegen (1 uit 2) · 5 = 30 goud · 6 = ongewone dobbelsteen of gear. | tabel |
| tile.boss_shadow | Asvorst-schaduw | core | [H] type / [A] | zijde, vanaf verdieping 5 | Gevecht tegen een *Schaduwwacht* (Stage-vijand +50% stats, 3 dobbelstenen). Winst: de schaduw verdwijnt, +1 relikwiescherf. Een onverslagen schaduw: baas +5% HP/ATK (max 5). | +50%, max 5 |
| tile.shop | Smous | core | [H] | zijde (vast) | Elke 3e verdieping actief; anders Stille Weg. Aanbod in BALANCING §8. Reroll: 10 goud (+5 per keer). | — |
| tile.duel_ring | Duelkring | core | [H?] | zijde | Een duel tegen een kampioen (Stage-vijand +25%, geen drankjes). Winreeks 1/2/3+ → beloning: ongewoon / zeldzaam / zeldzame dobbelsteen. Verlies = reeks 0 (het gevecht kost alleen HP, je gaat niet dood: het duel stopt op 1 HP). | +25% |
| tile.crucible | Smeltkroes | core ↑ | [X] | zijde | Kies 1: **Gravure** (een vlak +1, gratis) · **Herschikken** (twee vlakken van één dobbelsteen wisselen) · **Smelten** (een dobbelsteen uit de rij of reserve vernietigen → 20 goud). | 1× per bezoek |
| tile.elite_camp | Elitekamp | exp | [X] | zijde | Elite (+affix). Gegarandeerd: zeldzame gear of dobbelsteen. | — |
| tile.cursed_shrine | Vervloekte Schrijn | exp | [X] | zijde | Neem een vloek (`modifier.*`) voor een zeldzame relic-scherfbundel (3), of loop door. | — |
| tile.wandering_trader | Zwervende Handelaar | exp | [X] | zijde | Ruil 1 item (dobbelsteen of gear) voor 1 uit 3 items van gelijke zeldzaamheid. | — |
| tile.rite_stone | Ritesteen | exp | [X] | zijde | Wegrite-ladingen van de volgende worp tellen dubbel. Vereist X3. | requires x3 |
| tile.gamblers_alcove | Gokkersnis | exp | [X] | zijde | Gokkerskrocht-variant als zijvakje. | — |

---

## 3. Vijanden

**Formaat:** basiswaarden op verdieping 1 van Stage 1. De schaal staat in BALANCING §5.
Dobbelstenen: `d6` = 1–6; andere sets staan expliciet vermeld.

| ID | Naam | Pack | HP | ATK | Def | Eva | Speed | Dobbelstenen | Eigenschap (trait-ID) |
|---|---|---|---|---|---|---|---|---|---|
| enemy.ash_wraith | Asgeest | core | 38 | 5 | 0 | 20% | 1,2 | d6, d6 | — (ontwijkend) |
| enemy.grave_crawler | Grafkruiper | core | 50 | 5 | 1 | 0% | 1,0 | d6, d6 | trait.leech (Lifesteal 15%) |
| enemy.mourning_wolf | Rouwwolf | core | 42 | 6 | 0 | 5% | 1,3 | d6, d6 | trait.savage (natuurlijke crit op 5–6) |
| enemy.chain_knight | Ketenknecht | core | 65 | 5 | 4 | 0% | 0,8 | [2,3,3,4,4,5]×2 | trait.armored (Def; straft lage vlakken af) |
| enemy.lanternless_monk | Lantaarnloze Monnik | core | 55 | 5 | 1 | 0% | 1,0 | d6, d6 | trait.regenerate (Regen 4/ronde) |
| enemy.weir_ghost | Wiergeest | core | 44 | 5 | 0 | 10% | 1,2 | d6, d6 | trait.chill (bij een treffer: jouw volgende ronde ATK Speed −0,2) |
| enemy.bell_ringer | Klokkenluider | core | 60 | 6 | 1 | 0% | 0,8 | [1,1,2,2,6,6]×2 | trait.toll (elke 3e ronde alle slagen ×2; getelegrafeerd) ✎ |
| enemy.mirror_serpent | Spiegelslang | core | 48 | 5 | 1 | 5% | 1,0 | d6, d6 | trait.riposte (Counter 25%) |
| enemy.cinder_witch | Sintelheks | core | 46 | 6 | 0 | 5% | 1,0 | d6, d6 | trait.scorch (elke slag laat 2 schade per ronde na, 2 rondes) |
| enemy.crater_colossus | Kraterkolos | core | 110 | 7 | 3 | 0% | 0,6 | [3,4,5,6,7,8] | — (één zware dobbelsteen) |
| enemy.sky_moth | Hemelvlinder | core | 30 | 4 | 0 | 30% | 1,6 | d6, d6, d6 | — |
| enemy.extinguished_knight | Gedoofde Ridder | core | 70 | 6 | 2 | 0% | 1,0 | d6, d6 | trait.potion_leech (jouw drankje → hij heelt 10% max HP) ✎ |
| enemy.shadow_warden | Schaduwwacht | core | ×1,5 | ×1,5 | +1 | — | — | 3× Stage-d6 | — (asvorst-schaduw) |
| enemy.exp_* (8) | Fase 8 | exp | — | — | — | — | — | — | — |

**Elite-affixen (exp):** trait.affix_armored (+3 Def), trait.affix_possessed (+1 dobbelsteen),
trait.affix_frenzied (+0,4 Speed), trait.affix_cursed (jouw 6-en tellen als 5).

---

## 4. Bazen

| ID | Naam | Pack | Stage | Dobbelstenen | Fase 1 | Fase 2 (≤ 50% HP) | Vraagt om |
|---|---|---|---|---|---|---|---|
| boss.pale_toll | De Bleke Tollenaar | core | 1 | d6 ×3 | Drankjes helen 50% minder ✎ | Speed +0,5 | burst of tank; sparen met drankjes |
| boss.mother_of_chains | Moeder der Ketenen | core | 2 | [2–7] ×3 | Def 6 | **Ketent**: je hoogste dobbelsteen telt elke ronde als 1 ✎ | breedte (veel middelhoge dobbelstenen, straten) |
| boss.extinguished_star | De Gedoofde Ster | core | 3 | d6 ×4 | Regen 3% max HP/ronde | Elke 3e ronde: schild 10% max HP ✎ | sustained schade, lifesteal, combinaties |
| boss.sixless_king | De Zesloze Koning | exp | 1 | d6 ×3 | Jouw 6-en tellen als 0 (ook voor rites en triggers) | + Speed +0,3 | lage en middelhoge dobbelstenen, paren |
| boss.countess_mirrorsea | Gravin Spiegelzee | exp | 2 | d6 ×3 | Kopieert jouw hoogste stat (excl. HP) | Een herhaalde Slagrite doet halve schade | variatie in combinaties |
| boss.the_unrolled | Het Ongerolde | exp | 3 | d6 ×4 | Verbiedt elke fase 1 Slagrite (doet ×1) | Verbiedt 2 Slagrites | flexibele build, wildcards |

Basis: `HP = gem. vijandHP(N, s) × 6` · `ATK × 1,2` · schaduwbonus max +25% (BALANCING §6; ✎ verlaagd van ×8/×1,6 na rekencontrole).
Bazen zijn **immuun** voor het verwijderen van dobbelstenen (wel −1 op hun vlakwaarden, min 1).

---

## 5. Dobbelstenen en vlakken

### 5.1 Speciale vlakken (`face.*`)
| ID | Symbool | Pack | Effect bij gooien (Slag-context) |
|---|---|---|---|
| face.plain | — | core | alleen de waarde |
| face.shield | 🛡 | core | slag + schild = waarde × 2 (vervalt aan het einde van de ronde) |
| face.crown | 👑 | core | slag + **+0,5 rite-mult** voor alle scorende dobbelstenen deze ronde (additief) |
| face.wild | ★ | exp | waarde wordt door de engine gekozen (DR-03) |
| face.fire | 🔥 | exp (X5) | slag + Brand 2 rondes |
| face.frost | ❄ | exp (X5) | slag + Bevroren: de vijand verliest volgende ronde zijn hoogste dobbelsteen (bazen: −1 waarde) |
| face.storm | ⚡ | exp (X5) | slag + overkill-schade ketent naar het volgende gevecht (max 50% max HP van de doelvijand) |
| face.curse | ☠ | exp | slag + jij verliest 5% max HP |
| face.rite | ✦ | exp (X3) | +1 Wegrite-lading |

### 5.2 Dobbelstenen
Context: **Pad** = bewegingsslot · **Slag** = gevechtsslot · **beide**. Slotkosten: 1, tenzij anders vermeld.

| ID | Naam | Pack | Δ | Zeldzaamheid | Context | Vlakken | Effect | Tags | Prijs | Unlock |
|---|---|---|---|---|---|---|---|---|---|---|
| die.bone | Benen Steen | core | | common | beide | 1,2,3,4,5,6 | standaard | — | 25 | default |
| die.iron | IJzeren Steen | core | ✎ | common | Slag | 2,2,3,4,5,5 | stabiel; geen natuurlijke crit (max = 5) | control | 40 | default |
| die.broken | Gebroken Steen | core | | common | beide | 0,0,1,6,6,6 | gok; een 0-slag doet geen schade | risk | 30 | default |
| die.blood | Bloedsteen | core | ✎ | uncommon | beide | Slag: 3,4,5,6,7,8 · Pad: 1–6 +1 | Slag: kost 2% max HP per worp (kan niet onder 1 HP brengen). Pad (X1): +1 stap | risk | 70 | default |
| die.gold | Gouden Steen | core | ✎ | uncommon | beide | 1,2,3,4,5,6 | Slag: slagen ×0,75; bij een kill +goud = laatste waarde × 3 (1× per gevecht). Pad (X1): +1 goud per pip | gold | 60 | reachFloor(5) |
| die.blessed | Gezegende Steen | core | ⟲ | uncommon | Slag | 1🛡,2🛡,3🛡,4,5,6 | schildvlakken (face.shield) | defense | 65 | default |
| die.crown | Kroonsteen | core | ⟲ | rare | Slag | 1,2,3,4,5,6👑 | kroonvlak (face.crown); meerdere kronen stapelen additief | mult, combo | 120 | winStage(gravefields) |
| die.mirror | Spiegelsteen | core | ✎ | rare | Slag | — (kopie) | waarde = hoogste *basiswaarde* van de andere Slagstenen (stap 3 in de pipeline); kopieert geen speciale vlakken | combo, double | 110 | default |
| die.twin | Tweelingstenen | exp | ⟲ | rare | Slag | 1–6 (gedeeld) | één object, slotkosten 2: twee slagen met dezelfde waarde; telt altijd als minimaal een Paar | combo | 130 | milestone |
| die.ember | Sintelsteen | exp | | uncommon | Slag | 1,2,3,4,5,6🔥 | vuurvlak | fire | 70 | default (X5) |
| die.frost | Vorststeen | exp | | uncommon | Slag | 1❄,2,3,4,5,6 | vorstvlak | ice | 70 | default (X5) |
| die.storm | Stormsteen | exp | | rare | Slag | 1,2,3,4,5⚡,6 | stormvlak | lightning | 110 | default (X5) |
| die.cursed | Vervloekte Steen | exp | ✎ | rare | beide | 1☠,1☠,1☠,6,6,6 | 1 = vloekvlak; 6 = (X3) +1 Wegrite-lading, anders slag ×1,5. **Niet opnieuw te gooien** | risk, rite | 90 | milestone |
| die.star | Sterrensteen | exp | | rare | Slag | 1,2,3,4,5,★ | wildcard | control, combo | 140 | milestone |
| die.soul | Zielensteen | exp | ✎ | mythic | Slag | 1–6 (+n) | +1 op alle vlakken per elite- of baas-kill terwijl hij in de rij staat (max +2) | scaling | — (alleen als drop) | ascension(2) |
| die.pilgrim | Pelgrimssteen | exp | | common | Pad | 1,1,2,2,3,3 | korte, precieze stappen | movement | 30 | default (X1) |
| die.windrunner | Windloper | exp | | uncommon | Pad | 4,4,5,5,6,6 | snel; vaker de Poort passeren | movement, lap | 60 | default (X1) |
| die.omen | Voortekensteen | exp | | rare | Pad (3e) | 1–6 | telt **niet** voor de beweging; alleen voor Wegrites en triggers (X4) | rite | 100 | milestone |

### 5.3 Regelkaart per dobbelsteen (Audit DR-01)

**Algemene regels (gelden tenzij hieronder anders vermeld):**
- **Wanneer gegooid:** Padstenen bij `rollMovement` (2 tegelijk). Slagstenen aan het begin van **elke
  gevechtsronde**, allemaal tegelijk, voor de vijand. Bij Gokkerskrocht één willekeurige Slagsteen per trek.
- **Waarde:** een uniform willekeurig vlak (`movement`- of `combat`-RNG-stream) → de pipeline
  (GAME_DESIGN §4.4).
- **Vasthouden:** CORE nee (alles automatisch). E1 (Rituele Slag): ja, Slagstenen.
- **Opnieuw gooien:** CORE nee. X2: Padstenen (1 Asgloed per steen) en Slagstenen (1 Asgloed per steen,
  max 1× per ronde). `rerollable: false` blokkeert dit.
- **Opslag:** `DieInstance { iid, defID, faceOverrides[6], engravings, counters{}, lastValue?, slot }`
  (TECH §6.1).

| ID | Gegooid | Waarde bepaald door | Vast-houden (E1) | Reroll (X2) | Triggers die hij activeert | Interacties | Save-extra |
|---|---|---|---|---|---|---|---|
| die.bone | std. | vlak | ja | ja | onFaceRolled, onNaturalMax (6) | — | — |
| die.iron | std. | vlak | ja | ja | onFaceRolled; **nooit** onNaturalMax (geen 6) | wordt gekopieerd door Spiegel | — |
| die.broken | std. | vlak | ja | ja | onFaceRolled(0) telt als "zero"; onNaturalMax (6) | 0 kan geen combinaties vormen, behalve met andere 0-en (paar nullen = Paar, 0 schade × mult = 0) | — |
| die.blood | std. | vlak | ja | ja (elke reroll kost opnieuw 2% HP) | onFaceRolled, onNaturalMax (8), onSelfDamage | Rouwkroon (lage HP) | — |
| die.gold | std. | vlak | ja | ja | onFaceRolled, onKill → goud | goud-budget 60 per verdieping (OP-04) | counters.goldPaidThisCombat |
| die.blessed | std. | vlak | ja | ja | onFaceRolled, onShieldGained | schild stapelt met andere schildvlakken | — |
| die.crown | std. | vlak | ja | ja | onFaceRolled, onNaturalMax (6👑), onCrown | kroon-mult telt alleen als er een Slagrite ≥ Paar is | — |
| die.mirror | std. (waarde in stap 3) | max(basiswaarden van andere Slagstenen, na gravure, vóór de vijand-modifiers); alleen spiegels → gooi als d6 | ja (houdt zijn kopie vast) | ja | onFaceRolled (de gekopieerde waarde), **geen** onNaturalMax | meerdere spiegels kopiëren dezelfde waarde; kopieert niet van Tweelingstenen | — |
| die.twin | std. (1 worp → 2 slagen) | 1 vlak, 2 waarden | ja (samen) | ja (samen, 1 Asgloed) | onFaceRolled ×2 | telt in de combinatiedetectie als 2 dobbelstenen | — |
| die.ember · die.frost · die.storm | std. | vlak | ja | ja | onFaceRolled, onElementApplied | elementen stapelen per soort (BALANCING §7) | — |
| die.cursed | std. | vlak | ja | **nee** | onFaceRolled, onSelfDamage, onRiteCharge | — | — |
| die.star | std. | ★ → engine kiest de waarde 1–6 die de rondeschade maximaliseert (gelijk → laagste) | ja | ja | onFaceRolled (gekozen waarde); geen onNaturalMax | max 2 wildcards evalueerbaar; een 3e ★ telt als 3 | — |
| die.soul | std. | vlak + counters.soul | ja | ja | onFaceRolled, onNaturalMax (6+n) | — | counters.soul (0–2) |
| die.pilgrim · die.windrunner | `rollMovement` | vlak | n.v.t. | ja | onMovementRoll, onDouble | dubbel-triggers gelden normaal | — |
| die.omen | `rollMovement` (3e) | vlak | n.v.t. | ja | onMovementRoll (alleen rite-detectie) | telt niet voor de som | — |

---

## 6. Combinaties (rites)

### 6.1 Slagrites (CORE ↑, Slag-context) [X]
Herkend op de definitieve waarden (na stap 5 van de pipeline). Alleen de **beste** rite geldt (maximale
rondeschade; gelijk → hogere rang). De multiplier geldt **alleen voor de scorende dobbelstenen**.

| ID | Naam | Voorwaarde | Min. slots | Mult | Rang |
|---|---|---|---|---|---|
| combo.loose | Losse Slag | geen | 1 | ×1,0 | 0 |
| combo.pair | Paar | 2 gelijk | 2 | ×1,3 | 1 |
| combo.small_straight | Kleine Straat | 3 opeenvolgend | 3 | ×1,5 | 2 |
| combo.two_pair | Twee Paar | 2 × 2 gelijk | 4 | ×1,5 | 3 |
| combo.triple | Drieling | 3 gelijk | 3 | ×1,8 | 4 |
| combo.large_straight | Grote Straat | 4 opeenvolgend | 4 | ×2,0 | 5 |
| combo.full_house | Vol Huis | 3 + 2 gelijk | 5 | ×2,2 | 6 |
| combo.four | Viering | 4 gelijk | 4 | ×2,6 | 7 |
| combo.crown_straight | Kroonstraat | 5 opeenvolgend | 5 | ×2,8 | 8 |
| combo.five | Vijfling | 5 gelijk | 5 | ×3,5 | 9 |
| combo.ashflood | Asvloed | 6 gelijk | 6 (EXP) | ×4,5 | 10 |
| combo.even_row | Even Rij | alle ≥ 4 dobbelstenen even (0 telt als even) | 4 | ×1,6 | 3 | *exp ⟲* |
| combo.odd_row | Oneven Rij | alle ≥ 4 dobbelstenen oneven | 4 | ×1,6 | 3 | *exp ⟲* |

0-waarden: tellen mee voor gelijken en straten (0-1-2 is een straat). Een straat telt niet rond (6-0 is
geen opvolging).

### 6.2 Wegrites (EXP, X3) [X]: Pad-context, 2 (of 3) Padstenen
| ID | Naam | Voorwaarde | Lading (voor het volgende gevecht) |
|---|---|---|---|
| rite.double | Dubbel | 2 gelijk | +10% ATK |
| rite.snake_eyes | Slangenogen | 1-1 | +1 Asgloed (requires x2; fallback: +10% Evasion) |
| rite.double_six | Dubbel Zes | 6-6 | +20% Crit DMG |
| rite.holy_seven | Heilige Zeven | som 7 | +3 Def |
| rite.ascent | Opgang | opeenvolgend | +0,15 Speed |
| rite.even_path | Even Pad | beide even | +3% Lifesteal |
| rite.odd_path | Oneven Pad | beide oneven | +6% Counter |
| rite.high_throw | Hoge Worp | som ≥ 10 | +5% Crit Rate |
| rite.low_throw | Lage Worp | som ≤ 4 | +3 Regen |
| rite.triple | Drieling (X4) | 3 gelijk | +30% ATK |
| rite.straight | Straat (X4) | 3 opeenvolgend | +0,3 Speed |
Max 3 ladingen; ze vervallen na het eerstvolgende gevecht. Bij meerdere rites geldt de rite met de
hoogste rang.

---

## 7. Zegeningen (run-gebonden) [H] systeem · [A]/[X] inhoud

| ID | Naam | Pack | Δ | Zeldzaamheid | Effect | Tags | Budget |
|---|---|---|---|---|---|---|---|
| bless.sun | Zegen van de Zon | core | | common | +8% ATK | atk | — |
| bless.stone | Zegen van de Steen | core | ✎ | common | +3 Def | def | — |
| bless.hare | Zegen van de Haas | core | ✎ | common | +0,15 ATK Speed | speed | — |
| bless.owl | Zegen van de Uil | core | | common | +5% Crit Rate | crit | — |
| bless.wolf | Zegen van de Wolf | core | | uncommon | +0,25 Crit DMG | crit | — |
| bless.leech | Zegen van de Bloedzuiger | core | | uncommon | +4% Lifesteal | sustain | — |
| bless.moss | Zegen van het Mos | core | ✎ | common | +3 Regen per ronde | sustain | — |
| bless.raven | Zegen van de Raaf | core | | common | +8 goud na elk gewonnen gevecht | gold | goudbudget |
| bless.mirror | Zegen van de Spiegel | core | | uncommon | +10% Counter | counter | — |
| bless.mist | Zegen van de Nevel | core | | uncommon | +6% Evasion | evasion | — |
| bless.harvest | Zegen van de Oogst | core | | uncommon | Kill Recovery +6% | sustain | — |
| bless.twins | Zegen der Tweelingen | core | | rare | Bewegingsdubbel → heal 10% max HP | dice, double | 3/verdieping |
| bless.seven | Zegen van Zeven | core | | rare | Bewegingssom 7 → +1 drankjeslading | dice, seven | 1/verdieping |
| bless.pilgrim | Zegen van de Pelgrim | core | | rare | Elke voltooide verdieping: +4 max HP (run-blijvend) | lap, hp | — |
| bless.ember | Zegen van de Sintel | core | ✎ | rare | De eerste slag van elk gevecht is een natuurlijke crit | crit | 1/gevecht |
| bless.anvil | Zegen van het Aambeeld | core | ✚ | uncommon | Slagstenen: elke 1 telt als 2 | dice, low | — |
| bless.pairs | Zegen der Paren | core | ✚ | uncommon | Paar en Twee Paar: +0,3 rite-mult | combo | — |
| bless.ladder | Zegen van de Ladder | core | ✚ | rare | Straten (alle): +0,4 rite-mult | combo, straight | — |
| bless.fire · bless.ice · bless.storm · bless.shadow · bless.blood | Elementzegeningen (5) | exp | | uncommon | +50% elementeffect; requires x5 | element | — |
| bless.serpent | Zegen van de Slang | exp | | rare | Slangenogen → +1 extra Asgloed (requires x2, x3) | rite | — |
| bless.blood_oath | Bloedeed | exp | | rare | +25% ATK, −15% max HP | risk | — |
| bless.exp_* (12) | Fase 6–7 | exp | | — | — | — | — |

---

## 8. Sub-uitrusting (run-gebonden) [H] slots · [A]/[X] inhoud

### 8.1 Basistypen (`gearBase.*`), archetype-afweging ×1,2 / ×0,8 [H]
| ID | Slot | Naam | Primair | Afweging | Dobbelsteenkoppeling (✎ audit) |
|---|---|---|---|---|---|
| gearBase.sword | Wapen | Zwaard | ATK | — | Paar: +0,1 rite-mult |
| gearBase.spear | Wapen | Speer | Speed ×1,2 | ATK ×0,8 | — |
| gearBase.axe | Wapen | Bijl | ATK ×1,2 | Speed ×0,8 | slagen met waarde ≥ 5: +2 schade |
| gearBase.dagger | Wapen | Dolk | crit-bereik +1 (natuurlijke crit op max en max−1) | ATK ×0,8 | crit-bereik |
| gearBase.hammer | Wapen | Hamer | ATK ×1,2 | Accuracy −10 | waarden ≤ 2 tellen +1 |
| gearBase.buckler | Schild | Beukelaar | Evasion ×1,1 | Def ×0,8 | — |
| gearBase.tower | Schild | Torenschild | Def ×1,2 | Speed ×0,8 | schildvlakken +50% |
| gearBase.cleaver_shield | Schild | Kliefschild | Counter +8% | Def ×0,8 | counterslag gebruikt je **hoogste** dobbelsteen in plaats van de laagste |
| gearBase.iron_gloves | Handschoenen | IJzeren | ATK | — | — |
| gearBase.silk_gloves | Handschoenen | Zijden | Speed | — | — |
| gearBase.blood_gloves | Handschoenen | Bloedhandschoenen | Lifesteal | — | — |
| gearBase.mourning_boots | Beenstukken | Rouwlaarzen | Kill Recovery | — | — |
| gearBase.moss_treads | Beenstukken | Mosstappers | Regen | — | — |
| gearBase.shadow_steps | Beenstukken | Schaduwtreden | Evasion | — | — |

Zeldzaamheid bepaalt de stat-schaal en het aantal bonusregels (BALANCING §4).

### 8.2 Legendarische unieken (CORE: 8)
| ID | Naam | Basis | Uniek effect (✎ audit) |
|---|---|---|---|
| gear.weapon.toll_crown_sword | Kroonzwaard van de Tollenaar | sword | Elke 5e eigen slag (Echo inbegrepen, Counter niet) binnen een gevecht ×2 |
| gear.weapon.twin_dagger | Tweelingdolk | dagger | Bewegingsdubbel → volgend gevecht +15% Crit Rate |
| gear.weapon.bell_hammer | Klokhamer | hammer | Een Drieling of beter: alle slagen deze ronde negeren Def |
| gear.shield.vigil_shield | Waakschild | tower | Een ronde zonder ontvangen schade: +4 schild volgende ronde |
| gear.gloves.dice_gloves | Dobbelaarshandschoenen | iron_gloves | +1 vlakwaarde op je laagste Slagsteen per ronde |
| gear.gloves.leech_grip | Zuigersgreep | blood_gloves | Lifesteal ×2 op natuurlijke crits |
| gear.boots.last_march | Rouwlaarzen van de Laatste Mars | mourning_boots | Kill Recovery ×2 op verdiepingen ≥ 7 |
| gear.boots.pilgrim_soles | Pelgrimszolen | moss_treads | De Poort passeren: +1 gravure (gratis Smeltkroes-gravure) |

### 8.3 EXP: element-affixen, set-items (2-delig), vervloekte items. ID's volgen in Fase 7.

---

## 9. Relics (meta, 4 slots: Kroon / Zegel / Kelk / Talisman) [H] systeem · [A]/[X] inhoud

Sterren ☆1–3: `amount` ×1,0 / ×1,5 / ×2,0.

| ID | Type | Naam | Pack | Δ | Zeldzaamheid | Effect (☆1) | Tags | Budget |
|---|---|---|---|---|---|---|---|---|
| relic.ember_crown | Kroon | Sintelkroon | core | | common | +6% ATK | atk | — |
| relic.wolf_fang | Kroon | Wolfstand | core | | uncommon | +6% Crit Rate | crit | — |
| relic.splinter_one | Kroon | Splinter van Eén | core | ✎ | rare | Elke gegooide 1 (Slag): die slag doet +ATK × 0,5 extra | dice, low | — |
| relic.mourning_crown | Kroon | Rouwkroon | core | ✎ | legendary | Onder 30% HP: +0,3 Speed en +20% ATK | risk, speed | — |
| relic.iron_seal | Zegel | IJzeren Zegel | core | ✎ | common | +3 Def | def | — |
| relic.mist_seal | Zegel | Nevelzegel | core | | uncommon | +5% Evasion | evasion | — |
| relic.thorn_seal | Zegel | Doornzegel | core | | rare | +12% Counter | counter | — |
| relic.last_stand | Zegel | Laatste Wake | core | | legendary | 1× per run: een dodelijke klap → overleef met 1 HP | survival | 1/run |
| relic.cup_moss | Kelk | Moskelk | core | ✎ | common | +2 Regen per ronde | sustain | — |
| relic.cup_blood | Kelk | Bloedkelk | core | | uncommon | +4% Lifesteal | sustain | — |
| relic.cup_deep | Kelk | Diepe Kelk | core | | rare | +1 drankjescapaciteit | potion | — |
| relic.cup_pilgrim | Kelk | Pelgrimskelk | core | | legendary | De Poort passeren → heal 20% | lap, sustain | — |
| relic.twin_coin | Talisman | Tweelingmunt | core | | uncommon | Bewegingsdubbel → +1 willekeurige stat-stap (run-blijvend) | dice, double | 3/verdieping |
| relic.seven_star | Talisman | Zevenster | core | | rare | Bewegingssom 7 → +15 goud | dice, seven, gold | goudbudget |
| relic.builder_eye | Talisman | Bouwmeestersoog | core | | rare | Bouwveld: +1 baken | board | — |
| relic.chain_link | Talisman | Kettingschakel | core | ✚ | legendary | +1 Slagslot (max 5 in CORE) | dice, slots | — |
| relic.void_eye | Talisman | Oog van de Leegte | exp | ↓ | mythic | 1× per verdieping: kies de waarde van één Padsteen (requires diceControl) | dice, control | 1/verdieping |
| relic.snake_skin | Talisman | Slangenleer | exp | | rare | Slangenogen telt ook als Dubbel Zes voor Wegrites (requires x3) | rite | — |
| relic.blood_contract | Kroon | Bloedcontract | exp | | mythic | Alle schade ×1,4; −1% HP per eigen slag | risk, mult | — |
| relic.ashflood_crown | Kroon | Kroon van Asvloed | exp | | mythic | Wegrite-ladingen tot 6 (requires x3) | rite | — |
| relic.exp_* (20) | — | Fase 7 (resonantie-tags) | exp | | — | — | — | — |

---

## 10. Gezellen (pets) [H] systeem · [A]/[X] inhoud

| ID | Naam | Pack | Δ | Rol | Vaardigheid (cooldown in rondes) | Passief | Niveau-schaal |
|---|---|---|---|---|---|---|---|
| pet.ash_raven | Askraai | core | ✎ | schade | Bij een Slagrite ≥ Paar, als hij klaar is: pik = 60% ATK (cd 2) | +3% Crit Rate | +8% per niveau |
| pet.grave_hound | Grafhond | core | ✎ | controle | Brul: de vijand gooit volgende ronde 1 dobbelsteen minder (min 1; baas: −1 waarde) (cd 3) | +5% max HP | +8% per niveau (passief) |
| pet.candle_moth | Kaarsmot | core | ✎ | herstel | Heal 8% max HP (cd 4) | Elke gegooide 1 → +1 HP (max 3 per ronde) | +8% per niveau |
| pet.mirror_cat | Spiegelkat | exp | | counter | — | Counterslagen ×1,2 | — |
| pet.dice_beetle | Dobbelkever | exp | | dobbelsteen | Een bewegingsdubbel laadt de vaardigheid direct op | — | — |
| pet.cinder_snake | Sintelslang | exp | | element | Brand op de eerste slag (requires x5) | — | — |

Unlock: ash_raven default · grave_hound reachFloor(5) · candle_moth winStage(gravefields).

---

## 11. Events [H] type · [A] inhoud

| ID | Naam | Soort | Opties (exact) |
|---|---|---|---|
| event.lost_pilgrim | De Verdwaalde Pelgrim | goed | A: heal 20% · B: 30 goud |
| event.candle_window | Kaars in het Raam | goed | A: zegen (1 uit 2) |
| event.forgotten_grave | Vergeten Graf | goed | A: gear (ongewoon+) · B: graven (50%: zeldzame dobbelsteen, 50%: −15% HP) |
| event.singing_well | De Zingende Put | goed | A: +1 drankjeslading · B: een gratis gravure |
| event.old_smith | Oude Smid | goed | A: gear-zeldzaamheid +1 · B: een Slagsteen herschikken en graveren |
| event.raven_gift | Kraaiengift | goed | A: 25 goud |
| event.toll_gate | Tolpoort | slecht | A: betaal 30 goud · B: −15% HP |
| event.chain_curse | Ketenvloek | slecht | 2 verdiepingen: Speed −0,2 (uitweg: betaal 50 goud) |
| event.ash_rain | Asregen | slecht | −10% HP |
| event.thief | Diefstal | slecht | A: verlies 25% van je goud · B: gevecht tegen een *Dief* (Stage-vijand; winst = je goud terug + 20) |
| event.withered_blessing | Verdorde Zegen | slecht | A: verlies een willekeurige zegen · B: −20% HP |
| event.shadow_grows | Schaduw Groeit | slecht | +1 asvorst-schaduw op het bord (verdieping ≥ 3; anders −10% HP) |
| event.crooked_dice | De Scheve Teerling | slecht ✚ | A: een willekeurige Slagsteen −1 op zijn hoogste vlak · B: 40 goud betalen |

---

## 12. Upgrades (Tekens) — EXP [X]
| ID | Naam | Effect |
|---|---|---|
| upgrade.face_engrave | Vlakgraveur | een vlak +1 (max +3 per dobbelsteen, max waarde 9) |
| upgrade.face_chisel | Vlakbeitel | vervang een vlak door een speciaal vlak (uit een ontgrendelde lijst) |
| upgrade.element_inlay | Elementinleg | een element op een vlak (requires x5) |
| upgrade.rite_initiation | Rite-inwijding | een Slagrite +0,2 mult (max +0,6 per rite) |
| upgrade.ember_cup | Asbeker | +1 max Asgloed (requires x2) |
| upgrade.glowing_reroll | Gloeiende Reroll | een reroll die hoger uitvalt → die slag +20% (requires x2) |
| upgrade.prune | Snoeien | een dobbelsteen vernietigen → +1 gravure |
| upgrade.barter | Ruil | −1 drankjescapaciteit ↔ +1 max Asgloed (requires x2) |
| upgrade.sixth_finger | Zesde Vinger | +1 Slagslot (max 6) |

*In CORE zijn gravure en herschikken beschikbaar via de Smeltkroes en de Smous (een dienst).*

---

## 13. Meta-progressie (permanent)

| ID | Naam | Pack | Herkomst | Effect | Kosten |
|---|---|---|---|---|---|
| meta.training.atk · meta.training.hp · meta.training.def · meta.training.acc · meta.training.crit | Training | core | [H] | per niveau: ATK +2% · HP +3% · Def +0,5 · Acc +1 · Crit +0,5% (plafonds BALANCING §9) | Sintels |
| meta.forge.heirloom_* | **Erfstenen** (Smidse) | core ✎ | [X] | permanente start-Slagstenen: Benen → IJzeren → Gezegende; niveaus geven gravures (max +2) | Sintels |
| meta.appraiser | Taxateur | core | [H] | relic trekken (kies 1 uit 3); duplicaat = ☆+1 | scherven |
| meta.pet_level.* | Gezeltraining | core | [H] | gezelniveau 1–10 | Sintels |
| meta.metagear.* | Permanente uitrusting | **lab ↓** | [H?] | E7: Wapen, Schild, Helm, Harnas als meta-stats (evaluatie: overlapt met training) | — |
| meta.start_option.* | Startopties | exp | [X] | startdobbelsteen, startzegen, startgezel | Sintels/mijlpalen |
| ascension.level (1–10) | Asniveaus | exp | [X] | BALANCING §10 | — |

---

## 14. Modifiers en vloeken (`modifier.*`)
| ID | Pack | Effect |
|---|---|---|
| modifier.curse_slow | core | Speed −0,2 (Ketenvloek) |
| modifier.blood_moon | exp | vijanden Lifesteal 10% |
| modifier.heavy_dice | exp | jouw 6-en tellen als 5 |
| modifier.brittle | exp | schildvlakken −50% |
| modifier.greed | exp | +50% goud, winkelprijzen +50% |

---

## 15. Telling (voor de ID-controle)
Zie CONTENT_AUDIT §3: na v0.3 zijn alle ID's gecontroleerd op duplicaten (automatisch, met een
script); het resultaat staat in de audit.
