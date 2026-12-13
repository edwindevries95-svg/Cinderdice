# CINDERDICE — Content Catalog v1.0

Volledige Expanded-catalogus. Alle content is declaratief (`CinderCore/Content/Packs/{core,expansion,lab}`,
TECH §4). Getallen zijn **startwaarden** met status A (BALANCING). Gerelateerd: [GAME_DESIGN](GAME_DESIGN.md) ·
[BALANCING](BALANCING.md) · [DECISION_LOG](DECISION_LOG.md).

**Herkomst:** [H] · [H?] · [A] · [X] · [E] (GAME_DESIGN §0). **Pack:** `core` · `exp` · `lab`.
**Δ t.o.v. v0.3:** ✚ nieuw · ✎ inhoud gewijzigd (ID ongewijzigd, D36) · — ongewijzigd.
**Geen enkel v0.3-ID is verwijderd of hernoemd** (gecontroleerd met `Tools/check_catalog_ids.py --compare`).

---

## 0. Schema, ID-policy en validatie

### 0.1 Definitieschema (alle kinds)
```jsonc
{
  "id": "die.crown",                    // verplicht · uniek · stabiel (§0.2)
  "kind": "die",                        // verplicht (lijst §0.3)
  "pack": "core",                       // verplicht: core | expansion | lab
  "origin": "X",                        // verplicht: H | H? | A | X | E
  "name": "loc:die.crown.name",         // verplicht (EN + NL, D17)
  "description": "loc:die.crown.desc",  // verplicht; placeholders {x} komen uit "balance"
  "flavor": "loc:die.crown.flavor",     // optioneel
  "rarity": "rare",                     // verplicht voor items: common|uncommon|rare|legendary|mythic
  "tags": ["mult","combo"],             // verplicht (mag leeg); alleen tags uit tags.json
  "requires": [],                       // Ruleset-flags; zonder fallback alleen in profielen met die flags
  "effects": [ { "trigger": "onFaceRolled", "condition": {"faceIs":"crown"},
                 "effect": {"comboMultAdd": "{crownMult}"}, "budget": "perRound", "stacking": "additive",
                 "fallback": null } ],
  "balance": { "crownMult": 0.5, "price": 120, "weight": 1.0 },
  "unlock": { "type": "winStage", "ref": "stage.gravefields" },
  // kind-specifiek, bijv. die: "faces", "contexts", "rerollable", "slotCost", "identity"
}
```

### 0.2 ID-policy
1. Formaat `<kind>.<snake_name>`; subnamespaces toegestaan (`gear.weapon.*`, `die.enemy.*`).
2. ID's zijn Engels en staan los van de weergavenaam.
3. Een ID wordt nooit hergebruikt; verwijderde content gaat naar `deprecated.json` met een fallback-ID.
4. Een ID verandert niet bij een wissel van pack of bij een inhoudelijke wijziging met dezelfde rol (D36).
5. Een wildcard-ID (`relic.exp_*`) bestaat niet meer: alle v0.3-placeholders zijn in v1.0 uitgewerkt.

### 0.3 Kinds
`stage, tile, enemy, boss, trait, die, face, combo, rite, bless, gear, gearBase, gearSet, affix, relic,
pet, event, upgrade, meta, heirloom, ascension, modifier, start, ach, lore, daily, tag`

### 0.4 Validatieregels (ContentValidator, TEST_STRATEGY CV-*)
Verplichte velden · placeholders ↔ `balance` · bekende triggers, condities en effecten (TECH §6) ·
`requires` alleen bestaande flags · geen runbeloning verwijst naar een `relic.*` (D39) · een effect met `requires` binnen een item zonder diezelfde `requires`
moet een `fallback` hebben · `contexts` ↔ triggers · `unlock.ref` verwijst naar een bestaand ID
(`milestone` → `ach.*`, D27) · unieke ID's over alle packs · lokalisatie EN + NL compleet · elke `die`
heeft een `identity` (rol, voordeel, nadeel, D22) · geen `core`-content met `requires` op een
EXPANSION-flag.

### 0.5 Tags (`tags.json`)
Build-tags: `atk, def, speed, crit, evasion, sustain, counter, risk, gold, board, lap, hp, potion, dice,
double, seven, low, high, combo, straight, mult, control, rite, fire, ice, lightning, shadow, element,
scaling, slots, movement, survival, defense, economy`.
**Resonantie-tags** (D33, alleen relics): `combo, crit, sustain, risk, dice, element`.

---

## 1. Stages

| ID | Naam | Pack | Vijandpool | Baas | Baasvariant | Unlock |
|---|---|---|---|---|---|---|
| stage.gravefields | De Grafvelden | core | ash_wraith, grave_crawler, mourning_wolf, chain_knight · EXP: bone_choir, toll_hound | boss.pale_toll | boss.sixless_king | default |
| stage.drowned_abbey | Het Verdronken Klooster | core | lanternless_monk, weir_ghost, bell_ringer, mirror_serpent · EXP: drowned_bishop, candle_wraith | boss.mother_of_chains | boss.countess_mirrorsea | winStage(stage.gravefields) |
| stage.star_crater | De Sterkrater | core | cinder_witch, crater_colossus, sky_moth, extinguished_knight · EXP: star_shard, ash_titan | boss.extinguished_star | boss.the_unrolled | winStage(stage.drowned_abbey) |
| stage.ashrose_garden | De Asroos-tuin ✎ | exp | thorn_bride, rose_golem, petal_swarm, gardener | boss.ashrose_mother ✚ | boss.withered_gardener ✚ | ascension(3) op een willekeurige Stage |

`stageFactor` = [1,0 ; 1,9 ; 3,4 ; 4,6] (BALANCING §7). Baasvariant: 50% kans zodra hij ontgrendeld is
(via `ach.*`, §14).

---

## 2. Vakjes

| ID | Naam | Pack | Herkomst | Plaats | Effect (exact) |
|---|---|---|---|---|---|
| tile.gate | De Poort | core | [H] | hoek 0 | **Passeren:** verdieping +1, +1 drankjeslading (tot de capaciteit), heal 20% max HP (O-23, F5-144; eerder 10%). **Landen:** idem + 15 goud. Verdieping 4/8: Slagrij +1 (D19). |
| tile.builder_field | Het Bouwveld | core | [H] | hoek 6 | **Landen:** aparte worp met 2 Padstenen; plaats ⌊som/2⌋ bakens (min 1, max 5) op de volgende vakjes zonder baken. Bakens blijven de hele run; max 10 (D30). |
| tile.night_market | De Nachtmarkt | core | [H] | hoek 12 | Winkel: 3 stenen + 3 gear (ongewoon+), 1 dienst; prijzen ×1,5; **geen reroll**. |
| tile.gamblers_crypt | Gokkerskrocht | core | [H] regel / [X] stenen | hoek 18 | Eenentwintig: inzet 0/20/40. Elke trek = een willekeurige Slagsteen uit je rij (definitieve waarde, context `minigame`). Stop wanneer je wilt; >21 = bust (inzet kwijt). De geest trekt Lotstenen tot ≥ 17. Hoger dan de geest = inzet ×2 + een gewone gear of 15 goud (bij inzet 0); precies 21 = ×3. Gelijk = inzet terug. |
| tile.blood_path | Bloedpad | core | [H] | zijde | Gevecht met een normale vijand uit de Stage-pool. |
| tile.omen | Voorteken | core | [H] type | zijde | Een willekeurig goed event (§11). |
| tile.doom | Onheil | core | [H] type | zijde | Een willekeurig slecht event (§11). |
| tile.blessing_shrine | Zegenschrijn | core | [H] | zijde | Kies 1 uit 3 zegeningen (`blessingChoiceCount`). |
| tile.quiet_road | Stille Weg | core | [H] | zijde | Niets. *(EXP: +1 Asgloed.)* |
| tile.fortune_wheel | Fortuinrad | core | [H] | zijde | Gooi een Lotsteen: 1 = 10 goud · 2 = drankjeslading · 3 = gewone gear · 4 = zegen (1 uit 2) · 5 = 30 goud · 6 = ongewone steen of gear. |
| tile.boss_shadow | Asvorst-schaduw | core | [H] type / [A] | zijde, vanaf verdieping 5 | Gevecht met `enemy.shadow_warden`. Winst: de schaduw verdwijnt + 1 scherf. Staat een schaduw er nog bij het baasgevecht: baas +5% HP en +3% ATK per schaduw. Op het bord max 4; `event.shadow_grows` kan de 5e toevoegen (D30). |
| tile.shop | Smous | core | [H] | zijde (vast) | Elke 3e verdieping actief (anders Stille Weg). 2 stenen, 3 gear, 1 drankje, 1 dienst (gravure). Reroll 10 goud (+5 per keer). |
| tile.duel_ring | Duelkring | core | [H?] | zijde | Duel tegen `enemy.champion` ✚ (Stage-vijand +25%, geen drankjes; stopt op 1 HP). Reeks 1/2/3+: ongewone gear / Teken (EXP) of zeldzame gear / zeldzame steen. Verlies → reeks 0. |
| tile.crucible | Smeltkroes | core | [X] | zijde | Kies 1: Gravure (gratis) · Herschikken · Smelten (→ 20 goud) · (EXP) Teken (kies 1 uit 3). |
| tile.elite_camp | Elitekamp | exp | [X] | zijde (verdieping ≥ 3) | Stage-vijand + 1 affix (§3.3), 3 stenen. Gegarandeerd: zeldzame gear of steen (kies 1 uit 2). |
| tile.cursed_shrine | Vervloekte Schrijn | exp | [X] | zijde | Neem een willekeurige vloek (`modifier.curse_*`) voor de rest van de Stage → +3 scherven; of loop door. |
| tile.wandering_trader | Zwervende Handelaar | exp | [X] | zijde | Ruil 1 steen of gear voor 1 uit 3 van dezelfde zeldzaamheid. |
| tile.rite_stone | Ritesteen | exp | [X] | zijde | De Wegrite-ladingen van je volgende bewegingsworp tellen dubbel (max blijft gelden). |
| tile.gamblers_alcove | Gokkersnis | exp | [X] | zijde | Gokkerskrocht-variant; inzet max 20. |

