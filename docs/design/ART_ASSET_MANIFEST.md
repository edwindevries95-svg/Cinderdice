# Cinderdice — Art Asset Manifest

Status: **v1.1** (v1.0 goedgekeurd F5-119; v1.1: §11 de assetnamen zoals de app ze na V1–V7 gebruikt) · 2026-12-10 · stijl: Obsidian & Gold (`P2_4_VISUAL_DESIGN.md` §1)

## 0. Uitgangspunten
- **Origineel.** Geen afbeeldingen van internet als definitieve asset, geen nagebouwde look van een bestaande game.
  Referentiebeelden alleen voor sfeer en materiaal; ze komen niet in de repo.
- **Twee productieroutes:**
  - **Code** (vector, `Path`/`Canvas`, schaalt scherp, nu te maken): pictogrammen, UI-elementen, dobbelstenen,
    deeltjes, decoratie, voorlopige vijandfiguren.
  - **Raster** (illustratie, PNG/HEIC/JPG): achtergronden, vijand- en baasillustraties, sleutelbeelden. Te maken
    door de gebruiker, een illustrator of een beeldtool met rechten voor commercieel gebruik; levering @1x en @2x
    in `Assets.xcassets`.
- **Consistentie:** één lichtbron (warm, van linksonder-midden), palet uit P2-4 §1.1, randlicht in `#F3DCA0`,
  schaduwen naar rechtsonder, geen pure zwart (min `#0D0B0A`), geen pure wit (max `#F6EFE2`).
- **Pad:** `App/Cinderdice/Assets.xcassets/<Categorie>/<naam>.imageset` (raster) of
  `App/Cinderdice/Art/<Categorie>/*.swift` (code).
- **Kolommen:** *Soort* 1 = volledige achtergrond · 2 = transparante objectillustratie · 3 = UI-element ·
  4 = klein pictogram · 5 = deeltjeseffect · 6 = decoratie. *Bestaat*: ja / deels / nee.
  *Placeholder*: wat er tot de definitieve versie staat.

## 1. Board
| Naam | Beschrijving | Doel | Type | Afmeting | Ratio | Transp. | Gebruik | Soort | Bestaat | Placeholder |
|---|---|---|---|---|---|---|---|---|---|---|
| `board.plate` | ronde obsidiaanplaat, dubbele goudrand | bordondergrond | code (Canvas) | vector | 1:1 | ja | BoardView | 3 | nee (nu hout) | huidige houten plaat |
| `board.ring` | verzonken leren ringpad met stiksel | looppad | code | vector | 1:1 | ja | BoardView | 3 | nee | — |
| `board.arrow` | messing pijltje | looprichting | code | 12×12 pt | 1:1 | ja | BoardView | 6 | nee | — |
| `board.brazier` | brazier met zeshoekzegel en vlam | middelpunt, lichtbron | code + deeltjes | vector | 1:1 | ja | BoardView | 3 | nee | bordtitel |
| `board.tileStone` | ronde vakjesteen met goudrand + familiering | vakje | code | vector | 1:1 | ja | TileView | 3 | nee (perkament) | perkamenten vakje |
| `board.keystone` | grotere sleutelsteen (hoeken 0/6/12/18) | sleutelvakje | code | vector | 1:1 | ja | TileView | 3 | nee | — |
| `board.beacon` | messing bakentorentje | `hasBeacon` | code | vector | 1:2 | ja | TileView | 4 | deels (SF) | SF Symbol |
| `board.shadowMark` | violette rookring | `hasShadow` | code + deeltjes | vector | 1:1 | ja | TileView | 5 | deels | SF Symbol |
| `board.heroPawn` | gouden ridderpion met sokkel | spelerpositie | raster of code | 256×384 px @2x | 2:3 | ja | BoardView, `RunTabletop` | 2 | op het 3D-bord in code: `KnightRig` (ridder van RealityKit-blokken met loop- en slaganimatie, ontwerp van de gebruiker, F5-140); raster nog open | huidig medaillon |
| `board.table` | donkere stenen/houten tafel onder het bord | omgeving | raster | 2880×1800 px | 16:10 | nee | TableView | 1 | nee (in code) | huidige code-tafel |

