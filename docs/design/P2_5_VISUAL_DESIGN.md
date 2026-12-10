# P2-5 — Visueel ontwerp: gevechtsscherm en vijanden

Status: **v1.0, goedgekeurd** (F5-119: bord B, art in code met vervangbare namen, gepasseerd afgeleid, zijpaneel ingeklapt, geen SpriteKit) · 2026-12-10
Hoort bij: `P2_4_VISUAL_DESIGN.md` (palet, typografie, materialen; het technische plan staat daar in §7),
`ART_ASSET_MANIFEST.md`. Conceptbeelden: `docs/design/concepts/layout.png`, `enemies.png`, `dice.png`.

---

## 0. Fase A — wat er al is

### 0.1 Gevechtsflow (engine, ongewijzigd)
Een gevecht is een reeks `combatStep`s; elke stap levert `CombatEvent`s die de `EventPlayer` afspeelt:

`roundStarted` → `diceRolled` (held, vijand; met rite) → `initiative` → `strike` (per steen, met volledige
`StrikeTrace`: aanvaller, waarde, mult, crit, treffer/mis, `absorbed` door schild, `hpDamage`, HP over) → `effect` /
`statusTick` / `heal` / `shieldExpired` / `bossPhase` → `roundEnded` → … → `decision` / `decided` /
`potion` → `combatEnded(outcome)`; daarna in de run `combatFinished`, `combatGold`, `rewardOffered`.

De UI bepaalt **niets**: geen moment van aanvallen, geen schade, geen einde. Ze speelt alleen af wat er al is
gebeurd (TR-6). Dit blijft zo.

### 0.2 Wat de app nu doet (F5-115, F5-117)
- `CombatScreen` (CinderSession): HP per kant via `StepMark`s teruggerekend, de huidige worp, de laatste slag,
  beslissing, uitkomst, legale acties, automatische stap.
- `ArenaView` over het bord: achtergrond met sintels, ridderportret links, vijand rechts (`EnemyFigure`, 8
  vormen + attributen, in code getekend), HP-balken met naloop, worpen als kleine stenen, rondebanner,
  slag-animatie (uitval, slagboog, vonken, terugslag, ontwijken, schudden bij crit), schadegetal, heling- en
  statuseffecten, vergaan tot sintels, twee logregels, "Waarom?" met de slag-trace.
- Uitrusting in de dobbelbak (F5-118).

### 0.3 Gaten
| # | Gat | Oplossing |
|---|---|---|
| G-C1 | Stijl is nog warm-oranje, niet Obsidian & Gold | restyle volgens P2-4 §1 |
| G-C2 | **Statussen** (Schroei, `curse_slow`, schild, tijdelijke wijzigers zoals Kilte) zijn niet zichtbaar naast de HP | `CombatSideView` uitbreiden met `statuses`, `shield` uit `CombatState` (alleen-lezen) |
| G-C3 | Stenen in de arena tonen alleen waarden | `defID` per steen (zoals P2-4 G-A4) → materiaal per steen |
| G-C4 | Geen eigen beeld voor **verdediging/blok** (schild vangt schade), **vijand verslagen**, **speler verslagen**, **overwinning**, **beloning** | §3 |
| G-C5 | Bazen hebben geen eigen entree en geen fasewissel-beeld (`bossPhase`) | §2.3 |
| G-C6 | Geen gevechtslog met rite-label per ronde | zijpaneel-tab *Gevecht* (P2-4 §3) |

---

## 1. Indeling (zie `concepts/layout.png`, rechts)
- **Arena** over het bord (zoals nu), maar breder: 100 % van de centrale zone, 88 % hoogte.
- **Vijand rechts, groot** (de meeste aandacht): 46 % van de arenahoogte (licht) tot 70 % (baas).
- **Held links**, kleiner, gouden ridderfiguur op een sokkel; het eigen ridderportret blijft als medaillon bij de
  HP-balk.
- **Boven elke figuur**: naam (vijand), HP-balk (goud voor de held, karmijn voor de vijand), schildlaag als
  zilverblauwe overlay op de balk, daaronder statusiconen met stapels en resterende rondes.
