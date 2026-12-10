# P2-4 — Visueel ontwerp: bord, HUD, dobbelstenen, gebeurtenispanelen

Status: **v1.0, goedgekeurd** (F5-119: bord B, art in code met vervangbare namen, gepasseerd afgeleid, zijpaneel ingeklapt, geen SpriteKit) · 2026-12-10
Hoort bij: `P2_5_VISUAL_DESIGN.md` (gevecht), `ART_ASSET_MANIFEST.md` (assets), `docs/P2_PLAN.md`.
Conceptbeelden: `docs/design/concepts/*.png`, gerenderd uit `concepts.html`. Dit zijn **ontwerpschetsen**,
geen definitieve assets.

---

## 0. Fase A — wat er al is (stand `main` = `d8cd948` + F5-118 in uitvoering)

### 0.1 Engine en sessie (de waarheid)
| Onderdeel | Wat het levert aan de UI | Bron |
|---|---|---|
| `RunScreen.tiles` | 24 `BoardTile`s: index, content-ID, rij/kolom op een 7×7-ring, `isCorner`, `isHero`, `hasBeacon`, `hasShadow`, `isShop`, `isLanding`, `isOnPath` | `CinderSession/RunScreen.swift` |
| `RunScreen.hud` | HP/max, goud, drankjes/capaciteit, Graveertekens/max, verdieping/verdiepingen, stenen in de rij/slots | idem |
| `RunScreen.panel` | soort (begin, roll, preview, blessing, crucible, reward, shop, event, twentyOne, combat, victory, defeat, waiting), aanbod met prijzen, stenen met vlakken, event-opties, Eenentwintig-stand, legale acties, `automatic` | idem |
| `RunScreen.equipment` | gear per slot + totale combat-stats (F5-118) | `Equipment.swift` |
| `MovementPreview` | waarden van de Padstenen, totaal, pad, landing, Poort gepasseerd / laatste Poort | `RunScreen.swift` |
| `EventPlayer` | speelt `RunEvent`s met vaste duur (600/400/250 ms), snelheid 1×/2×/4×/direct, Overslaan; `heroStep` voor de loop | `EventPlayer.swift`, `HeroWalk.swift` |
| `RunEvent` | 43 cases, o.a. `movementRolled`, `movement`, `tileReached`, `beaconsBuilt`, `fortuneWheel`, `twentyOne*`, `shopOpened`, `eventStarted/Chosen`, `curseApplied`, `gearEquipped`, `combat(...)` | `RunManager.swift` |
| Content (core) | 14 vakjes, 15 vijanden, 3 bazen, 8 heldstenen + 5 vijandstenen + Lotsteen, vlakken plain/shield/crown, 13 events, 14 gear-basistypen, 10 Slagrites, 3 Stages | `Content/Packs/core/*.json` |

### 0.2 App (SwiftUI, 16 bestanden, ~3 600 regels)
- **Bord** (`BoardView.swift`): schuin (24°) houten bord, perkamenten vakjes op een 7×7-ring, SF Symbols per vakje,
  accentkleur per soort, ridder-medaillon dat vakje voor vakje loopt, kaart op het bord voor keuzes.
- **Dobbelbak** (`DiceTray.swift`, `RollingDice.swift`): vilt in een houten bak, rollende Padstenen (wit/ivoor),
  knoppen rechts, automatische bevestiging; tijdens gevecht/beloning de uitrusting (F5-118).
- **HUD** (`RunView.swift`): zwarte bovenbalk met SF Symbols en getallen; log van 300 pt rechts, altijd open.
- **Panelen** (`RunPanelView.swift`): perkamenten kaart, één ontwerp voor alle soorten (F5-116).
- **Gevecht** (`CombatArena.swift`, `EnemyFigure.swift`): zie P2-5.
- **Overig**: `StartView`, `CampView`, `ArtBackdrop`, `EmberDie`, `Theme` (ember/ash/coal/bronze).
- **Assets**: 3 rasterafbeeldingen van de gebruiker (`StartKnight`, `CampKnight`, `KnightToken`); de rest is in code
  getekend (`Canvas`).