## 2. Dice
| Naam | Beschrijving | Doel | Type | Afmeting | Ratio | Transp. | Gebruik | Soort | Bestaat | Placeholder |
|---|---|---|---|---|---|---|---|---|---|---|
| `die.material.<defID>` (14×: bone, iron, broken, blood, gold, blessed, crown, mirror, enemy.d6, enemy.chain, enemy.bell, enemy.colossus, enemy.abbey, system.fate) | materiaal, pips, kenmerk per steentype (P2-4 §4.1) | dobbelsteen | code (`DieRenderer`) | vector | 1:1 | ja | bak, Slagrij, arena, panelen | 3 | deels (ivoor in `RollingDice`, `EmberDie`) | huidige ivoren steen |
| `die.face.shield` | schildteken op een vlak | `face.shield` | code | vector | 1:1 | ja | DieRenderer | 4 | nee | — |
| `die.face.crown` | kroonteken, gloeiend | `face.crown` | code | vector | 1:1 | ja | DieRenderer | 4 | nee | — |
| `die.state.selected` | goudrand + lift + gloed | selectie | code | — | — | ja | DieRenderer | 3 | nee | — |
| `die.state.disabled` | ontkleurd 38 % | niet beschikbaar | code | — | — | ja | DieRenderer | 3 | nee | — |
| `die.slot` | verzonken leren slot | Slagrij-slot | code | vector | 1:1 | ja | DiceTray | 3 | nee | — |
| `die.rowStrap` | leren riem met messing rand | Slagrij | code | vector | 8:1 | ja | DiceTray | 3 | nee | — |
| `die.feltDust` | stofwolkje bij landen | landen | deeltjes | — | — | ja | RollingDice | 5 | nee | — |

## 3. Icons (eigen glyphs, geen SF Symbols in de speelzone)
| Naam | Beschrijving | Type | Afmeting | Gebruik | Soort | Bestaat | Placeholder |
|---|---|---|---|---|---|---|---|
| `icon.tile.<id>` (14 core-vakjes) | gegraveerde glyph per vakje (P2-4 §2.3) | code (`TileGlyph`) | vector, 24-pt raster | TileView, tooltips, panelen | 4 | nee | SF Symbols (nu) |
| `icon.hud.hp` · `gold` · `potion` · `engraving` · `row` · `floor` | HUD-glyphs | code | 18 pt | HUD | 4 | nee | SF Symbols |
| `icon.slot.weapon` · `shield` · `gloves` · `boots` | uitrustingsslot | code | 14 pt | EquipmentBar | 4 | nee | SF Symbols (F5-118) |
| `icon.status.<status>` (scorch, curse_slow, chill-wijziger, shield) + `icon.status.unknown` | status | code | 16 pt | arena | 4 | nee | — |
| `icon.stat.<HeroStat>` (12) | stat-glyph | code | 12 pt | EquipmentBar, tooltips | 4 | nee | tekstlabel |
| `icon.app` | app-icoon: zeshoekzegel met vlam op obsidiaan | raster | 1024×1024 + alle macOS-maten | Dock | 2 | nee | standaard |

## 4. HUD
| Naam | Beschrijving | Type | Afmeting | Ratio | Transp. | Gebruik | Soort | Bestaat |
|---|---|---|---|---|---|---|---|---|
| `hud.topBar` | antraciet balk, goudlijn onder, binnenhighlight | code | breedte × 52 pt | — | nee | RunView | 3 | deels |
| `hud.hpBar` | HP-balk goud/karmijn met naloop en schildlaag | code | 160×10 pt | 16:1 | ja | HUD, arena | 3 | deels (arena) |
| `hud.counter` | getal in serif met tik-animatie | code | — | — | ja | HUD | 3 | nee |
| `hud.sidePanel` | leren zijpaneel met tabs | code | 300 pt breed | — | nee | RunView | 3 | nee (log) |
| `hud.button.primary` / `secondary` | messing-goud knop met vuurgloed / omlijnd | code | min 120×36 pt | — | ja | overal | 3 | deels (EmberButtonStyle) |
| `hud.tooltip` | kleine obsidiaan kaart met goudrand | code | auto | — | ja | overal | 3 | nee |
| `hud.speed` | 1×/2×/4×/direct-schakelaar | code | 160×28 pt | — | ja | RunView | 3 | deels |

