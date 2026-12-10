# Cinderdice — Art Asset Manifest

Status: **v1.0, goedgekeurd** (F5-119) · 2026-12-10 · stijl: Obsidian & Gold (`P2_4_VISUAL_DESIGN.md` §1)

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
| `board.heroPawn` | gouden ridderpion met sokkel | spelerpositie | raster of code | 256×384 px @2x | 2:3 | ja | BoardView | 2 | deels (`KnightToken.jpg`, rond medaillon) | huidig medaillon |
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
| `combat.heroFigure` | gouden ridder op sokkel, 3 poses (rust, uitval, gevallen) | raster | 768×1024 px @2x per pose | 3:4 | ja | ArenaView | 2 | deels (portret `StartKnight`) |
| `combat.pedestal.<klasse>` | sokkel licht/midden/zwaar/baas | code | vector | 3:1 | ja | ArenaView | 3 | nee |
| `combat.riteLabel` | rite-naam in goud klein-kapitaal | code | — | — | ja | ArenaView | 3 | deels |
| `combat.damageNumber` / `crit` / `heal` | getallen met rand | code | — | — | ja | ArenaView | 3 | deels |
| `combat.shieldHex` | zilverblauw zeshoekschild, heel en gebarsten | code | vector | 1:1 | ja | ArenaView | 3 | nee |
| `combat.banner.victory` · `defeat` · `fled` · `phase2` · `bossName` | banners | code | breedte × 80 pt | — | ja | ArenaView | 3 | deels (ronde) |

## 6. Enemies
| Naam | Beschrijving | Type | Afmeting | Ratio | Transp. | Gebruik | Soort | Bestaat | Placeholder |
|---|---|---|---|---|---|---|---|---|---|
| `enemy.<id>` (15 core: ash_wraith, grave_crawler, mourning_wolf, chain_knight, lanternless_monk, weir_ghost, bell_ringer, mirror_serpent, cinder_witch, crater_colossus, sky_moth, extinguished_knight, shadow_warden, champion, thief) | volledige figuur in de eigen identiteit (P2-5 §2.2) | raster | 1024×1024 px @2x (licht 768) | 1:1 | ja | ArenaView | 2 | deels (in code, `EnemyFigure`) | `EnemyFigure` (code) |
| `boss.<id>` (3 core: pale_toll, mother_of_chains, extinguished_star) | baasfiguur, 2 fasen | raster | 1536×1536 px @2x per fase | 1:1 | ja | ArenaView | 2 | deels (code) | `EnemyFigure` |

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
