# CINDERDICE — Balancing v1.0

De centrale bron voor **alle formules, plafonds en startwaarden**. In code staan deze waarden in
`BalanceConfig` (data, TECH §8). Gerelateerd: [GAME_DESIGN](GAME_DESIGN.md) ·
[CONTENT_CATALOG](CONTENT_CATALOG.md) · [DECISION_LOG](DECISION_LOG.md) · [TEST_STRATEGY](TEST_STRATEGY.md).

## 0. Bewijsniveaus (status per waarde)
| Code | Niveau | Betekenis | Bijgewerkt door |
|---|---|---|---|
| **H** | Heroll | geverifieerde Heroll-regel | onderzoek |
| **A** | Aanname (theoretische balans) | ontwerpkeuze, niet gecontroleerd | ontwerp |
| **B** | Berekend (analytisch) | exact of met een verwachtingswaarde berekend met `Tools/*.py`; **nog niet in het spel gemeten** | ontwerp |
| **U** | Unit-test | de formule is in code geïmplementeerd en klopt met golden tests | Fase 2–4 |
| **S** | Simulatie | het effect op runs is gemeten met de simulator (rapport + commit-hash) | Fase 10 |
| **P** | Speeltest | bevestigd in echte speelsessies (logboek) | Fase 5+ |

**Huidige stand (Fase 3): de rite-verdeling van §5 is U; alle andere waarden zijn A of B.** Er zijn nog geen
S- of P-resultaten; de gevechtsformules van §3 worden in Fase 4 U. Een waarde gaat alleen omhoog in status met een verwijzing naar het testrapport (§16).

---

## 1. Doelen
| # | Doel | Waarde | Status | Validatie |
|---|---|---|---|---|
| G1 | Runduur (1 Stage) | 25–40 min bij 1× | A | PLAY-03 |
| G2 | Beurten per verdieping | ≈ 3,4 (24 vakjes ÷ 7) | B | U |
| G3 | Rondes per normaal gevecht (f1), **per vijand** (O-17) | 2–4 | B (§13); SIM-02 (§13.1): Grafkruiper 2,07 en Ketenknecht 2,94 binnen, Asgeest 1,74 eronder → O-17; **sinds F5-134** (Asgeest 48, Rouwwolf 54 HP; runmeting `reports/runs-2026-12-13-c986a44/`): Asgeest 2,07, Rouwwolf ≈ 2,05, Grafkruiper 2,06, Ketenknecht 2,92 | SIM-02, runs |
| G4 | Rondes per baasgevecht | 7–12 | B (§13); SIM-02 (§13.1): **niet gehaald** (5,71 rondes, winst 14,5 %) → **O-16**; met echte builds (bot `greedy`, F5-137) 3,23 rondes; **sinds F5-141** (O-16 besloten: baas-HP × 16, ATK × 0,7) **7,39 rondes, 39,0 % heldwinst** (`reports/runs-2026-12-13-greedy/BAAS_VARIANTEN.md`) | SIM-02, V-03 |
| G5 | HP-verlies per normaal gevecht (f1, zonder build) | 10–20% | **S** (§13.1: 11,7 / 18,0 / 12,2 %) | SIM-02, V-05 |
| G6 | Winstkans Stage 1, nieuw profiel | 20–35% | A; met echte builds (bot `greedy`) na F5-141 10,9 % → **O-23**; **sinds F5-144** (Schaduwwacht × 1,2, Poort 20 %) **22,9 %** (`reports/runs-2026-12-13-o16/G6_VARIANTEN.md`; `greedy` is een ondergrens) | SIM-01 |
| G7 | Winstkans Stage 1 na ~10 runs | 50–65% | A | SIM-08 |
| G8 | Winstkans per archetype | 35–60%; geen archetype > 1,3× het gemiddelde | A | SIM-03, V-02 |
| G9 | Dobbelsteen-aandeel in de schadevariatie tussen builds | ≥ 50% | A | SIM-05, V-01 |
| G10 | Geen item met winst-delta > +15 procentpunt | — | A | SIM-07, V-10 |

---

## 2. Held-basiswaarden
| Stat | Basis | Min | Plafond | Status |
|---|---|---|---|---|
| Max HP | 120 | 1 | — | A |
| ATK | 10 | 1 | — | A |
| ATK Speed | 1,0 | 0,5 | 2,0 | A |
| Crit Rate | 5% | 0 | 75% (totale crit-kans per slag) | A |
| Crit DMG | ×1,5 | ×1,0 | ×3,0 | A |
| Defense | 1 | 0 | zie §3.3 | A |
| Accuracy | 0 | 0 | — | A |
| Evasion | 3% | 0 | 50% | A |
| Lifesteal | 0% | 0 | 25% | A |
| HP Regen | 0 per ronde | 0 | heal-plafond §3.5 | A |
| Counter ATK | 0% | 0 | 40% | A |
| Kill Recovery | 0% | 0 | 25% | A |
| Slagrij | 3 slots | — | 5 (`core`) / 6 (`expanded`) | A |
| Drankjes | 2 ladingen, capaciteit 2 | — | capaciteit 4 | A |
| Asgloed (`expanded`) | 2, max 2 | 0 | max 4 | A |
| Graveertekens | 0 | 0 | 3 | A |

---

## 3. Gevechtsformules (Dobbelslag)

### 3.1 Volgorde
Zie GAME_DESIGN §6.1. Een slag volgt de StrikeResolver-volgorde in §3.2–3.4.

### 3.2 Slagschade
```
basis        = ATK × waarde / 3,5                                     (waarde = definitieve waarde 0–9)    A
mult         = (riteMult_scorend + Σ additieve mult) × Π multiplicatieve effecten                              A
mult         = min(mult, multCap)        multCap = 6 (core) / 8 (expanded)                                    A
crit         = natuurlijk maximum  OF  rng < min(CritRate, 0,75)                                               A (D20)
voor-Def     = basis × mult × (crit ? min(CritDMG, 3,0) : 1) + platte slagbonussen                              A
na-Def       = max(voor-Def × 0,25 , voor-Def − Def_doel)                                                       A
na-schild    = na-Def − geabsorbeerd schild
schade       = afronden(na-schild)  [half away from zero];  min 1 als waarde ≥ 1;  0 als waarde = 0           A
```
- Niet-scorende stenen: riteMult = 1,0 (wel additieve en multiplicatieve effecten).
- Echo: basis met de waarde van de hoogste steen (of `die.echo` × 1,5), riteMult 1,0, geen natuurlijke
  crit (D29).
- Counter: basis met de waarde van de laagste **slaande** steen van deze ronde, riteMult 1,0, geen natuurlijke crit;
  kans bij elke ontvangen slag, raak of mis (F4-9).