### 0.3 Wat ontbreekt of afwijkt van de nieuwe opdracht
| # | Gat | Gevolg voor het ontwerp |
|---|---|---|
| G-A1 | De huidige stijl is **warm hout + perkament**, niet Obsidian & Gold | volledige restyle van bord, bak, HUD, panelen |
| G-A2 | Vakjes gebruiken **SF Symbols** | eigen glyphs (vector, in code of als PDF-asset) |
| G-A3 | **Geen "bezocht"-toestand** in de engine | afleiden zonder regels: vakjes met index < held op deze verdieping zijn "gepasseerd" (pure positie, de held loopt altijd vooruit vanaf de Poort) — besluit nodig (V-4) |
| G-A4 | Dobbelstenen in de UI kennen **alleen waarden**, geen steentype | `MovementPreview` en `CombatSideView` uitbreiden met `defID` per steen (alleen CinderSession, uit `RollResult.dice[].defID`; geen engine-, save- of RNG-wijziging) |
| G-A5 | **Slagrij-editor / `moveDie`** bestaat nog niet (P2-6a/b) | de onderbalk toont de Slagrij alleen-lezen; verplaatsen pas na P2-6a |
| G-A6 | Geen **zijpaneel** met effecten (zegeningen, vloeken) en vakje-uitleg | nieuw, gevoed uit `RunState` via een nieuw alleen-lezen model in CinderSession |
| G-A7 | Bouwveld, Fortuinrad, Nachtmarkt, Onheil hebben **geen eigen presentatie** | eigen "tafereel" per soort (§5) |
| G-A8 | P2_PLAN zette art, deeltjes en `DieView` 2,5D in **P4** | deze opdracht haalt het naar voren; vastleggen als besluit (F5-119) |

---

## 1. Visuele identiteit: Obsidian & Gold

### 1.1 Palet (vervangt `Theme`; oude namen blijven als alias tot de restyle klaar is)
| Token | Hex | Gebruik |
|---|---|---|
| `obsidian` | `#0D0B0A` | achtergrond, bordplaat |
| `anthracite` | `#1B1917` | panelen, balken |
| `stone` | `#2A2622` | vakjesteen, sokkels |
| `leather` | `#3B2417` | Slagrij-riem, paneelranden, zijpaneel |
| `gold` | `#D4B06A` | lijnen, randen, koppen |
| `goldHighlight` | `#F3DCA0` | randlicht, actieve tekst |
| `brass` | `#8C6A38` | tweede lijnen, ornamenten |
| `ember` | `#E0782E` | vuuraccent: actief, gevaar, primaire knop |
| `ash` | `#C9BBA8` | lopende tekst |
| `ashDim` | `#8D806F` | bijschriften |

**Kleurfamilies van de vakjes** (één accent per familie, het pictogram onderscheidt binnen de familie):

| Familie | Hex | Vakjes |
|---|---|---|
| Poort | `#F3DCA0` | De Poort |
| Zegen | `#E6C15A` | Voorteken, Zegenschrijn |
| Kans | `#5FB3A3` (verdigris) | Gokkerskrocht, Fortuinrad |
| Gevecht | `#C23A32` (karmijn) | Bloedpad, Duelkring |
| Onheil | `#8A5AD0` (violet) | Onheil, Asvorst-schaduw |
| Handel | `#E39A3B` (amber) | Smous, Nachtmarkt |
| Smidse | `#E0682E` (vuur) | Smeltkroes, Bouwveld |
| Rust | `#8F8A80` (as) | Stille Weg |

Rariteitskleuren (gear, stenen): gewoon `#C9BBA8`, ongewoon `#8CC06E`, zeldzaam `#6EA8E0`,
legendarisch `#F2B84A`, mythisch `#E06ED0` (al in `EquipmentBar`, F5-118).

### 1.2 Materialen
- **Obsidiaan**: bijna zwart, radiale lichtval vanuit het brazier in het midden, fijne korrel (ruis 4–8%).
- **Verweerd goud / messing**: verloop `#F6E3A8 → #D4AD62 → #7D5A28`, dunne randlichtlijn boven, donkere onder.
- **Leer**: `#3B2417` met stiknaad (gestippelde messinglijn), gebruikt voor riemen en panelen die "vasthouden".
- **Steen**: vakjes als ronde stenen munten met goudrand en een binnenring in familiekleur.
- **Vuur**: alleen als accent: brazier, landing, kritieke treffer, primaire knop. Nooit als vlakvulling.

### 1.3 Typografie
- Koppen: serif in klein-kapitaal met letterspatiëring (`.serif` + `smallCaps`, tracking 1,5–3).
- Getallen: serif vet, tabulaire cijfers waar ze veranderen (HP, goud, schade).
- Lopende tekst: serif regular 12–14 pt, `ash`; bijschriften cursief `ashDim`.
- Minimale grootte 11 pt; contrast ≥ 4,5:1 voor tekst op `anthracite`.