## 5. Combat
| Naam | Beschrijving | Type | Afmeting | Ratio | Transp. | Gebruik | Soort | Bestaat |
|---|---|---|---|---|---|---|---|---|
| `combat.heroFigure` | gouden ridder op sokkel, 3 poses (rust, uitval, gevallen) | raster | 768×1024 px @2x per pose | 3:4 | ja | 3D-arena (`BattleArenaScene`) | 2 | in code: dezelfde `KnightRig` als op het bord, in de 3D-arena (rust met ademhaling, uitval met zwaardslag, gevallen), F5-142, sinds F5-147 in de eigen 3D-arena; raster nog open |
| `combat.pedestal.<klasse>` | sokkel licht/midden/zwaar/baas | code | vector | 3:1 | ja | ArenaView | 3 | nee |
| `combat.riteLabel` | rite-naam in goud klein-kapitaal | code | — | — | ja | ArenaView | 3 | deels |
| `combat.damageNumber` / `crit` / `heal` | getallen met rand | code | — | — | ja | ArenaView | 3 | deels |
| `combat.shieldHex` | zilverblauw zeshoekschild, heel en gebarsten | code | vector | 1:1 | ja | ArenaView | 3 | nee |
| `combat.banner.victory` · `defeat` · `fled` · `phase2` · `bossName` | banners | code | breedte × 80 pt | — | ja | ArenaView | 3 | deels (ronde) |

## 6. Enemies
| Naam | Beschrijving | Type | Afmeting | Ratio | Transp. | Gebruik | Soort | Bestaat | Placeholder |
|---|---|---|---|---|---|---|---|---|---|
| `enemy.<id>` (15 core: ash_wraith, grave_crawler, mourning_wolf, chain_knight, lanternless_monk, weir_ghost, bell_ringer, mirror_serpent, cinder_witch, crater_colossus, sky_moth, extinguished_knight, shadow_warden, champion, thief) | volledige figuur in de eigen identiteit (P2-5 §2.2) | raster | 1024×1024 px @2x (licht 768) | 1:1 | ja | 3D-arena | 2 | deels (in code: sinds F5-147 in 3D, `EnemyRig`; de 2D-tekening `EnemyFigure` is de basis) | `EnemyFigure` (code) |
| `boss.<id>` (3 core: pale_toll, mother_of_chains, extinguished_star) | baasfiguur, 2 fasen | raster | 1536×1536 px @2x per fase | 1:1 | ja | 3D-arena | 2 | deels (code, `EnemyRig` met kroon) | `EnemyFigure` |

## 7. Effects (deeltjes, alle in code)
| Naam | Beschrijving | Max. deeltjes | Gebruik | Soort | Bestaat |
|---|---|---|---|---|---|
| `fx.embers` | stijgende sintels | 60 | arena, brazier | 5 | ja |
| `fx.sparks` | slagvonken | 24 | strike | 5 | ja |
| `fx.critBurst` | gouden ring + 40 vonken | 40 | crit | 5 | deels |
| `fx.heal` | groen-gouden fonkels | 20 | heal/potion | 5 | ja |
| `fx.statusFire` / `statusIce` | kleurwolk | 16 | statusTick | 5 | deels |
| `fx.crumble` | vergaan tot sintels | 120 | vijand verslagen | 5 | ja |
| `fx.goldCoins` | munten naar de HUD | 12 | combatGold, goud | 5 | nee |
| `fx.landingRing` | uitdijende ring | 1 | landing | 5 | nee |
| `fx.gateWave` | goudgolf over de ring | 1 | Poort | 5 | nee |
| `fx.smoke` | rook (schaduw, gedoofde ridder) | 30 | vijanden, bord | 5 | nee |

## 8. Backgrounds
| Naam | Beschrijving | Type | Afmeting | Ratio | Transp. | Gebruik | Soort | Bestaat | Placeholder |
|---|---|---|---|---|---|---|---|---|---|
| `bg.start` | titelbeeld | raster | 2880×1800 | 16:10 | nee | StartView | 1 | ja (`StartKnight`) | — |
| `bg.camp` | kampvuur | raster | 2880×1800 | 16:10 | nee | CampView | 1 | ja (`CampKnight`) | — |
| `bg.combat.gravefields` | mistige grafheuvels | raster | 2880×1620 | 16:9 | nee | ArenaView | 1 | nee | code-achtergrond |
| `bg.combat.drowned_abbey` | ondergelopen schip met kaarsen | raster | 2880×1620 | 16:9 | nee | ArenaView | 1 | nee | idem |
| `bg.combat.star_crater` | kraterrand, vallende sterren | raster | 2880×1620 | 16:9 | nee | ArenaView | 1 | nee | idem |
| `bg.combat.boss.<id>` (3) | baasvariant | raster | 2880×1620 | 16:9 | nee | ArenaView | 1 | nee | Stage-achtergrond donkerder |
| `bg.scene.shop` · `nightMarket` · `shrine` · `crypt` · `forge` · `chest` · `tablet` | tafereel-achtergronden voor de panelen (P2-4 §5) | code nu, raster later | 1600×1000 | 8:5 | ja (randen) | RunPanelView | 1 | nee | perkamenten kaart |

