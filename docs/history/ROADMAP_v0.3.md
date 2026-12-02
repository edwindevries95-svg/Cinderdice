# CINDERDICE — Roadmap

Versie 0.3 (na CONTENT_AUDIT 1.0). Volgt de 10 prioriteiten uit de ontwerprichting.
**Elke fase eindigt met een stabiele, testbare applicatie. EXPANSION begint pas na Fase 5.**

Status: ✅ klaar · 🟡 bezig · ⬜ gepland · ⏸ wacht op beslissing

Na elke fase rapporteer ik: wat er gebouwd is · gewijzigde bestanden · testresultaten · openstaande
problemen · de volgende stap.

---

## Fase 1 — Origineel verifiëren, ontwerp en audit ✅
- ✅ Onderzoek (R1–R25, labels)
- ✅ GAME_DESIGN, CONTENT_CATALOG, BALANCING, TECHNICAL_ARCHITECTURE: v0.3
- ✅ CONTENT_AUDIT 1.0: 83 bevindingen, alle verwerkt of als 🧪 gemarkeerd voor validatie
- ✅ Hulpscripts: `Tools/check_catalog_ids.py` (213 ID's, 0 duplicaten), `Tools/combo_odds.py`
- ⏸ Open: speltaal (D9); akkoord op D10–D15 (dobbelstenen centraal)

## Fase 2 — Core-gameplayloop in CinderCore (zonder UI)
**2a. Dobbelsteenfundament** (eerst, want dit is de kern)
- ⬜ Package-opzet, SeededRNG + streams, content-schema, ContentValidator, core-pack (alleen de content van deze fase)
- ⬜ DieDefinition/Face/DieInstance, **RollPipeline**, **ComboDetector**, DiceRowManager
- ⬜ Tests: de pipeline-volgorde, alle Slagrites, kansen gelijk aan `combo_odds.py`, Spiegel/Tweeling-randgevallen

**2b. Gevecht**
- ⬜ StatModifierStack, CapPolicy, EffectResolver, TriggerBudget
- ⬜ CombatEngine (rondes), StrikeResolver, vijandstenen, beslispunten
- ⬜ Tests: formules uit BALANCING §2 (golden), plafonds, budgets, determinisme

**2c. Run**
- ⬜ BoardGenerator, MovementResolver, TileResolver; Bloedpad, Zegenschrijn, Stille Weg, Voorteken/Onheil, Fortuinrad, Smeltkroes, Poort
- ⬜ RunManager: verdiepingen → baas → afrekening
- ⬜ Property-test: duizenden willekeurige runs eindigen altijd, zonder crash
- ⬜ Debug-CLI: een run in de terminal te spelen of te simuleren
- **Resultaat:** een volledige run speelbaar en testbaar zonder UI. Eerste ruwe meting van de rekencontroles (BALANCING §11).

## Fase 3 — Volledig speelbaar (macOS-app, functionele UI) — **je Mac nodig**
- ⬜ Xcode-project; GameSession, EventPlayer
- ⬜ Schermen: Hoofdmenu, Nieuwe Run, Bord, Gevecht (beide worpen, rite, slag-opbouw, log), Keuze, Winkel/Nachtmarkt, **Slagrij-editor**, Game Over, Runoverzicht, Instellingen (basis)
- ⬜ Overige CORE-vakjes: Gokkerskrocht, Bouwveld, Nachtmarkt, Smous, Asvorst-schaduw, Duelkring
- ⬜ Alle CORE-content (CATALOG v0.3)
- ⬜ Basisthema (functioneel donker), muis + sneltoetsen, snelheid
- **Resultaat:** Stages 1–3 zijn van begin tot eind speelbaar.

## Fase 4 — Opslaan en laden
- ⬜ SaveManager (envelope, checksum, `.bak`, migraties, quarantaine), DieInstance-serialisatie, deprecated-mapping
- ⬜ Autosave na elke actie en elke gevechtsronde; Doorgaan
- ⬜ Tests: interrupted runs, corrupte en incompatibele saves

## Fase 5 — Meta-progressie (CORE)
- ⬜ Sintels, scherven, Training, **Erfstenen**, Taxateur (relics ☆), Gezellen (3), ontgrendelingen, Zuivere Run
- ⬜ Archief, Reliccollectie, **Dobbelcollectie**, Statistieken
- **Mijlpaal: CORE compleet.** Een "CORE-baseline" wordt bevroren als regressietest.

## Fase 6 — Extra dobbelstenen en upgrades (EXPANSION)
- ⬜ X1 Padstenen, X2 Asgloed, X3 Wegrites, X4 Voortekensteen
- ⬜ EXP-dobbelstenen (Tweeling, Vervloekt, Ster, Ziel, Pelgrim, Windloper, Omen), Tekens, Even/Oneven Rij, Zesde Vinger

## Fase 7 — Relic-synergieën en elementen (EXPANSION)
- ⬜ X5 elementen (vlakken, stenen, zegeningen), X7 resonantie, mythische relics

## Fase 8 — Uitdagingen (EXPANSION)
- ⬜ X8 Asniveaus, baasvarianten, elites/affixen, modifiers, dagelijkse seed, Stage 4

## Fase 9 — Progressie-uitbreiding en dark-fantasy-presentatie
- ⬜ X9 prestaties, startopties, codex
- ⬜ Visuele identiteit (gloeiende dobbelstenen centraal), animaties, deeltjes, audio

## Fase 10 — Balans en afwerking
- ⬜ Simulator (BALANCING §13) → waarden van status A naar T
- ⬜ Prestaties, bugfixes, offline-verificatie, controle van alle knoppen; README, CREDITS
- ⬜ Experimentele features evalueren (E1–E8)

---

## Risico's
| Risico | Mitigatie |
|---|---|
| Dobbelslag voelt te passief (automatisch) | Beslispunten, duidelijke worp- en rite-presentatie; E1 en X2 als actieve opties; vroege speltest in Fase 3 |
| Balanswaarden zijn alleen aannames | Rekencontroles (B) gedaan; simulator in Fase 10; alle waarden staan in data |
| Geen Mac in deze cloudsessie | Fase 2 kan zonder Mac; vanaf Fase 3 is je Mac nodig |
| Scope-groei | Faseringspoort: geen EXPANSION vóór het einde van Fase 5 |

## Volgende stap
Na je akkoord: **Fase 2a**, het dobbelsteenfundament (RNG, content-schema en -validator, RollPipeline,
ComboDetector, Slagrij) met tests.