- Crit-bereik (`critRangeAdd`): waarde ≥ natuurlijk max − n is crit, maar mist wel en is geen natuurlijk maximum (F4-8).
- Een 0-slag is een slag met 0 schade (F4-18). Lifesteal over schade aan HP na schild, zonder overkill (F4-23).
- Kroonvlak +0,5 telt op in de rite-mult van alle scorende stenen (F4-10).
- Keuze van de rite en de ★: verwachte ruwe schade vóór Def, crit en treffen, met per-steen-mults (F4-15).

### 3.3 Treffen en verdediging
```
trefkans     = clamp(0,95 + (Acc_aanvaller − Eva_doel×100) / 100 ; 0,40 ; 1,00)                               A
natuurlijk maximum mist nooit                                                                                   A
Defense      = platte aftrek per ontvangen slag, met een bodem van 25% van voor-Def                             A
Def-waarschuwing: ContentValidator waarschuwt als vijand-Def > 60% van de gemiddelde held-slag op die verdieping  A
```
**Waarom plat per slag (D14):** lage waarden worden door Defense grotendeels weggevaagd, hoge niet. Dat
maakt gravure en hoge stenen nuttig tegen pantser, en breedte nuttig tegen ontwijking.

### 3.4 ATK Speed, initiatief en Echo
```
initiatief   = hoogste Speed slaat eerst; gelijk → held                                                        A
echoAcc     += (Speed − 1,0) aan het begin van elke ronde (alleen als Speed > 1,0)                              A
zolang echoAcc ≥ 1,0:  +1 Echo-slag, echoAcc −= 1,0   (max 1 Echo per ronde)                                    A
Speed < 1,0: geen straf behalve het initiatief                                                                  A
```

### 3.5 Healing
```
drankje        = 30% max HP (Tollenaar fase 1: × 0,5); 1 per ronde; tussen rondes                              A
capaciteit     = 2 (+1 `relic.cup_deep`; −1 `upgrade.barter`) · min 1, max 4; `start.potion` eenmalig erboven      A
herstel        = +1 lading bij het passeren van de Poort (tot de capaciteit)                                    H concept / A waarde
Poort          = heal 20% max HP bij passeren (sinds F5-144, O-23; eerder 10%) (Asniveau 9: 0)                  A
passieve heal per ronde (Lifesteal + Regen + triggered heals) ≤ 15% max HP; het overschot vervalt (D28);
  geldt voor beide kanten (F4-4)                                                                                 A
Kill Recovery  = KR × max HP bij een kill (buiten het plafond, max 25%)                                         A
overheal       = niet mogelijk; schild is de enige tijdelijke buffer                                            A
```

### 3.6 Schild
`schild` absorbeert schade vóór HP; vervalt aan het einde van de ronde (tenzij `relic.ward_seal`: blijft,
max 20% max HP). Schildvlak: definitieve waarde × 2 (× 1,5 met Torenschild), in stap 7; de steen slaat ook (F4-17). **A**

### 3.7 Statuseffecten
| Status | Scope | Effect | Stapels | Status |
|---|---|---|---|---|
| Schroei (`trait.scorch`) | core | per stapel 2 × verdiepingsschaal schade aan rondestart, 2 rondes; negeert Def, schild absorbeert (F4-14) | max 3 | A |
| Ketenvloek (`modifier.curse_slow`) | core | Speed −0,2 | — | A |
| Brand | exp | per stapel: 2 + 10% van de ATK van de bron per ronde, 2 rondes (verversen) | max 3 | A |
| Bevroren | exp | het doel verliest volgende ronde zijn hoogste steen (baas: −1 waarde op alle stenen) | — | A |
| Keten | exp | overkill → schade aan het begin van het volgende gevecht, max 50% max HP van het nieuwe doel | — | A |
| Schaduw | exp | Def −3, 2 rondes | max 2 | A |

### 3.8 Sudden death (O-3, V-04)
**Besloten (O-3, F5-135, 2026-12-13): behouden als vangnet.** Releaserun `c986a44`: 1 van 68.852 gevechten haalt ronde 12; uit-zetten verandert niets.
Vanaf gevechtsronde 12 (baas: 20): beide kanten +15% schade per ronde (lineair cumulatief: factor
1 + 0,15 × (ronde − startronde + 1), F4-11; multiplicatief na
multCap). **A — open balansvraag, wordt beslist met SIM-04.** Voorlopig gebruikersbesluit (O-3, issue 7): de
huidige waarden blijven (aan, 12/20, +15 %); dat is geen bevestiging dat ze optimaal zijn. Tot de definitieve beslissing zijn alle drie de
waarden (`suddenDeath.enabled`, `.startRound`/`.bossStartRound`, `.stepPct`) instelbaar in BalanceConfig;
`suddenDeath.mode` is `linear` (F4-11, enige modus).
Voorlopige SIM-04-meting (stap 10, `reports/sim-2026-12-03-5a587fb/`, INT-05-matrix, 20 herhalingen per cel, dezelfde seeds per
variant): bij gewone vijanden (verdieping 5) verandert de huidige variant 12/20 de uitkomst in 0,4 % (core) en 0,1 % (expanded) van de
gevechten tegenover *uit*; gevechten langer dan 12 rondes: 11,8 % (core) en 8,4 % (expanded), boven het SIM-04-doel van < 5 %, vooral
door de Vuist-rij (58 % bereikt sudden death, winst ±19 %) en in core de Tweeling-rij (24 %). Bij bazen (verdieping 10) bereikt geen enkel
gevecht ronde 20: de held verliest eerder (winst 4,8 % core, 5,6 % expanded), dus geen enkele variant verandert daar iets. Geen besluit:
O-3 wordt definitief beslist na de runs van Fase 5 (F4-87 c).

---

## 4. Statwaarden van content

### 4.1 Zegeningen en relics
Zie de effecten in CATALOG §7 en §9 (status A). Relic-sterren: ×1,0 / ×1,5 / ×2,0. Relics zitten in
geen enkele runbeloningstabel (D39); hun kracht wordt alleen via de meta-economie (§9) gedoseerd.

### 4.2 Gear-basiswaarden (gewoon, verdieping 1)
| Stat | Waarde | Status |
|---|---|---|
| ATK | +3 | A |
| Speed | +0,10 | A |
| Crit Rate | +3% | A |
| Def | +1 | A |
| Evasion | +3% | A |
| Lifesteal | +2% | A |
| Regen | +2 | A |
| Kill Recovery | +3% | A |
| Counter | +5% | A |

### 4.3 Archetype-regel [H]
Versterkte stat ×1,2, verzwakte stat ×0,8; HP en Evasion ×1,1 / ×0,9. **H**

### 4.4 Stat-stap (`statUp(random)`, o.a. `relic.twin_coin`)
Uniform één van: ATK +1 · max HP +6 · Def +1 · Speed +0,05 · Crit +1% · Crit DMG +0,05 · Evasion +1% ·
Lifesteal +1% · Regen +1 · Counter +2% · Kill Recovery +1% · Accuracy +2. Stats op hun plafond worden
overgeslagen. Budget: 3 per verdieping per bron. **A**

---