## 9. Typography
| Naam | Beschrijving | Type | Gebruik | Bestaat |
|---|---|---|---|---|
| `type.display` | serif klein-kapitaal, tracking 2–3 (systeem-serif "New York") | systeemlettertype | titels, banners | ja (systeem) |
| `type.body` | serif 12–14 pt | systeem | lopende tekst | ja |
| `type.numeric` | serif vet, tabulaire cijfers | systeem | HP, goud, schade | ja |
| `type.customDisplay` | optioneel eigen display-font (OFL-licentie) | OTF | titels | nee — pas na akkoord, licentie in `CREDITS.md` |

## 10. Transitions
| Naam | Beschrijving | Duur (1×) | Gebruik | Bestaat |
|---|---|---|---|---|
| `tr.sceneRise` | tafereel rijst op uit het vakje (schaal 0,92→1, fade) | 280 ms | panelen | deels |
| `tr.arenaEnter` | arena schuift omhoog over het bord, bord dimt | 450 ms | gevecht | ja |
| `tr.bossEntrance` | verduisteren, ring, naam, opstijgen | 600 ms | baas | nee |
| `tr.floor` | goudgolf + verdiepingsbanner | 600 ms | Poort | nee |
| `tr.defeat` | desatureren, val | 1 200 ms | verlies | nee |
| `tr.screen` | kamp ↔ run ↔ start: kruisfade via zwart | 350 ms | schermen | deels |

Alle overgangen volgen de `EventPlayer`-snelheid waar ze aan een event hangen; Reduce Motion → alleen fade.

## 11. Assetnamen in de app (na V1–V7)
Elke tekening in code staat achter een `ArtSlot` (`App/Cinderdice/Art/ArtSlot.swift`). Staat er in
`Assets.xcassets` een afbeelding met precies deze naam, dan toont de app die in plaats van de code-tekening;
geen codewijziging nodig. Een content-ID wordt `art_` + het ID met `.` → `_` (`ArtLibrary.name(for:)`).

| Assetnaam | Wat het vervangt | Bestand | Verhouding / opmerking |
|---|---|---|---|
| `art_board_plate` | de ronde bordplaat (rand, leren ring, pijlen, binnenveld) | BoardView | 1:1, transparant buiten de cirkel |
| `art_board_brazier` | het brazier met zegel en vlam | BoardView | 1:1 |
| `art_tile_<id>` (bv. `art_tile_blood_path`) | de vakjesteen van dat vakje | BoardView | 1:1, rond |
| `art_hero_pawn` | de gouden pion | BoardView | 2:3 |
| `glyph_<naam>` (31: gate, beacon, moonLantern, cards, blade, swords, eclipse, crackedEye, eye, candle, wheel, pouch, crucible, road, blank, heart, coin, flask, seal, die, floor, weapon, shield, glove, boot, flame, frost, chain, rune, crown, skull) | een glyph | Art/Glyphs | 1:1, sjabloon of kleur |
| `art_die_<id>` (bv. `art_die_bone`, `art_die_enemy_chain`) | het materiaal van een dobbelsteen (de ogen blijven getekend) | Art/DieArt | 1:1, vierkant met afgeronde hoeken |
| `art_scene_<soort>` (shop, nightMarket, doom, omen, blessing, reward, crucible, twentyOne, plain) | de achtergrond van een gebeurteniskaart | Art/SceneArt | ± 8:5, vult de kaart |
| `art_scene_<soort>_vignette` | de kopillustratie van die kaart | Art/SceneArt | 1:1, rond |
| `art_plinth_<klasse>` (light, medium, heavy, boss) | de sokkel onder een vijand; sinds F5-147 niet getoond (de vijand staat in 3D op het podium) | Art/EnemyStyle | ± 3,5:1 |
| `art_arena_background` | de vloer van de arena; vervallen in F5-147 (de vloer is de 3D-scène `BattleArenaScene`) | — | — |

Nog in code zonder naam (volgt bij de eerste rasterillustraties): de vijandfiguren (`EnemyFigure`, straks
`art_enemy_<id>` / `art_boss_<id>`), de tafel, de dobbelbak, het Fortuinrad en de banners.

