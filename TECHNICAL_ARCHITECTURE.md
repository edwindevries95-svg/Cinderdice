# CINDERDICE — Technische Architectuur v1.77

Versie **1.7** · 2026-12-03 · Status: **definitieve architectuur; Fase 2 (fundamenten) en Fase 3 (dobbelsteensystemen) geïmplementeerd** —
zie [docs/PHASE2_PLAN.md](docs/PHASE2_PLAN.md) en [docs/PHASE3_PLAN.md](docs/PHASE3_PLAN.md) voor wat gebouwd en getest is.
Vervangt v0.3 (D35). Doel: de **volledige Expanded-visie** (GAME_DESIGN §12) moet passen zonder dat
de fundamenten veranderen. Content toevoegen = **data** toevoegen, geen code (behalve nieuwe
effecttypes, §6.6).
Gerelateerd: [GAME_DESIGN](GAME_DESIGN.md) · [CONTENT_CATALOG](CONTENT_CATALOG.md) ·
[BALANCING](BALANCING.md) · [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) ·
[TEST_STRATEGY](TEST_STRATEGY.md) · [DECISION_LOG](DECISION_LOG.md) (T1–T11).

Doelplatform: **macOS 14+ (Sonoma), Apple Silicon (arm64)**, Swift 6, volledig offline, zonder externe
dependencies.

---

## 1. Uitgangspunten
| # | Principe | Gevolg |
|---|---|---|
| P1 | **Logica ⟂ content ⟂ presentatie** | `CinderCore` (alleen Foundation) kent geen UI. Content is JSON. De app kent geen regels. |
| P2 | **Determinisme** | Alle willekeur via geseede, benoemde RNG-streams in de state (T2). Seed + acties ⇒ identieke run. |
| P3 | **Eén ingang** | Alleen `RunManager.apply(GameAction)` wijzigt state; `legalActions()` bepaalt wat mag. |
| P4 | **Event-gedreven** | Elke actie geeft `[GameEvent]` terug; de app speelt ze af (EventPlayer). |
| P5 | **Declaratief** | Content = definities in packs; gedrag = triggers × condities × effecten uit een gesloten vocabulaire (§6). |
| P6 | **Centrale balans** | Elk getal staat in `BalanceConfig` (BALANCING) of in het `balance`-blok van content. Geen magische getallen in code. |
| P7 | **Begrensd** | Plafonds (CapPolicy) en budgetten (TriggerBudget) zijn engine-regels, geen contentregels. |
| P8 | **Scope-isolatie** | EXPANSION haakt in via extension points; EXPERIMENTAL zit achter `lab`-flags en kan `core`/`expanded` niet beïnvloeden (regressietests). |
| P9 | **Uitlegbaar** | Elke worp, stat en slag heeft een trace (`RollTrace`, `StatBreakdown`, `StrikeTrace`) voor UI en tests. |
| P10 | **Veilige saves** | Versieerd, atomisch, met checksum, back-up, migraties en quarantaine (§9). |

---

## 2. Projectstructuur
```
Cinderdice/
├─ App/                                    # macOS SwiftUI-app (presentatie, §10); alleen schermen, geen regels (F5-109 T-2)
│  ├─ Cinderdice.xcodeproj                 # project.xcproj (JSON, Xcode 27); bundle-ID nl.cinderdice.app, macOS 14, Swift 6, App Sandbox zonder netwerk
│  └─ Cinderdice/                          # gesynchroniseerde map (T-3)
│     ├─ CinderdiceApp.swift · AppModel.swift · StartView.swift · RunView.swift · CampView.swift · SettingsPanel.swift · Theme.swift · EmberDie.swift · ArtBackdrop.swift · BoardView.swift · RunPanelView.swift · RollingDice.swift · DiceTray.swift · CombatArena.swift · EnemyFigure.swift · Arena3D/ (3D-gevechtsarena, F5-147) · Assets.xcassets/StartKnight, CampKnight, KnightToken (P2-3, P2-4, P2-5)
│     ├─ Screens/ · Components/ · Rendering/ (SpriteKit-deeltjes) · Audio/ · Theme/
│     └─ Assets, fonts, audio; de app-teksten staan in CinderSession (F5-108 S-1)
├─ Packages/CinderCore/
│  ├─ Sources/CinderCore/
│  │  ├─ Random/        SeededRNG (Xoshiro256**), RNGStreams
│  │  ├─ Content/       ContentID, ContentDefinition (per kind), ContentDatabase, PackLoader,
│  │  │                 ContentValidator, Localization keys
│  │  │  └─ Packs/core/*.json · Packs/expansion/*.json · Packs/lab/*.json · tags.json · deprecated.json
│  │  ├─ Rules/         Ruleset, RulesetFlag, RulesetProfile, BalanceConfig, CapPolicy
│  │  │  (Content/Balance/balance.json + balance.expanded.json + balance.lab.json)
│  │  ├─ Effects/       Trigger, Condition, Effect, EffectResolver, TriggerBudget, StatModifierStack
│  │  ├─ Dice/          DieDefinition, FaceDefinition, DieInstance, RollPipeline, ComboDetector,
│  │  │                 DiceRowManager, Crucible (gravure/herschikken/smelten)
│  │  ├─ Board/         BoardGenerator, MovementResolver, TileResolver
│  │  ├─ Combat/        CombatEngine, StrikeResolver, EnemyBehavior, BossRules, StatusSystem
│  │  ├─ Encounters/    Events, Shop, NightMarket, Blackjack21, Builder, Fortune, Duel
│  │  ├─ Rewards/       RewardGenerator
│  │  ├─ Run/           RunManager, RunPhase, GameAction, GameEvent, RunScore, RunStatistics
│  │  ├─ Progression/   ProfileState, Training, Forge (Erfstenen), Appraiser, Pets, Unlocks, Settlement
│  │  ├─ Persistence/   SaveManager, SaveEnvelope, SaveDocument, MigrationRegistry, IDRemapper, SaveFixtures, GoldenRecords, GoldenMatrix
│  │  ├─ Model/         RunState, HeroState, DieInstance, CombatState (schema), ProfileState, Settings, RunFactory
│  │  ├─ Foundation/    JSONValue (canonieke JSON), SHA256
│  │  └─ Extension/     RunExtension-protocol, ExtensionRegistry, ExtensionStateBlob
│  ├─ Sources/CinderSession/                # sessielogica van de app (P2, F5-107): Foundation + Observation, geen SwiftUI
│  │  ├─ SessionSetup.swift                 # opslagmap, taal (UserDefaults, standaard Engels), sessie, seed van een nieuwe run (P2-3)
│  │  ├─ GameSession.swift                  # @MainActor @Observable: acties → engine, events → EventPlayer, autosave
│  │  ├─ EventPlayer.swift                  # event-queue, snelheid 1×/2×/4×/direct, overslaan; tijd van buiten (driver met Clock)
│  │  ├─ EventTiming.swift                  # vaste duur per eventsoort (F5-108 S-2)
│  │  ├─ SessionText.swift                  # TextKey per actie en event, SessionLine met argumenten (F5-108 S-1)
│  │  ├─ UIText.swift                       # UIKey (schermteksten ui.*), UITexts, UIMessages per SessionProblem (P2-3)
│  │  ├─ RunScreen.swift                    # bordscherm als data: vakjes in het raster, preview, HUD, paneel per fase (P2-4)
│  │  ├─ HeroWalk.swift                     # waar de held staat terwijl de EventPlayer een loop afspeelt, stap voor stap (P2-4)
│  │  ├─ CombatScreen.swift                 # gevechtsscherm als data: HP, worpen, slag, beslissing, automatische stap; StepMark (P2-5)
│  │  └─ Resources/loc/nl.json · en.json · ui/nl.json · ui/en.json   # app-teksten NL + EN; los van de content-loc
│  ├─ Sources/CinderExpansion/              # EXPANSION + Lab (afhankelijk van CinderCore)
│  │  ├─ PathDice/ (X1) · Ember/ (X2) · WayRites/ (X3) · Omen/ (X4) · Elements/ (X5)
│  │  ├─ Resonance/ (X7) · Challenges/ (X8: Asniveaus, elites, modifiers) · LongTerm/ (X9: prestaties,
│  │  │  codex, startopties, dagelijkse seed) · DiceControl/ · Upgrades/ (Tekens)
│  │  └─ Lab/ (E1 RitualStrike, E5 Endless, E8 ClassicTimeCombat …)
│  └─ Tests/ CinderCoreTests/ · CinderExpansionTests/ · Fixtures/ (saves per schemaversie, golden traces)
├─ Tools/
│  ├─ Simulator/                           # Swift-CLI op de echte CinderCore (T7)
│  ├─ ci_fast.sh · ci_testcheck.py          # de CI: release-tests parallel per klasse + inventariscontrole (F5-27, F5-28)
│  ├─ catalog_to_packs.py · check_doc_refs.py   # catalogus → packs (stubs) en controles
│  ├─ check_catalog_ids.py · combo_odds.py · round_ev.py   # analytische hulpmiddelen
│  (cinder-tool: Swift-CLI in Packages/CinderCore: validate, seed, daily, make-fixtures, make-golden, simulate-combat)
└─ *.md (documentenset) · docs/history/
```
**Afhankelijkheidsregel:** `App → CinderSession → CinderExpansion → CinderCore`. CinderCore importeert nooit
CinderExpansion. De app spreekt de engine alleen aan via `GameSession`. In P2 importeert CinderSession alleen
CinderCore; CinderExpansion komt erbij met de EXP-schermen. CinderSession bevat geen SwiftUI, zodat de sessielogica
op Linux en macOS getest wordt (F5-107).

---

## 3. Ruleset, profielen en extension points