- **Midden**: rite-label van de huidige worp (bijv. "Drieling ×1,6") in goud klein-kapitaal; ronde-nummer.
- **Onderbalk**: de worpen van beide kanten als materiaalstenen (P2-4 §4) en de uitrusting (F5-118).
- **Zijpaneel**: tab *Gevecht* met het log per ronde en de uitklapbare slag-trace ("Waarom?").
- **Acties** (drankje `Q`, beslissing) als messing knoppen rechtsonder, alleen legale acties.

## 2. Vijandpresentatie

### 2.1 Gewichtsklassen (zie `concepts/enemies.png`, schematisch)
Alleen bestaande vijanden; de klasse volgt uit hun content (HP, Speed, aantal/type stenen), niet uit nieuwe regels.

| Klasse | Vijanden (core) | Schaal | Sokkel | Licht |
|---|---|---|---|---|
| Licht | Hemelvlinder, Asgeest, Wiergeest, Dief | 55 % | geen, zweeft (bob 2 s) | koel, van boven |
| Midden | Rouwwolf, Grafkruiper, Lantaarnloze Monnik, Sintelheks, Spiegelslang | 75 % | lage steen | neutraal |
| Zwaar | Ketenknecht, Gedoofde Ridder, Klokkenluider, Kraterkolos, Schaduwwacht, Kampioen | 95 % | brede steen, barsten | karmijn rim-light, stof bij beweging |
| Baas | De Bleke Tollenaar, Moeder der Ketenen, De Gedoofde Ster | 115 % | gouden ring | eigen kleur + achtergrond, brazier-gloed |

De klasse staat in één tabel in de app (`EnemyStyle`), gekoppeld aan het content-ID; een onbekend ID valt terug
op "midden".

### 2.2 Identiteit per vijand
De bestaande vormen/attributen van `EnemyFigure` blijven de basis; per vijand komen erbij: materiaal (bot, ijzer,
was, as, glas), eigen gloedkleur, eigen silhouetdetail en eigen idle-beweging:

| Vijand | Silhouet en materiaal | Idle |
|---|---|---|
| Asgeest | gescheurde lijkwade, koud blauw | zweeft, randen rafelen |
| Grafkruiper | laag, veel ledematen, ziekelijk groen | kruipt 2 px heen en weer |
| Rouwwolf | magere wolf, ijzige ogen | ademt, staart |
| Ketenknecht | harnas + ketens om de schouders | ketens zwaaien |
| Lantaarnloze Monnik | kap, staf met gedoofde lantaarn | lichte buiging |
| Wiergeest | druipende geest, waterlijn | druppels |
| Klokkenluider | kap + grote klok | klok zwaait (en luidt bij `trait.toll`-ronde) |
| Spiegelslang | opgerichte slang, spiegelschubben | wiegen |
| Sintelheks | kap, lantaarn met vuur | vlam flakkert |
| Kraterkolos | massief, gloeiende barsten | barsten pulseren |
| Hemelvlinder | grote vleugels, stofglans | vleugelslag |
| Gedoofde Ridder | harnas, gedoofd zwaard | rookpluim |
| Schaduwwacht | violet harnas, groot zwaard | schaduwrook |
| Kampioen | harnas, groot zwaard, rode cape | cape wappert |
| Dief | kap, dolk | wipt |

### 2.3 Bazen
- **Entree** (bij `combatStarted` met een `boss.*`): arena verduistert 300 ms, gouden ring licht op, naam in
  groot klein-kapitaal met ondertitel uit de content-loc, baas rijst op uit de sokkel (600 ms bij 1×).
- **Fasewissel** (`bossPhase`): scherm schudt licht, kleurtoon verschuift (Tollenaar: bleek → ijsblauw;
  Moeder: rood → dieprood met ketens; Gedoofde Ster: violet → wit-heet), korte banner "Fase 2".
- **Eigen achtergrond** per baas (zie manifest `bg.combat.boss.*`).