---

## 3. Vijanden

### 3.1 Normale vijanden
Basiswaarden op verdieping 1; Stage-schaal en verdiepingsschaal: BALANCING §7. Normale vijanden: Crit 0%,
CritDMG ×1,5 (D20), geen Slagrites.

| ID | Naam | Pack | Stage | HP | ATK | Def | Eva | Speed | Stenen | Trait | Δ |
|---|---|---|---|---|---|---|---|---|---|---|---|
| enemy.ash_wraith | Asgeest | core | 1 | 48 | 5 | 0 | 20% | 1,2 | d6 ×2 | — | |
| enemy.grave_crawler | Grafkruiper | core | 1 | 50 | 5 | 1 | 0% | 1,0 | d6 ×2 | trait.leech | |
| enemy.mourning_wolf | Rouwwolf | core | 1 | 54 | 6 | 0 | 5% | 1,3 | d6 ×2 | trait.savage | ✎ |
| enemy.chain_knight | Ketenknecht | core | 1 | 65 | 5 | 4 | 0% | 0,8 | chain ×2 | trait.armored | |
| enemy.cleaver_knight | Kliefridder (F6-7) | core | 1 | 72 | 6 | 3 | 0% | 0,7 | d6 ×2 | trait.armored | ✚ |
| enemy.lanternless_monk | Lantaarnloze Monnik | core | 2 | 55 | 5 | 1 | 0% | 1,0 | d6 ×2 | trait.regenerate | |
| enemy.weir_ghost | Wiergeest | core | 2 | 44 | 5 | 0 | 10% | 1,2 | d6 ×2 | trait.chill | |
| enemy.bell_ringer | Klokkenluider | core | 2 | 60 | 6 | 1 | 0% | 0,8 | bell ×2 | trait.toll | |
| enemy.mirror_serpent | Spiegelslang | core | 2 | 48 | 5 | 1 | 5% | 1,0 | d6 ×2 | trait.riposte | |
| enemy.bone_magus | Beendermagiër (F6-7) | core | 2 | 46 | 6 | 0 | 5% | 1,0 | d6 ×2 | trait.regenerate | ✚ |
| enemy.gargoyle | Gargouille (F6-7) | core | 2 | 66 | 5 | 4 | 0% | 0,9 | d6 ×2 | trait.armored | ✚ |
| enemy.cinder_witch | Sintelheks | core | 3 | 46 | 6 | 0 | 5% | 1,0 | d6 ×2 | trait.scorch | |
| enemy.crater_colossus | Kraterkolos | core | 3 | 110 | 7 | 3 | 0% | 0,6 | colossus ×1 | — | |
| enemy.sky_moth | Hemelvlinder | core | 3 | 30 | 4 | 0 | 30% | 1,6 | d6 ×3 | — | |
| enemy.extinguished_knight | Gedoofde Ridder | core | 3 | 70 | 6 | 2 | 0% | 1,0 | d6 ×2 | trait.potion_leech | |
| enemy.cinder_hound | Sintelhond (F6-7) | core | 3 | 50 | 6 | 0 | 10% | 1,4 | d6 ×2 | trait.scorch | ✚ |
| enemy.shadow_warden | Schaduwwacht | core | alle | Stage-gem. ×1,2 (O-23, F5-144; eerder ×1,5) | ×1,2 | +1 | 0% | 1,0 | d6 ×3 | — | |
| enemy.champion | Kampioen ✚ | core | alle | willekeurige Stage-vijand ×1,25 | ×1,25 | +0 | = | = | = +1 steen | trait van de basisvijand | ✚ |
| enemy.thief | Dief ✚ | core | alle | Stage-gem. ×0,8 | ×0,8 | 0 | 15% | 1,3 | d6 ×2 | trait.flee (vlucht na ronde 4: geen beloning) | ✚ |
| enemy.bone_choir | Bottenkoor | exp | 1 | 45 | 4 | 1 | 0% | 1,0 | d6 ×2 (+1 per ronde, max 4) | trait.swelling | ✚ |
| enemy.toll_hound | Tolhond | exp | 1 | 40 | 5 | 0 | 10% | 1,4 | d6 ×2 | trait.gold_bite (−2 goud per treffer, max 20 per gevecht) | ✚ |
| enemy.drowned_bishop | Verdronken Bisschop | exp | 2 | 58 | 5 | 2 | 0% | 0,9 | d6 ×2 | trait.drown_ones (jouw 1-en tellen als 0) | ✚ |
| enemy.candle_wraith | Kaarsgeest | exp | 2 | 42 | 6 | 0 | 15% | 1,1 | d6 ×2 | trait.snuff (elke 2e ronde: je hoogste steen −2) | ✚ |
| enemy.star_shard | Sterrenscherf | exp | 3 | 34 | 6 | 8 | 0% | 1,0 | d6 ×2 | trait.crystal (Def 8; natuurlijke maxima negeren Def) | ✚ |
| enemy.ash_titan | Astitaan | exp | 3 | 130 | 6 | 2 | 0% | 0,5 | titan ×4 | — | ✚ |
| enemy.thorn_bride | Doornbruid | exp | 4 | 52 | 6 | 1 | 5% | 1,0 | d6 ×2 | trait.riposte + trait.thorns (20% van ontvangen schade terug) | ✚ |
| enemy.rose_golem | Rozengolem | exp | 4 | 90 | 5 | 3 | 0% | 0,7 | chain ×2 | trait.bloom_shield (schild 15% max HP per ronde) | ✚ |
| enemy.petal_swarm | Bloesemzwerm | exp | 4 | 32 | 3 | 0 | 25% | 1,5 | d6 ×4 | — | ✚ |
| enemy.gardener | Tuinman | exp | 4 | 60 | 5 | 1 | 0% | 1,0 | d6 ×2 | trait.prune_pairs (jouw Paar/Twee Paar −0,2 mult) | ✚ |

### 3.2 Traits
| ID | Effect |
|---|---|
| trait.leech | Lifesteal 15% |
| trait.savage ✎ | crit-bereik +1 (natuurlijke crit op 5 en 6) |
| trait.armored | geen extra effect; markering voor tooltip/codex (hoge Def) |
| trait.regenerate | Regen 4 per ronde (× verdiepingsschaal) |
| trait.chill | treffer → jouw ATK Speed −0,2 tot het einde van de volgende ronde (stapelt niet) |
| trait.toll | elke 3e ronde alle slagen ×2; de ronde ervoor getelegrafeerd |
| trait.riposte | Counter 25% |
| trait.scorch | elke treffer: Schroei 2 schade per ronde, 2 rondes (max 3 stapels; core-status, BALANCING §3.7) |
| trait.potion_leech ✎ | jouw drankje → hij heelt 10% max HP |
| trait.flee ✚ | ontsnapt aan het einde van ronde 4 |
| trait.swelling ✚ | +1 steen per ronde (max 4) |
| trait.gold_bite ✚ | treffer: −2 goud (max 20 per gevecht) |
| trait.drown_ones ✚ | pipeline stap 5: 1 → 0 |
| trait.snuff ✚ | pipeline stap 5: elke 2e ronde hoogste steen −2 |
| trait.crystal ✚ | natuurlijke maxima negeren Def |
| trait.thorns ✚ | reflecteert 20% van de ontvangen slagschade (telt niet als counter) |
| trait.bloom_shield ✚ | schild 15% max HP aan rondestart |
| trait.prune_pairs ✚ | Paar en Twee Paar van de held −0,2 mult |

### 3.3 Elite-affixen (exp)
| ID | Effect |
|---|---|
| trait.affix_armored | +3 Def |
| trait.affix_possessed | +1 steen |
| trait.affix_frenzied | +0,4 Speed |
| trait.affix_cursed | jouw 6-en tellen als 5 (pipeline stap 5) |
| trait.affix_vampiric ✚ | Lifesteal 20% |
| trait.affix_warded ✚ | schild 10% max HP aan rondestart |

