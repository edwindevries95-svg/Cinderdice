# Cinderdice

Dark-fantasy dice roguelite voor macOS (Swift, SwiftUI, Apple Silicon, offline). Persoonlijk project.

**Status:** Fase 1 (ontwerp) gereed · Fase 2 (technische fundamenten) gereed · **Fase 3 (dobbelsteensystemen) gereed**.
`Packages/CinderCore` bevat:
- deterministische RNG (xoshiro256**, aparte streams), 387 content-ID's als packs (71 `ready`, 316 `stub`),
  ContentValidator (CV-01..12, 14..16), Ruleset + BalanceConfig, savegame-schema v1 en SaveManager;
- het dobbelsteensysteem: steenmodel en Smeltkroes (gravure, herschikken, smelten, vloek, tellers),
  Slagrij/reserve/Padslots/Voortekenslot, RollPipeline (7 stappen), ComboDetector met Slagrites, Wegrites
  en ★, waardewijzigers met TriggerBudget.

`Tools/ci.sh`: 147/147 tests groen op Linux (Swift 6.0.3) en macOS 26 arm64 (Swift 6.4.2), identieke
contenthashes en golden worpen (Xcode vereist voor `swift test` op de Mac).
Nog niet gebouwd: gevechten en schade (Fase 4, CombatEngine), bord, run, meta en de app.

## Bouwen en testen
```bash
Tools/ci.sh
```
Of los, in `Packages/CinderCore`: `swift build`, `swift test`, `swift run cinder-tool validate --profile expanded`.

## Documenten
| Document | Inhoud |
|---|---|
| [GAME_DESIGN](GAME_DESIGN.md) | wat en waarom |
| [CONTENT_CATALOG](CONTENT_CATALOG.md) | alle content (387 ID's) |
| [BALANCING](BALANCING.md) | formules, plafonds, getallen met bewijsniveau |
| [TECHNICAL_ARCHITECTURE](TECHNICAL_ARCHITECTURE.md) | architectuur, state-model, saves |
| [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) | fasen 1–10 + presentatiespoor |
| [TEST_STRATEGY](TEST_STRATEGY.md) | testsoorten, test-ID's en status (§13) |
| [docs/PHASE2_PLAN](docs/PHASE2_PLAN.md) | plan en resultaat Fase 2 |
| [docs/PHASE3_PLAN](docs/PHASE3_PLAN.md) | plan, besluiten F3-1..17 en resultaat Fase 3 |
| [docs/PHASE4_PLAN](docs/PHASE4_PLAN.md) | analyse en plan Fase 4 (Dobbelslag en CombatEngine), na de audit; wacht op de [U]-keuzes |
| [docs/PHASE4_AUDIT](docs/PHASE4_AUDIT.md) | architectuur- en risicoaudit van het Fase 4-plan (savegame, herstel, determinisme) |
| [DECISION_LOG](DECISION_LOG.md) | besluiten, aannames, open vragen |
| [CONTENT_AUDIT](CONTENT_AUDIT.md) | audit 1.0 (historisch) |

## Hulpmiddelen
```bash
python3 Tools/catalog_to_packs.py --check
python3 Tools/check_doc_refs.py
python3 Tools/check_catalog_ids.py CONTENT_CATALOG.md --compare docs/history/CONTENT_CATALOG_v0.3.md
python3 Tools/combo_odds.py
python3 Tools/round_ev.py 10 3 1
```