## 5. Dobbelstenen en rites (Berekend)
Script: `Tools/combo_odds.py` (beste Slagrite volgens §3.2, standaard d6's, alle worpen opgesomd).
**Status U (Fase 3):** de ComboDetector levert over alle 6ⁿ worpen (n = 1..5) exact dezelfde verdeling als het
script (fixture `combo_odds.json`), en een Monte Carlo van 10⁵ worpen via de RollPipeline ligt binnen ±0,5 pp
(`ComboDetectorTests`, UT-COMBO-05..06). De schadeformule zelf (§3) volgt in Fase 4.

| Stenen | E[Σ waarde × riteMult] | Factor t.o.v. zonder rites | Rite-verdeling | Status |
|---|---|---|---|---|
| 3 | 12,19 | ×1,16 | geen 44% · Paar 42% · K.Straat 11% · Drieling 3% | U |
| 4 | 18,25 | ×1,30 | Paar 44% · K.Straat 22% · geen 11% · Drieling 9% · Twee Paar 7% · G.Straat 6% · Viering 0,5% | U |
| 5 | 25,92 | ×1,48 | Twee Paar 23% · K.Straat 21% · Paar 19% · Drieling 15% · G.Straat 12% · Vol Huis 4% · Kroonstraat 3% · Viering 2% | U |

Gevolg: een slot is +50% (3→4) en +42% (4→5) rondeschade. Daarom is slotgroei vast in de run ingebouwd
(D19) en zijn extra slots zeldzaam. **B**

**E[waarde] per steen** (vóór Def, zonder effecten): Benen 3,50 · IJzer 3,50 · Gebroken 3,17 · Bloed 5,50 ·
Goud 3,50 (×0,75) · Gezegend 2,67 (+ schild ≈ 2,3 per ronde) · Kroon 2,83 (+0,5 mult op 1/6) · Spiegel
= max van de andere · Sintel 3,00 · Vorst 3,33 · Storm 3,33 · Vervloekt 3,50 · Ster ≥ 3,5 · Ziel 2,5 (+2 max) ·
Lood 5,00 · Zandloper 3,5 + (ronde − 3). **B**

---

## 6. Zeldzaamheid en schaal
| Zeldzaamheid | Stat-mult | Bonusregels (gear) | Prijs-mult | Status |
|---|---|---|---|---|
| Gewoon | ×1,0 | 0 | ×1,0 | A |
| Ongewoon | ×1,35 | 1 | ×1,6 | A |
| Zeldzaam | ×1,8 | 2 | ×2,8 | A |
| Legendarisch | ×2,4 | 2 + uniek | ×4,5 | A |
| Mythisch (relics, stenen) | — | uniek | — | A |
```
gearStat(f, s) = basis × rariteitMult × (1 + 0,12 × (f − 1)) × stageFactor[s]^0,6                              A
```
**Gear-regels (F5-39..F5-41):**
- **Primaire regel:** `gearStat` met de primaire stat van de basis. Een basis zonder primaire stat (de dolk) krijgt geen
  primaire regel.
- **Bonusregels:** het aantal uit de tabel hierboven; de stats uniform zonder teruglegging uit de negen stats van §4.2,
  zonder de primaire stat en zonder dubbele (zonder primaire stat: alle negen). Waarde: dezelfde formule `gearStat`.
- **Opslag:** `amountMilli = roundHalfAwayFromZero(gearStat × 1000)`; `stageFactor^0,6` zonder libm
  (`Numerics.rationalPower`). Exact halve duizendsten komen voor, bijv. Crit/Evasion/Kill Recovery ongewoon f=1:
  0,03 × 1,35 = 0,0405 → 41; Counter ongewoon f=1: 0,05 × 1,35 = 0,0675 → 68.
- De **archetypefactor** (§4.3) zit niet in de regel; die geldt alleen in de stat-stack (F4-50).
- **Trekvolgorde** (stream `rewards`): zeldzaamheid → slot (uniform, elk 25 %) → basis (uniform binnen het slot) of uniek
  item → bonusregels.
- **Legendarisch (tijdelijk, F5-41):** zonder ready én ontgrendeld uniek item (CATALOG §14: `ach.first_boss`) wordt een
  legendarische trekking zeldzaam. Tot het ontgrendelingssysteem (Fase 7) is de effectieve verdeling van §8.1:
  1–3: 70/25/5/0 · 4–6: 45/38/17/0 · 7–9: 25/40/35/0 · 10: 10/35/55/0 (gewoon/ongewoon/zeldzaam/legendarisch, %).

---

## 7. Vijanden en bazen

### 7.1 Schaal
```
stageFactor     = [1,0 ; 1,9 ; 3,4 ; 4,6]                                                                     A
vijandHP(f,s)   = basisHP  × (1 + 0,18 × (f − 1)) × stageFactor[s]                                            A
vijandATK(f,s)  = basisATK × (1 + 0,15 × (f − 1)) × stageFactor[s]^0,8                                         A
vijandDef(f,s)  = basisDef + ⌊(f − 1)/3⌋ + (s − 1) × 2                                                        A
Regen/schroei-traits × (1 + 0,15 × (f − 1))                                                                   A
```
### 7.2 Stenen
Schaduwwacht (`scaling.shadow`): Stage-basis (`scaling.stageBase`, F5-134) × 1,2 HP/ATK (sinds F5-144, O-23; eerder × 1,5), Def basis (afgerond) + 1, Eva 0, Speed 1,0,
3 × `die.enemy.d6`, geen traits; Kampioen (`scaling.champion`): een Stage-vijand × 1,25 HP/ATK, + 1 steen (zijn laatste)
(CATALOG §3.1, F4-61). **A**
Dief (`scaling.thief`, sinds stap 5.6-4): Stage-basis × 0,8 HP/ATK, Def 0 (absoluut), Eva 0,15,
Speed 1,3, 2 × `die.enemy.d6`, traits `trait.flee` (CATALOG §3.1, F5-82; gekozen lezing F5-92 T1: `enemy.thief` blijft
stub en staat in geen Stage-pool). Gespeeld sinds 5.6-6 (F5-96 D-1): HP en ATK met de verdiepings- en Stage-factoren
(zoals de Schaduwwacht), Def altijd 0, zonder verdiepings- of Stage-stap. Bij winst: het afgenomen goud terug +
`winBonus` (20, in de `balance` van `event.thief`, F5-96 D-3); alleen de 20 telt in `goldEarned`. **A**

**Eventgetallen (sinds stap 5.6-4, F5-78 E1):** de getallen van de twaalf CORE-events staan in de `balance` van hun
record (CATALOG §11), de prijzen in hun `event`-payload; CV-20 eist precies de getallen die de handler leest. **Risico
(F5-92 T5):** de NL- en EN-teksten noemen dezelfde getallen letterlijk; een balanswijziging van een eventgetal of
-prijs vraagt dus ook een tekstwijziging (afgedekt door `EventContentTests`, die tekst en spec samen vastleggen).
Hetzelfde geldt sinds F5-94 voor `structure.blessingChoiceCount` (3): de NL- en EN-tekst van de Zegenschrijn noemen het
aantal letterlijk; `LocCleanupTests` laat een balanswijziging zonder tekstwijziging falen. Sinds stap 5.6-5 (F5-95 B-5)
is ook `floors` van `event.chain_curse` (2) gekoppeld: de savegame-invariant staat 1…`RunCurse.floors` (2) toe, dus een
andere waarde vraagt eerst een besluit over de invariant; `EventRunTests` (UT-EVT-21) laat een afwijking falen. Sinds
stap 5.6-6 (F5-96 D-3) staat ook `winBonus` (20) van `event.thief` in de content; de NL- en EN-tekst noemen "+ 20"
letterlijk (`EventContentTests`). De Ketenvloek geeft in elk gevecht Speed `statuses.curseSlow.speed` (−0,2) en stapelt
niet met de status van Ijzige aanraking: samen hoogstens −0,2 (F5-96 D-4).
Sinds Fase 6 (F6-2) geeft de status Scherp (`keen`, van de Tweelingdolk na een dubbel op het pad) het volgende gevecht
Crit Rate `statuses.keen.critRate` (+0,15), het hele gevecht; de status stapelt niet en is daarna op. De NL- en EN-tekst
van de Tweelingdolk noemen "+15%" letterlijk.

Normaal 2 · Schaduwwacht/Elite/Kampioen 3 (Kampioen: basis + 1) · Baas 3–4 (CATALOG §4). Normale
vijanden: geen rites. Bazen: Slagrites, Crit 5%. Vijanden: `enemy.critRate` 0, `enemy.critDmg` ×1,5 (D20, F4-25). **A**

### 7.3 Elites (exp)
Stage-vijand × 1,4 HP/ATK + 1 affix + 3 stenen. **A**

### 7.4 Bazen (D21)
**Stage-basis (F5-134):** de Schaduwwacht, de Dief en de baas rekenen met een vaste basis per Stage in
`scaling.stageBase` (HP, ATK, Def): de poolgemiddelden van stap 5.10, Grafvelden 48,75/5,25/1,25, Verdronken Abdij
51,75/5,25/0,75, Sterrenkrater 64/5,75/1,25. Het afstellen van één Stage-vijand verandert die drie dus niet. **A**
```
baasHP   = basisHP van de Stage (`scaling.stageBase`) × (1 + 0,18 × 9) × stageFactor × 16 × (1 + 0,05 × schaduwen)         A (B-gecontroleerd §13)
baasATK  = basisATK van de Stage × (1 + 0,15 × 9) × stageFactor^0,8 × 0,7 × (1 + 0,03 × schaduwen)                    A
schaduwen ≤ 5 (D30)  →  max +25% HP, +15% ATK                                                                  A
fase 2 bij ≤ 50% HP; Asniveau ≥ 6: fase 3 bij ≤ 20% HP (+20% ATK)                                              A
```

---

## 8. Drops, winkels en het bord

### 8.1 Drops
| Bron | Goud | Gear | Steen | Overig | Status |
|---|---|---|---|---|---|
| Normaal gevecht | (8 + 2f) × √stageFactor (F5-36) | 45% (F5-149; was 30%) | 10% (1 uit 2) | — | A |
| Groepsgevecht (F6-8) | normaal × 1,5 (2 vijanden) of × 2 (3) | 70%, minstens ongewoon | 20% | — | A |
| Schaduwwacht | × 1,5 | 60% | 25% | +1 scherf | A |
| Kampioen (duel) | — | reeks | reeks | — | A |
| Elite (exp) | × 2 | 100% zeldzaam+ (1 uit 2) | of 1 steen | — | A |
| Baas | 100 × s | 100% legendarisch (1 uit 3) | 100% zeldzaam+ (1 uit 3) | Teken (1 uit 3, exp) | A |

**Groepsgevechten (F6-8, `scaling.group`):** vanaf verdieping `fromFloor` (3) is een gewoon gevecht op een Bloedpad
met kans `chance` (20 %) een groep van twee; vanaf `threeFromFloor` (7) is een groep met kans `threeChance` (35 %) drie.
De held slaat de voorste; de anderen slaan elke ronde één keer terug met `flankAtkMult` (0,5) × hun ATK (directe schade,
geen counter). Valt de voorste, dan stapt de volgende naar voren; de rest van de worp van de gevallen vijand vervalt.
Beloning: goud × `goldMult` (1,5 of 2,0), gearkans `gearChance` (70 %) met minstens `minGearRarity` (ongewoon),
steenkans `dieChance` (20 %). De groepstrekking gebruikt een eigen generator uit de runseed en de plek van het gevecht,
zodat geen spelstroom verschuift.

**Gevechtsgoud (F5-36):** `gold = roundHalfAwayFromZero((8 + 2f) × √stageFactor)`, met f = de verdieping van het
gevecht en `stageFactor` uit `scaling.stageFactor` (Stage = volgorde van de Stage). De wortel wordt zonder libm berekend
(`Numerics.rationalPower(x, 0,5)`, F4-62). Verwachte waarden, onafhankelijk berekend (decimaal, 50 cijfers):

| Stage (`stageFactor`) | f=1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 (1,0) | 10 | 12 | 14 | 16 | 18 | 20 | 22 | 24 | 26 | 28 |
| 2 (1,9) | 14 | 17 | 19 | 22 | 25 | 28 | 30 | 33 | 36 | 39 |
| 3 (3,4) | 18 | 22 | 26 | 30 | 33 | 37 | 41 | 44 | 48 | 52 |
| 4 (4,6) | 21 | 26 | 30 | 34 | 39 | 43 | 47 | 51 | 56 | 60 |

Stage 3, f=4 ligt dicht bij een halve: 16 × √3,4 = 29,5025… → 30.

**Drops (F5-35..F5-38):** gear- en steendrop zijn onafhankelijk en kunnen in hetzelfde gevecht vallen. Trekvolgorde in
de stream `rewards`: gear-kans, steenkans, dan alleen bij een drop de gear-details en de steendetails. Gevechtsgoud telt
niet mee voor het triggerbudget (§9.1). In stap 5.4 geeft alleen een gewonnen normaal gevecht een beloning; de andere
rijen volgen in hun eigen stap (Schaduwwacht 5.8, baas 5.9, elite en kampioen Fase 8).

**Zeldzaamheid van gear en stenen:** de tabel hieronder geldt voor gear (regels in §6; legendarisch voorlopig zeldzaam,
F5-41) en voor stenen (F5-42, F5-50): per aangeboden steen een zeldzaamheid; legendarisch wordt zeldzaam; is die
zeldzaamheid leeg, dan de eerstvolgende lagere, en zijn alle lagere leeg, dan de eerstvolgende hogere; zonder enige
steen vervalt de optie. Het zoeken trekt niets extra. De steenpool: ready held-stenen met `unlock: default` die het ruleset toestaat.

| Verdieping | Gewoon | Ongewoon | Zeldzaam | Legendarisch | Status |
|---|---|---|---|---|---|
| 1–3 | 70% | 25% | 5% | 0% | A |
| 4–6 | 45% | 38% | 15% | 2% | A |
| 7–9 | 25% | 40% | 28% | 7% | A |
| 10 | 10% | 35% | 40% | 15% | A |

### 8.2 Prijzen
| Item | Prijs | Status |
|---|---|---|
| Steen | gewoon 30 · ongewoon 65 · zeldzaam 120 (of de catalogusprijs) | A |
| Gear | 30 / 50 / 90 / 160 | A |
| Drankjeslading | 35 | A |
| Gravure (dienst) | 30 × 1,5^n (n = bestaande gravures op die steen) | A |
| Smous-reroll | 10, +5 per keer | A |
| Inflatie | +10% per aankoop per bezoek | A |
| Nachtmarkt | × 1,5 | A |

### 8.3 Vakjesverdeling (zijvakjes; per Stage aanpasbaar)
`core`: Bloedpad 38% · Stille Weg 12% · Zegenschrijn 10% · Voorteken 10% · Onheil 10% · Fortuinrad 8% ·
Smeltkroes 7% · Duelkring 5%. **A**
`expanded` (vervangt deels): Bloedpad 34% · Elitekamp 4% (f ≥ 3) · Stille Weg 10% · Zegenschrijn 9% ·
Voorteken 9% · Onheil 9% · Fortuinrad 6% · Smeltkroes 7% · Duelkring 4% · Vervloekte Schrijn 3% ·
Zwervende Handelaar 3% · Ritesteen 2%. **A**
Vast: 1 Smous. Schaduwen: vanaf f5, +1 per verdieping op een Bloedpad, max 4 op het bord. **A**

---

## 9. Economie en meta-progressie

### 9.1 Run-economie (goud)
| | Verwacht per Stage 1-run | Status |
|---|---|---|
| Goud uit gevechten (~16) | ≈ 300 | B (formule × verwacht aantal) |
| Bakens (gemiddeld 5 bakens × ~4 passages × 5) | ≈ 100 | B |
| Events, Fortuinrad, Poort | ≈ 80 | A |
| **Totaal** | **≈ 480** | A/B |
| Doel restgoud aan het einde | 10–20% | A (SIM-06) |
**Triggerbudget goud:** max 60 per verdieping (Gouden Steen, Zevenster, Raaf, Gelukspad, bakens tellen
**niet** mee). **A**
Verduidelijking (F5-23, F5-35): het budget geldt alleen voor goud uit **triggers** (effect `gainGold`). Gevechtsgoud
(§8.1), het Poort-goud bij landen en het goud van smelten tellen **niet** mee; ze tellen wel in `stats.goldEarned`. Ook
als het budget vol is, wordt een gevechtsbeloning volledig toegekend.

### 9.2 Afrekening (meta)
| Bron | Sintels | Scherven | Status |
|---|---|---|---|
| Per bereikte verdieping | 5 × stageFactor | — | A |
| Schaduwwacht verslagen | — | 1 | A |
| Duel gewonnen | 10 | — | A |
| Elite verslagen (exp) | 10 | — | A |
| Vervloekte Schrijn (exp) | — | 3 | A |
| Baas | 100 × s | 5 × s | A |
| Eerste winst van een Stage | +200 | +10 | A |
| Asniveau-bonus | × (1 + 0,1 × niveau) | — | A |
| Dagelijkse seed | × 1,0 | × 1,0 | A |
| **Verwacht:** winst Stage 1 / verlies op f6 | ≈ 180 / ≈ 45 | ≈ 7 / ≈ 1 | B |

### 9.3 Meta-kosten en plafonds
| Systeem | Kosten | Plafond | Status |
|---|---|---|---|
| Training (per stat) | 20 × 1,22^n (n = 0–19) | ATK +40% · HP +60% · Def +10 · Acc +20 · Crit +10% | A |
| Training: totaal één stat | ≈ 4.760 Sintels (≈ 26 Stage 1-winsten) | — | B |
| Erfsteen smeden (type wisselen) | 100 | — | A |
| Erfgravure | 60 × 1,4^n (n = 0–1) | +2 per Erfsteen | A |
| Gezelniveau | 40 × 1,3^n (n = 1–9) | niveau 10 (+72%) | A |
| Taxateur | 10 scherven per trekking | — | A |
| Startopties | gratis na ontgrendeling | 1 per run | A |
**Meta-bijdrage op het maximum ≈ +45% effectieve kracht** (B, op basis van ATK +40%, HP +60%, Def +10).
Zuivere Run: training uit. Asniveau 10: ook de Erfgravures uit.

---

## 10. Relic-resonantie (D33, exp)
| Tag | 2 relics met deze tag | 4 relics | Status |
|---|---|---|---|
| combo | +0,1 mult op rites ≥ Paar | +0,25 | A |
| crit | +3% Crit Rate | +0,15 Crit DMG | A |
| sustain | +1 Regen | +2% Lifesteal | A |
| risk | +5% ATK onder 50% HP | +10% | A |
| dice | +1 Graveerteken bij de start | +2 | A |
| element | +20% elementschade | +40% | A |
Max één resonantie per tag. 4 relics met dezelfde tag is alleen mogelijk als alle 4 types die tag
hebben. Validatie: V-08.

---

## 11. Archetypen: tegenwichten
Zie GAME_DESIGN §7.1 (kern, zwakte, baas). Balansregels:
1. Elk percentage heeft een plafond (§2).
2. Multiplicatieve effecten zijn voorwaardelijk (drempel, kans of nadeel).
3. Elke baas straft ≥ 1 archetype af en beloont een ander (CATALOG §4).
4. Defense: platte aftrek met een bodem, zodat stapelen nooit onkwetsbaar maakt.
5. Geen steen is strikt beter dan Benen (D22; test CV-09).

---

## 12. Synergiebeperkingen en budgetten
| Regel | Waarde | Status | Waarom |
|---|---|---|---|
| Multiplier-plafond per slag | ×6 (`core`) / ×8 (`expanded`) | A | OP-01 |
| Kroonvlakken | additief +0,5 | A | OP-01 |
| Recursiediepte | 1 (een getriggerd effect triggert niets) | A | eindeloze ketens |
| Counter | geen counter op een counter; plafond 40% | A | OP-06 |
| Stat-winst-triggers | 3 per verdieping per bron | A | OP-03 |
| Goud uit triggers | 60 per verdieping (alleen triggers; gevechtsgoud, Poort en smelten niet, F5-23, F5-35) | A | OP-04 |
| Asgloed-winst | 3 per verdieping | A | V-07 |
| Graveertekens | max 3 tegelijk | A | — |
| Passieve heal | 15% max HP per ronde | A | OP-02 |
| Slots | 5 / 6; Tweeling = 2 slots | A | OP-08 |
| Wildcards | max 2 geëvalueerd | A | prestaties |
| Steen verwijderen | vijand min 1; bazen immuun | A | OP-10 |
| Zielensteen | max +2 | A | OP-09 |
| Laatste Wake | 1 per run; redt tegen alle dodelijke schade behalve statusschade (F4-89) | A | OP-07 |
| Wegrite-ladingen | 3 (6 met een relic); vervallen na 1 gevecht | A | RE-06 |
| Echo | max 1 per ronde | A | — |
| Bakens | max 10 | A | D30 |
| Schaduwen | max 4 op het bord, 5 totaal | A | D30 |

---

## 13. Rekencontroles (status B)
Tool: `Tools/round_ev.py` (exacte verwachtingswaarde per ronde, inclusief rites, natuurlijke crits,
crit-kans, trefkans, Def met bodem, Echo; zonder schilden, sustain, statussen of triggers).

| Scenario | Invoer | E[rondeschade] | Gevolg | Status |
|---|---|---|---|---|
| Held f1 vs Grafkruiper | ATK 10, 3 stenen, Def 1 | 36,2 | 50 HP → **2 rondes** | B |
| Held f1 vs Ketenknecht | Def 4 | 28,3 | 65 HP → **3 rondes** (bedoeld contrast) | B |
| Held f1 vs Asgeest | Def 0, trefkans 0,75 | 33,9 | 38 HP → **2 rondes** | B |
| Bijdrage van rites op f1 | met / zonder rites | 36,2 / 30,9 | rites ≈ **+17%** | B |
| Vijand f1 vs held | ATK 5, 2 stenen, held Def 1, trefkans 0,92 | 9,2 per ronde | × 2–3 rondes = 18–27 HP = **15–23%** van 120 | B (rand van G5) |
| Held f10 vs baas 1 | ATK 18, **5** stenen, crit 10%, Speed 1,15, baas Def 3 | 140,6 | baasHP ≈ 48,75 × 2,62 × 8 ≈ **1.022** → **≈ 7,3 rondes** | B |
| Held f10 zonder slotgroei | idem, 4 stenen | 98,6 | ≈ 10,4 rondes | B |
| Baas 1 vs held | ATK 14,8, 3 stenen + rites, held Def 6, trefkans 0,90 | 40,4 per ronde | × 7,3 ≈ 295 schade vs held 170 HP + 2 drankjes (102) + sustain → **krap** | B → V-03 |
| ~~v0.3: baas ×6~~ | 5 stenen | — | 5,5 rondes, te kort → D21 (×8) | B |
| **F5-141 (O-16):** baas HP × 16, ATK × 0,7 | gemeten met echte builds (bot `greedy`, 2.785 baasgevechten) | — | baasHP 48,75 × 2,62 × 16 ≈ **2.044**, ATK 8,64 → **7,39 rondes**, heldwinst 39,0 % (was × 8 / × 1,2: 3,23 rondes, 22,2 %) | S |

Conclusie: de doelen G3–G5 liggen binnen of op de rand van het bereik. De baas is "krap winbaar" met een
gemiddelde build. Dat is bedoeld, maar dit is een **berekening, geen meting**; de simulator beslist (V-03).

### 13.1 Meting SIM-02 (Fase 4 stap 10, F4-87)
Rapport: `reports/sim-2026-12-03-5a587fb/` (`report.md` en CSV's), `cinder-tool simulate-batch --n 10000 --sim04-reps 20`,
profiel `expanded`, commit `5a587fb`. Intervallen: 95 %, gemiddelden met de normale benadering, percentages met Wilson.
Rondeschade gemeten in 20 volledige rondes per gevecht (beide kanten ×1000 max HP, sudden death uit), 200.000 rondes per scenario.

| Scenario | E[rondeschade] (round_ev, met rite-tabel uit de content) | gemeten | afwijking | gevecht: rondes (alle / gewonnen) | winst | HP-verlies |
|---|---|---|---|---|---|---|
| S1 Held f1 vs Grafkruiper | 36,26 | 36,30 ± 0,08 | +0,11 % | 2,07 ± 0,01 | 100 % | 11,7 % |
| S2 Held f1 vs Ketenknecht | 28,38 | 28,32 ± 0,08 | −0,21 % | 2,94 ± 0,02 | 100 % | 18,0 % |
| S3 Held f1 vs Asgeest | 33,97 | 33,93 ± 0,08 | −0,14 % | **1,74 ± 0,01** | 100 % | 12,2 % |
| S5 Vijand f1 vs held | 9,21 | 9,20 ± 0,02 | −0,18 % | — | — | — |
| S6 Held f10 vs baas 1, 5 stenen | 141,07 | 140,82 ± 0,29 | −0,18 % | **5,71 ± 0,03 / 6,80 ± 0,05** | **14,5 % [13,8; 15,2]** | 96,7 % (gewonnen: 77,3 %) |
| S7 Held f10, 4 stenen | 100,90 | 100,94 ± 0,21 | +0,04 % | 5,87 ± 0,03 / 8,23 ± 0,21 | **1,1 % [0,9; 1,3]** | 99,8 % |
| S8 Baas 1 vs held f10 | 40,59 | 40,57 ± 0,11 | −0,05 % | — | — | — |

- De engine volgt de rekenregels: alle 7 scenario's binnen ±2 % (grootste afwijking −0,21 %). De verwachting valt bij elk scenario
  binnen het 95 %-interval van de meting. De E-waarden wijken licht af van de tabel hierboven (36,2 → 36,26; 140,6 → 141,07),
  omdat de engine de Echo-frequentie van het meetvenster gebruikt en het profiel `expanded` de rites `combo.even_row` en `combo.odd_row` heeft.
  Die kent `round_ev.py` niet; `Tools/sim_compare.py` leest ze uit de content.
- **G3**: Asgeest valt eronder (1,74 rondes; 37 % van de gevechten duurt 1 ronde). **G5** gehaald. **G4 niet gehaald**: de held
  verliest het baasgevecht meestal na ±5,7 rondes; "krap winbaar" uit §13 blijkt in de meting 14,5 % winst (5 stenen) en 1,1 % (4 stenen).
  Geen waarde gewijzigd; dit is invoer voor V-03 en de balansbeslissingen (O-3 en volgende stappen), niet zelf een besluit.
- §13 rij 4 (rites aan/uit) is niet gemeten: de engine heeft daar geen schakelaar voor (F4-87).

### 13.2 Factoronderzoek O-16 (baasgevecht, geen waarde gewijzigd)
Onderzoek voor O-16 (GitHub-issue 18). Methode: een tijdelijke probe-test (niet gecommit) speelt S6/S7 met varianten van
`balance.json` die alleen in het geheugen bestaan, via `BalanceConfig.decode(JSONValue.encode(variant))` (zie de valkuil
hieronder). Dezelfde seeds per variant; S6 n = 5000, S7 en "onsterfelijke held" n = 2000. Intervallen 95 % (Wilson).

| Variant (S6, 5 stenen) | winst | rondes (alle) | drankjes | HP-verlies |
|---|---|---|---|---|
| basis | 14,4 % [13,4; 15,4] | 5,72 ± 0,04 | 1,64 | 96,7 % |
| zonder baasfase 2 | 14,6 % [13,6; 15,6] | 5,72 | 1,64 | — |
| drankje niet gehalveerd (Tollenaar ×1,0) | **33,8 % [32,5; 35,2]** | 6,47 ± 0,05 | 1,67 | 87,7 % |
| niet gehalveerd + zonder fase 2 | 34,0 % [32,7; 35,3] | 6,48 | 1,70 | — |
| drinkdrempel 60 % (i.p.v. 40 %) | 11,8 % [11,0; 12,7] | 5,86 | 1,91 | — |
| drinkdrempel 25 % | 13,1 % [12,2; 14,1] | 5,55 | 1,26 | — |
| onsterfelijke held (pure schaderace) | 100 % | **7,91 ± 0,05** | — | — |
| S7 (4 stenen) basis / onsterfelijk | 0,9 % [0,5; 1,4] / 100 % | 5,85 / **10,87 ± 0,07** | — | — |

- **De schaderace zelf valt binnen G4** (7,91 rondes met 5 stenen, 10,87 met 4). Het probleem is overleven: de held sterft na ±5,7 rondes.
- **Grootste factor: de Tollenaar-halvering van drankjes** (F4-70): +19 procentpunt winst als die wegvalt. Zelfs dan duurt het
  gevecht gemiddeld 6,5 rondes en wint de held 34 %.
- **Baasfase 2 is per saldo verwaarloosbaar.** Fase 2 doet twee dingen: Speed +0,5 voor de baas (slechter voor de held) en het einde
  van de drankjeshalvering, want die hoort alleen bij fase 1 (`boss.json`: `onPotionUsed` staat in fase 1). Dat beide elkaar ongeveer
  opheffen is een interpretatie, niet apart gemeten.
- **Een hogere drinkdrempel helpt niet, maar schaadt** (60 %: 11,8 % winst ondanks meer drankjes). Verklaring, bevestigd met een
  gekoppeld gevecht (S6, gevecht 25, zelfde seed): met drempel 60 % drinkt de held beide drankjes in fase 1 (2 × 26 HP, gehalveerd);
  met 40 % drinkt hij het tweede pas in fase 2 (51 HP, niet gehalveerd). Het verschil van 25 HP beslist het gevecht in ronde 6.
  Over 2000 seeds: basis wint en 60 % verliest in 56 gevechten, omgekeerd in 13.
- **Valkuil in de meetmethode:** `@`-verwijzingen in content (bv. `@scaling.boss.phase2AtHPPct`) lezen de geladen JSON (`source`), niet de
  structvelden van `BalanceConfig`. Een variant die alleen een structveld wijzigt, verandert die verwijzingen dus niet (de eerste poging
  "zonder fase 2" was daardoor gelijk aan de basis). De SIM-04-varianten van §13.1 lezen structvelden en zijn wel effectief.

---

## 14. Asniveaus (exp), cumulatief, per Stage
| Niveau | Regel | Status |
|---|---|---|
| 1 | vijanden +10% HP | A |
| 2 | −1 drankjeslading bij de start | A |
| 3 | schaduwen vanaf verdieping 3 | A |
| 4 | winkelprijzen +25% | A |
| 5 | Elitekamp-kans ×2 | A |
| 6 | bazen krijgen fase 3 | A |
| 7 | zegeningen: kies 1 uit 2 | A |
| 8 | vijanden +0,2 Speed | A |
| 9 | de Poort heelt niet | A |
| 10 | Zuivere Run, ook zonder Erfgravures | A |

---

## 15. Asgloed (exp, D31)
Start 2, max 2 (+1 per `upgrade.ember_cup`, `relic.cup_reroll`, `upgrade.barter`: max 4). Bronnen: Stille Weg +1, Slangenogen +1, Askelk +1,
Gokkershandschoenen (`gear.cursed.gamblers_gloves`) +1. Winstbudget 3 per verdieping. Kosten: 1 per steen. Bleke Tollenaar: 3% HP per
reroll. **A**, validatie V-07.

---

## 16. Validatieproces en changelog
- Een waarde gaat van **A/B → U** als een golden test de formule vastlegt (TEST_STRATEGY UT-*).
- **→ S** als een simulatierapport (`reports/sim-<datum>-<commit>.md`) het doel bevestigt.
- **→ P** als het speeltestlogboek (`reports/playtest-*.md`) het bevestigt.
- Elke wijziging van een waarde komt in de changelog hieronder, met reden en bewijs.

| Datum | Wijziging | Reden | Bewijs |
|---|---|---|---|
| 2026-12-02 | v0.2 startwaarden | Fase 1 | — |
| 2026-12-02 | v0.3 Dobbelslag-formules, platte Def, Echo, heal-plafond | audit | analytisch |
| 2026-12-02 | v1.0: baas ×8 (D21); held HP 120; stat-stap-tabel; resonantie; Asgloed; Expanded-vakjesverdeling; vijand-crits (D20); nieuwe stenen | consolidatie | `Tools/round_ev.py`, `Tools/combo_odds.py` (B) |
| 2026-12-03 | Fase 4 stap 0: verduidelijkingen in §3.2, §3.5–§3.8, §7.2 volgens F4-4, 8–11, 14, 15, 17, 18, 23, 25 (geen waarde gewijzigd) | ontwerpbesluiten | DECISION_LOG §3.2 |
| 2026-12-03 | Fase 4 stap 3: `caps.statFloors` (kolom Min van §2: max HP 1, ATK 1, Def/Accuracy/Regen 0) en `meta.trainingRelative` (ATK en max HP relatief, §9.3) in `balance.json`; §2-formule en plafonds A → U (geen waarde gewijzigd) | StatModifierStack | `StatStackTests` (UT-STAT-01..06) |
| 2026-12-03 | Fase 4 stap 6: `scaling.shadow` en `scaling.champion` in `balance.json` (waarden uit CATALOG §3.1); §7.1 en de bazenformule van §7.4 A → U; `stageFactor^0,8` als tabel 1,000/1,671/2,662/3,390 (R-3) | EnemyFactory | `EnemyFactoryTests` (UT-ENM-01..07, UT-CFG-04) |
| 2026-12-03 | Fase 4 stap 7: de regels van §3.4 (initiatief, Echo-accumulator), §3.5 (drankje, heal-plafond, Kill Recovery) en §3.8 (sudden-death-factor) worden in de CombatEngine gespeeld en door tests vastgelegd; geen waarde gewijzigd, O-3 blijft open (SIM-04) | CombatEngine | `CombatEngineTests` (UT-CMB-01..10, PT-07, PT-08) |
| 2026-12-03 | Fase 4 stap 8: §7.4 baasfasen (`phase2AtHPPct`, `phase3AtHPPct`, `phase3ATKBonus`, `phase3FromAscension`, `critRate`) en de Tollenaar-drankjesregel van §3.5 (×0,5, vóór de heal) worden gespeeld; drempel inclusief (F4-71); geen waarde gewijzigd | Fase 4 stap 8 | `BossRulesTests` (UT-BOSS-01..06) |
| 2026-12-03 | §3.8: voorlopig besluit O-3 vastgelegd (huidige sudden-death-waarden behouden tot SIM-04); geen waarde gewijzigd | — | SIM-04 |
| 2026-12-03 | Fase 4 stap 10: §13.1 meting SIM-02 (rondeschade 7/7 binnen ±2 % van `round_ev.py`); G5 → S; G3 deels (Asgeest 1,74 rondes), G4 niet gehaald (baas 5,71 rondes, 14,5 % winst); SIM-04 voorlopig zonder uitkomstverschil bij bazen; geen waarde gewijzigd | simulator (F4-87) | `reports/sim-2026-12-03-5a587fb/` |
| 2026-12-03 | §5 rite-verdeling B → U (geen waarde gewijzigd); `combo_odds.py` kiest bij gelijke schade de hoogste rang (F3-7) | Fase 3 | `ComboDetectorTests` (exact + Monte Carlo) |
| 2026-12-04 | §13.2 factoronderzoek O-16 (drankjeshalvering grootste factor, schaderace binnen G4, drinkdrempel 60 % schaadt); geen waarde gewijzigd | O-16 onderzoek | probe in het geheugen, §13.2 |
| 2026-12-04 | G3 geldt per vijand (O-17, optie a); geen waarde gewijzigd, balansaanpassing wacht tot Fase 5 | gebruikersbesluit | DECISION_LOG O-17 |
| 2026-12-07 | §8.1 steenzeldzaamheid: na de lagere ook de hogere zeldzaamheden (F5-50); geen waarde gewijzigd | stap 5.4, P2 | DECISION_LOG F5-50 |
| 2026-12-08 | Stap 5.6-6 (F5-96): `winBonus` 20 in `event.thief.balance` (content, D-3); Dief-schaling vastgelegd (D-1: HP/ATK geschaald, Def 0); Ketenvloek niet stapelend met Ijzige aanraking (D-4); balans.json ongewijzigd, balanshashes ongewijzigd; contenthashes nieuw | gebruikersbesluit D-1, D-3, D-4 | `ThiefCurseRunTests` (UT-EVT-25..31), `EventContentTests` |
| 2026-12-08 | Stap 5.6-5 (F5-95 B-5): `floors` van `event.chain_curse` gekoppeld aan `RunCurse.floors` (bij de eventgetallen); geen waarde gewijzigd; balanshashes ongewijzigd | gebruikersbesluit B-5 | `EventRunTests` (UT-EVT-21) |
| 2026-12-08 | Issue #44 (F5-94): `structure.blessingChoiceCount` gekoppeld aan de Zegenschrijn-teksten (bij de eventgetallen); geen waarde gewijzigd; balanshashes ongewijzigd | gebruikersbesluit (issue #44, V2) | `LocCleanupTests` |
| 2026-12-08 | Stap 5.6-4: `scaling.thief` toegevoegd (§7.2; F5-82, F5-92 T1); eventgetallen in de content (CATALOG §11); geen bestaande waarde gewijzigd; balanshash core `65e2ee8d…` → `6bb0d6d1…`, expanded en lab `9d268698…` → `a771547d…` | stap 5.6-4 | `EventContentTests`, DECISION_LOG F5-93 |
| 2026-12-07 | §6 gear-regels (primair, bonusregels, afronding, archetype buiten de regel, trekvolgorde), legendarisch tijdelijk zeldzaam met effectieve verdeling; §8.1 zeldzaamheid voor stenen; geen waarde gewijzigd | stap 5.4-voorbereiding | DECISION_LOG F5-39..F5-42 |
| 2026-12-07 | §8.1 goudformule verduidelijkt: (8 + 2f) × √stageFactor, half-away-from-zero, zonder libm, met tabel; drops onafhankelijk, trekvolgorde; §9.1 en §12: gevechtsgoud, Poort en smelten buiten het triggerbudget; geen waarde gewijzigd | stap 5.4-voorbereiding | DECISION_LOG F5-35..F5-38 |
| 2026-12-13 | `scaling.boss.hpMultiplier` 8 → **16**, `atkMultiplier` 1,2 → **0,7** (O-16 besloten, F5-141; D21 herzien); geldt voor elke baas | G4 met echte builds niet gehaald (3,23 rondes) | `reports/runs-2026-12-13-greedy/BAAS_VARIANTEN.md` (S) |
| 2026-12-13 | `scaling.shadow.statMult` 1,5 → **1,2**, `combat.gateHealPct` 0,1 → **0,2** (O-23 besloten, F5-144) | G6 met echte builds niet gehaald (10,9 % runwinst met `greedy`) | `reports/runs-2026-12-13-o16/G6_VARIANTEN.md` (S) |
| 2026-12-13 | `drops.normalGearChance` 0,3 → **0,45** (F5-149) | Gebruiker: gear "mag vaker gevonden worden" | `reports/runs-2026-12-13-gear45/` (S): runwinst `greedy` 22,9 → 28,7 %, G6 blijft gehaald |
| 2026-12-13 | nieuw: `statuses.keen.critRate` **0,15** (F6-2) | Fase 6: Tweelingdolk ("+15% Crit Rate in het volgende gevecht", CATALOG) | Waarde uit de catalogus; meting per item in F6-3 |
| 2026-12-13 | nieuw: `scaling.group` (fromFloor 3, chance 0,2, threeFromFloor 7, threeChance 0,35, flankAtkMult 0,5, goldMult 1,5/2,0, gearChance 0,7, dieChance 0,2, minGearRarity uncommon) (F6-8) | Gebruiker: "soms meer dan 1 vijand ... maar ook betere rewards"; gekozen: 20 % vanaf verdieping 3, per vijand meer | Lezing van de ontwikkelaar voor threeChance en flankAtkMult; meting volgt (F6-3) |
| 2026-12-13 | `relic.iron_seal` Def **+3 → +2** (F6-10; contentwaarde, niet in balance.json) | Gebruiker: "verlaag ijzeren zegel naar +2" | Voorlopige meting F6-9 (greedy, 2000 runs): +3 gaf 57,9 % tegen 33,6 % basis (+24,3 pp, boven de grens van +15 pp); +2 meet de gebruiker zelf |
| 2026-12-13 | `pet.grave_hound` cooldown **3 → 4** (F6-11; contentwaarde) | Gebruiker: "verlaag grafhond ook een beetje" | Voorlopige meting F6-9 (greedy, 2000 runs): cooldown 3 gaf 49,3 % tegen 33,6 % basis (+15,6 pp); cooldown 4 meet de gebruiker zelf |