---

## 4. Bazen
Statregels (D21, BALANCING §7.4): `HP = Stage-basisHP(f10) × 16 · ATK = Stage-basisATK(f10) × 0,7 (O-16, F5-141) ·
Def` en de rest volgens de tabel. Bazen gebruiken Slagrites, zijn immuun voor het verwijderen van stenen
(−1 waarde, min 1) en hebben Crit 5%, CritDMG ×1,5.

| ID | Naam | Pack | Stage | Def | Eva | Speed | Stenen | Fase 1 | Fase 2 (≤ 50%) | Straft af / beloont | Δ |
|---|---|---|---|---|---|---|---|---|---|---|---|
| boss.pale_toll | De Bleke Tollenaar | core | 1 | 3 | 0% | 1,0 | d6 ×3 | drankjes helen 50% minder; elke Asgloed-reroll kost 3% HP (EXP) | Speed +0,5 | straft drankjes en rerolls af / beloont burst, sustain | ✎ |
| boss.mother_of_chains | Moeder der Ketenen | core | 2 | 6 | 0% | 0,9 | abbey ×3 | — | je hoogste Slagsteen telt elke ronde als 1 | straft hoge waarden en Echo af / beloont breedte en straten | ✎ |
| boss.extinguished_star | De Gedoofde Ster | core | 3 | 4 | 5% | 1,0 | d6 ×4 | Regen 3% max HP per ronde | elke 3e ronde schild 10% max HP; +1 steen | straft crit/burst af / beloont sustained schade, rites, lifesteal | ✎ |
| boss.sixless_king | De Zesloze Koning | exp | 1 | 2 | 0% | 1,0 | d6 ×3 | jouw 6-en tellen als 0 (ook voor rites en triggers) | Speed +0,3 | straft hoge waarden af / beloont lage waarden en paren | — |
| boss.countess_mirrorsea | Gravin Spiegelzee | exp | 2 | 4 | 10% | 1,0 | d6 ×3 | kopieert jouw hoogste stat-bonus (excl. HP) | een herhaalde Slagrite (dezelfde als de vorige ronde) doet halve schade | straft combinatie-spam af / beloont variatie | — |
| boss.the_unrolled | Het Ongerolde | exp | 3 | 4 | 0% | 1,0 | d6 ×4 | verbiedt elke fase 1 Slagrite (willekeurig uit jouw meest gebruikte 3) | verbiedt 2 | straft eenzijdige builds af / beloont flexibiliteit, wildcards | — |
| boss.ashrose_mother | De Asroosmoeder ✚ | exp | 4 | 5 | 5% | 1,0 | abbey ×4 | Doornen: elke eigen slag met waarde ≤ 2 kost jou 3 HP | Speed +0,3; Lifesteal 10% | straft breedte en lage waarden af / beloont hoge waarden | ✚ |
| boss.withered_gardener | De Verdorde Hovenier ✚ | exp | 4 | 3 | 0% | 1,0 | d6 ×4 | elke 2e ronde: je laagste Slagsteen wordt voor de rest van het gevecht uitgeschakeld (min 3 actief) | +1 steen | straft brede, zwakke rijen af / beloont een kleine, sterke rij | ✚ |

---

## 5. Dobbelstenen

### 5.1 Speciale vlakken
| ID | Symbool | Pack | Effect (Slag-context; Pad-context: alleen de waarde, tenzij vermeld) |
|---|---|---|---|
| face.plain | — | core | alleen de waarde |
| face.shield | 🛡 | core | slag + schild = waarde × 2 (tot het einde van de ronde) |
| face.crown | 👑 | core | slag + **+0,5 mult** op de scorende stenen, alleen als de rite ≥ Paar is (additief) |
| face.wild | ★ | exp | waarde wordt gekozen in pipeline stap 6 |
| face.fire | 🔥 | exp | slag + Brand |
| face.frost | ❄ | exp | slag + Bevroren |
| face.storm | ⚡ | exp | slag + Keten |
| face.curse | ☠ | exp | slag + jij verliest 5% max HP (onSelfDamage) |
| face.rite | ✦ | exp | Pad-context: +1 Wegrite-lading; Slag-context: geen effect |

### 5.2 Held-dobbelstenen
Context: `path` / `combat` / `both`. Prijs = basisprijs bij de Smous. "Max" = natuurlijk maximum.

| ID | Naam | Pack | Δ | Zeld. | Context | Vlakken | Effect | Tags | Prijs | Unlock |
|---|---|---|---|---|---|---|---|---|---|---|
| die.bone | Benen Steen | core | — | common | both | 1 2 3 4 5 6 | geen | — | 25 | default |
| die.iron | IJzeren Steen | core | — | common | combat | 2 2 3 4 5 5 | — | control | 40 | default |
| die.broken | Gebroken Steen | core | — | common | both | 0 0 1 6 6 6 | — | risk, high | 30 | default |
| die.blood | Bloedsteen | core | — | uncommon | both | combat: 3 4 5 6 7 8 · path: 1–6 | combat: −2% max HP per worp (niet onder 1 HP); path (X1): +1 stap | risk, high | 70 | default |
| die.gold | Gouden Steen | core | — | uncommon | both | 1 2 3 4 5 6 | combat: slagen ×0,75; kill → +goud = laatste waarde × 3 (1× per gevecht). path (X1): +1 goud per pip | gold, economy | 60 | ach.gold_hoard |
| die.blessed | Gezegende Steen | core | ✎ | uncommon | combat | 1🛡 1🛡 2🛡 3🛡 4 5 | schildvlakken | defense | 65 | default |
| die.crown | Kroonsteen | core | ✎ | rare | combat | 1 1 2 3 4 6👑 | kroonvlak | mult, combo | 120 | winStage(stage.gravefields) |
| die.mirror | Spiegelsteen | core | — | rare | combat | — | waarde = hoogste basiswaarde van de andere Slagstenen; alleen spiegels → als d6 | combo, double | 110 | default |
| die.twin | Tweelingstenen | exp | — | rare | combat | 1–6 (gedeeld) | slotkosten 2; twee slagen met dezelfde waarde; telt als ≥ Paar | combo | 130 | ach.pairs_100 |
| die.ember | Sintelsteen | exp | ✎ | uncommon | combat | 1 2 3 4 5 3🔥 | vuurvlak | fire, element | 70 | default |
| die.frost | Vorststeen | exp | ✎ | uncommon | combat | 1❄ 2❄ 3 4 5 5 | vorstvlakken | ice, element | 70 | default |
| die.storm | Stormsteen | exp | ✎ | rare | combat | 1 2 3 4 5⚡ 5 | stormvlak | lightning, element | 110 | default |
| die.cursed | Vervloekte Steen | exp | — | rare | both | 1☠ 1☠ 1☠ 6 6 6 | combat: 6 = slag ×1,5; path: 6 = +1 Wegrite-lading; **niet te rerollen** | risk, rite | 90 | ach.low_hp_win |
| die.star | Sterrensteen | exp | — | rare | combat | 1 2 3 4 5 ★ | wildcard | control, combo | 140 | ach.five_kind |
| die.soul | Zielensteen | exp | ✎ | mythic | combat | 0 1 2 3 4 5 (+n) | +1 op alle vlakken per elite- of baas-kill terwijl hij in de rij staat (max +2) | scaling | — (alleen drop) | ascension(2) |
| die.pilgrim | Pelgrimssteen | exp | — | common | path | 1 1 2 2 3 3 | — | movement | 30 | default |
| die.windrunner | Windloper | exp | — | uncommon | path | 4 4 5 5 6 6 | — | movement, lap | 60 | default |
| die.omen | Voortekensteen | exp | — | rare | path (Voortekenslot) | 1 2 3 4 5 6 | telt niet voor de beweging | rite | 100 | ach.wayrites_50 |
| die.hourglass | Zandloper | exp | ✚ | rare | combat | 1 2 3 4 5 6 | waarde + (ronde − 3), grenzen 0–9 | scaling | 110 | ach.long_fight |
| die.prism | Prismasteen | exp | ✚ | rare | combat | 1 2 3 4 5 6 | mag in een straat één ontbrekende waarde vullen; eigen slag ×0,5 | straight, combo | 120 | ach.crown_straight |
| die.ash | Assteen | exp | ✚ | uncommon | combat | 1 2 3 4 5 6 | na elk gewonnen gevecht +1 op een willekeurig vlak (max +3); **niet te graveren** | scaling | 75 | default |
| die.thorn | Doornsteen | exp | ✚ | uncommon | combat | 1 2 3 4 5 6 | slaat niet; geeft deze ronde Counter +5% per pip (plafond geldt) | counter, defense | 65 | default |
| die.lead | Loden Steen | exp | ✚ | uncommon | combat | 4 4 5 5 6 6 | −0,1 ATK Speed per Loden Steen in de rij | high, crit | 80 | default |
| die.echo | Echosteen | exp | ✚ | rare | combat | 1 2 3 4 5 6 | Echo-slagen gebruiken de waarde van deze steen ×1,5 in plaats van de hoogste | speed | 110 | ach.echo_100 |
| die.compass | Kompassteen | exp | ✚ | rare | path | 1 2 3 4 5 5 | na de bewegingsworp mag je deze steen ±1 aanpassen (requires diceControl) | control, movement | 100 | ach.full_lap_7 |