### 1.4 Licht en schaduw
Eén lichtbron: het brazier in het midden van het bord (warm, van onder/midden). Alles werpt schaduw naar buiten en
iets naar beneden. Panelen krijgen een binnenrand-highlight van 1 pt (`#FFFFFF10`) en een slagschaduw `#000A`.

### 1.5 Wat vermeden wordt
SF Symbols in de speelzone (alleen nog in instellingen/systeemmenu's), platte knoppen, standaard `List`/`Form`,
meer dan één animatie tegelijk op dezelfde plek, willekeurige kleuren buiten dit palet.

---

## 2. Het speelbord

### 2.1 Drie composities (zie `concepts/board.png`)
| | A — De Obsidiaanplaat | **B — De Sintelcirkel (aanbevolen)** | C — Het Asgewelf |
|---|---|---|---|
| Vorm | vierkante ring 7×7 (zoals nu) | cirkel, 24 stenen op gelijke afstand | afgeronde rechthoek (superellips) |
| Sleutelstenen 0/6/12/18 | hoeken | windrichtingen (Poort onder) | midden van de zijden |
| Leesbaarheid looprichting | goed (rij/kolom) | zeer goed (pijlen in de ring, één draairichting) | goed |
| Eigen identiteit | laag | hoog: ritueel, brazier als middelpunt | middel |
| Ruimtegebruik breed venster | best | middel (schuin → ellips, wint hoogte terug) | best |
| Risico | geen | `BoardLayout` blijft voor tests; de app krijgt een eigen ringlayout (alleen hoek per index) | idem |

**Aanbeveling: B.** Een cirkel maakt het bord herkenbaar als *Cinderdice*, de vier sleutelstenen staan als
kompaspunten, het brazier in het midden is de lichtbron en de plek voor het zegel en de bordtitel. Schuin bekeken
(24°, zoals nu) wordt de cirkel een ellips en neemt hij minder hoogte in.

### 2.2 Opbouw (B)
1. **Plaat**: ronde obsidiaanplaat met dubbele goudrand en een dunne messing binnenring.
2. **Ringpad**: verzonken leren band (breedte ≈ 0,075 × diameter) waarop de stenen liggen; tussen elke twee stenen
   een kleine messingpijl in de looprichting (kloksgewijs vanaf de Poort, zoals de engine telt).
3. **Vakjestenen**: ronde munten, Ø ≈ 0,075 × diameter; sleutelstenen Ø × 1,45 met dikkere goudrand.
4. **Brazier**: midden, Ø ≈ 0,38 × diameter; zeshoekig dobbelsteenzegel met vlam (het Cinderdice-teken),
   flakkerende gloed (6–8 % helderheidsvariatie, 0,6 Hz), uit bij Reduce Motion.
5. **Markeringen**: baken = kleine messing toren op de rand van de steen; schaduw = violette rookring
   (beide uit `hasBeacon`/`hasShadow`); Smous inactief = gedoofd (zoals nu uit `RunScreen`).

### 2.3 Vakjesidentiteit (zie `concepts/tiles.png`)
Elk vakje: steen + goudrand + binnenring in familiekleur + eigen gegraveerde glyph:

| Vakje | Glyph |
|---|---|
| De Poort | boog met binnenpoort |
| Bouwveld | baken met vlam |
| Nachtmarkt | halve maan met lantaarn |
| Gokkerskrocht | twee waaierende kaarten |
| Bloedpad | zwaard met bloeddruppel |
| Duelkring | gekruiste zwaarden |
| Asvorst-schaduw | eclips |
| Onheil | gebarsten oog |
| Voorteken | stralend oog |
| Zegenschrijn | kaars in nis |
| Fortuinrad | rad met zes spaken |
| Smous | buidel met munt |
| Smeltkroes | kroes met vlam |
| Stille Weg | kronkelpad |

Glyphs worden als `Path` in code getekend (één bestand `TileGlyph.swift`), lijndikte schaalt mee, geen bitmap.

### 2.4 Toestanden
| Toestand | Bron | Weergave |
|---|---|---|
| Toekomstig | standaard | volle kleur, binnenring 75 % |
| Op het pad | `isOnPath` | gestippelde goudring, zachte puls (1,2 s) |
| Landing | `isLanding` | gloed in familiekleur, steen 4 pt omhoog |
| Gepasseerd | afgeleid (V-4) | glyph as-grijs, binnenring 25 %, steen 38 % donkerder |
| Held | `isHero` / `heroStep` | gouden pion (eigen vorm, vervangt het medaillon) met sokkelschaduw |
| Hover | UI | steen 2 pt omhoog, tooltip met naam + korte uitleg (content-loc) |

### 2.5 Bordanimaties (alle via `EventPlayer`, dus snelheid/Overslaan/Reduce Motion gelden)
| Moment | Event | Animatie | Duur (1×) |
|---|---|---|---|
| Verplaatsing | `movement` / `heroStep` | pion glijdt over de boog van steen naar steen met kleine sprong; elke gepasseerde steen dimt | bestaand (per stap) |
| Pad tonen | preview | pad-stenen lichten na elkaar op (40 ms verschoven) | 300 ms |
| Landing | `tileReached` | steen veert 4 pt omhoog, gloedring dijt uit en vervaagt | 400 ms |
| Activering | eerste event na landing | glyph licht op in goud, vonkjes (6–10) uit de steen | 250 ms |
| Gebeurtenis openen | `choiceOffered`/`shopOpened`/`eventStarted` | tafereel (§5) rijst op uit de steen: schaal 0,92 → 1, ondoorzichtigheid 0 → 1 | 280 ms |
| Verwerken | gekozen / gekocht | gekozen item schuift naar de HUD-teller die verandert; teller tikt | 350 ms |
| Poort | `gatePassed`/`newFloor` | goudgolf over de ring, verdiepingsbanner | 600 ms |

Geen animatie bepaalt iets: de UI leest na afloop altijd `RunScreen` (TR-6).

---

## 3. HUD en indeling (zie `concepts/layout.png`)

| Zone | Inhoud (alleen bestaande gegevens) | Gedrag |
|---|---|---|
| **Bovenbalk** | HP/max (balk + getal), goud, drankjes x/cap, Graveertekens x/max, verdieping x/n, Slagrij x/slots; rechts: Kamp, Instellingen | eigen glyphs, getallen tikken bij wijziging; HP-balk vloeiend |
| **Centrale zone** | het bord, de pion, het tafereel van de huidige gebeurtenis | schaalt met het venster |
| **Onderbalk** (dobbelbak) | Padstenen + totaal + knoppen; Slagrij-strook (alleen-lezen tot P2-6a); in gevecht/beloning de uitrusting (F5-118) | leren riem met verzonken sloten |
| **Zijpaneel** | tabs: *Effecten* (zegeningen, vloeken met resterende verdiepingen), *Vakje* (uitleg van het aangewezen vakje), *Logboek* | inklapbaar (⌘L), standaard open bij ≥ 1 280 pt breed, anders ingeklapt |
| **Snelheid** | 1× / 2× / 4× / direct, Overslaan | klein, rechtsonder |

**Venstergroottes:** minimum blijft 1 100 × 720. Onder 1 280 pt breed klapt het zijpaneel in tot een rand met
tab-iconen; het bord neemt de vrijgekomen ruimte.

**Tooltips:** vakjes, HUD-tellers, zegeningen, gear en stenen tonen hun content-naam en -beschrijving
(`ContentDatabase.text`), nooit verzonnen getallen.

---

## 4. Dobbelstenen en Slagrij (zie `concepts/dice.png`)

### 4.1 Materiaal per bestaand steentype (core)
| Steen | Materiaal | Pips/vlak | Kenmerk |
|---|---|---|---|
| `die.bone` | ivoorbeen, warm | donkerbruin, gegraveerd | fijne poriën |
| `die.iron` | donker smeedijzer | ivoor | klinknagels in de hoeken |
| `die.broken` | gebarsten grafsteen | goud | kintsugi-goudnaad |
| `die.blood` | donkerrood glas | bleekroze | glasreflex, binnengloed |
| `die.gold` | geslagen goud | donkerbruin | metaalglans |
| `die.blessed` | wit marmer | blauw | schildvlakken met schildteken |
| `die.crown` | obsidiaan | goud | kroonvlak gloeit |
| `die.mirror` | gepolijst zilver | zwart | diagonale spiegelglans |
| `die.enemy.d6` | ruwe zwarte steen | karmijn | — |
| `die.enemy.chain` | grijs ijzer | karmijn | ketenband |
| `die.enemy.bell` | klokbrons | zwart | — |
| `die.enemy.colossus` / `abbey` | basalt / klooster-leisteen | as / blauwgrijs | — |
| `die.system.fate` | violette nachtsteen | goud | sterrenstippen |

Bijzondere vlakken (`face.shield`, `face.crown`) tekenen hun teken naast/onder de pips, zodat de waarde
leesbaar blijft. Waarde en vlak komen altijd uit `RollResult` (CinderCore); de renderer kiest alleen het materiaal
op `defID`.

### 4.2 Toestanden
rust · geselecteerd (goudrand, 8 pt omhoog, gloed) · niet beschikbaar (38 % dekking, ontkleurd) · resultaat
(maximum = binnengloed in de eigen kleur) · in de Slagrij (in een verzonken leren slot).

### 4.3 Rollen en landen
Het bestaande `RollingDiceRenderer`-principe blijft (tuimelen tijdens `movementRolled`, landen op de
engine-waarde), maar met het materiaal van de steen, een korte stuiter bij het landen (2 bounces, 120 ms) en een
stofwolkje op het vilt. Niets wordt in de UI gegooid: de waarden staan al vast.

---

## 5. Gebeurtenispanelen: een eigen tafereel per soort
Het bord blijft op de achtergrond zichtbaar (gedimd tot 45 %); het tafereel rijst op uit het vakje.

| Soort (panel) | Tafereel | Kenmerk |
|---|---|---|
| Smous (`shop`) | leren uitstalkleed met haken; items als hangende kaartjes met prijskaartje | reroll-knop als belletje |
| Nachtmarkt (`shop` op `tile.night_market`) | idem, maar indigo nacht, lantaarns, prijs ×1,5 zichtbaar uit de prijzen zelf | geen reroll (uit `actions`) |
| Onheil / Voorteken (`event`) | stenen tablet met gebarsten (violet) of stralende (goud) rand; opties als gegraveerde regels | niet-mogelijke optie gedoofd (F5-116) |
| Zegenschrijn (`blessing`) | drie kaarsen in nissen, elke zegen een kaars | gekozen kaars vlamt op |
| Beloning (`reward`) | geopende kist met de buit als munten/kaarten | gear met rariteitskleur |
| Smeltkroes (`crucible`) | aambeeld + kroes; stenen met hun vlakken op een werkbank | gravure/herschik/smelt als gereedschap |
| Eenentwintig (`twentyOne`) | groene speltafel in de krocht; trekken als stenen die op tafel vallen, de geest als blauwe schim | inzet als fiches |
| Bouwveld (`beaconsBuilt`) | geen paneel: bakens rijzen één voor één op de ring op | Padstenen-worp in de bak |
| Fortuinrad (`fortuneWheel`) | geen paneel: rad in het brazier draait en stopt op het vlak uit het event | uitkomst als banner |

Alle knoppen blijven exact de legale acties uit `RunPanel` (UX-02).

---

## 6. Open ontwerpvragen (Fase E)
- **V-1** Bordcompositie: A, **B (aanbevolen)** of C?
- **V-2** Art-productie: alles in code tekenen (vector/`Canvas`, direct mogelijk) en later rasterillustraties
  invoegen, of nu rasterillustraties laten maken (door jou / een illustrator / een beeldtool)?
  Zie `ART_ASSET_MANIFEST.md` §0.
- **V-3** SpriteKit: advies **niet** toevoegen (zie `P2_5_VISUAL_DESIGN.md` §6).
- **V-4** "Gepasseerd": afleiden uit de positie (index < held op deze verdieping), of niet tonen?
- **V-5** Zijpaneel standaard open of ingeklapt?

---

## 7. Fase D — technisch implementatieplan (P2-4 en P2-5 samen)

### 7.1 Architectuurregels (ongewijzigd)
Swift 6, SwiftUI, macOS 14. `App → CinderSession → CinderCore`. Geen spelregels in views: elke waarde komt uit
`RunScreen`/`CombatScreen`/`EquipmentView`, elke knop is één legale actie. Animaties lezen alleen de
`EventPlayer`-tijd en veranderen de run nooit. Geen nieuwe externe afhankelijkheden, geen SpriteKit (P2-5 §6).
CinderCore verandert **niet**; savegame, RNG-streams, fixtures, golden-bestanden en content-loc blijven
byte-identiek.

### 7.2 Stappen (klein en controleerbaar; elk eindigt met één gerichte controle, commit en push)
| Stap | Inhoud | Bestanden | Controle |
|---|---|---|---|
| **V1 Stijlbasis** | nieuw palet en typografie (`Theme` uitgebreid, oude namen als alias), `ObsidianPanel`, `GoldButtonStyle`, `Tooltip`, glyph-bibliotheek (`TileGlyph`, HUD-, slot-, stat-, status-glyphs) | `Theme.swift`, nieuw `Art/Glyphs.swift`, `Art/Materials.swift` | Mac-build |
| **V2 Bord** | gekozen compositie (V-1), vakjestenen met families en toestanden, brazier, ringpad met pijlen, pion, bord-animaties (landing, pad, activering, Poort) | `BoardView.swift` (herschreven), nieuw `Art/BoardRing.swift` (hoek per index, puur), `TileView` | Mac-build; Linux-test voor de ringlayout als die in CinderSession komt |
| **V3 Dobbelstenen** | `DieRenderer` met materiaal per `defID`, toestanden, rollen/landen; `MovementPreview.diceIDs` en `CombatSideView.diceIDs` (CinderSession, uit `RollResult`) | nieuw `Art/DieRenderer.swift`, `RollingDice.swift`, `RunScreen.swift`, `CombatScreen.swift` | Linux: nieuwe tests UT-SCR-12, UT-CBT-09 (ID's = de engine-stenen); Mac-build |
| **V4 HUD + zijpaneel + onderbalk** | bovenbalk met glyphs en tikkende tellers, inklapbaar zijpaneel (Effecten, Vakje, Logboek), Slagrij-strook alleen-lezen, uitrusting restyle | `RunView.swift`, `DiceTray.swift`, `EquipmentBar.swift`, nieuw `SidePanel.swift`; CinderSession: `RunEffectsView` (zegeningen, vloeken uit `RunState`) | Linux: UT-SCR-13 (effecten = run); Mac-build |
| **V5 Taferelen** | eigen presentatie per paneelsoort (P2-4 §5), Bouwveld- en Fortuinrad-animatie op het bord | `RunPanelView.swift` opgesplitst in `Scenes/*.swift` | Mac-build |
| **V6 Arena** | restyle, gewichtsklassen (`EnemyStyle`), statussen + schild bij de HP, feedback per event (P2-5 §3), baasentree/fase, verlies/overwinning/vlucht | `CombatArena.swift`, `EnemyFigure.swift`, nieuw `EnemyStyle.swift`; CinderSession: `CombatSideView.statuses`, `shield` | Linux: UT-CBT-10 (statussen/schild = engine na elke stap); Mac-build |
| **V7 Afronding** | Reduce Motion-pad overal, venstergroottes 1 100–2 560 pt, prestatie-meting (Instruments: ≥ 55 fps in de zwaarste scène), docs | alle | Mac: jouw test + screenshots |

### 7.3 Hergebruik
`EventPlayer`, `heroStep`, `CombatScreen`-replay, `ArenaMoment` (timing van uitval/impact), `ArenaEffects`
(deeltjes), `RollingDiceRenderer` (tuimelbaan), `EnemyFigure`-vormen (als basis), `EquipmentView`,
`RunPanel`-acties, `GameSession.eventOptionLabels`.

### 7.4 Tests (beperkt, volgens het nieuwe testbeleid)
Alleen waar CinderSession verandert, één nieuwe test per nieuw model (UT-SCR-12/13, UT-CBT-09/10) en een paar
gerichte mutaties per model. Geen volledige suite na elke stap; per stap één `swift build` + de gerichte tests,
aan het eind van een stap één volledige `Tools/ci_fast.sh` vóór de commit. SwiftUI-code kan op Linux niet
compileren: de Mac-build doe jij (ik meld dat bij elke oplevering eerlijk).

### 7.5 Risico's
| Risico | Maatregel |
|---|---|
| SwiftUI-fouten pas op de Mac zichtbaar | kleine stappen; bekende patronen (MainActor, `nonisolated` renderers); bij een fout eerst die oplossen |
| Prestatie van veel `Canvas`-lagen | deeltjes begrensd (manifest §7), `drawingGroup()` waar statisch, meting in V7 |
| Cirkelbord vergt nieuwe hit-testing en tooltips | `BoardRing` puur en klein; `BoardLayout` blijft voor tests en eventueel concept A |
| Raster-art ontbreekt | alles heeft een code-placeholder; de illustraties zijn uitwisselbaar per naam |
| Scope-groei | alleen wat in deze documenten staat; nieuwe ideeën als vraag, niet als code |
