# Cinderdice

Dark-fantasy dice roguelite voor macOS (Swift, SwiftUI, Apple Silicon, offline). Persoonlijk project.

**Status:** Fase 1 (definitief ontwerp) is gereed; er is nog geen code.

## Documenten
| Document | Inhoud |
|---|---|
| [GAME_DESIGN](GAME_DESIGN.md) | wat en waarom |
| [CONTENT_CATALOG](CONTENT_CATALOG.md) | alle content (387 ID's) |
| [BALANCING](BALANCING.md) | formules, plafonds, getallen met bewijsniveau |
| [TECHNICAL_ARCHITECTURE](TECHNICAL_ARCHITECTURE.md) | architectuur, state-model, saves |
| [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md) | fasen 1–10 + presentatiespoor |
| [TEST_STRATEGY](TEST_STRATEGY.md) | testsoorten en test-ID's |
| [DECISION_LOG](DECISION_LOG.md) | besluiten, aannames, open vragen |
| [CONTENT_AUDIT](CONTENT_AUDIT.md) | audit 1.0 (historisch) |

## Hulpmiddelen
```bash
python3 Tools/check_catalog_ids.py CONTENT_CATALOG.md --compare docs/history/CONTENT_CATALOG_v0.3.md
python3 Tools/combo_odds.py
python3 Tools/round_ev.py 10 3 1
```