Noot (Fase 3): in de packs heeft `die.gold` unlock `default`, omdat `ach.gold_hoard` EXP-content is en een
core-record er niet naar mag verwijzen (DECISION_LOG T12). `die.soul` heeft prijs 0: alleen een drop (T13).

### 5.3 Identiteit en regelkaart (D22, DR-01)
**Algemeen:** Padstenen worden gegooid bij `rollMovement`; Slagstenen aan het begin van elke
gevechtsronde (allemaal tegelijk); minigames volgens GAME_DESIGN §4.3. Waarde via de pipeline
(GAME_DESIGN §5.3). Vasthouden alleen in E1. Reroll alleen met Asgloed (EXP), tenzij `rerollable: false`.
**Opslag:** `DieInstance {iid, defID, origin, faceOverrides, engravings, counters, location}` (TECH §7.2).

| ID | Rol | Voordeel | Nadeel | Speciale regels en interacties | Extra save-velden |
|---|---|---|---|---|---|
| die.bone | allrounder | flexibel; elke rite mogelijk | geen | referentie (E = 3,5) | — |
| die.iron | consistentie | geen 1-en; goed tegen Def | max 5 → zelden een natuurlijke crit (alleen op 5); geen 6-paren | Spiegel kopieert maximaal 5 | — |
| die.broken | gok | 50% maxima (crit, mist nooit) | 33% een 0-slag (geen schade) | 0 telt voor gelijken en straten (0-1-2) | — |
| die.blood | brute kracht | hoogste gemiddelde (5,5); max 8 | 2% HP per worp; ook bij een reroll | kan niet onder 1 HP brengen; triggert onSelfDamage | — |
| die.gold | economie | goud bij een kill | ×0,75 schade | goudbudget 60 per verdieping | counters.goldPaidThisCombat |
| die.blessed | verdediging | schild op 4 van 6 vlakken | E = 2,67; max 5 | schild stapelt binnen de ronde | — |
| die.crown | rite-versterker | +0,5 mult bij een rite ≥ Paar | E = 2,83 | meerdere kronen stapelen additief; mult-plafond geldt | — |
| die.mirror | paarmaker | maakt bijna altijd een Paar | geen natuurlijke crit; nutteloos alleen | waarde na stap 2; kopieert geen speciale vlakken; geen kopie van Tweeling of andere spiegels | — |
| die.twin | gegarandeerd paar | altijd ≥ Paar; 2 slagen | 2 slots | één worp, telt als 2 stenen; reroll samen (1 Asgloed) | — |
| die.ember | brand | DoT | E = 3,0 | Brand stapelt (max 3) | — |
| die.frost | controle | 1/3 kans op Bevroren | E = 3,33; geen 6 | Bevroren werkt niet op bazen (−1 waarde) | — |
| die.storm | overkill | Keten bij overkill | E = 3,33; geen 6 | max 50% van de max HP van het doel | — |
| die.cursed | alles of niets | 50% een 6 (×1,5) | 50% een 1 + 5% HP | niet te rerollen | — |
| die.star | joker | ★ vult elke rite | geen natuurlijke crit op ★ | max 2 wildcards geëvalueerd | — |
| die.soul | schaler | groeit tot 2–7 | begint op 0–5; alleen als drop | teller alleen in de rij | counters.soul |
| die.pilgrim | precisie | korte stappen; kleine Bouwveld-worpen | minder verdiepingen per beurt → meer vakjes, meer gevechten | — | — |
| die.windrunner | snelheid | vaker de Poort passeren (heal en lading) | minder encounters, dus minder loot | — | — |
| die.omen | rites | extra steen voor patronen | kost een eigen slot; doet niets voor de beweging | — | — |
| die.hourglass | lange gevechten | sterk vanaf ronde 4 | zwak in ronde 1–2 (−2/−1) | grenzen 0–9; natuurlijk max = 6 + correctie | — |
| die.prism | straat-enabler | vult een gat in een straat | eigen slag ×0,5 | max 1 gat per straat, ook met meerdere prisma's | — |
| die.ash | groeier | groeit zonder goud | niet te graveren | groei op een willekeurig vlak (rewards-stream) | counters.ashGrowth[6] |
| die.thorn | counter | Counter +5% per pip | slaat niet | telt mee voor rites (zijn waarde) | — |
| die.lead | zwaar | E = 5,0; 1/3 maxima | −0,1 Speed per steen | — | — |
| die.echo | Echo-anker | sterkere Echo | vereist Speed > 1 | meerdere Echostenen: de hoogste telt | — |
| die.compass | bewegingscontrole | ±1 op de bewegingsworp | max 5 | budget 1× per worp | — |

### 5.4 Vijand- en systeemstenen (D25)
| ID | Pack | Vlakken | Gebruikt door |
|---|---|---|---|
| die.enemy.d6 ✚ | core | 1 2 3 4 5 6 | standaard ("d6" in §3) |
| die.enemy.chain ✚ | core | 2 3 3 4 4 5 | Ketenknecht, Rozengolem |
| die.enemy.bell ✚ | core | 1 1 2 2 6 6 | Klokkenluider |
| die.enemy.colossus ✚ | core | 3 4 5 6 7 8 | Kraterkolos |
| die.enemy.abbey ✚ | core | 2 3 4 5 6 7 | Moeder der Ketenen, Asroosmoeder |
| die.enemy.titan ✚ | exp | 1 2 3 3 4 5 | Astitaan |
| die.system.fate ✚ | core | 1 2 3 4 5 6 | Fortuinrad, de geest in de Gokkerskrocht |

---

## 6. Combinaties

### 6.1 Slagrites (`combo.*`), CORE, context `combat`
| ID | Naam | Voorwaarde | Min. stenen | Mult | Rang | Pack |
|---|---|---|---|---|---|---|
| combo.loose | Losse Slag | geen | 1 | ×1,0 | 0 | core |
| combo.pair | Paar | 2 gelijk | 2 | ×1,3 | 1 | core |
| combo.small_straight | Kleine Straat | 3 opeenvolgend | 3 | ×1,5 | 2 | core |
| combo.two_pair | Twee Paar | 2 × 2 gelijk | 4 | ×1,5 | 3 | core |
| combo.even_row | Even Rij | ≥ 4 stenen, alle even (0 = even) | 4 | ×1,6 | 3 | exp |
| combo.odd_row | Oneven Rij | ≥ 4 stenen, alle oneven | 4 | ×1,6 | 3 | exp |
| combo.triple | Drieling | 3 gelijk | 3 | ×1,8 | 4 | core |
| combo.large_straight | Grote Straat | 4 opeenvolgend | 4 | ×2,0 | 5 | core |
| combo.full_house | Vol Huis | 3 + 2 gelijk | 5 | ×2,2 | 6 | core |
| combo.four | Viering | 4 gelijk | 4 | ×2,6 | 7 | core |
| combo.crown_straight | Kroonstraat | 5 opeenvolgend | 5 | ×2,8 | 8 | core |
| combo.five | Vijfling | 5 gelijk | 5 | ×3,5 | 9 | core |
| combo.ashflood | Asvloed | 6 gelijk | 6 | ×4,5 | 10 | exp |
Even/Oneven Rij: alle stenen in de rij zijn scorend. Asvloed vereist 6 slots (`upgrade.sixth_finger`).

### 6.2 Wegrites (`rite.*`), EXP, context `movement` (2–3 Padstenen)
| ID | Naam | Voorwaarde | Lading (volgend gevecht, ronde 1 t/m einde) |
|---|---|---|---|
| rite.double | Dubbel | 2 gelijk | +10% ATK |
| rite.snake_eyes | Slangenogen | 1-1 | +1 Asgloed (fallback zonder X2: +10% Evasion) |
| rite.double_six | Dubbel Zes | 6-6 | +0,2 Crit DMG |
| rite.holy_seven | Heilige Zeven | som 7 | +3 Def |
| rite.ascent | Opgang | opeenvolgend | +0,15 Speed |
| rite.even_path | Even Pad | alle even | +3% Lifesteal |
| rite.odd_path | Oneven Pad | alle oneven | +6% Counter |
| rite.high_throw | Hoge Worp | som ≥ 10 | +5% Crit Rate |
| rite.low_throw | Lage Worp | som ≤ 4 | +3 Regen |
| rite.triple | Drieling (X4) | 3 gelijk | +30% ATK |
| rite.straight | Straat (X4) | 3 opeenvolgend | +0,3 Speed |
Per worp telt één rite: de rite met de hoogste rang, in tabelvolgorde (Drieling > Straat > Dubbel Zes >
Slangenogen > Dubbel > Heilige Zeven > Opgang > Hoge/Lage Worp > Even/Oneven Pad). Max 3 ladingen
(6 met `relic.ashflood_crown`); ze vervallen na het eerstvolgende gevecht.