### 3.1 Ruleset
De Ruleset bevat alleen **welke regels** gelden; **alle getallen** staan in BalanceConfig (§8). Dat is
een wijziging ten opzichte van v1.0, waar structuur- en plafondgetallen in de Ruleset stonden: zo is er één
bron voor balanswaarden en verandert een balanswijziging geen savegame-regels.
```swift
public struct Ruleset: Codable, Equatable, Sendable {
    public var profile: RulesetProfile            // .core | .expanded | .lab   (D16)
    public var flags: Set<RulesetFlag>            // EXPANSION-flags (GAME_DESIGN §12); standaard per profiel
    public var lab: Set<LabFeature>               // EXPERIMENTAL, alleen in .lab
    public var ascension: Int                     // 0–10, vereist flag .ascension
    public var pureRun: Bool                      // Zuivere Run: training uit
    public var daily: Bool                        // dagelijkse seed (D34), vereist .longTerm en pureRun
}
public enum RulesetFlag { pathDice, emberRerolls, wayRites, omenDie, elements, extraContent, resonance,
                          challenges, ascension, longTerm, diceControl, upgrades }   // met afhankelijkheden
public enum LabFeature { ritualStrike, routeChoice, tileOwnership, dice3D, endless, luckyShot, metaGear, classicTimeCombat }
```
| v1.0-veld in de Ruleset | Nu in BalanceConfig |
|---|---|
| `boardSize`, `floorsPerStage`, `combatSlotsStart`, `combatSlotGrowthFloors`, `reserveSlots`, `pathSlots`, `blessingChoiceCount` | `structure.*` |
| `combatSlotsMax`, `multCap` (6 / 8 in expanded) | `caps.*` (+ `balance.expanded.json`) |
| `decisionHPThreshold` | `combat.decisionHPThreshold` (standaard voor `Settings`) |
| `metaStatsEnabled` | `Ruleset.pureRun` (omgekeerd) |
| startdobbelstenen (nieuw) | `structure.startingDice` (content-ID's) |

- Profielen zijn **vaste presets**. De speler kiest geen profiel; de release draait `expanded`. Een
  speelbare klassieke modus valt buiten de eerste release (D40). `core`
  is de regressiebaseline en het profiel van de vertical slice (D32).
- `Ruleset.validate()` weigert inconsistenties (bijv. `omenDie` zonder `pathDice`, lab-feature buiten
  `.lab`).
- De Ruleset wordt bij de runstart bevroren in `RunState` (een save heeft altijd zijn eigen regels).

### 3.2 Extension points
```swift
public protocol RunExtension: Sendable {
    static var id: ExtensionID { get }
    static var requiredFlags: Set<RulesetFlag> { get }
    func rollPipelineStages() -> [RollPipelineStage]                       // invoegen in stap 2–6 (§5.4)
    func decisionPoints(_ c: CombatState, _ r: RunState) -> [DecisionPoint] // X2: reroll na de worp
    func onMovementRolled(_ roll: RollResult, _ s: inout RunState) -> [GameEvent]  // X3 ladingen
    func statModifiers(_ s: RunState) -> [StatModifier]                    // X7 resonantie, X5
    func tileTypes() -> [TileKind]                                         // Elitekamp, Vervloekte Schrijn …
    func legalActions(_ s: RunState) -> [GameAction]
    func apply(_ a: ExtensionAction, _ s: inout RunState) throws -> [GameEvent]
    func effectHandlers() -> [EffectKind: EffectHandler]                   // EXP-effecten (§6.3)
}
```
- De `ExtensionRegistry` registreert extensies in een **vaste volgorde** (op `id`). Alleen extensies
  waarvan alle `requiredFlags` aan staan, zijn actief.
- Extensie-state: `RunState.extensions[ExtensionID]: ExtensionStateBlob` (versieerde Codable).
  Een save zonder blob laadt met een lege standaardstate.

---

## 4. Content: packs, schema en validatie
### 4.1 Packs
| Pack | Map | Laadt in profiel | Mag verwijzen naar |
|---|---|---|---|
| `core` | `Content/Packs/core/` | core, expanded, lab | core |
| `expansion` | `Content/Packs/expansion/` | expanded, lab | core, expansion |
| `lab` | `Content/Packs/lab/` | lab | alles |
- Eén bestand per kind per pack (`<pack>/<kind>.json`, bijv. `core/die.json`). De pack-volgorde is vast
  (core → expansion → lab). Een latere pack mag een definitie **niet** overschrijven; dubbele ID's zijn
  een fout (CV-01).
- In CONTENT_CATALOG heet de expansion-pack kortweg `exp`; in bestanden en code is het `expansion`.
- `tags.json` bevat de toegestane tags (CATALOG §0.5). `deprecated.json` mapt verwijderde ID's naar een
  fallback-ID (D36).
- Teksten zijn lokalisatiesleutels (`loc:<id>.name|desc|flavor`). CinderCore bevat per pack
  `<pack>/loc/en.json` en `<pack>/loc/nl.json` (D17); de app kan die later naar `Localizable.xcstrings` exporteren.
- **Recordstatus:** `stub` (ID, kind, pack, NL-naam en -tekst uit de catalogus plus de ruwe catalogusvelden in
  `design`) of `ready` (volledig kind-schema, EN + NL, strenge validatie). Alleen `ready` komt in
  gameplaypools (`ContentDatabase.ready(_:)`); een stub wordt in de fase van zijn systeem `ready` gemaakt.
  Stubs worden gegenereerd door `Tools/catalog_to_packs.py` (`--check`, `--refresh-stubs`), dat `ready`-records
  nooit aanraakt.
- Expansion-vijanden die in core-stages verschijnen, verwijzen zelf naar de stage (`enemy.stages`), zodat
  core nooit naar expansion verwijst.

### 4.2 Schema
```swift
public struct ContentID: Hashable, Codable, Sendable, RawRepresentable { public let rawValue: String } // "<kind>.<name>"
public protocol ContentDefinition: Codable, Sendable {
    var id: ContentID { get }; var pack: PackID { get }; var origin: Origin { get }   // H, H?, A, X, E
    var name: LocKey { get }; var description: LocKey { get }; var flavor: LocKey? { get }
    var rarity: Rarity? { get }; var tags: [Tag] { get }; var requires: Set<RulesetFlag> { get }
    var effects: [EffectSpec] { get }; var balance: [String: BalanceValue] { get }; var unlock: UnlockRule? { get }
}
```
*Implementatie Fase 2:* één `ContentDefinition`-struct met de gemeenschappelijke velden en een getypeerde
kind-payload voor `die`, `face`, `enemy` en `stage`; de overige kinds blijven generiek tot hun fase.
Oorspronkelijk ontwerp: per kind een concrete struct (`DieDefinition`, `RelicDefinition`, `EnemyDefinition`, `BossDefinition`,
`TileDefinition`, `EventDefinition` met keuzegraaf, `StageDefinition`, …). Het veldschema volgt
CATALOG §0.1. Placeholders `{x}` in teksten en effecten worden uit `balance` ingevuld.

### 4.3 ContentDatabase en ContentValidator
- `ContentDatabase.load(profile:)` → laadt de packs, lost referenties op en bouwt indexen (per kind, per
  tag, per unlock).
- **ContentValidator** (regels: CATALOG §0.4, tests CV-*): verplichte velden · ID-formaat en uniciteit ·
  referenties bestaan · placeholders ↔ `balance` · trigger-, conditie- en effectnamen uit §6 ·
  `requires` ↔ fallback · `contexts` ↔ triggers · tags uit `tags.json` · lokalisatie EN + NL compleet ·
  `identity` aanwezig bij elke steen · geen `core`-content met een EXPANSION-`requires` · Def-waarschuwing (BALANCING §3.3) · geen `relic.*` als runbeloning (D39, CV-14).
- Draait als unit-test (CI) en bij het opstarten in debug (fail-fast). In release: fouten worden gelogd
  en het item wordt uitgesloten (de run blijft speelbaar).
- Geïmplementeerd: CV-01..12 en CV-14 (+ READY-STUB-waarschuwing). CV-13 (Def-waarschuwing) volgt in Fase 4,
  omdat het de slagformule nodig heeft. `cinder-tool validate --profile <p>` draait de validator.

---

## 5. Kernstromen

### 5.1 Actie → state → events, en `legalActions()`
```swift
public enum RunPhase: Codable { case awaitingRoll, movementPreview(RollResult), resolvingTile,
    combat(CombatState), choice(PendingChoice), shop(ShopState), event(EventState),
    minigame(MinigameState), rowEditor, bossIntro, victory, defeat }

public enum GameAction: Codable, Equatable {
    case rollMovement, confirmMovement, continueAfterTile
    case usePotion
    case advanceCombat(until: CombatAdvance)            // .nextDecision | .end
    case moveDie(iid: DieIID, to: DieLocation)          // buiten gevechten
    case crucible(CrucibleOp)                           // graveren | herschikken | smelten
    case useEngravingToken(iid: DieIID, face: Int)      // Graveerteken (D23)
    case choose(index: Int), skipChoice
    case buy(slot: Int), sell(itemID: ItemIID), rerollShop, buyEngraving(iid: DieIID, face: Int), leaveShop
    case minigame(MinigameAction)                       // hit / stand / bouwveld-keuze …
    case equip(itemID: ItemIID), discard(itemID: ItemIID)
    case abandonRun
    case ext(ExtensionID, ExtensionAction)              // bijv. Asgloed-reroll, Wegrite-lading inzetten
}
public final class RunManager {
    public func legalActions() -> [GameAction]
    public func apply(_ a: GameAction) throws -> [GameEvent]   // gooit .illegalAction als a ∉ legalActions()
}
```
**Regel:** de UI zet een knop alleen aan als zijn actie in `legalActions()` staat; `apply` controleert
hetzelfde opnieuw. Property-test: elke actie uit `legalActions()` slaagt; elke andere gooit (UT-RUN-02).

**Opslagvorm van de fasen (F5-09, Fase 5 stap 5.2).** Het blok hierboven is de doelset van fasen en acties. In de code is
`RunPhase` een **string-enum zonder geassocieerde waarden**; elke fase met eigen state heeft een **eigen optioneel veld**
in `RunState` met de invariant "fase ⇔ state", zoals `combat` ⇔ `combat` (Fase 4). Zo blijft de save additief uit te
breiden (F5-14). Gebouwd in stap 5.2 (`Run/RunManager.swift`):
- **Fasen:** `awaitingRoll`, `movementPreview` (state: `pendingMove`, de bewegingsworp), `combat`, `victory`, `defeat`.
  De andere fasen uit het blok komen met hun stap (5.3 e.v.), elk met een eigen optioneel veld.
- **Acties:** `beginRun` (F5-15: de enige legale actie zolang het bord niet gegenereerd is; maakt het bord uit de
  stream `board`, F5-10), `rollMovement` (2 Padstenen, stream `movement`) en `confirmMovement` (passeren, Poort, landen;
  bij een Poort onder de laatste verdieping eindigen de budgetten per verdieping en wordt het bord ververst, F5-13).
- **`RunManager`** is een `struct` (zoals `CombatSession`): `apply` werkt op een kopie, toetst invarianten en de
  inhoudelijke controle (F4-74) en legt dan pas vast; eindigt de stap buiten een gevecht, dan wordt de HP van de held
  eerst begrensd op zijn max HP (F5-130: bv. na het wisselen van gear met een max-HP-regel). Een actie buiten `legalActions()` gooit `illegalAction` en wijzigt
  niets. `apply(_:savingTo:)` slaat na elke stap op via `SaveManager`; een mislukte save gooit `SaveFailed` en houdt de
  stap in het geheugen (`hasUnsavedState`), `persist` probeert opnieuw zonder de stap te herhalen (F4-75).
  `RunManager.resume` laadt en voert niets uit. Events: `RunEvent` (`boardGenerated`, `movementRolled`, `movement`,
  `newFloor`, `tileReached`).
- **Bord- en runtriggers (F5-136, issue #54):** `Run/RunTriggers.swift` vuurt de triggers buiten een gevecht in de
  stap die het moment veroorzaakt, met de `EffectResolver`: `rollMovement` → `onMovementRoll`, dan `onDouble` (dubbel
  van de bewegende stenen); een Poort-passage die de verdieping verhoogt, ná de passage-effecten en het nieuwe bord →
  `onLapComplete`, dan `onFloorComplete`; `finishCombat` van een gewonnen gevecht dat de run niet beëindigt, vóór de
  beloning → `onCombatWon`. De laatste Poort geeft niets (F5-07). Luisteraars: zegeningen, talismannen, gear, Tekens
  en de gezel (TECH §5.3-volgorde), geen stenen of vlakken (padeffecten: issue #58). `chance` en `statUp` trekken uit
  `board`. Elk effect is een `RunEvent.runEffect(EffectLog)`.
- **Stap 5.3 (F5-18..F5-26):** vakjeseffecten in `Run/TileRules.swift` (Poort, Stille Weg, Zegenschrijn, Bloedpad,
  Smeltkroes); andere vakjes zijn neutraal tot hun stap (F5-24). Nieuwe fase `choice` (state: `pendingChoice`) met de
  acties `choose(index)`, `skipChoice` (altijd legaal, F5-19), `engrave`, `rearrange` en `melt` (via `Crucible`).
  Fase `combat` met `combatStep`, `combatDecide(option)` en `finishCombat` (F5-25): elke actie is één bewaarpunt van de
  bestaande `CombatSession` (`CombatEngine`, `CombatContext`) en één save; `finishCombat` is een eigen stap (F4-76). De
  landing (inclusief de start van een gevecht of een keuze) hoort bij dezelfde stap als de beweging. Events: ook
  `gatePassed`, `gateGold`, `choiceOffered`, `blessingChosen`, `choiceSkipped`, `dieEngraved`, `dieRearranged`,
  `dieMelted`, `combatStarted`, `combat(CombatEvent)` en `combatFinished`.
- **Stap 5.4 (besloten F5-31..F5-38; uitgevoerd in 5.4-1..5.4-7, F5-51..F5-58):** een gewonnen `normal`-gevecht wordt in de stap
  `finishCombat` van de RunManager afgesloten en beloond (F5-32); `RunState.finishCombat()` en
  `CombatSession.finish(savingTo:)` worden `internal` (F5-33). `Rewards/RewardGenerator` krijgt het encountertype als
  invoer; andere types geven niets en trekken niets (F5-37). Goud = round((8 + 2f) × √stageFactor) via `ScalingTable`
  en `Numerics.rationalPower`, zonder libm (F5-36), direct naar `hero.gold` en buiten het triggerbudget (F5-35). Drops
  uit de stream `rewards` in vaste volgorde: gear-kans, steenkans, dan de details alleen bij een drop (F5-38). Een
  wachtende keuze staat in fase `reward` met `pendingReward` (F5-31), met vastgelegde waarden (F5-34).
  Gear (F5-39..F5-41): zeldzaamheid → slot → basis → bonusregels, regels in duizendsten zonder archetypefactor;
  legendarisch voorlopig zeldzaam. Stenen (F5-42, F5-50): per optie zeldzaamheid → steen uit de `default`-pool; een lege zeldzaamheid zoekt eerst omlaag, dan omhoog, zonder extra trekking. Kandidaten
  altijd in een vaste volgorde (ID-volgorde, stats in `StatKey`-volgorde), nooit in de volgorde van een `Dictionary`.
  Acties (F5-43): eerst gear, dan steen; elke keuze een eigen vastgelegde en opgeslagen stap.
- **Stap 5.4-1 (gereed):** `Rewards/RewardRules` (intern, puur): `normalCombatGold` (F5-36), `grantCombatGold`
  (F5-35, buiten `ResourceBudget`), `normalDropChances` (gear-kans, dan steenkans, F5-38), `rarityRow`/`drawRarity`
  (één `weightedIndex` over gewoon/ongewoon/zeldzaam/legendarisch). Alleen de stream `rewards`; nog nergens aangesloten.
- **Stap 5.4-2 (gereed):** `Rewards/GearFactory` (intern, puur): `make` (zeldzaamheid → slot → basis → bonusregels,
  F5-39..F5-41), `lines` (primair, dan bonus zonder teruglegging in `StatKey`-volgorde), `amountMilli` (BALANCING §6,
  `Milli.from`, volle precisie van `stageFactor^0,6`). `availableUniques` is leeg tot Fase 7 (F5-41). CV-19 in
  `ContentValidator.validateGearSlots`.
- **Stap 5.4-3 (gereed):** `Rewards/DieDropFactory` (intern, puur): `pool` (ready held-stenen, `unlock: default`,
  ruleset, ContentID-volgorde) en `options` (hoogstens twee: per optie `drawRarity`, legendarisch → zeldzaam, zoeken
  omlaag en dan omhoog zonder trekking, één `nextInt` per gevonden steen, F5-42/F5-50).
- **Stap 5.4-4 (gereed):** `Rewards/RewardGenerator` (intern, puur, F5-53): `generate(encounter:_:)` geeft voor `normal`
  een `CombatReward` (`gold`, `gear`, `dieOptions`) en voor elk ander type `nil` zonder trekking (F5-37). Volgorde in
  `rewards`: gear-kans, steenkans, gear-details na een gear-drop, steenopties na een steendrop (F5-38). Verdieping en
  Stage uit de run (`run.floor`, `stageData.order`). Kent geen goud toe (dat doet `finishCombat` in 5.4-6); trekt op een
  kopie die pas bij succes de run vervangt.
- **Stap 5.4-5 (gereed):** fase `reward` met `RunState.pendingReward` (`PendingReward`: optioneel `gear` als
  `GearInstance`, optioneel `dieOptions`; geen goud; F5-31, F5-54). Invarianten in `SaveDocument`, laadcontrole in
  `RunContentCheck` zonder herberekening uit de BalanceConfig (F5-34); de keuzeacties volgen in 5.4-6.
  F5-55: `PendingReward` decodeert streng (een onbekende sleutel → incompatibel; alleen voor `pendingReward`) en een
  legendarisch gear-aanbod wordt geweigerd.
- **Stap 5.4-6 (gereed, F5-57):** de RunManager-stap `finishCombat` sluit het gevecht af met de ongewijzigde basisfunctie
  en beloont **alleen een gewonnen `normal`-gevecht**: goud via `RewardRules.grantCombatGold` (buiten het triggerbudget),
  drops via de RewardGenerator in `rewards`, bij een keuze fase `reward` met `pendingReward`; alles in één stap en één
  save. Acties in fase `reward` (F5-43): eerst `equipGear`/`discardGear`, dan `takeDie(index:)` (alleen opties die
  `DiceLoadout.acquire` kan plaatsen) of `skipDie`; elke keuze is een eigen opgeslagen stap zonder trekking. Events
  `combatGold`, `rewardOffered`, `gearEquipped`, `gearDiscarded`, `dieTaken`, `dieSkipped`. `RunState.finishCombat()` en
  `CombatSession.finish(savingTo:)` zijn `internal` (F5-33, UT-LINT-03). De steendrop-pool sluit tot en met Fase 8
  stenen uit die `elements` vereisen (`DieDropFactory.systemsNotBuilt`, F5-56, issue #31).
- **Stap 5.4-7 (gereed, F5-58):** integratie en regressie over hele runs (`RewardIntegrationTests`); geen broncode gewijzigd.
- **Stap 5.5 (ontwerp besloten, nog niet geïmplementeerd, F5-59..F5-66):** fase `shop` met het optionele v3-veld
  `pendingShop` (soort, aanbod met basisprijzen, verkocht, k, r en alle factoren vastgelegd; strenge sleutels).
  Alleen landen opent de winkel; `leaveShop` altijd legaal. Prijzen in `Shop/ShopPricing` met exacte gehele
  rekenkunde en één afronding; het aanbod in `Shop/ShopGenerator` uit alleen de stream `shop` (de generatoren krijgen
  een stream-parameter met standaard `rewards`). De acties worden concreter dan de doelacties hierboven
  (vastgesteld in F5-67: `buyDie`, `buyGear`, `buyPotion`, `buyEngraving`, `rerollShop`, `leaveShop`); `sell` valt buiten 5.5
  (F5-64). Plan: PHASE5_PLAN §5.5.
- **Stap 5.5-1 (gereed, F5-68):** `Shop/ShopPricing` (intern, puur, nog niet aangesloten): `ShopKind`, `ShopPriceFactors`,
  `ExactPrice` (gereduceerde breuk, gecontroleerd), basisprijzen, `price(base:purchases:factors:)` met een vaste formule
  en één afronding half weg van nul, `rerollPrice`; `nil` = onbetaalbaar bij overloop (F5-67), monotoon in k.
- **Stap 5.5-2 (gereed, F5-69):** `drawRarity`, `GearFactory.make`/`lines` en `DieDropFactory.options` nemen
  `stream: RNGStream = .rewards`; de beloning is bit-identiek (vastgepinde vingerafdruk), met `shop` beweegt alleen `shop`.
- **Stap 5.5-3 (gereed, F5-70):** `Shop/ShopGenerator` (intern, puur, niet aangesloten): `open(kind, &run)` en
  `reroll(offer, &run)` geven een `ShopOffer` (steen- en gear-plaatsen met basisprijs en verkocht, drankje, factoren);
  alleen stream `shop`, transactioneel; `DieDropFactory.options` kreeg `count`/`exclude`, `GearFactory.make` `minimumRarity`.
- **Stap 5.5-4 (gereed, Linux en macOS, F5-71):** fase `shop` met `RunState.pendingShop` (`PendingShop`: soort, vakje, factoren, plaatsen
  met basisprijs en verkocht, drankje, k en r; geen prijs of goud opgeslagen). Strenge decodering op elk niveau (een
  onbekende sleutel → incompatibel, alleen voor `pendingShop`), invarianten in `shopViolations`, contentcontrole gedeeld
  met de beloning; niets herberekend. `legalActions()` geeft in fase `shop` voorlopig `[]` (acties in 5.5-6).
- **Stap 5.5-4a (gereed, Linux en macOS, F5-72, issue #28 gesloten):** de laadcontrole van `pendingChoice` toetst het aantal opties niet meer aan
  de huidige `blessingChoiceCount` (de grens geldt bij het trekken).
- **Stap 5.5-4b (gereed, Linux en macOS, F5-73, issue #35 gesloten):** een gewijzigde `boardSize` maakt een lopende run met een
  gegenereerd bord bewust incompatibel: de laadcontrole toetst de grootte vóór `BoardGenerator.validate`, met een eigen
  melding; beweging, verversen en generatie ongewijzigd.
- **Stap 5.5-4c (gereed, Linux en macOS, F5-74, issue #36 gesloten):** een run met `floor > floorsPerStage` is bij het laden incompatibel,
  met een eigen melding, zodat hij nooit een worp zonder legale actie bereikt; de laatste verdieping blijft speelbaar en
  een verhoging is toegestaan. De Stage-structuur per run (`boardSize`, `floorsPerStage`) is een beslispunt vóór de release.
- **Stap 5.5-5 (gereed, Linux en macOS, F5-75):** `tile.shop` en `tile.night_market` zijn ready met de goedgekeurde Engelse
  teksten; nieuwe contenthashes, golden bestanden opnieuw (alleen hashverschillen).
- **Stap 5.5-6 (gereed, Linux en macOS, F5-76):** landen op de actieve Smous (verdieping 3, 6, 9;
  `TileRules.shop(on:floor:balance:)`) of de Nachtmarkt (elke verdieping) opent in dezelfde stap een nieuw bezoek
  (`ShopGenerator.open`, alleen stream `shop`, fase `shop`, event `shopOpened`). Acties `buyDie`, `buyGear`, `buyPotion`,
  `buyEngraving`, `rerollShop` (alleen de Smous, niet als alles verkocht is) en `leaveShop` (altijd legaal, als laatste);
  elke actie één vastgelegde en opgeslagen stap. Prijzen uit de opgeslagen factoren (`ShopPricing`), goud eraf, `goldEarned`
  ongewijzigd. De gravure-dienst gebruikt de smalle `Crucible`-bron `EngravingSource.shop` (alleen `engrave`, alleen in
  fase `shop`). Savegame-schema, content, balans en hashes ongewijzigd.
- **Stap 5.5-7 (gereed, Linux en macOS bij `75266f5`, F5-77; stap 5.5 afgerond):** alleen tests en documentatie: INT-SHOP-01..05 over hele runs met
  vier winkelstrategieën en een eigen, van de implementatie onafhankelijke audit; geen broncode gewijzigd.
- **Stap 5.6-1 (gereed, Linux, F5-88):** `Events/EventCycle` (intern, puur, nog niet aangesloten): de eventselectie van F5-04 per
  pool (`EventPool` `good`/`bad`, `EventCycleState` `used`/`last`), één uniforme trekking uit stream `events` (ook bij één
  kandidaat), transactioneel; oude ID's worden genegeerd, niet opgeschoond. `RunState` en de savegame ongewijzigd (de cyclus
  komt in 5.6-3 in `RunState.eventCycles`).
- **Stap 5.6-2 (gereed, Linux en macOS bij `6b6e6d2`, F5-89, F5-90):** `Events/EventRules` (intern, puur, nog niet aangesloten): `EventSpec` (P1),
  `EventOutcome` (P2), `EventChoice`; `legalChoices`, `allowed` (alleen events met een legale optie, F5-89 P4 en F5-90),
  `apply` (legaliteit eerst, transactioneel op een kopie) en `applyEngraving`, voor twaalf CORE-events; alle effecttrekkingen
  uit stream `events`. De Scheve Teerling A raakt alleen stenen waarvan de vloek het hoogste vlak echt verlaagt (de
  Smeltkroes beslist, op een kopie). `TileRules.blessingOptions(count:stream:)` en `DieDropFactory.options(rarity:)`
  hebben standaardwaarden die het oude gedrag houden; `rewards` bit-identiek.
- **Stap 5.6-3 (gereed, Linux, F5-91):** savegame v3 additief: fase `event` met `pendingEvent` (`event`, `tile`, `pool`,
  `node` `options`/`engrave(die)`), `eventCycles` (per pool `used`/`last`, lege pools weggelaten), `curses`
  (`modifier`, `floorsLeft` 1…2) en `CombatState.Encounter.thief` met `stolenGold`; strikte sleutels; invarianten in
  `SaveDocument`, contentcontrole in `RunContentCheck` (een opgeslagen event zonder uitvoerbare optie met de actuele
  content is incompatibel; tot de parser in 5.6-4 heeft geen record een spec); `legalActions()` geeft in fase `event` en
  in een Dief-gevecht tijdelijk `[]`; de `EnemyFactory` weigert `thief` tot 5.6-6. macOS groen bij `9f9296c`.
- **Stap 5.6-4 (gereed, Linux, F5-92, F5-93):** `event` is een getypeerde soort (`Content/EventSchema.swift`) met payload
  `{pool, options: [{key, goldCost}]}` (optielabels alleen in de desc), getallen in de `balance` van het record;
  `EventRules.contentSpec` leest die payload; CV-20 houdt content, `EventRules.handlers` en `EventRules.numbers` gelijk.
  `BalanceConfig.Scaling.Thief` (`statMult`, `def` absoluut, `evasion`, `speed`, `die`, `dice`, `traits`) draagt de
  Dief-stats en `trait.flee`; `enemy.thief` blijft stub (zoals de Schaduwwacht) en staat dus in geen Stage-pool; de
  `EnemyFactory` bouwt hem pas in 5.6-6. Details: PHASE5_PLAN §5.6.6. Linux en macOS groen bij `db37ccb`.
- **Issue #44, eerste stap (F5-94):** alleen lokalisatie (zes NL- en twee EN-teksten zonder ontwerpnotatie); geen
  architectuur- of codewijziging. De lokalisatie telt mee in de contenthash (`ContentDatabase`), dus alle profielen
  krijgen een nieuwe hash. De Zegenschrijn-teksten noemen het aantal letterlijk; `LocCleanupTests` koppelt het aan
  `structure.blessingChoiceCount`. macOS groen bij `c35d15a` (620/620).
- **Stap 5.6-5 (gereed, Linux, F5-95):** de `RunManager` speelt de events. Landen op `tile.omen` (pool `good`) of
  `tile.doom` (pool `bad`) trekt in dezelfde stap één event: de ready eventrecords van de ruleset met een legale optie
  (`EventRules.allowed`, F5-89 P4), één trekking via `EventCycle` uit stream `events`, de cyclus teruggeschreven; zonder
  toegestaan event doet het vakje niets en trekt het niets. Fase `event` met `pendingEvent`; de legale acties zijn
  `GameAction.resolveEvent(EventChoice)` met de keuzes van `EventRules` (opties nooit opgeslagen, V1), tot 5.6-6 zonder
  Diefstal B. Het vervolg: het bord, fase `reward` (Vergeten Graf), fase `choice` (Kaars in het Raam, op het Voorteken;
  `RunContentCheck` staat een zegeningskeuze daar toe), de knoop `engrave` van De Oude Smid, of `curses` (Ketenvloek A:
  geschreven of ververst, afgeteld bij elke Poort-passage die de verdieping verhoogt; nog zonder gevechtseffect). Nieuwe
  `RunEvent`s: `eventStarted`, `eventChosen`, `curseApplied`, `cursesCountedDown`. De Smeltkroes heeft een smalle bron
  voor fase `event`: `EngravingSource.event` en `rearrange`/`curse` in fase `event`; de rest blijft op het bord. De schets
  in §5.1 (`event(EventState)`) is in de code fase `event` met `pendingEvent` (F5-78 E2). Linux en macOS groen bij
  `9e27c8a` (632/632).
- **Stap 5.6-6 (gereed, Linux, F5-96):** het Dief-gevecht en de Ketenvloek in het gevecht. Diefstal B neemt 25 % van het
  goud en start in dezelfde stap het gevecht (`RunManager.resolveEvent`, encounter `thief`, `stolenGold`); de stap trekt
  niets. `EnemyFactory.make(.thief)` bouwt de Dief uit `scaling.thief` (`EnemyFactory.thiefID`; HP en ATK geschaald, Def
  altijd 0); de laadcontrole (`RunContentCheck`, F4-74) staat de stub `enemy.thief` alleen in een Dief-gevecht toe en
  een Dief-gevecht alleen tegen hem. Alleen de RunManager-stap `finishCombat` van een gewonnen Dief-gevecht betaalt
  `stolenGold` + `winBonus` terug (`EventRules.thiefWinBonus`, uit `event.thief.balance`; `RunEvent.thiefRepaid`), in
  dezelfde stap waarin het gevecht verdwijnt: opslaan, hervatten of een crash geven nooit een tweede uitbetaling;
  `RunState.finishCombat` blijft zonder statistiek. Een actieve Ketenvloek wordt bij elke gevechtsstart in
  `EnemyFactory.start` een `TimedModifier` zonder looptijd in `combat.hero.modifiers` (bron `modifier.curse_slow`):
  bewaard met het gevecht, dus een lopend gevecht houdt zijn stats (R-4, F5-86 c); `StatusSystem.modifiers` voegt voor
  de status `curse_slow` niets toe als die wijziger er al is (niet stapelen). Geen schemawijziging.
- **Stap 5.6-7 (gereed, Linux, F5-97):** alleen tests, geen architectuurwijziging. INT-EVT-04 bevestigt dat een eventstap één atomair opgeslagen stap is (een crash geeft de stap ervoor of erna, nooit dubbel); INT-EVT-05 en DT-05 bevestigen dat `events` geen andere stream voedt en dat een eventkeuze van geen andere stream afhangt. Linux en macOS groen bij `819eaca` (642/642).
- **Stap 5.7 (F5-99..F5-106):** de minigames in `Minigames/MinigameRules.swift`, alleen uit de stream `minigame`.
  Bouwveld en Fortuinrad werken bij het landen in dezelfde stap (bakens; goud, drankjes, of fase `reward`/`choice`).
  Eenentwintig speelt in de nieuwe fase `minigame` met het optionele v3-veld `pendingMinigame` en de actie
  `twentyOne(bet/leave/draw/stand/takeGold/takeGear)`, elke actie een eigen opgeslagen stap (F5-106).
- **Stand van de code (2026-12-10, `6d960d3`):** de doelset hierboven is nog niet helemaal gebouwd.
  - **Fasen in de code:** `awaitingRoll`, `movementPreview`, `choice`, `reward`, `shop`, `event`, `minigame`,
    `combat`, `victory`, `defeat`.
  - **Acties in de code:** `beginRun`, `rollMovement`, `confirmMovement`, `choose`, `skipChoice`, `engrave`,
    `rearrange`, `melt`, `combatStep`, `combatDecide`, `finishCombat`, `equipGear`, `discardGear`, `takeDie`,
    `skipDie`, `buyDie`, `buyGear`, `buyPotion`, `buyEngraving`, `rerollShop`, `leaveShop`, `resolveEvent`, `twentyOne`.
  - **Nog niet gebouwd uit de doelset:** `moveDie` (gepland in P2-6a, F5-107 A3: alleen in `awaitingRoll`, geen
    schemawijziging, trekt niets), `usePotion` buiten het gevecht, `useEngravingToken`, `sell`, `ext`,
    en de fasen `rowEditor` en `bossIntro`. De Slagrij-editor wordt in P2 geen eigen fase: het is een scherm in fase
    `awaitingRoll` dat `moveDie` gebruikt.
- **Einde van de run (stap 5.9, F5-124):** een worp die de laatste Poort bereikt, wordt bevestigd en gaat in dezelfde stap
  naar het baasgevecht (drankjeslading, 10 % herstel, `finalGatePassed`, `combatStarted`). De overwinning op de baas
  (`victory`) of een nederlaag (`defeat`) eindigt de run in de stap zelf met `runEnded(RunEnding)`: afrekening naar
  `pendingEmbers`/`pendingShards` (`RunSettlementRules`) en de score (`RunScore`). Opgeven is `RunManager.abandon()`
  (`abandon(savingTo:as:)` met opslag), een menuactie buiten `legalActions()`; het resultaat is een nederlaag met
  uitkomst `abandoned`. Een beëindigde run (`isEnded`) heeft geen legale acties.

### 5.2 Gevecht in rondes (Dobbelslag)
`CombatEngine.advance(_:until:)` speelt hele rondes af volgens GAME_DESIGN §6.1:
1. **Rondestart**, in deze volgorde (F4-66): sudden-death-factor van de ronde en wachtende baasfasen (F4-22) →
   `onCombatStart` (alleen ronde 1) → dood-check → `onBossStart` (ronde 1, alleen tegen een baas, F4-73) →
   dood-check → geplande effecten (`when: nextRound`) → dood-check → Regen (held, dan vijand; heal-plafond) → statusticks → dood-check → `onLowHP`
   (F4-81) → gezel-cooldown −1 → Echo-accumulator → `onRoundStart` → dood-check. `onCombatStart` en geplande
   effecten komen dus vóór de Regen; de cooldown daalt pas na de statusticks, zodat een statusdood het gevecht
   beëindigt zonder cooldownstap (F4-66, bevestigd).
2. **Worpen:** held (RollPipeline `combat`) en vijand (`die.enemy.*`, zelfde pipeline, stap 4 = vijand-
   wijzigers op zichzelf).
3. **Rite:** ComboDetector → beste rite (held, bazen).
4. **Beslispunt "na de worp"** (EXP, `emberRerolls`, optioneel): Asgloed-rerolls → opnieuw stap 7 van de
   pipeline en stap 3.
5. **Initiatief:** hoogste Speed; gelijk → held.
6. **Slagen om en om** (StrikeResolver §5.5); een zijde zonder resterende stenen wacht. Kill → gevecht
   eindigt na afhandeling van `onKill`.
7. **Echo** (max 1 per zijde per ronde) · **rondeeinde:** `onRoundEnd`, schilden vervallen (F4-1), looptijden −1 (F4-30), beslispunt drankje bij HP < 40%.

Uitvoer: `[CombatEvent]` (`roundStarted`, `diceRolled(side, RollTrace)`, `riteFormed`, `strike(StrikeTrace)`,
`echo`, `counter`, `statusTick`, `heal(capped:)`, `decision`, `roundEnded`, `combatEnded`).

**Bewaarpunten en hervattingscontract (F4-34).** Een gevecht wordt alleen opgeslagen op een bewaarpunt
`CombatState.cursor`: `roundStart(n)` (niets van ronde n toegepast), `decision(kind)` (Fase 4: `potion` aan het
rondeeinde; `afterRoll` voor X2 in Fase 8) of `ended(outcome)` (afsluiting F4-32 toegepast). Op een bewaarpunt is elk
effect vóór de cursor volledig toegepast (state, budgetten, RNG) en geen enkel effect erna; `advance` gaat verder vanaf
de cursor; laden voert niets uit en trekt niets. Opslaan midden in een slag kan niet. De RNG staat in `RunState.rng`
(stream `combat`, F4-2). Toets: DT-09 (hervatten = onafgebroken), DT-10 (twee processen), DT-11 (`.end` = stapsgewijs).

**Implementatie (Fase 4 stap 2a, `Combat/`).**
- `CombatSession` speelt van bewaarpunt naar bewaarpunt: `step()` (vanaf `roundStart`), `decide(option)` (vanaf een
  beslispunt), `advance(until: .nextDecision | .end, threshold:)`, `automaticChoice(threshold:)` (F4-33),
  `save(to:)` en `resume(from:…)` (laden voert niets uit en trekt niets).
- De regels van een ronde zitten achter het protocol `CombatRules` (`playRound`, `resolve`). Een regelstap werkt op
  een kopie van de run en wordt alleen vastgelegd als hij eindigt op een geldig volgend bewaarpunt
  (`roundStart(n+1)`, beslispunt of einde in dezelfde ronde, invarianten in orde); anders `contractViolated` en blijft
  de sessie ongewijzigd. Een half gespeelde ronde is dus nooit zichtbaar of op te slaan.
- ~~`ProbeCombatRules`~~ (stap 2a, triviaal proefgevecht om het raamwerk te toetsen) is in stap 7 verwijderd; alles
  (simulatie, `cinder-tool`, harnas, DT-09..11) draait nu op de `CombatEngine`.
- `CombatScenario`: held + vijand zonder volledige run (vijandwaarden ongeschaald uit content, heldstats expliciet
  tot stap 3); `simulate` geeft elke gebeurtenis en elk bewaarpunt als canonieke JSON-regel.
- `cinder-tool simulate-combat --seed CODE [--enemy ID] [--hp N] [--save FILE]` voor DT-10.
- `CombatEvent` wordt niet opgeslagen en mag per versie veranderen.
- **Opslaan na elke stap (stap 9.3, F4-75):** `step(savingTo:)`, `decide(_:savingTo:)`, `advance(until:threshold:savingTo:)`
  en `persist(to:)`. Volgorde: regelstap op een kopie → vastleggen → atomisch opslaan → events teruggeven. Een
  mislukte opslag gooit `CombatSession.SaveFailed` (events, cursor, reden); de sessie houdt de vastgelegde stap
  (`hasUnsavedState`) en de volgende opslag schrijft alles opnieuw. Een crash laat het vorige of het nieuwe
  bewaarpunt achter (primair, `.tmp` via P-3 of `.bak`); het vervolg daarvandaan is identiek. Gevolg (O-11): bij een
  crash tussen een keuze en de volgende geslaagde opslag kan die keuze opnieuw gemaakt worden.
- **Statistieken en afsluiting (stap 9.4, F4-76):** `RunStatistics` worden in de regelstappen bijgewerkt
  (`combatsWon` bij een overwinning, `goldEarned` bij `gainGold`, `highestStrike` per slag van de held) en horen bij
  het bewaarpunt. `RunState.finishCombat()` vanaf `ended`: verlies → `.defeat`, baas verslagen → `.victory`, andere
  overwinning of gevluchte vijand → `.awaitingRoll`; `combat = nil` en de fase samen, idempotent.
  `CombatSession.finish(savingTo:)` slaat dat atomisch op; de sessie zelf blijft ongewijzigd (herhaalbaar).
  `highestStrike` = hoogste daadwerkelijke schade van één slag van de held (schild + HP, zonder overkill en
  gezelschade). Een baas vlucht nooit (F4-77): CV-17 en de laadcontrole verbieden het; `finishCombat` weigert het.

**Implementatie (Fase 4 stap 7, `Combat/CombatEngine.swift`, `Combat/CombatEvent.swift`; F4-64..68).**
- `CombatEngine` is de `CombatRules` van het spel en alleen coördinator: worpen, waardewijzigers, ★ en rite komen uit
  RollPipeline/ComboDetector/StrikeEvaluator; triggers, condities, budgetten en toestandseffecten uit de EffectResolver
  (die slageffecten en `custom` teruggeeft); één slag uit de StrikeResolver; statussen uit het StatusSystem; effectieve
  stats uit de StatModifierStack (+ statusmodifiers + `activePassives`); plafonds uit CapPolicy. `CombatContext` draagt
  die diensten. Wie slaat (Doornsteen niet) leest de engine via `StrikeEvaluator.strikes`, dezelfde lezing als de
  rite-keuze.
- Ronde n: rondestart (F4-66) → worpen held, vijand → worp-events (F4-65) → initiatief → slagen om en om per
  combinatiewaarde met Echo na de eigen laatste slag (F4-64); per slag `onStrike` → StrikeResolver → trace-events →
  dood-check doel (Laatste Wake) → `onKill` of counter → dood-check aanvaller (F4-13) → rondeeinde of afsluiting (F4-68).
  Sudden death via `StrikeInput.damageFactor` (`CombatEngine.suddenDeathFactor`) op gewone slagen, Echo, counter en
  gezel-/effectschade; niet op status- en zelfschade (F4-11).
- Worp-triggers in twee fasen (F4-65): de waardewijzigers van `onCombatRoll`/`onEnemyRoll` in pipeline-stap 4–5
  (`DiceModifier`), de overige effecten bij de worp-events van stap 7; de EffectResolver slaat steen-effecten in de
  eventfase over, dus geen regel draait twee keer. `lastRolls` wordt bij de worp gewist: de vlakken van de vorige
  ronde tellen niet mee.
- **Eén dood-afhandeling** (`deathCheck`, F4-66) voor elke schadebron: slag, Echo, counter en effectschade lopen via
  `afterStrike` (trace-events met `onDamageTaken`/Laatste Wake → dood-check doel eerst → `onKill` van de doder →
  `onLowHP` → counter); statusticks, geplande effecten, zelfschade en `onRoundEnd`/`onPotionUsed` via dezelfde
  `deathCheck` zonder doder (held eerst, geen `onKill`). Geplande effecten worden bij de rondestart verwerkt als
  effecten van de trigger die ze plande. **Laatste Wake (F4-89):** redt bij elke dodelijke schade behalve een statustick.
  Bij slagschade antwoordt hij op `onDamageTaken`; waar de recursiegrens dat onderdrukt (effect- en gezelschade) en bij
  baasregelschade (`rerollCost`) vraagt `deathCheck(rescue:)` hem, op niveau 0 en alleen de `surviveLethal`-luisteraars;
  een statustick vuurt `onDamageTaken` zonder Laatste Wake.
- `onLowHP(p)` (definitief, F4-81; O-7 optie (b)): vuurt wanneer de HP van een kant overgaat van ≥ p naar < p van
  de max HP, strikt in duizendsten zoals `hpBelowPct`; één keer per daadwerkelijke daling; eerst de dood-check, daarna
  de trigger; alleen voor de kant die HP verliest; elke drempel van een luisteraar afzonderlijk; na genezing tot ≥ p
  kan een nieuwe daling opnieuw vuren (geen opgeslagen toestand). Elke schadebron controleert alleen haar eigen daling
  (HP vlak ervoor → vlak erna; bij de controle nog onder p): slagschade op het niveau van `onDamageTaken`, statusticks
  op niveau 0, geneste schade en HP-verlies binnen een effect één niveau dieper (bij de recursiegrens onderdrukt en
  gelogd). Zo vuurt één daling nooit twee keer.
- **Echo** (F4-82, F4-83): de Echo volgt na de eigen laatste slag en gebruikt de hoogste **slaande** steen (gelijk → de
  eerste in de worp; slaat geen steen, dan geen Echo; een Slagrij zonder stenen: de Vuist), riteMult 1, geen natuurlijke crit. `onStrike` van de Echo vuurt
  op het oorspronkelijke slot van die steen; `onEcho` vuurt zonder slot. Bron: de accumulator (−1) of een `addEcho`;
  een `addEcho` gaat vóór en laat de accumulator staan. Hoogstens `caps.echoPerRound` Echo's per kant per ronde.
- **Slagmodifiers uit worp-events** (F4-84, bevestigd) gelden voor alle eigen slagen van die ronde: gewone slagen
  (Tweeling twee keer, Vuist) en de Echo; `comboMultAdd` alleen voor scorende stenen (dus niet de Echo, F4-10). Niet
  voor counters, niet voor `dealDamage` en niet voor gezelschade. Ze vervallen aan het einde van de ronde (regelstap-boekhouding, R-1).
- **Statusdood** (F4-85): een dood door een statustick heeft geen doder: de dood-check zonder doder, geen `onKill`.
- **Gezel-cooldown** (F4-86): klaar bij de start van elk gevecht; gevuurd in ronde r → weer klaar in ronde r + N
  (−1 bij elke rondestart, na de statusticks en hun dood-check, F4-66).
- De boekhouding van één ronde (worpen, slageffecten uit de worp, Echo's) leeft alleen binnen één regelstap; alles wat
  een bewaarpunt overleeft staat in `RunState` (R-1). `CombatEngine.advance(_:until:threshold:context:)` loopt via
  `CombatSession`, dus via het hervattingscontract.
- `CombatEngine(audit: true)` controleert na **elk** event de PT-08-invarianten en gooit
  `auditFailed(event:round:cursor:last:problems:)`: de index van het event in de regelstap, de ronde, de cursor, het
  event zelf en per schending een regel die met de code begint en de waarden noemt. Het DT-09-harnas en alle
  engine-tests spelen zo.

  | Code | Invariant (na elk event) |
  |---|---|
  | A1 | RunState-invarianten (`invariantViolations`): 0 ≤ HP ≤ max, schilden ≥ 0, statussen en cursor geldig |
  | A2 | passieve heal deze ronde ≤ heal-plafond, per kant (D28, F4-4) |
  | A3 | per slag: mult ≤ `multCap`, crit-kans ≤ plafond, trefkans binnen [min, max] (niet bij `direct`/niet-slaand), geen negatieve schade |
  | A4 | een counter volgt direct op een gewone slag of Echo van de tegenstander die een counter gooide, en wordt zelf nooit gecounterd (F4-9) |
  | A5 | elke slag, Echo, counter en gezel-/effectschade draagt de sudden-death-factor van de ronde (F4-11) |
  | A6 | Echo's per kant per ronde ≤ `caps.echoPerRound` (BAL §3.4) |
  | A7 | drankjes ≤ 1 per ronde; ladingen binnen [0, capaciteit] (BAL §3.5) |
  | A8 | geen budget boven zijn maximum; Laatste Wake ≤ `budgets.lastWakePerRun` (BAL §12) |
  | A9 | baasgevecht: fase en wachtende fase ≤ aantal fasen; de baas heeft precies de stenen (in volgorde) en de permanente fasemodifiers van zijn ingegane fasen (nooit minder, F4-19; geen reset, F4-69); buiten een baasgevecht fase 1 zonder wachtende fase; een fase wisselt alleen direct na `roundStarted` (F4-22, F4-69) |
- `BossRules` (stap 8, `Combat/BossRules.swift`): een dienst in `CombatContext` naast `StatusSystem`, **geen** tweede engine. Pure functies over RunState: `reachedPhase` (in de dood-check: zet `enemy.pendingPhase`, drempel inclusief in duizendsten, F4-71), `enterNextPhase` (eerste stap na `roundStarted`, één fase per `bossPhase`-event: `addDice` met nieuwe iid, `addStats` en de generieke fase 3 als `TimedModifier` zonder einde; niets wordt gereset, F4-69), `potionHealMult` (Tollenaar vóór de heal, F4-70), `custom` (baasregels; `rerollCost` wacht op `onReroll`, F4-73), `applyImmunity` (−1 per baassteen in de ronde waarin een verwijdering wordt uitgevoerd, stap 5, F4-72) en `invariantViolations` (A9). `onBossStart` vuurt in ronde 1 na `onCombatStart`. Waardewijzigers van een baasfase komen per luisteraar uit `allEffects`, dus alleen die van de actieve fase. Alles wat een baas tussen bewaarpunten houdt, staat al in savegame v2 (`enemy.phase`, `enemy.pendingPhase`, `enemy.dice`, `enemySide.modifiers`)
- `CombatEvent`: `roundStarted`, `heal`, `statusTick`, `diceRolled`, `initiative`, `strike(StrikeTrace)` (gewoon,
  Echo, Counter, gezelschade), `effect(EffectLog)`, `suppressed`, `shieldExpired`, `roundEnded`, `decision`,
  `decided`, `potion`, `combatEnded`.
- `EnemyFactory.start` legt de gezel vast met zijn vaardigheid klaar (F4-28). De ID-remapper van SaveManager laat
  `path`-waarden (`ScheduledEffect.path`, bijv. `pet.ability`) ongemoeid: dat zijn plaatsen in een record, geen ID's.

**Determinismeregels (F4-35).**
| # | Regel |
|---|---|
| R-1 | Elke waarde die het vervolg beïnvloedt, staat in `RunState` of is een pure functie van `RunState` + content + BalanceConfig; caches worden na het laden opnieuw opgebouwd |
| R-2 | Opgeslagen gevechtswaarden zijn gehele getallen; percentages en Speed in duizendsten (`…Milli`); `Double` alleen binnen één berekening, met de afrondingsplekken van BALANCING (T6) |
| R-3 | Geen libm (`pow`, `exp`, `log`) in de gameplay; gehele exponenten via herhaald vermenigvuldigen; gebroken exponenten één keer per Stage als getoetste tabel (UT-CFG-04) |
| R-4 | Vijand-, baasstats en held-max-HP worden bij de gevechtsstart als gehele getallen vastgelegd; wijzigingen lopen via opgeslagen tijdelijke modificatoren |
| R-5 | In `Combat/` en `Effects/` geen iteratie over `Dictionary`/`Set` die trekt, optelt of uitzendt (UT-LINT-02, DT-10) |
| R-6 | Een identiek vervolg geldt bij gelijke content- én balanshash; een andere `balanceHash` geeft een melding (§9) |

### 5.3 Volgorde van effecten (deterministisch)
Geldt voor de StatModifierStack, stap 4 van de RollPipeline en voor triggers met dezelfde trigger:
```
basisstats → archetype (×1,2/×0,8) → meta (training, Erfstenen) → relics (loadout-volgorde)
→ sub-uitrusting (slotvolgorde) → zegeningen (volgorde van verkrijgen) → Tekens → gezel
→ extensies (registratievolgorde) → baas-/vloek-/modifier-regels → CapPolicy
```
Stat-formule: `(basis + Σplat) × (1 + Σpct) × Πmul`, daarna plafonds. Binnen een bron: volgorde in de
definitie. Gelijk moment, verschillende zijden: eerst de zijde die aan zet is.

**Implementatie (Fase 4 stap 3, `Combat/StatModifierStack.swift`, `Combat/StatBreakdown.swift`; F4-49..52).**
`StatModifierStack.hero(run)` en `.enemy(base:traits:ruleset:)` geven een `StatBreakdown`: per `StatKey` (vaste
volgorde) de basis, de bijdragen (`StatLayer`, bron, plat/pct/mul), de ruwe waarde, de begrensde waarde en welke grens
gold, plus de overgeslagen statregels met reden; `combatStats` levert de vastgelegde `CombatStats` (R-4).
`effective(_:modifiers:)` legt de `TimedModifier`s erop tijdens het gevecht. Grenzen alleen via
`CapPolicy.clamp(_ stat:_:)` (plafonds + `caps.statFloors`). `CombatScenario` neemt beide kanten uit de stack.
Lint (vanaf stap 3 in elke stap): UT-LINT-01 (geen getallen behalve 0 en 1 in `Combat/`, `Effects/`; uitzondering
alleen met `// lint: allow <reden>`), UT-LINT-02 (geen ongesorteerde iteratie over Dictionary/Set).

### 5.4 RollPipeline (GAME_DESIGN §5.3)
```swift
public enum RollContext { case movement, combat(side: Side), minigame(MinigameKind) }
public struct RollPipeline { public func roll(_ dice: [DieInstance], _ ctx: RollContext,
                                              _ s: RollEnvironment, rng: inout SeededRNG) -> RollResult }
```
| Stap | Wat | Uitbreidbaar via |
|---|---|---|
| 1 Gooien | uniform vlak per steen (stream per context) | — |
| 2 Basis | vlakwaarde + gravures + tellers (Ziel, As) | extensie-stage |
| 3 Afgeleid | Spiegel, Tweeling, Zandloper | — |
| 4 Held-wijzigers | effecten in volgorde §5.3 | effecten |
| 5 Vijand-/baas-wijzigers | Zesloze Koning, Moeder der Ketenen, affixen; clamp 0–9 | effecten |
| 6 Wildcards | ★ kiest 1–6 die de rondeschade maximaliseert (gelijk → laagste); max 2 ★ geëvalueerd | — |
| 7 Definitief | ComboDetector, `naturalMax`-vlaggen, triggers `onFaceRolled`/`onNaturalMax`/`onCombo` | EXP: `onRite` |
`RollResult` bevat per steen: `rolledFace`, `base`, `derived`, `final`, `isNaturalMax`, `special`,
en een `RollTrace` (welke bron wat veranderde).

**ComboDetector:** een pure functie `(finalValues, context, ruleset) → [ComboCandidate]`, tabelgedreven
uit `combo.*` (combat) en `rite.*` (movement, EXP). De keuze van de beste rite rekent de verwachte
schade per kandidaat uit (zonder RNG). Bij gelijke schade wint de hoogste rang. Wildcards: brute force
≤ 6².

### 5.5 StrikeResolver (BALANCING §3.2–3.4)
```
1 trefkans (natuurlijk max → raak)    2 crit (natuurlijk max of kans, CapPolicy)
3 basis = ATK × waarde / 3,5          4 mult = (rite + Σadd) × Πmul → min(multCap)
5 × CritDMG (≤ ×3) + platte bonussen  6 Def: max(0,25x, x − Def)
7 schild                              8 afronden (half away from zero, T6); min 1 als waarde ≥ 1
9 HP − schade; lifesteal → heal-pool (plafond 15%/ronde)
10 triggers onHit/onCrit/onDamageTaken (TriggerBudget, recursie 1)    11 counter-check (geen counter op counter)
```
Uitvoer: `StrikeTrace` met alle tussenwaarden (UT-STR-* gebruikt deze als golden).

**Implementatie (Fase 4 stap 5).** `Combat/StrikeTrace.swift`, `StrikeResolver.swift`, `StrikeEvaluator.swift`:
- `StrikeInput` (soort `normal`/`echo`/`counter`/`direct`, waarde, natuurlijk max, rite-mult, Σadd, Πmul, plat,
  crit-override, `noStrike`, sudden-death-factor); `apply(_:atk:)` vouwt de `StrikeEffect`s van de EffectResolver in en
  geeft `addEcho`/`dealDamage` terug aan de engine (F4-58).
- `StrikeResolver.resolve(input, attacker:, defender:, state:, draws:)` is puur: de trekkingen komen als
  `StrikeDraws` binnen; `strike(_:attacker:defender:&run)` trekt ze uit `combat` (F4-60) en schrijft HP, schild,
  lifesteal en tellers. `echoValue`/`counterValue` voor Echo en Counter (F4-9).
- `StrikeEvaluator` (F4-15, F4-59) kiest rite en ★ op ruwe schade met per-steen-factoren en rite-bonussen;
  `Tools/round_ev.py --rounding` rondt elke slag af zoals de engine (C-4).

**Implementatie vijanden en statussen (Fase 4 stap 6).** `Combat/ScalingTable.swift`, `EnemyFactory.swift`,
`StatusSystem.swift`, `Foundation/Numerics.swift`:
- `ScalingTable`: HP-, ATK- en Def-schaal per verdieping en Stage (BALANCING §7.1), `stageFactor^0,8` als tabel in
  duizendsten via `Numerics.rationalPower` (geen libm, R-3), trait-factor.
- `EnemyFactory.make(_:encounter:floor:stage:shadows:ruleset:)` → `EnemyBlueprint` (geschaalde basis, stenen, traits,
  `StatBreakdown`, vastgelegde `CombatStats`) voor normaal, kampioen, schaduw en baas; elite gooit `notYet` (F4-61/62).
  `start(&run, …)` legt de stats vast (R-4) en zet de cursor op `roundStart(1)`.
- `StatusSystem`: Schroei aan het rondebegin, Ketenvloek als Speed-modifier, aftellen aan het rondeeinde (statussen en
  `TimedModifier`s), opruimen aan het einde van het gevecht (F4-63).

---

## 6. Triggers, condities en effecten
Een effect in content: `{ trigger, condition?, effect, budget?, stacking?, fallback?, requires? }`
(CATALOG §0.1). De vocabulaire is **gesloten**: alleen onderstaande namen zijn geldig (CV-04).

### 6.1 Triggers
| Groep | CORE | EXP |
|---|---|---|
| Run/bord | `passive`, `onRunStart`, `onFloorStart`, `onMovementRoll`, `onDouble`, `onPassTile`, `onLandTile`, `onLapComplete`, `onShopEnter`, `onChoiceOffered`; F5-136: `onFloorComplete` (bord), `onCombatWon` | `onRite(k)`, `onRiteCharge`, `onReroll` |
| Gevecht | `onCombatStart`, `onBossStart`, `onRoundStart`, `onCombatRoll`, `onEnemyRoll`, `onFaceRolled(v)`, `onNaturalMax`, `onCombo(k)`, `onStrike`, `onHit`, `onCrit`, `onMiss`, `onEcho`, `onCounter`, `onDamageTaken`, `onShieldGained`, `onShieldBroken`, `onSelfDamage`, `onKill`, `onPotionUsed`, `onLowHP(p)`, `onRoundEnd`, `onCombatEnd` | `onElementApplied`, `onStatusTick` |
| Dobbelsteen | `onDieUpgraded`, `onDieAcquired`, `onDieMelted` | — |

### 6.2 Condities
`rollIs(double | sumEq(n) | sumGte(n) | sumLte(n) | contains(v))`, `comboAtLeast(k)`, `faceIs(f)`,
`valueIs(v)`, `dieIs(id)`, `dieTag(t)`, `hpBelowPct(p)`, `hpAbovePct(p)`, `floorGte(n)`, `stageIs(id)`,
`tagCount(t, n)`, `chance(p)`, `roundGte(n)`, `isBoss`, `goldGte(n)`, `and[…]`, `or[…]`, `not(…)`.
EXP: `riteIs(k)`, `elementOn(e)`, `emberGte(n)`, `isElite` (flag `challenges`).
Fase 4 (F4-21): `roundEvery {n, offset}` (CORE): waar in ronde r met (r − offset) mod n = 0.
Fase 4 (F4-40): `strikeEvery {n}` (CORE): waar op elke n-de eigen slag in dit gevecht (Echo telt, Counter niet).
Fase 3 evalueert per steen: `valueIs`, `faceIs`, `dieIs`, `dieTag`, `chance`, `roundGte`, `and`/`or`/`not`;
de overige condities hebben gevechts- of runstate nodig (Fase 4) en gooien tot dan een fout in plaats van te gokken.
`chance(p)` trekt uit de stream van de lopende context (determinisme).
**Buiten een gevecht (F5-136).** Er vuren alleen `onMovementRoll`, `onDouble`, `onLapComplete`, `onFloorComplete` en
`onCombatWon` (§5.1); `onRunStart`, `onFloorStart`, `onPassTile`, `onLandTile`, `onShopEnter` en `onChoiceOffered`
hebben nog geen moment en geen content. `rollIs` leest bij een bewegingstrigger de bewegende waarden van die worp
(`EffectContext.movementRoll`), anders de gevechtsworp van de eigen kant. `chance` en `statUp` trekken uit `board`.
`statAdd` van de held is buiten een gevecht een run-blijvende winst (`hero.statGainsMilli`, F4-48); `statMul` doet daar
niets.

### 6.3 Effecten
| Groep | CORE | EXP |
|---|---|---|
| Stats | `statAdd`, `statMul`, `statUp(random)` (BALANCING §4.4) | `resonanceBonus` |
| Leven | `heal`, `healPct`, `addShield`, `gainPotionCharge`, `selfDamage` | — |
| Economie | `gainGold`, `gainEngravingToken`, `modifyPrice` | `gainEmber` |
| Slag | `bonusDamage`, `modifyStrike` (mult/add/crit), `addEcho`, `critRangeAdd`, `comboMultAdd` | `applyElement` |
| Dobbelsteen | `dieValueAdd {amount, target?}`, `setDieValue {value, target?}` (target `each`/`lowest`/`highest`), `modifyFace`, `engrave`, `dieCounterAdd {counter, amount ≥ 1, face?: 0–5 \| "random"}`, `removeEnemyDie` (min 1, bazen immuun) | `gainReroll`, `riteCharge`, `setPathValue` (diceControl) |
| Bord | `modifyTileWeights`, `placeBeacon`, `teleport(n)` | — |
| Status | `applyStatus(curse_slow, scorch)` | `applyStatus(burn, frozen, chain, shadow)` |
| Overig | `custom {id, rule?}`: alleen voor bazen, events en traits; `id` = eigen record-ID; golden test per (id, rule) | — |
| Fase 4 | `dealDamage {atkMult}` (schade buiten een slag, F4-41), `surviveLethal {hp}` (F4-42) | — |

**Fase 4-uitbreidingen (F4-21).** Een effect krijgt een optioneel veld `subject`: `"self"` (standaard) of
`"opponent"`: het effect luistert dan naar de trigger van de tegenstander (bijv. `onPotionUsed` van de held voor
`trait.potion_leech`). Bazen krijgen een fase-schema `phases: [{atHPPct, addDice, addStats, effects}]` in plaats van
fase-effecten (overgang F4-22). `custom(id)` gebruikt de ID van het eigen record (`boss.pale_toll`, `trait.flee`).

**Gevechtsschema (Fase 4-stap 1, `Content/CombatSchema.swift`, CV-17/CV-18).** Getallen zijn overal een getal,
`{sleutel}` (uit `balance` van het record) of `@pad` (BalanceConfig).
| Effect | Argumenten (gesloten) |
|---|---|
| `statAdd` | `stat`, `amount` (≠ 0), `perPip?` — plat (F4-38) |
| `statMul` | `stat`, `amount` — Σpct; met `stacking: multiplicative` Πmul (F4-38) |
| `heal` · `healPct` | `amount` · `pct` (0–1) |
| `addShield` | precies één van `amount`, `pctMaxHP`, `valueMult` |
| `selfDamage` | precies één van `amount`, `pctMaxHP`; `minHP?` ≥ 1 (nooit dodelijk, F4-12) |
| `gainGold` | precies één van `amount`, `perLastValue`, `perPip` |
| `bonusDamage` | precies één van `amount`, `atkMult` |
| `modifyStrike` | ≥ 1 van `mult`, `add`, `crit` (`force`/`natural`), `noStrike`, `echoValueMult` (F4-39) |
| `critRangeAdd` · `comboMultAdd` | `amount` (geheel 1–5) · `amount` (> 0) |
| `removeEnemyDie` | `count?` (1–3), `when?` (`thisRound`/`nextRound`) |
| `applyStatus` | statusnaam, of `{status, stacks?, rounds?}`; treft de tegenstander |
| `dealDamage` · `surviveLethal` | `atkMult` · `hp` (geheel ≥ 1) |
| `custom` | `id` (= eigen ID), `rule?`, verder alleen getallen; alleen boss/event/trait |
Condities: `roundEvery {n ≥ 2, offset < n}`, `strikeEvery {n ≥ 2}`, `hpBelowPct`/`hpAbovePct`/`chance` (0 < p < 1),
`comboAtLeast` (een `combo.*`), `valueIs` (0–9 of een lijst), `roundGte`/`floorGte` (≥ 1), `isBoss` (bool).
`subject: "opponent"` alleen bij triggers met één handelende kant (`CombatSchema.actorTriggers`).
Recordschema's: `boss {stats, dice, phases}` (F4-44), `gearBase {slot, primary?, archetype?}` en `gear {base}` (F4-45),
`pet {role, ability}` + `balance.cooldown` (F4-43). Wat de getallen in een gevecht doen, volgt in stap 3–8.
Een baas vlucht nooit (F4-77): een `custom`-regel op een baas moet in `BossRules.rules` staan (CV-17) en een baas heeft geen `traits`.

### 6.4 Budget en stapelen
- `budget`: `perStrike | perRound | perCombat | perFloor | perRun` + max (standaard: BALANCING §12).
- `stacking`: `additive` (standaard) · `multiplicative` (vereist een conditie, BALANCING §11, regel 2) ·
  `highestOnly` · `unique`.
- **TriggerBudget** telt per `(bron-instantie, effect-index, scope)` en reset op scopegrenzen.
  **Recursiediepte 1:** een effect dat door een trigger is ontstaan, vuurt zelf geen triggers
  (het event wordt wel gelogd).

**Implementatie (Fase 4 stap 4).** `Effects/EffectResolver.swift`, `EffectContext.swift`, `ResourceBudget.swift`:
- `EffectResolver.handling` geeft elk vocabulaire-effect één afhandeling (`state`, `strike`, `engine`, `dice`,
  `later(fase)`; F4-56). `fire(ctx, &run)` loopt de luisteraars af (F4-53), `fireAll` ook de gevolg-events
  (breedte eerst, tot de recursiegrens), `fireAbility` de gezelvaardigheid, `runScheduled(round:)` geplande effecten,
  `activePassives(of:)` de voorwaardelijke stat-regels als `TimedModifier`s voor `StatModifierStack.effective`.
- `EffectContext {event, actor, value, stream}`; `EffectResult {fired, strike, engine, followUps, suppressed}`:
  slag-effecten (`StrikeEffect`) en `custom` worden teruggegeven, niet uitgevoerd.
- `ResourceBudget`: goud uit triggers per verdieping, stat-stappen per bron per verdieping, Laatste Wake per run;
  tellers in `RunState.counters.resources` (F4-48). Condities en bedragen: F4-54..F4-57.

### 6.5 Fallback
Een effect met `requires` dat in een profiel zonder die flag draait, gebruikt zijn `fallback` (bijv.
`gainReroll` → `gainGold(10)`), of wordt overgeslagen als het hele item die `requires` heeft (dan zit het
niet in de pool).

### 6.6 Een nieuw effecttype toevoegen
1. Enum-case + `EffectHandler` (CORE of extensie). 2. Validatorregel. 3. Golden test. 4. Vermelding in
deze tabel. Content die het gebruikt, kan pas daarna in een pack.

---

## 7. State-model
### 7.1 RunState en HeroState
```swift
public struct RunState: Codable, Equatable {
    public var schemaVersion: Int
    public var runID: UUID, seed: UInt64, ruleset: Ruleset, contentHash: String   // packversie bij de start
    public var rng: RNGStreams                    // board, movement, combat, rewards, events, shop, minigame
    public var stageID: ContentID, floor: Int, turn: Int, ascension: Int, dailySeed: String?
    public var phase: RunPhase
    public var board: BoardState                  // vakjes, positie, bakens (≤ 10), schaduwen (≤ 4)
    public var hero: HeroState
    public var pet: PetState?
    public var metaSnapshot: MetaLoadout          // training, Erfstenen, relic-loadout (★), startoptie — bevroren
    public var counters: Counters                 // budgetten perFloor/perRun, Laatste Wake, goud-uit-triggers
    public var runStats: RunStatistics            // voor Runscore en Statistieken
    public var extensions: [ExtensionID: ExtensionStateBlob]
}
public struct HeroState: Codable, Equatable {
    public var archetype: ContentID?, hp: Int, gold: Int
    public var potions: (charges: Int, capacity: Int)
    public var engravingTokens: Int               // Graveertekens, max 3 (D23)
    public var gear: [GearSlot: GearInstance]     // 4 slots
    public var blessings: [ContentID], upgrades: [ContentID]    // Tekens (EXP)
    public var dice: [DieInstance]                // alle stenen; locatie in DieInstance.location
    public var combatSlots: Int                   // 3 → 5/6 (D19)
    public var statuses: [StatusInstance]
}
// EXP-state in extensieblobs: Ember { current, max }, WayRites { charges ≤ 3 }, Omen { slotUnlocked }
```

### 7.2 DieDefinition, FaceDefinition, DieInstance
```swift
public struct FaceDefinition: Codable, Equatable { public var value: Int; public var special: ContentID? } // face.*
public struct DieDefinition: ContentDefinition {
    public var faces: [FaceDefinition]            // altijd 6
    public var contexts: DieContexts              // .path | .combat | .both
    public var rerollable: Bool, slotCost: Int    // Tweeling = 2
    public var identity: DieIdentity              // rol, voordeel, nadeel (D22)
    public var counters: [CounterSpec]            // bijv. soul max 2
}
public struct DieInstance: Codable, Equatable, Identifiable {
    public var iid: DieIID                        // deterministisch (rewards-stream), uniek in de run
    public var defID: ContentID
    public var origin: DieOrigin                  // .run | .heirloom (D26) | .start
    public var faceOverrides: [Int: FaceDefinition]   // alleen afwijkingen (herschikt, beitel, vloek)
    public var engravings: [Int]                  // per vlakindex; som ≤ 3; vlak ≤ 9
    public var element: (face: Int, element: Element)? // EXP
    public var counters: [String: Int]
    public var location: DieLocation              // .path(i) | .omen | .row(i) | .reserve(i)
}
```
Vijand- en systeemstenen (`die.enemy.*`, `die.system.*`) zijn `DieDefinition`s zonder held-instantie;
vijanden krijgen tijdelijke instanties in `CombatState`. Een worp staat nooit in de DieInstance, maar in
`CombatState.lastRolls`.

### 7.3 CombatState
Schema v2 (Fase 4, F4-24, F4-34..37); gebouwd in stap 2 (`Model/CombatState.swift`), bevroren aan het einde van
stap 9. Alle opgeslagen breukwaarden zijn gehele duizendsten (`Milli`, half van nul af afgerond; R-2).
```swift
public struct CombatState: Codable, Equatable {
    public var encounter: EncounterKind           // normal, shadow, champion, elite, boss
    public var cursor: CombatCursor               // roundStart(n) | decision(kind) | ended(outcome)
    public var round: Int
    public var enemy: EnemyInstance               // ID, vastgelegde stats (R-4), HP, stenen (tijdelijke iid's), traits,
                                                  // fase + wachtende fase (F4-22)
    public var hero: CombatSide, enemySide: CombatSide   // schild, vastgehouden schild, heal deze ronde, echoAccMilli,
                                                  // statussen, TimedModifier's, tellers (slagen, schade, drankje)
    public var scheduled: [ScheduledEffect]       // "volgende ronde"-effecten
    public var pet: PetCombatState?               // cooldown, vlaggen (F4-28)
    public var lastRolls: CombatRolls             // SavedRoll per kant: RollResult (Codable) + rite + waardeslots
    public var pendingDecision: DecisionPoint?
}
// De RNG staat in RunState.rng (stream combat); één TriggerBudget in RunState (alle scopes).
```
`CombatStats` (vastgelegd bij gevechtsbegin, R-4) bevat maxHP, `critRange` en de overige stats in duizendsten.
`CombatState.invariantViolations` controleert cursor ↔ ronde/beslissing, HP binnen 0…max, schilden en tellers ≥ 0,
statussen, modifiers, een niet-lege set unieke vijandstenen, fase, cooldown en geen geplande effecten in het verleden;
een schending telt als compatibiliteitsfout (P-1, SV-22).

### 7.4 ProfileState (meta)
```swift
public struct ProfileState: Codable {
    public var schemaVersion: Int
    public var embers: Int, relicShards: Int                // Sintels, Relikwiescherven (D37: geen andere)
    public var training: [StatKey: Int]                     // 0–20
    public var heirlooms: [HeirloomSlot]                    // 3 slots: defID + erfgravures (≤ 2)
    public var relics: [ContentID: RelicStars]              // ☆1–3
    public var relicLoadout: [ContentID]
    public var pets: [ContentID: Int]                       // niveau
    public var unlocks: Set<ContentID>, startOptions: Set<ContentID>
    public var ascension: [ContentID: Int]                  // hoogste Asniveau per Stage
    public var achievements: [ContentID: AchievementProgress]
    public var codex: Set<ContentID>                        // ontdekte content en lore
    public var daily: DailyRecord                           // laatste datum, beste score per seed
    public var statistics: LifetimeStatistics
    public var activeRunID: UUID?                           // anti-dubbeltelling
}
```
**Relics (D39):** `RewardGenerator` trekt nooit uit kind `relic`; relics komen alleen in de run via
`metaSnapshot.relicLoadout`. Scherven die in een run verdiend worden, staan in `RunState.counters.pendingShards`
en gaan alleen via Settlement naar het profiel.

**Harde run/meta-scheiding:** alleen `Settlement.apply(run:profile:)` schrijft van run naar profiel
(Sintels, scherven, statistieken, ontgrendelingen, prestaties, codex). Unit-test UT-PROG-01: geen enkel
ander pad muteert `ProfileState` tijdens een run.

---

## 8. BalanceConfig en CapPolicy
- `BalanceConfig` = `Content/Balance/balance.json` + overlay `balance.<profiel>.json` (diepe merge) met alle waarden uit BALANCING §2–§15:
  basisstats, plafonds, schaalformule-parameters, drop- en prijstabellen, vakjesgewichten, meta-kosten,
  budgetten, Asniveau-regels.
- Elke waarde heeft een `key` dat overeenkomt met BALANCING, zodat een simulatierapport een waarde kan
  noemen (`caps.critRate = 0.75`).
- **CapPolicy** is de enige plek waar plafonds worden toegepast: `clamp(stat:)`, `capMult(_:)`,
  `capHeal(round:)`, `capSlots(_:)`. Contenteffecten kunnen plafonds alleen verhogen via een expliciete
  `capRaise` in BalanceConfig (in v1.0 niet gebruikt).
- Afronding: `Double`, per slag één keer afronden met `.toNearestOrAwayFromZero` (T6).
- `BalanceConfig.hash` komt in elk simulatierapport (TEST_STRATEGY §8) en in elke RunState (`balanceHash`).
- **Varianten in het geheugen** (F4-90, GitHub-issue 23): de secties van `BalanceConfig` zijn buiten het type alleen-lezen. Een
  configuratie ontstaat alleen via `decode` (bestand) of `with { $0.sectie.veld = … }` (getypeerd, geen stringpaden). `with`
  vervangt de gewijzigde secties in de bron-JSON en doet opnieuw `decode`: strikte sleutels, invarianten, een nieuwe `source`
  (die de `@`-verwijzingen van de content lezen) en een nieuwe `hash`. Een lege wijziging geeft dezelfde configuratie.
  De content wordt niet opnieuw tegen de variant gevalideerd (daarvoor is de database nodig).
- Laden is **strikt**: onbekende of ontbrekende keys zijn een fout; keys die met `_` beginnen zijn commentaar.
  Bij het laden controleert `checkInvariants` o.a. dat de slotgroei binnen `caps.combatSlotsMax` blijft, percentages
  binnen 0–1 liggen, zeldzaamheidskansen per verdieping optellen tot 1 en heldbasiswaarden onder de plafonds liggen.

---

## 9. Persistence (savegame-schema)
| Bestand (`~/Library/Application Support/Cinderdice/`) | Inhoud | Moment |
|---|---|---|
| `active_run.json` | `SaveEnvelope<RunState>` | na elke actie (debounced ≤ 250 ms), na elke gevechtsronde, bij afsluiten en bij app-deactivatie |
| `profile.json` | `SaveEnvelope<ProfileState>` | na de afrekening, na Archief-acties |
| `settings.json` | taal, audio, animatie, snelheid, beslisdrempel | bij wijziging |
| `history/` | laatste 50 runoverzichten (+ replay: seed + acties) | na een run |

**SaveEnvelope:** `{ format: "cinderdice", kind, schemaVersion, appVersion, contentHash, savedAt, sha256, payload }`.
- **Atomisch:** schrijven naar `.tmp` → `replaceItemAt`; het vorige bestand wordt `.bak`. **Eén seriële schrijver per bestand** (stap 9.3): `SaveManager.save` neemt een slot per pad, zodat saves van hetzelfde bestand nooit door elkaar lopen. **Bekend risico:** dat slot geldt binnen één proces; schrijven vanuit meerdere processen naar hetzelfde bestand is niet afgedekt (F4-75). Dit is een **geaccepteerd risico** (F5-132, issue #12 gesloten): de app is één macOS-app op één profiel; opnieuw bekijken bij synchronisatie tussen apparaten of meerdere instanties op hetzelfde profiel.
- **Laden:** formaat → checksum → decode → migratieketen `vN → vN+1 → … → huidig` (genummerde, pure
  functies op JSON, T5) → `deprecated.json`-mapping voor onbekende ID's → validatie van de invarianten.
- **Fout:** `.bak` proberen → anders `corrupt/<timestamp>.json` (quarantaine) + melding. Een corrupte
  run raakt het profiel nooit.
- **Nieuwere save dan de app:** niet laden, niet overschrijven; alleen-lezen-melding.
- **Andere contentHash:** laden is toegestaan (melding `contentHashChanged`); verouderde ID's → `deprecated.json`; gelogd.
- **Inhoudelijke controle (Fase 4 stap 9.2, F4-74):** na decoderen en de domeininvarianten toetst `SaveDocument.contentViolations(database:balance:)` de save aan de geladen content en balans; voor een run: profiel = `ruleset.profile`; elk verwezen content-ID bestaat en is `ready` (stenen zijn stenen, de vijand is een vijand of baas); statussen en modifier-stats bekend; elk gepland effect wijst naar een bestaand effectpad; elke budgettelling hoort bij een effect met dat budget en die scope en blijft ≤ max; resourcetellers binnen hun plafond; baasgevechten voldoen aan A9 (fase, wachtende fase, stenen in volgorde, permanente fasemodifiers). Alle zeven RNG-streams zijn verplicht, een onbekende stream ook een fout. Elke schending maakt een intacte save **incompatibel** (P-1: blijft staan, kopie met reden naar `corrupt/`, daarna `.tmp`/`.bak`); er wordt nooit iets gerepareerd of genormaliseerd. `CombatSession.init` doet dezelfde controle, zodat ook een run die niet van schijf komt nooit wordt doorgespeeld.
- **Replay:** `seed + ruleset + [GameAction]` reproduceert een run (debug, bugrapporten, determinisme-tests).
- Fixtures: elke schemaversie krijgt een opgeslagen voorbeeld in `Tests/CinderCoreTests/Fixtures/saves/`
  (`run_v1.json`, `profile_v1.json`, `settings_v1.json`, `run_v2.json`), gemaakt met `cinder-tool make-fixtures`; een
  bestaande fixture wordt alleen vervangen als hij na `--force` bij naam genoemd wordt, en dat wordt met de oude en nieuwe
  hash gemeld (SV-06). `run_v1_migrated_v2.json` is de golden uitvoer van de migratie (SV-19).
- **Referentiefixture v2 (stap 9.5a, F4-78):** `run_v2.json` is een lopende baasrun op een drankje-beslispunt (fase 2,
  fase 3 wachtend), gemaakt door `SaveFixtures.bossRunV2` met de echte regels; elk opgeslagen veld is gevuld of staat met
  reden op de uitzonderingslijst van `SaveV2FreezeTests`.
- **Savegame v2 bevroren (stap 9.5b, F4-80):** `SaveFixtures.frozen` pint de SHA-256 van alle vijf fixtures;
  `SaveFixtures.write` (en `make-fixtures`) overschrijft een bevroren bestand nooit, ook niet met `--force`, en meldt
  een gewijzigd of ontbrekend bevroren bestand als fout. `Fixtures/schema/run_v2_fields.txt` is de schemavingerafdruk
  (SV-25): elk veldpad van `RunState` v2 met zijn JSON-soort. Een optioneel veld met een veilige standaard mag binnen
  v2 (vingerafdruk bewust bijwerken, DECISION_LOG); verwijderen, hernoemen of van betekenis veranderen vraagt v3.
- **Savegame v3 (Fase 5 stap 5.2, F5-05, F5-14, F5-16, F5-17):** `RunState.currentSchemaVersion` = 3. v3 voegt alleen toe:
  `board.shopIndex`, `pendingMove` en de fase `movementPreview`. `RunMigrations.v2ToV3` is puur, verbruikt geen RNG en
  verandert alleen `schemaVersion`; het v2-bord blijft tot `beginRun` (F5-16). v3 groeit tijdens Fase 5 additief
  (`schema/run_v3_fields.txt`, SV-25) en wordt in stap 5.11 bevroren. `make-fixtures` schrijft `run_v2.json` nog steeds
  met het v2-recept (`SaveFixtures.runV2Envelope`), zodat de bevroren fixture herstelbaar blijft; een v3-referentiefixture
  volgt bij het bevriezen. Golden migratie: `saves/run_v2_migrated_v3.json` (SV-26). Sinds stap 5.3 ook `pendingChoice`
  (fase `choice`), sinds stap 5.4-5 `pendingReward` (fase `reward`, F5-54), sinds stap 5.5-4 `pendingShop` (fase `shop`,
  F5-71); de golden migratie bleef byte-identiek.
- **Het bewaarde origineel (F5-08, stap 5.2):** slaagt een load van een run **met een migratie**, dan bewaart
  `SaveManager` exact de gelezen bytes (uit primair, `.tmp` of `.bak`) als `<naam>.v<oude versie>` (voor een v2-save
  `active_run.json.v2`): `writeDurably` naar `<kopie>.tmp`, dan een harde link die nooit overschrijft, het tijdelijke
  bestand weg en een fsync van de map. Een bestaande kopie blijft ongemoeid (melding `originalAlreadyPreserved`);
  mislukt het maken, dan faalt de load met `preservationFailed` zonder halve kopie (test-hook `preservationFault`). De
  kopie staat buiten de save- en laadvolgorde en wordt nooit automatisch geladen. Verwijderen gebeurt alleen na een
  definitief opgeslagen eindstaat, met een controle van de `runID` (stap 5.9: `SaveManager.removePreservedOriginal`,
  uitkomst `removed`/`kept` met reden in `RunManager.lastCopyRemoval`; mislukt het verwijderen, dan blijft de run beëindigd).
- **Golden bestanden (`Fixtures/golden/`, F4-78):** `run_v2_continuation.json` (de fixture uitgespeeld met "drink" en
  met "skip") en `dt12_fights.json` (DT-12), gemaakt met `cinder-tool make-golden`. Per bewaarpunt de SHA-256 van de
  opgeslagen bytes en van de events; ze gelden bij de content- en balanshash waarmee ze gemaakt zijn (R-6). Een andere
  hash wordt expliciet gemeld; opnieuw maken kan alleen bewust met `--force` en een registratie in DECISION_LOG.
- **Combinatiematrix (`golden/int05_matrix.json`, INT-05, F4-79):** `GoldenMatrix` bouwt 420 gevechten (5 Slagrijen ×
  6 buildlagen × 7 tegenstanders × `core`/`expanded`) en speelt ze in auditmodus. Het bestand bevat per profiel de
  content- en balanshash, de uitkomst van elke cel zonder open ontwerpvraag (SHA-256 van de events en de eindtoestand)
  en de uitgesloten cellen met reden (geen meer: O-6(g) → F4-88, O-6(e) → F4-89). Zelfde bescherming als de andere golden bestanden (`make-golden`).

**Fase 4-besluiten** (F4-36, F4-37, R-6; gebouwd in Fase 4 stap 2):
- **P-1 Foutklassen:** een integriteitsfout (geen JSON, formaat, checksum) → quarantaine zoals nu. Een
  compatibiliteitsfout bij een checksum-geldige save (migratie, decodering, invariant) → melding `.incompatible`; de
  bestanden worden **gekopieerd** naar `corrupt/` met een reden, zodat een latere appversie ze opnieuw kan proberen; de
  `.bak`-fallback blijft gelijk.
- **P-2:** `fsync` van `.tmp` vóór het hernoemen, daarna van de map.
- **P-3:** is de primaire save afwezig of kapot en is `.tmp` geldig en nieuwer dan `.bak`, dan wordt `.tmp` geladen en
  gepromoveerd; een ongeldige `.tmp` wordt verwijderd.
- **R-6:** naast `contentHashChanged` een melding `balanceHashChanged`; een identiek vervolg is alleen gegarandeerd bij
  gelijke hashes.
- **Schemabeleid:** RunState v2 met migratie v1 → v2 (eerste productiestap); v2 bevroren aan het einde van Fase 4;
  een nieuw veld met standaardwaarde via `normalize` vraagt geen nieuwe versie.

**Implementatie Fase 4 stap 2** (getest: SV-18..24, PT-10, UT-JSON-05; SV-04/05/06/17 aangepast aan v2):
- `RunState.currentSchemaVersion = 2`; productieketen `RunMigrations.all = [v1ToV2]` (F4-47, F4-48). Elke afwijking
  van "ongewijzigd overnemen" staat in `RunMigrations.v1ToV2Changes`.
- Nieuw in v2: `budget: TriggerBudget`, `counters.resources`, `hero.statGainsMilli`, `GearInstance.lines`,
  `CombatState` (§7.3). `RollResult`/`DieRoll`/`RollTraceEntry` zijn Codable.
- P-2: `writeDurably` (schrijven + `synchronize`) voor `.tmp`; na de laatste hernoeming `fsync` van de map
  (`WriteStep.syncedDirectory`, best effort).
- P-1: `SaveEnvelope.ParseError` en `wrongKind` → quarantaine (verplaatsen); een fout bij migratie, decodering of
  invarianten van een checksum-geldig bestand → kopie + `.reason.txt` in `corrupt/`, melding `.incompatible`,
  daarna `.tmp`/`.bak`. Blijft niets over, dan `Error.incompatible` (bestanden blijven staan).
- P-3: laadvolgorde primair → `.tmp` (alleen als de primaire ontbreekt of in quarantaine ging, en `.tmp.savedAt ≥
  .bak.savedAt`) → `.bak`; een geldige `.tmp` wordt gepromoveerd (`.recoveredTemporary`), een onleesbare verwijderd
  (`.discardedTemporary`). Een intacte maar onleesbare primaire laat `.tmp` ongemoeid.
- R-6: `load(…, balance:)` meldt `.balanceHashChanged`; laden blijft toegestaan.

**Implementatie Fase 2** (getest: SV-01..08, SV-12, INT-01..03):
- `SaveDocument`-protocol (`saveKind`, `currentSchemaVersion`, `normalize`, `invariantViolations`); RunState,
  ProfileState en Settings zijn v1. Een schending van de invarianten telt als corrupt (→ `.bak`).
- Atomisch: `.tmp` schrijven → vorig geldig bestand naar `.bak` → `.tmp` naar het primaire pad (`moveItem`;
  `replaceItemAt` bestaat niet op Linux). Na een onderbreking bij elke stap is er een geldige primaire of `.bak`.
- Checksum: SHA-256 over de **canonieke** JSON van `payload`, dus herformatteren breekt een save niet.
- 64-bitwaarden (RNG-state, streamseed) staan als hex-strings in de save; de seed als seedcode.
- Quarantaine: `corrupt/<UTC-tijd>-<bestandsnaam>`, nooit overschreven.
- Migraties: `MigrationRegistry` met genummerde stappen per `SaveKind`; de productieketen is nog leeg.
- `IDRemapper` past `deprecated.json` toe op waarden én object-keys; onbekende ID's blijven staan en worden
  als `Note.unknownID` gemeld. Meldingen (`SaveManager.Note`) zijn het log voor de app.
- `loadOrCreateProfile`: ontbrekend/leeg/kapot profiel → nieuw profiel (kapotte bestanden in quarantaine).
- `RunFactory.newRun` maakt de begintoestand uit content + BalanceConfig + bevroren `MetaLoadout`
  (Erfstenen eerst, dan `structure.startingDice`).

---

## 10. Presentatielaag (app)
- **SwiftUI** voor alle schermen (GAME_DESIGN §15); `AppModel.screen` voor de navigatie.
- **GameSession** (`@MainActor @Observable`, target `CinderSession`): roept `legalActions()` aan, stuurt acties via
  `apply(_:savingTo:)`, zet events in de **EventPlayer**, triggert autosave en audio. Gameplayregels en sessielogica
  zitten in de engine of in CinderSession; de SwiftUI-laag blijft dun (F5-107).
- **EventPlayer:** speelt `GameEvent`s af als animaties (snelheid 1×/2×/4×/direct, overslaan). De UI-state
  wordt afgeleid van de engine-state na afloop; animaties wijzigen nooit gameplay.
- **Dobbelstenen:** `DieView` (2,5D: gradients, bevel, gloed per zeldzaamheid en speciaal vlak).
  E4 (echte 3D, SpriteKit/SceneKit) alleen in `lab`.
- **Uitleg:** tooltips tonen `StatBreakdown`, `RollTrace` en `StrikeTrace`.
- **Deeltjes:** SpriteKit `SKEmitterNode` als achtergrondlaag; respecteert Reduce Motion.
- **Audio:** `AudioManager` (AVAudioEngine) met de mapping `GameEvent → SoundID`.
- Venster minimaal 1100×720, volledig scherm, sneltoetsen via `Commands`. Taal EN/NL vanaf P2 (F5-107 A4):
  content-teksten via `ContentDatabase.text` uit de bestaande `loc/nl.json` en `loc/en.json` (byte-identiek); de
  teksten van de app zelf (acties, events, waarden) in `CinderSession/Resources/loc/nl.json` en `en.json`, met een
  stabiele `TextKey` per actie en per event (F5-108 S-1 B). Een `SessionLine` draagt de sleutel en de argumenten
  (getal, content-ID, steen, waarde-sleutel); de sessie vult de namen in de gekozen taal in.
- **P2-2 (F5-108):** `GameSession` voert alleen acties uit `legalActions` uit, slaat elke stap op
  (`apply(_:savingTo:)`) en blokkeert na `SaveFailed` alle acties tot `retrySave()` slaagt (S-4 A); een nieuwe run
  vervangt een bestaande alleen met bevestiging en een save van een nieuwer schema nooit (S-3); profiel `core`,
  stage `stage.gravefields` (S-5); geen automatische acties (S-6). De `EventPlayer` krijgt de tijd van buiten
  (`advance(to:)`; in de app via `EventPlayerDriver` met een `Clock`) en gebruikt de vaste duur uit `EventTiming`
  (S-2: worp en slag 600 ms, beweging, landen en beloning 400 ms, ronde-begin en -einde en effect 250 ms,
  `suppressed` 0 ms); 2× en 4× delen de duur, direct speelt alles meteen.
- **P2-3 (F5-109):** `SessionSetup` geeft de app de opslagmap (`Application Support/Cinderdice`; in de sandbox in de
  container van de app), de taal (de keuze van de speler in `UserDefaults`, anders Engels; F5-110 vervangt T-6), de content en een sessie die de opgeslagen run hervat zonder zelf een run te starten, en de seed en
  het run-ID van een nieuwe run uit `SystemRandomNumberGenerator` (T2). Een beschadigde save gaat volgens SV-03 naar
  `corrupt/`; de sessie meldt `loadFailed` en daarna is er geen run meer, dus een nieuwe run vraagt dan geen
  bevestiging. De app-schil: `AppModel` laadt de content buiten de main actor, maakt daarna de sessie en kiest het
  scherm (start of run); `StartView` (donkere stijl met gloed, `Theme.swift`; de ridder-afbeelding `StartKnight` achter de titel met vignet,
  gloed, mist en hoekornamenten, en daarvoor de getekende gouden dobbelsteen `EmberDieView` uit `EmberDie.swift`; F5-110, F5-112) is altijd Engels en heeft één knop, Enter, naar het kamp; `CampView`
  (F5-111, F5-113; de kampvuur-afbeelding `CampKnight` met vuurgloed en vonken, via `PortraitBackdrop` zoals het
  startscherm) toont als schildjes de vergrendelde onderdelen van Fase 7, de stand van de run, Doorgaan, Nieuwe run (met bevestiging bij een
  bestaande run, S-3) en Settings (`SettingsPanel`, ook vanuit de run); `RunView` (P2-4, F5-114) toont de HUD-balk, het bord (`BoardView`, raster 7 × 7, in code getekend: stenen tafel, looprand, platen met accentkleur, zegel) met in het midden het paneel van de fase (`RunPanelView`) en rechts het log via de
  `EventPlayer` (snelheid, overslaan; `EventPlayerDriver` met `ContinuousClock` zolang het scherm zichtbaar is) en
  "opnieuw opslaan" na `SaveFailed` (S-4). Schermteksten via `UIKey`/`UITexts` (`loc/ui`), meldingen via `UIMessages`.
  Het bord ligt als spelbord licht schuin op een tafel (`TableView`, `BoardView`); de keuzes van een vakje liggen als
  kaart op het bord; vóór het bord staat de dobbelbak (`DiceTrayView`) met Begin en Roll (Bevestigen alleen als er na de worp iets te kiezen is, F5-116). Animatie, alleen
  beeld en getimed door de `EventPlayer`: de bewegingsworp rolt in de dobbelbak (`RollingDice`), en de held (een medaillon uit de eigen ridder-art, `KnightToken`) loopt vakje voor vakje mee met de
  bewegingsevents (`EventPlayer.heroStep`, UT-SCR-08); zolang dat speelt is het paneel verborgen.
  Een gevecht schuift als arena over het bord (`ArenaView` in `CombatArena.swift`, F5-115): ridder links, vijand rechts
  (`EnemyFigure`, in code getekend per soort), HP-balken, de worpen rollen in de arena, een slag laat de aanvaller
  uitvallen en toont schade, crit of mis; Waarom? opent de `StrikeTrace`. Alles komt uit `CombatScreen`
  (`GameSession.combatScreen`): terwijl een stap speelt, begint het bij de waarden van vóór de stap
  (`GameSession.stepMarks`) en volgt het de gespeelde events; daarna de waarden van de engine. Het gevecht speelt
  automatisch (`CombatScreen.automatic`), knoppen alleen bij een beslissing en aan het einde (UT-CBT-01..07).
  De kaart op het bord (F5-116; sinds F5-120 obsidiaan met een tafereel per soort): icoon van het vakje, accentband. Een event toont al zijn
  opties (`RunPanel.eventOptions`; een niet-mogelijke grijs, zonder knop) met de tekst uit de beschrijving
  (`GameSession.eventOptionLabels`). Is bevestigen de enige legale actie na de worp, dan doet de dobbelbak dat zelf
  (`RunPanel.automatic`, UT-SCR-09, UT-SCR-10).
  De arena animeert elk gevechtsitem uit de `EventPlayer` (F5-117, `ArenaMoment` in `CombatArena.swift`): uitval,
  slagboog en vonken, terugslag, ontwijken, schudden bij een kritieke treffer, helings- en statuseffecten, rondebanner,
  een vijand die tot sintels vergaat; HP beweegt bij de treffer. Alleen beeld; de waarden komen uit `CombatScreen`.
  Sinds F5-147 speelt het gevecht in een eigen 3D-arena (`App/Cinderdice/Arena3D/`): `BattleArenaScene` in een
  `RealityView` (podium, pilaren met bogen, fakkels, vuurschalen, sintels) met de ridder van het bord (`KnightRig`) en de
  vijand in dezelfde stijl (`EnemyRig`, per soort uit `EnemyFigureRenderer.kind(of:)`). `BattleArenaFrame` rekent per
  moment de poses en effecten uit `ArenaMoment` (zelfde timing: uitval tot 0,18, inslag op 0,45, slag van 0,2 tot 0,7);
  `BattleArenaCamera` zet de camera zo dat de vechters in de vrije strook van de panelen staan
  (`ArenaView.stageZone(in:)`), en de getallen erboven (`ArenaPopups`) gebruiken dezelfde punten. `CombatStage` legt de
  panelen (`ArenaView`: kop, HP, statussen, dobbelstenen, rite, log, knoppen) en de dobbelbak over de scène.
  In gevecht en beloning toont de dobbelbak de uitrusting (F5-118, `RunScreen.equipment`, `EquipmentView` en `HeroStat` in
  `Equipment.swift`; `EquipmentBar.swift` in de app): de vier slots en de stats van `StatModifierStack` (UT-SCR-11).
  Sinds F5-148 toont elk slot wat dat stuk zelf aan de held geeft (`EquipmentView.PieceStat`: vaste waarden, procenten
  en de archetypefactoren, uit `StatModifierStack.gearContributions(of:ruleset:)`, dezelfde onderdelen als `hero`);
  daaronder het totaal van de held ("Held totaal", UT-SCR-16).
  Obsidian & Gold (F5-119, F5-120; ontwerp in `docs/design/`): alle tekenwerk staat in `App/Cinderdice/Art/` als
  `nonisolated` renderers (`Canvas`) achter een `ArtSlot` met een vaste assetnaam (manifest §11), zodat een
  rasterillustratie de code-tekening vervangt zonder codewijziging. Het bord is sinds F5-123 een RealityKit-scène naar
  het ontwerp van de gebruiker (`App/Cinderdice/Tabletop/`: `BoardScene`, `RunTabletop` in een `RealityView`): het
  vierkant van `BoardLayout` in het midden van een 10 × 10-sanctum, met SwiftUI-kaarten erover; dezelfde map bevat de
  speeltafel-sandbox (SwiftData voor eigen borden, los van de savegames). Minimaal macOS 15. Het beginscherm is de
  SpriteKit-scène `StartScene` (de crypte `BattleScene` is sinds F5-147 vervangen door de 3D-arena); de
  scènes krijgen een `Equatable` toestand van SwiftUI en houden geen regels (`BoardRing` blijft in CinderSession voor
  UT-SCR; gepasseerd afgeleid uit de positie, UT-SCR-12); dobbelstenen tekenen hun materiaal
  per soort (`DieMaterial`, ID's uit `MovementPreview.diceIDs` en `CombatSideView.diceIDs`); de bovenbalk, het
  zijpaneel (Effecten, Vakje, Logboek; `RunEffectsView`) en de Slagrij-riem (`rowSlots`) lezen alleen het scherm;
  een gebeurteniskaart kiest haar tafereel uit soort en vakje (`SceneKind`); de arena kiest grootte en sokkel per
  vijand (`EnemyWeight`) en toont statussen, schild en bazenfase (`CombatSideView.statuses`/`shield`,
  `CombatScreen.phase`). Bordtaferelen en baasmomenten spelen 1 400 ms bij 1× (`EventTiming.scene`).
- **P2 (app-skelet):** plan in [docs/P2_PLAN.md](docs/P2_PLAN.md). Functionele schermen zonder art; sinds stap 5.9 loopt een run door tot
  het baasgevecht en toont het runscherm na het einde een overzicht (`RunSummary`), met Opgeven in de HUD.

---

## 11. Modules (overzicht)
| Module | Verantwoordelijkheid | Fase |
|---|---|---|
| SeededRNG / RNGStreams | Xoshiro256**, Codable-state, onafhankelijke streams | 2 |
| ContentDatabase / PackLoader / ContentValidator | §4 | 2 |
| SaveManager / Migrations | §9 | 2 |
| BalanceConfig / CapPolicy | §8 | 2 |
| DieDefinition / DieInstance / DiceRowManager / Crucible | stenen, slots, gravure, herschikken, smelten | 3 |
| RollPipeline / ComboDetector | §5.4 | 3 |
| EffectResolver / TriggerBudget / StatModifierStack | §5.3, §6 | 3–4 |
| CombatEngine / StrikeResolver / EnemyBehavior / BossRules / StatusSystem | §5.2, §5.5 | 4 |
| BoardGenerator / MovementResolver / TileResolver / Encounters / RewardGenerator / RunManager | bord, vakjes, events, winkels, runs | 5 |
| Settlement / Training / Forge / Appraiser / Pets / Unlocks | meta (§7.4) | 7 |
| CinderExpansion-modules | X1–X9 | 8–9 |
| Simulator (Tools) | batches runs met bots, rapporten | 4 (basis) → 10 |
| App: GameSession / EventPlayer / Screens / Audio | §10 | P1–P4 (D32) |

---

## 12. Simulator en bots
- `swift run simulator --profile expanded --stage gravefields --runs 10000 --bot greedy --seed 1`.
- Bots: `random` (legale acties), `greedy` (hoogste verwachte waarde per keuze), `archetype(<id>)`
  (voorkeur voor tags). Bots gebruiken alleen `legalActions()` en `apply()`.
- Uitvoer: `reports/sim-<datum>-<commit>.md` + CSV met de commit, het BalanceConfig-hash en de
  contentHash. Gebruikt voor SIM-01..08 (TEST_STRATEGY §6).

---

## 13. Bouwomgeving en CI
- Xcode 16+, Swift 6 (strict concurrency), macOS 14+, arm64. Geen externe dependencies. App Sandbox
  **zonder** netwerk-entitlement (de app kan technisch niet online). Signing: "Sign to Run Locally".
  Bundle-ID `nl.cinderdice.app`, `appVersion` 0.2.0 in P2 (F5-109 T-1, T-7, T-8). Het projectbestand is JSON
  (`project.xcproj`, Xcode 27): `MARKETING_VERSION` 0.2.0, `SWIFT_VERSION` 6.0, deployment target 14.0; het app-target
  heeft `SWIFT_DEFAULT_ACTOR_ISOLATION` MainActor en `MemberImportVisibility`, dus elk bestand importeert CinderCore
  en CinderSession zelf.
- CI (T8): `swift test` voor CinderCore + CinderExpansion (macOS en Linux); `xcodebuild test` voor de app
  (alleen macOS); de ContentValidator en het ID-script draaien in elke build. **P2:** de testbundel van
  CinderSession draait in `Tools/ci_fast.sh` (P2-2; het script vindt de testklassen zelf, geen wijziging nodig);
  `xcodebuild build` van de app komt erbij in P2-7, alleen op macOS (F5-107).
- **CI** is `Tools/ci_fast.sh` (F5-27, goedgekeurd; sinds F5-28 de enige CI): documentreferenties, catalogus-ID's =
  pack-ID's, één build van de tests in release, alle tests parallel per testklasse met een volledige
  inventariscontrole, en `cinder-tool validate` voor core, expanded en lab (+ catalogusvergelijking), in ongeveer
  een minuut. De oude referentie `Tools/ci.sh` en het vergelijkingsscript `Tools/ci_compare.sh` zijn uitgefaseerd
  en verwijderd (F5-28).
- **Cloudsessie:** Swift 6.0.3 op Linux (x86_64). **Mac:** Xcode (niet alleen de Command Line Tools: die
  missen XCTest), Swift 6.4.2, macOS 26 arm64; beide groen. Linux controleert geen `@available`: een
  macOS-API die nieuwer is dan macOS 14 wordt alleen op de Mac gevonden, dus elke fase eindigt met een Mac-run.

---

## 14. Technische risico's
| # | Risico | Maatregel |
|---|---|---|
| TR-1 | Effectvocabulaire groeit ongecontroleerd | gesloten enum + §6.6-procedure; `custom(id)` alleen voor bazen en events |
| TR-2 | Niet-determinisme (Dictionary-volgorde, floating point) | geordende collecties, één afronding per slag, replay-tests |
| TR-3 | Saves breken bij contentwijzigingen | stabiele ID's (D36), `deprecated.json`, contentHash, fixtures |
| TR-4 | Wildcard-/rite-evaluatie wordt traag | max 2 ★, max 6 stenen → ≤ 36 evaluaties; performancetest PF-02 |
| TR-5 | Lab lekt in de release | lab-pack laadt alleen in `.lab`; regressietest REG-02 |
| TR-6 | EventPlayer en engine lopen uit sync | UI leest de state na de events; geen gameplay in animaties |
| TR-7 | Balanswaarden verspreid in code | BalanceConfig-keys; lint-test "geen numerieke literals in Combat/Effects" (UT-LINT-01) |
| TR-8 | Procesafhankelijke volgorde (`Hasher` wordt per proces geseed) | R-5; UT-LINT-02; DT-10 (twee processen) |
| TR-9 | Platformverschillen door libm of `Double`-tekst in saves | R-2, R-3; DT-12, DT-13, UT-JSON-05, UT-CFG-04 op Linux en macOS |
| TR-10 | Dubbele effecten of extra trekkingen na het laden | bewaarpunten en hervattingscontract (§5.2); DT-09, PT-09, INT-06 |

---

## 15. Wijzigingshistorie
| Versie | Wijziging |
|---|---|
| v0.2 | Eerste architectuur (tijd-auto-gevecht) |
| v0.3 | Audit TC-01..11: Dobbelslag, RollPipeline, ComboDetector-contexten, TriggerBudget, CapPolicy, DieInstance (toen §6.1) |
| v1.0 | Profielen (§3), packs als eigen hoofdstuk (§4), gesloten effectvocabulaire (§6), DieInstance nu §7.2 met `origin`, HeroState met Graveertekens, ProfileState met prestaties/codex/daily, BalanceConfig-keys (§8), replay en contentHash (§9), simulator (§12), risico's (§14) |
| v1.10 | Fase 4 stap 6: §5.5 implementatie ScalingTable, EnemyFactory, StatusSystem, Numerics (F4-61..63) |
| v1.11 | Fase 4 stap 7: §5.2 implementatie CombatEngine en CombatEvent; ProbeCombatRules verwijderd (F4-64..68) |
| v1.12 | Fase 4 stap 7, aanvullende controle: §5.2 worp-triggers in twee fasen, één dood-afhandeling, `onLowHP` (O-7), audit-invarianten A1–A8 |
| v1.83 | F5-148: stats per stuk gear (`gearContributions`, `EquipmentView.PieceStat`; §10) |
| v1.82 | F5-147: eigen 3D-gevechtsarena (`Arena3D/`: `BattleArenaScene`, `EnemyRig`, `BattleArenaFrame`, `BattleArenaCamera`, `CombatStage`; §10) |
| v1.81 | F5-136: §5.1 en §6 bord- en runtriggers (`RunTriggers`, `onFloorComplete`, `onCombatWon`, `rollIs` op de bewegingsworp, `statAdd` buiten een gevecht) |
| v1.80 | F5-130: §5 `RunManager.apply` begrenst HP op max HP buiten een gevecht; F5-132: §9 meerdere processen als geaccepteerd risico (#12 gesloten) |
| v1.79 | F5-123: bord in RealityKit (`RunTabletop`, `BoardScene` van de gebruiker), speeltafel-sandbox, macOS 15 (§10) |
| v1.78 | F5-122: isometrisch bord (`BoardScene`, `IsoBoard`) en beginscherm (`StartScene`) in SpriteKit (§10) |
| v1.77 | F5-119/F5-120: art-laag met `ArtSlot`, Sintelcirkel, materialen, zijpaneel, taferelen, arena (§10) |
| v1.76 | F5-118: uitrusting in de dobbelbak (`EquipmentView`, `HeroStat`, §10) |
| v1.75 | F5-117: gevechtsanimatie (`ArenaMoment`, effecten), gedetailleerde `EnemyFigure`, logregels in de arena (§10) |
| v1.74 | F5-116: `RunPanel.eventOptions`, `RunPanel.automatic`, `GameSession.eventOptionLabels`; perkamenten kaart (§10) |
| v1.73 | F5-115: gevechtsscherm als arena (`CombatScreen.swift`, `GameSession.stepMarks`, `EventPlayer.enqueuedCount`, `CombatArena.swift`, `EnemyFigure.swift`; §2, §10) |
| v1.72 | F5-114 (8): bord op tafel, `DiceTray.swift` (`TableView`, `DiceTrayView`), keuzes als kaart (§2, §10) |
| v1.71 | F5-114: bewegingsworp en lopende held op het bord (`RollingDice`, `HeroWalk.swift`, `KnightToken`); `RunScreen.swift` in de bestandslijst (§2, §10) |
| v1.70 | F5-114: bordscherm (`RunScreen` in CinderSession, `BoardView`, `RunPanelView`), alleen-lezende winkelprijzen in `ShopPrices.swift` (§2, §10) |
| v1.69 | F5-113: kampvuur-afbeelding als achtergrond van het kamp, `ArtBackdrop.swift` (`PortraitBackdrop`, `CornerOrnaments`) gedeeld door start en kamp (§2, §10) |
| v1.68 | F5-112: ridder-afbeelding als achtergrond van het startscherm, `EmberDieView`, `KnightScene.swift` vervalt (§2, §10) |
| v1.67 | F5-111: kamp tussen startscherm en run, `CampView.swift`, `SettingsPanel.swift` (§2, §10) |
| v1.66 | F5-110: standaardtaal Engels, `Theme.swift` en de stijl van het startscherm (§2, §10) |
| v1.65 | P2-3 deel 2 (F5-109): §2 app-bronnen, `UIText.swift` en `loc/ui`; §10 app-schil; §13 projectbestand |
| v1.64 | P2-3 (F5-109): §2 `App/` met project en gesynchroniseerde map, `SessionSetup`; §10 opslagmap, taal en nieuwe run; §13 bundle-ID en versie |
| v1.63 | P2-2 (F5-108): §2 bestanden van CinderSession, §10 tekstbron van de app (S-1 B), gedrag van GameSession en EventPlayer, §13 CI zonder scriptwijziging |
| v1.62 | P2-1 (F5-107): §2 target CinderSession en afhankelijkheden, §5.1 stap 5.7 en de stand van de code (doelset versus gebouwd, `moveDie` gepland), §10 GameSession en talen, §13 CI voor P2 |
| v1.61 | §5.1 stap 5.6-5: events gespeeld door de RunManager, smalle Smeltkroes-bron voor fase `event` (F5-95) |
| v1.60 | §5.1 `db37ccb` op macOS groen; issue #44 eerste stap: alleen lokalisatie (F5-94) |
| v1.59 | §5.1 stap 5.6-4 uitgevoerd: eventpayload, CV-20, `Scaling.Thief` (F5-93) |
| v1.58 | §5.1 stap 5.6-3 op macOS groen; stap 5.6-4 gepland: eventpayload, CV-20, `Scaling.Thief` (F5-92) |
| v1.57 | §5.1 stap 5.6-3: savegame voor events (F5-91) |
| v1.56 | §5.1 stap 5.6-2: `Events/EventRules` (F5-89, F5-90) |
| v1.55 | §5.1 stap 5.6-1: `Events/EventCycle` (F5-88) |
| v1.54 | §5.1 stap 5.5-7: macOS groen bij `75266f5`; stap 5.5 afgerond |
| v1.53 | §5.1 stap 5.5-7: INT-SHOP-01..05 (F5-77) |
| v1.52 | §5.1 stap 5.5-6: macOS groen bij `e1b5c36`; issue #27 opgelost bij `a00a610` |
| v1.51 | §5.1 stap 5.5-6: landen opent de winkel, winkelacties en gravurebron `shop` (F5-76) |
| v1.50 | §5.1 stap 5.5-5: macOS groen bij `2df623c` |
| v1.49 | §5.1 stap 5.5-5: winkelvakjes ready (F5-75) |
| v1.48 | §5.1 stap 5.5-4c: macOS groen bij `d2864f5`; issue #36 gesloten |
| v1.47 | §5.1 stap 5.5-4c: `floor > floorsPerStage` incompatibel bij het laden (F5-74, issue #36) |
| v1.46 | §5.1 stap 5.5-4b: macOS groen bij `f6c2ad5`; issue #35 gesloten |
| v1.45 | §5.1 stap 5.5-4b: gewijzigde `boardSize` bewust incompatibel (F5-73, issue #35) |
| v1.44 | §5.1 stap 5.5-4 en 5.5-4a: macOS groen bij `4d86305`; issue #28 gesloten |
| v1.43 | §5.1 stap 5.5-4a: geen balansgrens op een opgeslagen Zegenschrijn-keuze (F5-72); issue #35 |
| v1.42 | §5.1 stap 5.5-4, §9 savegame v3: fase `shop` en `pendingShop` (F5-71) |
| v1.41 | §5.1 stap 5.5-3 (ShopGenerator) uitgevoerd (F5-70) |
| v1.40 | §5.1 stap 5.5-2 (stream-parameter) uitgevoerd (F5-69) |
| v1.39 | §5.1 stap 5.5-1 (prijsregels) uitgevoerd (F5-68) |
| v1.38 | §5.1 ontwerp van stap 5.5 (winkel) besloten, nog niet geïmplementeerd (F5-59..F5-66); actienamen vastgesteld (F5-67) |
| v1.37 | §5.1 stap 5.4 als uitgevoerd gemarkeerd; stap 5.4-7 (integratie en regressie) |
| v1.36 | §5.1 stap 5.4-6: gevechtsbeloning in de RunManager, acties in fase `reward`; F5-56 steendrop-pool zonder element-stenen |
| v1.35 | §5.1 F5-55: strenge decodering van `pendingReward`, geen legendarisch aanbod |
| v1.34 | §5.1 stap 5.4-5, §9 savegame v3: fase `reward` en `pendingReward` |
| v1.33 | §5.1 stap 5.4-4: `Rewards/RewardGenerator` |
| v1.32 | §5.1 stap 5.4-3: `Rewards/DieDropFactory` |
| v1.31 | §5.1 stap 5.4-2: `Rewards/GearFactory`, CV-19 |
| v1.30 | §5.1 stap 5.4-1: `Rewards/RewardRules` |
| v1.29 | §5.1 stap 5.4: gear-, steen- en keuzeregels (F5-39..F5-43), vaste kandidaatvolgorde |
| v1.28 | §5.1 stap 5.4: besloten ontwerp van de beloningen (F5-31..F5-38), nog niet geïmplementeerd |
| v1.27 | F5-28: `ci.sh` en `ci_compare.sh` uitgefaseerd en verwijderd; `ci_fast.sh` is de enige CI |
| v1.26 | CI-versnelling: `Tools/ci_fast.sh` (release-tests, parallel per klasse, inventariscontrole), `ci_testcheck.py`, `ci_compare.sh` naast de referentie `ci.sh` (F5-27) |
| v1.25 | Fase 5 stap 5.3: §5.1 vakjes (`TileRules`), fase `choice` met `pendingChoice`, gevechtsacties via `CombatSession` (F5-18..F5-26) |
| v1.24 | Fase 5 stap 5.2: §5.1 opslagvorm van de fasen (F5-09), `RunManager` met `beginRun`/`rollMovement`/`confirmMovement` (F5-15); §9 savegame v3 en het bewaarde origineel (F5-05, F5-08, F5-14, F5-16, F5-17) |
| v1.23 | §5.2 stap 1: de volledige volgorde van de rondestart (F4-66 bevestigd); F4-84 exacte reikwijdte bevestigd |
| v1.22 | O-6(a)–(d), (f) bevestigd (F4-82..F4-86): §5.2 Echo, `addEcho`, slagmodifiers uit worp-events, statusdood, gezel-cooldown |
| v1.21 | O-7 besloten (F4-81): §5.2 en §6.1 `onLowHP(p)` definitief, elke schadebron controleert haar eigen daling |
| v1.20 | Fase 4 stap 9.5b: §9 savegame v2 bevroren, `SaveFixtures.frozen`, schemavingerafdruk (F4-80) |
| v1.19 | Fase 4 stap 9.5 (deelstap): §9 combinatiematrix `int05_matrix.json` en `GoldenMatrix` (F4-79) |
| v1.18 | Fase 4 stap 9.5a: §9 referentiefixture v2, golden bestanden, `make-fixtures --force NAAM`, `make-golden` (F4-78) |
| v1.17 | F4-76 bevestigd; F4-77 (een baas vlucht nooit: CV-17, laadcontrole); §6 gevechtsschema |
| v1.16 | Fase 4 stap 9.4: §5.2 statistieken en `finishCombat` (F4-76); §9 meerprocesrisico |
| v1.15 | Fase 4 stap 9.3: §5.2 opslaan na elke stap, `SaveFailed`; §9 seriële schrijver (F4-75) |
| v1.14 | Fase 4 stap 9.2: §9 inhoudelijke laadcontrole, strikte RNG-streams; A9 uitgebreid (F4-74) |
| v1.13 | Fase 4 stap 8: §5.2 BossRules, event `bossPhase`, audit-invariant A9 (F4-69..73) |
| v1.9 | Fase 4 stap 5: §5.5 implementatie StrikeResolver, StrikeTrace, StrikeEvaluator (F4-58..60) |
| v1.8 | Fase 4 stap 4: §6.4 implementatie EffectResolver, EffectContext, ResourceBudget (F4-53..57) |
| v1.7 | Fase 4 stap 3: §5.3 implementatie StatModifierStack, StatBreakdown, CapPolicy-grenzen, lint |
| v1.6 | Fase 4 stap 2a: §5.2 implementatie hervattingsframework (CombatSession, CombatRules, ProbeCombatRules, CombatScenario, `simulate-combat`) |
| v1.5 | Fase 4 stap 2: §7.3 CombatState v2 gebouwd (Milli, CombatStats, invarianten); §9 implementatie P-1..P-3, R-6, migratie v1 → v2, fixtures `run_v2.json` en golden migratie |
| v1.4 | Fase 4 stap 1: §6.2 `strikeEvery`; §6.3 `dealDamage`, `surviveLethal`, `custom {id, rule}`, gevechtsschema (argumenten, baas-, gear- en gezelschema; CV-17/18) |
| v1.3 | Fase 4 stap 0: §5.2 schildtiming, bewaarpunten en hervattingscontract, regels R-1..R-6; §6.2 `roundEvery`; §6.3 `subject`, baasfasen, `custom`-ID's; §7.3 CombatState v2; §9 P-1..P-3, R-6, schemabeleid; §14 TR-8..10 |
| v1.2 | Fase 3: §6.2 `isElite` en de condities die de RollPipeline nu evalueert; §6.3 argumentvorm van `dieValueAdd`/`setDieValue` en nieuw effect `dieCounterAdd` |
| v1.1 | D39/D40 verwerkt; Fase 2: getallen uit de Ruleset naar BalanceConfig (§3.1), stub/ready en loc per pack (§4), strikte BalanceConfig (§8), implementatie persistence (§9), CI (§13) |