## 3. Gevechtsfeedback per bestaand event
| Feedback | Event / bron | Beeld | Duur (1×) |
|---|---|---|---|
| Aanval (held) | `strike`, aanvaller held | uitval naar rechts, gouden slagboog | 600 ms (bestaand) |
| Vijandelijke aanval | `strike`, aanvaller vijand | uitval naar links, karmijn slagboog, kleine camera-ruk | 600 ms |
| Schade | `trace.hpDamage > 0` | wit-oranje flits op het doel, terugslag, schadegetal (serif vet, omhoog zwevend, zwarte rand) | binnen de slag |
| Kritieke treffer | `trace.crit` | groter getal in goud met "KRITIEK", 2 frames witte flits, schudden, ring van vonken | binnen de slag |
| Ontwijken | `!trace.hit` (`hitReason`) | doel schuift opzij, "ontweken" in as-grijs, geen flits | binnen de slag |
| Verdediging / blok | `trace.absorbed > 0` (schild) | zilverblauw zeshoekschild flitst op voor het doel, gebarsten bij doorslag; schildlaag op de HP-balk krimpt | binnen de slag |
| Schild vervalt | `shieldExpired` | schildlaag vervaagt | 250 ms |
| Genezing | `heal`, `potion` | groene/goud fonkels omhoog, HP-balk groeit, "+n" in groen | 400 ms |
| Statusverandering | `statusTick`, `effect` | statusicoon pulseert, kleine kleurwolk (Schroei: vuur, Kilte: ijs); schade "−n" klein | 250–400 ms |
| Vijand verslagen | `combatEnded(.victory)` | vergaat tot sintels (bestaand), sokkel dooft, gouden "Overwinning" | 900 ms |
| Speler verslagen | `combatEnded(.defeat)` | scherm desatureert, ridder knielt/valt, "Gevallen" in karmijn | 1 200 ms |
| Gevlucht (Dief) | `combatEnded(.fled)` | vijand rent de arena uit, rook, "Ontsnapt" in as-grijs | 700 ms |
| Overwinning → beloning | `combatGold`, `rewardOffered` | munten springen naar de goudteller; beloningstafereel (kist, P2-4 §5) | 600 ms |

Regels: maximaal één grote animatie tegelijk per figuur; getallen altijd leesbaar (≥ 18 pt, contrastrand);
HP-balken bewegen vloeiend (0,35 s ease-out) met een naloopbalk; Reduce Motion vervangt bewegingen door
kleurwissels en zet schudden uit.

## 4. Statussen
Bron: `CombatSide.statuses` (`status`, `stacks`, `roundsLeft`), `shield`, `modifiers` (tijdelijke wijzigers).
Icoon per status in eigen glyph-stijl (vuur, ijs, ketting, …), stapels rechtsonder, rondes als stippen. Onbekende
status-ID → generiek runeteken met de naam als tooltip. Geen verzonnen statussen.

## 5. Achtergronden
Per Stage een arena-achtergrond (Grafvelden: mistige grafheuvels; Verdronken Klooster: ondergelopen schip met
kaarsen; Sterkrater: kraterrand met vallende sterren), per baas een eigen variant. Tot de illustraties er zijn:
de bestaande in code getekende achtergrond in de Stage-kleur.

## 6. SpriteKit: onderzoek en advies
| Criterium | SwiftUI `Canvas` + `TimelineView` (nu) | SpriteKit (`SpriteView`) |
|---|---|---|
| Deeltjes (sintels, vonken, rook) | werkt al (CampFire, ArenaEffects, ~100–300 deeltjes, 60 fps) | `SKEmitterNode`, duizenden deeltjes |
| Integratie | één view-boom, één coördinatenstelsel, `EventPlayer`-tijd direct bruikbaar | aparte scène, eigen klok, tijd moet uit de `EventPlayer` worden doorgegeven |
| Testbaarheid / determinisme | renderers zijn pure `nonisolated struct`s met een tijd-parameter | emitters zijn willekeurig en eigen-getimed |
| Extra framework | nee | ja (systeemframework, geen package) |

**Advies: nu géén SpriteKit.** Alle effecten in dit ontwerp passen binnen `Canvas` met < 400 deeltjes. Heroverwegen
alleen als een profiel op de Mac < 55 fps laat zien bij de zwaarste scène (baasentree + crit + sintels); dan
uitsluitend als losse effectlaag (`SpriteView` met transparante achtergrond) zonder afhankelijkheid in
CinderCore/CinderSession.