---

## 7. Zegeningen (run) [H] systeem · [A]/[X] inhoud
**Bordtriggers (F5-136, issue #54):** Poortzegen en Pelgrim vuren bij een Poort-passage die de verdieping verhoogt
(niet bij de laatste Poort naar de baas; Pelgrim via `onFloorComplete`); Raaf na elk gewonnen gevecht dat de run niet
beëindigt (`onCombatWon`); Zeven en Zevenster bij een bewegingssom 7; Tweelingen en Tweelingmunt (§9) bij een dubbel
van de Padstenen. Alle CORE-zegeningen zijn sindsdien ready.
| ID | Naam | Pack | Δ | Zeld. | Effect | Tags | Budget |
|---|---|---|---|---|---|---|---|
| bless.sun | Zegen van de Zon | core | — | common | +8% ATK | atk | — |
| bless.stone | Zegen van de Steen | core | — | common | +3 Def | def | — |
| bless.hare | Zegen van de Haas | core | — | common | +0,15 ATK Speed | speed | — |
| bless.owl | Zegen van de Uil | core | — | common | +5% Crit Rate | crit | — |
| bless.wolf | Zegen van de Wolf | core | — | uncommon | +0,25 Crit DMG | crit | — |
| bless.leech | Zegen van de Bloedzuiger | core | — | uncommon | +4% Lifesteal | sustain | — |
| bless.moss | Zegen van het Mos | core | — | common | +3 Regen per ronde | sustain | — |
| bless.raven | Zegen van de Raaf | core | — | common | +8 goud na elk gewonnen gevecht | gold | goudbudget |
| bless.mirror | Zegen van de Spiegel | core | — | uncommon | +10% Counter | counter | — |
| bless.mist | Zegen van de Nevel | core | — | uncommon | +6% Evasion | evasion | — |
| bless.harvest | Zegen van de Oogst | core | — | uncommon | Kill Recovery +6% | sustain | — |
| bless.twins | Zegen der Tweelingen | core | — | rare | bewegingsdubbel → heal 10% | dice, double | 3/verdieping |
| bless.seven | Zegen van Zeven | core | — | rare | bewegingssom 7 → +1 drankjeslading | dice, seven | 1/verdieping |
| bless.pilgrim | Zegen van de Pelgrim | core | — | rare | voltooide verdieping → +4 max HP (run-blijvend) | lap, hp | — |
| bless.ember | Zegen van de Sintel | core | — | rare | eerste eigen slag van elk gevecht = natuurlijke crit | crit | 1/gevecht |
| bless.anvil | Zegen van het Aambeeld | core | — | uncommon | Slagstenen: 1 telt als 2 (stap 4) | dice, low | — |
| bless.pairs | Zegen der Paren | core | — | uncommon | Paar en Twee Paar: +0,3 mult | combo | — |
| bless.ladder | Zegen van de Ladder | core | — | rare | alle straten: +0,4 mult | combo, straight | — |
| bless.gate | Poortzegen | core | ✚ | uncommon | de Poort passeren → +1 Graveerteken | dice, lap | 1/verdieping |
| bless.fire | Zegen van het Vuur | exp | — | uncommon | Brand +50% | fire, element | — |
| bless.ice | Zegen van het IJs | exp | — | uncommon | Bevroren: ook −1 op de andere vijandstenen | ice, element | — |
| bless.storm | Zegen van de Storm | exp | — | uncommon | Keten-maximum 75% | lightning, element | — |
| bless.shadow | Zegen van de Schaduw | exp | — | uncommon | natuurlijke maxima geven Schaduw (Def −3, 2 rondes) | shadow, element | — |
| bless.blood | Zegen van het Bloed | exp | — | uncommon | onSelfDamage → +5% ATK tot het einde van het gevecht (max +20%) | risk | — |
| bless.serpent | Zegen van de Slang | exp | — | rare | Slangenogen → +1 extra Asgloed (requires emberRerolls, wayRites) | rite | 1/verdieping |
| bless.blood_oath | Bloedeed | exp | — | rare | +25% ATK, −15% max HP | risk | — |
| bless.weighted | Verzwaarde Hand | exp | ✚ | uncommon | stap 4: laagste Slagsteen +1, hoogste −1 | dice, control | — |
| bless.patience | Zegen van Geduld | exp | ✚ | uncommon | vanaf gevechtsronde 3: +0,3 mult op alle rites ≥ Paar | combo, scaling | — |
| bless.first_light | Eerste Licht | exp | ✚ | uncommon | gevechtsronde 1: alle eigen slagen +40% | atk | — |
| bless.echoing | Galmende Zegen | exp | ✚ | rare | Echo-slagen krijgen de rite-mult van je hoogste scorende steen | speed | — |
| bless.zero | Zegen van Niets | exp | ✚ | uncommon | 0-slagen doen ATK × 0,5 schade | risk, low | — |
| bless.house | Zegen van het Huis | exp | ✚ | rare | Vol Huis +0,5 mult | combo | — |
| bless.balance | Zegen van Evenwicht | exp | ✚ | uncommon | Even/Oneven Rij +0,4 mult | combo | — |
| bless.fortune | Zegen van Fortuin | exp | ✚ | common | Fortuinrad: gooi 2 Lotstenen, kies 1 | board | — |
| bless.reckless | Roekeloze Zegen | exp | ✚ | rare | natuurlijke crits +0,5 Crit DMG; andere slagen −10% | crit, risk | — |
| bless.thrift | Zuinige Zegen | exp | ✚ | common | Smous en Nachtmarkt −15% | gold, economy | — |
| bless.shield_wall | Schildmuur | exp | ✚ | rare | schildvlakken ×2; Lifesteal telt niet | defense | — |
| bless.lucky_road | Gelukspad | exp | ✚ | uncommon | Stille Weg geeft ook 10 goud | board, gold | goudbudget |

---

## 8. Sub-uitrusting (run) [H] slots
### 8.1 Basistypen (`gearBase.*`), archetype-afweging ×1,2 / ×0,8 [H]
| ID | Slot | Naam | Primair | Afweging | Dobbelsteenkoppeling |
|---|---|---|---|---|---|
| gearBase.sword | Wapen | Zwaard | ATK | — | Paar +0,1 mult |
| gearBase.spear | Wapen | Speer | Speed ×1,2 | ATK ×0,8 | — |
| gearBase.axe | Wapen | Bijl | ATK ×1,2 | Speed ×0,8 | slagen met waarde ≥ 5: +2 schade |
| gearBase.dagger | Wapen | Dolk | crit-bereik +1 | ATK ×0,8 | natuurlijke crit op max en max−1 |
| gearBase.hammer | Wapen | Hamer | ATK ×1,2 | Accuracy −10 | waarden ≤ 2 +1 (stap 4) |
| gearBase.buckler | Schild | Beukelaar | Evasion ×1,1 | Def ×0,8 | — |
| gearBase.tower | Schild | Torenschild | Def ×1,2 | Speed ×0,8 | schildvlakken +50% |
| gearBase.cleaver_shield | Schild | Kliefschild | Counter +8% | Def ×0,8 | counter met je hoogste steen |
| gearBase.iron_gloves | Handschoenen | IJzeren | ATK | — | — |
| gearBase.silk_gloves | Handschoenen | Zijden | Speed | — | — |
| gearBase.blood_gloves | Handschoenen | Bloedhandschoenen | Lifesteal | — | — |
| gearBase.mourning_boots | Beenstukken | Rouwlaarzen | Kill Recovery | — | — |
| gearBase.moss_treads | Beenstukken | Mosstappers | Regen | — | — |
| gearBase.shadow_steps | Beenstukken | Schaduwtreden | Evasion | — | — |

Zeldzaamheid: het aantal bonusregels (0/1/2/2+uniek) en de stat-schaal (BALANCING §6). Bonusregels
worden uniform gekozen uit de negen gear-stats (BALANCING §4.2), zonder de primaire stat en zonder dubbele (F5-40);
een tag- of gewogen selectie kan later. Stap 5.4 maakt speer, beukelaar, de drie handschoenen en de drie beenstukken
ready (F5-39); Torenschild en Kliefschild zijn sinds Fase 6 ready (F6-2: schildvlakken ×1,5 en counters met de hoogste
slagwaarde, regels `shieldFaceMult` en `counterHighestDie`; issue #55). Een drop kiest eerst
uniform een slot, dan uniform een basis binnen dat slot.

### 8.2 Legendarische unieken (core)
| ID | Naam | Basis | Uniek effect |
|---|---|---|---|
| gear.weapon.toll_crown_sword | Kroonzwaard van de Tollenaar | sword | elke 5e eigen slag (Echo inbegrepen, Counter niet) in een gevecht ×2 |
| gear.weapon.twin_dagger | Tweelingdolk | dagger | bewegingsdubbel → volgend gevecht +15% Crit Rate |
| gear.weapon.bell_hammer | Klokhamer | hammer | Drieling of beter → alle slagen deze ronde negeren Def |
| gear.shield.vigil_shield | Waakschild | tower | een ronde zonder ontvangen schade → +4 schild volgende ronde |
| gear.gloves.dice_gloves | Dobbelaarshandschoenen | iron_gloves | stap 4: je laagste Slagsteen +1 |
| gear.gloves.leech_grip | Zuigersgreep | blood_gloves | Lifesteal ×2 op natuurlijke crits |
| gear.boots.last_march | Rouwlaarzen van de Laatste Mars | mourning_boots | Kill Recovery ×2 op verdiepingen ≥ 7 |
| gear.boots.pilgrim_soles | Pelgrimszolen ✎ | moss_treads | de Poort passeren → +1 Graveerteken (D23) |

### 8.3 Affixen (exp): extra bonusregel op ongewone+ gear
| ID | Effect |
|---|---|
| affix.fire ✚ | natuurlijke maxima geven Brand |
| affix.frost ✚ | 10%: een slag geeft Bevroren |
| affix.storm ✚ | Keten-maximum +10 procentpunt |
| affix.shadow ✚ | crits geven Schaduw |
| affix.rite ✚ | een specifieke Slagrite +0,1 mult (willekeurig bij de drop) |

### 8.4 Sets (exp): bonus bij beide stukken
| Set-ID | Stukken | Setbonus |
|---|---|---|
| gearSet.gravewalker ✚ | gear.weapon.gravewalker_blade (sword) · gear.boots.gravewalker_boots (shadow_steps) | bewegingsdubbel → +1 Graveerteken (1/verdieping) |
| gearSet.bellwarden ✚ | gear.shield.bellwarden_bulwark (tower) · gear.gloves.bellwarden_gauntlets (iron_gloves) | elke 3e gevechtsronde: alle eigen slagen ×1,5 |
| gearSet.starseer ✚ | gear.weapon.starseer_spear (spear) · gear.gloves.starseer_wraps (silk_gloves) | Echo-slagen krijgen natuurlijke crit als je hoogste steen een maximum is |

### 8.5 Vervloekte items (exp)
| ID | Basis | Effect | Vloek |
|---|---|---|---|
| gear.cursed.hungry_blade ✚ | axe | +40% ATK | −3% max HP per gewonnen gevecht (run-blijvend) |
| gear.cursed.glass_buckler ✚ | buckler | +15% Evasion | elke ontvangen treffer: −1 Def tot het einde van het gevecht |
| gear.cursed.gamblers_gloves ✚ | silk_gloves | elke natuurlijke max: +1 Asgloed (budget 1/gevecht) | elke 1: 3 schade aan jezelf |
| gear.cursed.heavy_greaves ✚ | moss_treads | +6 Regen | Padsteen-som −1 (min 2) |

---

## 9. Relics (meta, 4 slots) [H] systeem
**Verkrijging (D39):** uitsluitend via de Taxateur (`meta.appraiser`) met Relikwiescherven. Geen enkele
runbron (drop, vakje, event, winkel, beloning, Teken) geeft een relic; relics zijn alleen tijdens een run
*actief* via de loadout. ContentValidator-regel CV-14.
Types [A]: **Kroon** (aanval) · **Zegel** (verdediging) · **Kelk** (herstel) · **Talisman** (worp/bord).
Sterren ☆1/☆2/☆3 = `amount` ×1,0/×1,5/×2,0 (niet voor effecten zonder getal; die krijgen ☆-varianten in
`balance.perStar`). Resonantie-tags: §0.5, BALANCING §10.

| ID | Type | Naam | Pack | Δ | Zeld. | Effect (☆1) | Resonantie | Budget |
|---|---|---|---|---|---|---|---|---|
| relic.ember_crown | Kroon | Sintelkroon | core | — | common | +6% ATK | — | — |
| relic.wolf_fang | Kroon | Wolfstand | core | — | uncommon | +6% Crit Rate | crit | — |
| relic.splinter_one | Kroon | Splinter van Eén | core | — | rare | elke gegooide 1 (Slag): die slag + ATK × 0,5 | dice | — |
| relic.mourning_crown | Kroon | Rouwkroon | core | — | legendary | onder 30% HP: +0,3 Speed en +20% ATK | risk | — |
| relic.iron_seal | Zegel | IJzeren Zegel | core | — | common | +2 Def (was +3, F6-10) | — | — |
| relic.mist_seal | Zegel | Nevelzegel | core | — | uncommon | +5% Evasion | — | — |
| relic.thorn_seal | Zegel | Doornzegel | core | — | rare | +12% Counter | — | — |
| relic.last_stand | Zegel | Laatste Wake | core | — | legendary | een dodelijke klap → overleef met 1 HP | risk | 1/run |
| relic.cup_moss | Kelk | Moskelk | core | — | common | +2 Regen | sustain | — |
| relic.cup_blood | Kelk | Bloedkelk | core | — | uncommon | +4% Lifesteal | sustain | — |
| relic.cup_deep | Kelk | Diepe Kelk | core | — | rare | +1 drankjescapaciteit | sustain | — |
| relic.cup_pilgrim | Kelk | Pelgrimskelk | core | — | legendary | de Poort passeren → heal 20% | sustain | — |
| relic.twin_coin | Talisman | Tweelingmunt | core | — | uncommon | bewegingsdubbel → +1 willekeurige stat-stap (BALANCING §4.4) | dice | 3/verdieping |
| relic.seven_star | Talisman | Zevenster | core | — | rare | bewegingssom 7 → +15 goud | dice | goudbudget |
| relic.builder_eye | Talisman | Bouwmeestersoog | core | — | rare | Bouwveld +1 baken | — | — |
| relic.chain_link | Talisman | Kettingschakel | core | ✎ | legendary | de Slagrij-groei van verdieping 4 gaat bij de start in (start 4 slots; max blijft 5/6) (D19) | dice | — |
| relic.void_eye | Talisman | Oog van de Leegte | exp | — | mythic | kies de waarde van één Padsteen (requires diceControl) | dice | 1/verdieping |
| relic.snake_skin | Talisman | Slangenleer | exp | — | rare | Slangenogen telt ook als Dubbel Zes (requires wayRites) | dice | — |
| relic.blood_contract | Kroon | Bloedcontract | exp | — | mythic | alle schade ×1,4; −1% HP per eigen slag | risk | — |
| relic.ashflood_crown | Kroon | Kroon van Asvloed | exp | — | mythic | max Wegrite-ladingen 6 (requires wayRites) | combo | — |
| relic.ashen_scepter | Kroon | Asscepter | exp | ✚ | rare | Slagrites ≥ Drieling +0,4 mult | combo | — |
| relic.storm_crown | Kroon | Stormkroon | exp | ✚ | rare | Keten-maximum 100% | element | — |
| relic.hourglass_crown | Kroon | Zandloperkroon | exp | ✚ | rare | elke gevechtsronde +5% ATK (max +40%) | — | — |
| relic.frost_seal | Zegel | Vorstzegel | exp | ✚ | rare | Bevroren duurt 2 rondes (niet bij bazen) | element | — |
| relic.mirror_seal | Zegel | Spiegelzegel | exp | ✚ | uncommon | counterslagen gebruiken je hoogste steen; Counter −5% | crit | — |
| relic.ward_seal | Zegel | Wachtzegel | exp | ✚ | rare | schild vervalt niet aan het rondeeinde (max 20% max HP) | sustain | — |
| relic.gambler_seal | Zegel | Gokkerszegel | exp | ✚ | uncommon | Gokkerskrocht: een bust kost de helft van de inzet | risk | — |
| relic.cup_ember | Kelk | Sintelkelk | exp | ✚ | uncommon | per Brand-stapel op de vijand: heal 1 per ronde (heal-plafond) | element | — |
| relic.cup_reroll | Kelk | Asgloedkelk | exp | ✚ | rare | +1 max Asgloed (requires emberRerolls) | dice | — |
| relic.cup_ash | Kelk | Askelk | exp | ✚ | uncommon | een drankje geeft ook +1 Asgloed (requires emberRerolls) | sustain | 1/gevecht |
| relic.cup_patience | Kelk | Geduldskelk | exp | ✚ | uncommon | vanaf gevechtsronde 4: Regen +4 | sustain | — |
| relic.compass_rose | Talisman | Windroos | exp | ✚ | rare | ±1 op de bewegingssom (requires diceControl) | dice | 1/verdieping |
| relic.omen_bone | Talisman | Voortekenbeen | exp | ✚ | rare | ontgrendelt het Voortekenslot bij de start, met een Voortekensteen (requires omenDie) | dice | — |
| relic.prism_shard | Talisman | Prismascherf | exp | ✚ | legendary | straten mogen één gat hebben (zoals `die.prism`, niet stapelend) | combo | — |
| relic.heirloom_chain | Talisman | Erfketen | exp | ✚ | rare | Erfstenen beginnen met +1 extra gravure (boven het smidse-maximum, max +3 totaal) | dice | — |
| relic.merchant_coin | Talisman | Handelsmunt | exp | ✚ | uncommon | de Smous biedt 1 extra steen aan | — | — |

---

## 10. Gezellen [H] systeem
| ID | Naam | Pack | Rol | Vaardigheid (cooldown in rondes) | Passief | Unlock |
|---|---|---|---|---|---|---|
| pet.ash_raven | Askraai | core | schade | bij een rite ≥ Paar en klaar: pik = 60% ATK (cd 2) | +3% Crit Rate | default |
| pet.grave_hound | Grafhond | core | controle | brul: vijand volgende ronde −1 steen (min 1; baas: −1 waarde) (cd 4; was 3, F6-11) | +5% max HP | reachFloor(5) |
| pet.candle_moth | Kaarsmot | core | herstel | heal 8% max HP (cd 4) | elke gegooide 1 → +1 HP (max 3 per ronde; heal-plafond) | winStage(stage.gravefields) |
| pet.mirror_cat | Spiegelkat | exp | counter | elke 3e ronde: de volgende counter is gegarandeerd (cd 3) | counterslagen ×1,2 | ach.counter_50 |
| pet.dice_beetle | Dobbelkever | exp | dobbelsteen | bij een bewegingsdubbel: de vaardigheid is direct klaar; vaardigheid: je laagste Slagsteen deze ronde = je hoogste (cd 4) | — | ach.doubles_100 |
| pet.cinder_snake | Sintelslang | exp | element | eerste eigen slag van elk gevecht geeft Brand (requires elements); vaardigheid: Brand +1 stapel (cd 3) | — | ach.burn_kill |
Niveau 1–10: +8% op getallen per niveau (BALANCING §9).

---

## 11. Events [H] type · [A]/[X] inhoud
| ID | Naam | Pack | Soort | Opties (exact) |
|---|---|---|---|---|
| event.lost_pilgrim | De Verdwaalde Pelgrim | core | goed | A: heal 20% · B: 30 goud |
| event.candle_window | Kaars in het Raam | core | goed | A: zegen (1 uit 2) |
| event.forgotten_grave | Vergeten Graf | core | goed | A: gear (ongewoon+) · B: graven (50%: zeldzame steen · 50%: −15% HP) |
| event.singing_well | De Zingende Put | core | goed ✎ | A: +1 drankjeslading · B: +1 Graveerteken |
| event.old_smith | Oude Smid | core | goed | A: gear-zeldzaamheid +1 · B: één Slagsteen herschikken + graveren |
| event.raven_gift | Kraaiengift | core | goed | A: 25 goud |
| event.toll_gate | Tolpoort | core | slecht | A: betaal 30 goud · B: −15% HP |
| event.chain_curse | Ketenvloek | core | slecht | `modifier.curse_slow` voor 2 verdiepingen · uitweg: betaal 50 goud |
| event.ash_rain | Asregen | core | slecht | −10% HP |
| event.thief | Diefstal | core | slecht | A: verlies 25% goud · B: gevecht tegen `enemy.thief` (winst: goud terug + 20) |
| event.withered_blessing | Verdorde Zegen | core | slecht | A: verlies een willekeurige zegen · B: −20% HP |
| event.shadow_grows | Schaduw Groeit | core | slecht | +1 schaduw (verdieping ≥ 3, mag de 5e zijn); anders −10% HP |
| event.crooked_dice | De Scheve Teerling | core | slecht | A: een willekeurige Slagsteen: hoogste vlak −1 · B: betaal 40 goud |
| event.chain.lost_die_1 | De Verloren Teerling I ✚ | exp | keten | vind een fragment (keten start); A: volgen · B: negeren (keten stopt) |
| event.chain.lost_die_2 | De Verloren Teerling II ✚ | exp | keten | (≥ 2 verdiepingen later, op een Voorteken) A: −15% HP voor een tweede fragment · B: stoppen + 40 goud |
| event.chain.lost_die_3 | De Verloren Teerling III ✚ | exp | keten | (verdieping ≥ 8) beloning: `die.soul` of 2 Graveertekens + 60 goud |
| event.gravefields.mourners | Rouwstoet ✚ | exp | goed (Stage 1) | A: loop mee (+1 zegen, −10% HP) · B: groet (+15 goud) |
| event.abbey.drowned_bell | De Verdronken Klok ✚ | exp | slecht (Stage 2) | luiden: alle vijanden deze verdieping trait.toll; beloning: +1 Teken (keuze) |
| event.crater.falling_star | Vallende Ster ✚ | exp | goed (Stage 3) | A: vang hem (zeldzame steen) · B: wens (+1 relic-scherf, uitbetaald bij de afrekening; D39) |
| event.ashrose.thorn_garden | Doornentuin ✚ | exp | slecht (Stage 4) | A: −20% HP · B: een Slagsteen: 2 vlakken −1 |
| event.lore.dicewielder | De Eerste Dobbelaar ✚ | exp | lore | ontgrendelt `lore.first_wielder`; A: +1 Graveerteken |
| event.wager | De Weddenschap ✚ | exp | risico | gooi je Slagrij: rite ≥ Drieling → 60 goud · anders −20% HP; C: weigeren |
| event.forge_spirit | Smeedgeest ✚ | exp | goed | A: herschik 2× · B: verwijder een vloek-vlak (`face.curse` → plain) |

---

## 12. Tekens (`upgrade.*`), EXP; bronnen: D24
| ID | Naam | Effect | Plafond |
|---|---|---|---|
| upgrade.face_engrave | Vlakgraveur | +2 Graveertekens | Graveertekens max 3 |
| upgrade.face_chisel | Vlakbeitel | een vlak → speciaal vlak (🛡/👑, EXP: ★ niet) | +1 speciaal vlak per steen |
| upgrade.element_inlay | Elementinleg | een vlak → 🔥/❄/⚡ (requires elements) | 1 per steen |
| upgrade.rite_initiation | Rite-inwijding | een Slagrite +0,2 mult | +0,6 per rite |
| upgrade.ember_cup | Asbeker | +1 max Asgloed (requires emberRerolls) | max 4 |
| upgrade.glowing_reroll | Gloeiende Reroll | een reroll die hoger uitvalt → die slag +20% (requires emberRerolls) | — |
| upgrade.prune | Snoeien | een steen vernietigen → +1 Graveerteken | — |
| upgrade.barter | Ruil | −1 drankjescapaciteit ↔ +1 max Asgloed (requires emberRerolls) | — |
| upgrade.sixth_finger | Zesde Vinger | Slagrij-max 6 en +1 slot | 1× per run |

---

## 13. Meta: Training, Smidse/Erfstenen, Taxateur, gezelniveaus
| ID | Naam | Pack | Effect | Kosten |
|---|---|---|---|---|
| meta.training.atk | Training: Kracht | core | +2% ATK per niveau (20 niveaus) | BALANCING §9 |
| meta.training.hp | Training: Uithouding | core | +3% max HP per niveau | idem |
| meta.training.def | Training: Weerstand | core | +0,5 Def per niveau | idem |
| meta.training.acc | Training: Vizier | core | +1 Accuracy per niveau | idem |
| meta.training.crit | Training: Instinct | core | +0,5% Crit Rate per niveau | idem |
| meta.forge.heirloom_1 ✚ | Erfslot I | core | 1 Erfsteen | 0 (standaard: Benen) |
| meta.forge.heirloom_2 ✚ | Erfslot II | core | 2e Erfsteen | ach.first_win |
| meta.forge.heirloom_3 ✚ | Erfslot III | core | 3e Erfsteen | winStage(stage.drowned_abbey) |
| meta.forge.engrave ✚ | Erfgravure | core | +1 gravure op een Erfsteen (max +2 per steen) | BALANCING §9 |
| meta.appraiser | Taxateur | core | relic: kies 1 uit 3 | 10 scherven |
| meta.pet_level.ash_raven ✚ · meta.pet_level.grave_hound ✚ · meta.pet_level.candle_moth ✚ · meta.pet_level.mirror_cat ✚ · meta.pet_level.dice_beetle ✚ · meta.pet_level.cinder_snake ✚ | Gezeltraining | core/exp | niveau 1–10 | BALANCING §9 |
| meta.metagear | Permanente uitrusting | **lab** | E7 | — |

**Erfsteen-pool** (`heirloom.*`, types die je in een Erfslot kunt smeden):
| ID | Steen | Unlock |
|---|---|---|
| heirloom.bone ✚ | die.bone | default |
| heirloom.iron ✚ | die.iron | default |
| heirloom.blessed ✚ | die.blessed | ach.first_win |
| heirloom.broken ✚ | die.broken | ach.broken_six |
| heirloom.crown ✚ | die.crown | winStage(stage.drowned_abbey) |
| heirloom.lead ✚ | die.lead (exp) | ach.high_roller |
| heirloom.hourglass ✚ | die.hourglass (exp) | ach.long_fight |
Smeden kost Sintels (BALANCING §9); omsmeden naar een ander type behoudt de gravures op dezelfde
vlakindexen.

---

## 14. Ontgrendelingen (overzicht)
| Wat | Vereiste |
|---|---|
| stage.drowned_abbey · stage.star_crater | win de vorige Stage |
| stage.ashrose_garden | ascension(3) op een willekeurige Stage |
| Baasvarianten (sixless_king, countess_mirrorsea, the_unrolled, withered_gardener) | ach.boss_slayer_1 / _2 / _3 / _4 (win de Stage-baas 3×) |
| Relic-pool tier 1 / 2 / 3 / 4 (common / uncommon / rare+legendary / mythic) | default / ach.first_win / winStage(stage.drowned_abbey) / ascension(3) |
| Legendarische gear in de drop-pool | versla een baas (ach.first_boss); tot Fase 7 wordt een legendarische drop zeldzaam (F5-41) |
| Gezellen | §10 |
| Dobbelstenen | §5.2 `unlock`; tot Fase 7 droppen alleen stenen met `unlock: default` (F5-42) |
| Erfsteen-types | §13 |
| Startopties | §15 |
| Asniveau n+1 voor Stage s | win Stage s op Asniveau n |
| Dagelijkse seed | ach.first_win |

## 15. Startopties (`start.*`), EXP; kies er 1 bij Nieuwe Run
| ID | Naam | Effect | Unlock |
|---|---|---|---|
| start.extra_die ✚ | Extra Steen | een Gebroken Steen in je reserve | ach.first_win |
| start.purse ✚ | Beurs | +50 goud | ach.gold_hoard |
| start.blessing ✚ | Ochtendgebed | een willekeurige gewone zegen | ach.blessings_20 |
| start.potion ✚ | Veldfles | +1 drankjeslading (boven de capaciteit, eenmalig) | ach.potion_saver |
| start.engraver ✚ | Graveerkist | 2 Graveertekens | ach.engrave_30 |
| start.blood_pact ✚ | Bloedpact | Bloedsteen in plaats van een Benen Steen; +20 goud | ach.low_hp_win |

## 16. Prestaties (`ach.*`), EXP; offline, lokaal
| ID | Voorwaarde | Ontgrendelt |
|---|---|---|
| ach.first_boss ✚ | versla een baas | legendarische gear in de pool |
| ach.first_win ✚ | win een run | heirloom_2, heirloom.blessed, start.extra_die, relic-tier 2, dagelijkse seed |
| ach.boss_slayer_1 ✚ | versla De Bleke Tollenaar 3× | boss.sixless_king |
| ach.boss_slayer_2 ✚ | versla Moeder der Ketenen 3× | boss.countess_mirrorsea |
| ach.boss_slayer_3 ✚ | versla De Gedoofde Ster 3× | boss.the_unrolled |
| ach.boss_slayer_4 ✚ | versla De Asroosmoeder 3× | boss.withered_gardener |
| ach.pairs_100 ✚ | gooi 100 Paren (totaal) | die.twin |
| ach.five_kind ✚ | gooi een Vijfling | die.star |
| ach.crown_straight ✚ | gooi een Kroonstraat | die.prism |
| ach.wayrites_50 ✚ | vorm 50 Wegrites | die.omen |
| ach.long_fight ✚ | win een gevecht dat ≥ 10 rondes duurt | die.hourglass, heirloom.hourglass |
| ach.echo_100 ✚ | 100 Echo-slagen | die.echo |
| ach.full_lap_7 ✚ | voltooi een verdieping in 2 beurten | die.compass |
| ach.low_hp_win ✚ | versla een baas met ≤ 10% HP | die.cursed, start.blood_pact |
| ach.gold_hoard ✚ | heb 300 goud tegelijk | die.gold, start.purse |
| ach.broken_six ✚ | 3 Gebroken Stenen tegelijk op 6 | heirloom.broken |
| ach.high_roller ✚ | één slag ≥ 200 schade | heirloom.lead |
| ach.counter_50 ✚ | 50 counters in één run | pet.mirror_cat |
| ach.doubles_100 ✚ | 100 bewegingsdubbels (totaal) | pet.dice_beetle |
| ach.burn_kill ✚ | dood een baas met Brand | pet.cinder_snake |
| ach.blessings_20 ✚ | 20 zegeningen in één run | start.blessing |
| ach.potion_saver ✚ | win een Stage zonder drankjes | start.potion |
| ach.engrave_30 ✚ | 30 gravures (totaal) | start.engraver |
| ach.pure_win ✚ | win een Zuivere Run | codex: lore.pure_flame |
| ach.ascension_5 ✚ | win op Asniveau 5 | lore.ash_crown |
| ach.ascension_10 ✚ | win op Asniveau 10 | lore.rekindled_star (titel) |
| ach.all_stages ✚ | win alle 4 Stages | lore.the_ring |
| ach.daily_7 ✚ | 7 dagelijkse seeds gewonnen | een cosmetische dobbelsteengloed (presentatie) |
| ach.codex_full ✚ | ontdek alle content | lore.last_page |
| ach.no_reroll_win ✚ | win zonder Asgloed te gebruiken (`expanded`) | lore.heroll_echo |

## 17. Codex en lore (`lore.*`), EXP
De Codex toont elke content-ID zodra die is **ontdekt** (gezien in een run): dobbelstenen, vlakken,
rites, relics, zegeningen, gear, vijanden, bazen, events en vakjes, met naam, effect, flavor en
statistieken (aantal gebruikt, winstkans). Lore-pagina's:
| ID | Titel | Ontgrendeld door |
|---|---|---|
| lore.first_wielder ✚ | De Eerste Dobbelaar | event.lore.dicewielder |
| lore.pale_toll ✚ | Wie tol heft | boss.pale_toll verslagen |
| lore.mother ✚ | Ketenmoeder | boss.mother_of_chains verslagen |
| lore.dead_star ✚ | Toen de ster doofde | boss.extinguished_star verslagen |
| lore.ashrose ✚ | De tuin van as | boss.ashrose_mother verslagen |
| lore.pure_flame ✚ | Zuivere vlam | ach.pure_win |
| lore.ash_crown ✚ | De askroon | ach.ascension_5 |
| lore.rekindled_star ✚ | De herontstoken ster | ach.ascension_10 |
| lore.the_ring ✚ | De Asring | ach.all_stages |
| lore.last_page ✚ | De laatste bladzijde | ach.codex_full |
| lore.heroll_echo ✚ | Een oude echo | ach.no_reroll_win |

## 18. Dagelijkse seed, modifiers en Asniveaus
| ID | Pack | Definitie |
|---|---|---|
| daily.standard ✚ | exp | de dagelijkse seed volgens D34 (zie hieronder) |

**Dagelijkse seed** (D34): seed = hash(YYYYMMDD); Stage = rotatie op dag-index
(alleen ontgrendelde Stages); 2 modifiers uit de `daily`-pool; Zuivere Run; Asniveau 0; vaste gezel
(rotatie); één poging per dag telt voor de dagstatistiek (opnieuw spelen kan, maar telt niet).

**Modifiers (`modifier.*`)**
| ID | Pack | Effect | Pools |
|---|---|---|---|
| modifier.curse_slow | core | Speed −0,2 | vloek |
| modifier.blood_moon | exp | vijanden Lifesteal 10% | daily, vloek |
| modifier.heavy_dice | exp | jouw 6-en tellen als 5 | daily, vloek |
| modifier.brittle | exp | schildvlakken −50% | daily, vloek |
| modifier.greed | exp | +50% goud, prijzen +50% | daily |
| modifier.short_road ✚ | exp | bord 20 vakjes | daily |
| modifier.echo_world ✚ | exp | iedereen +0,3 Speed | daily |
| modifier.fragile ✚ | exp | max HP −20%, goud +30% | daily |
| modifier.curse_weak ✚ | exp | −10% ATK | vloek |
| modifier.curse_bleed ✚ | exp | −2 HP per gevechtsronde | vloek |

**Asniveaus**
| ID | Pack | Definitie |
|---|---|---|
| ascension.level | exp | niveau 0–10 per Stage, cumulatieve regels (BALANCING §14); ontgrendeling: §14 |

## 19. Experimentele content (pack `lab`)
| ID | Systeem |
|---|---|
| lab.ritual_strike ✚ | E1 |
| lab.route_choice ✚ | E2 |
| lab.tile_ownership ✚ | E3 |
| lab.dice_3d ✚ | E4 (presentatie) |
| lab.endless ✚ | E5 |
| lab.lucky_shot ✚ | E6 |
| (zie §13) | E7: `meta.metagear` |
| lab.classic_time_combat ✚ | E8 |

## 20. Telling
Zie `Tools/check_catalog_ids.py`. Het resultaat van de laatste controle staat in DECISION_LOG §7.
