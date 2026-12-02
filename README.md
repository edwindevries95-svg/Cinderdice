# Cinderdice

Dark-fantasy dice roguelite voor macOS (Swift, SwiftUI, Apple Silicon, offline). Persoonlijk project.

**Status:** Fase 1 (ontwerp) gereed · Fase 2 (technische fundamenten) gebouwd: `Packages/CinderCore` met
deterministische RNG, 387 content-ID's als packs (10 `ready`, 377 `stub`), ContentValidator, Ruleset +
BalanceConfig, savegame-schema v1 en SaveManager. Tests groen op Linux en macOS (Xcode vereist voor `swift test` op de Mac).
Er is nog geen gameplay (worpen, gevechten, bord) en nog geen app.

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
