# Fase 2 — Technische fundamenten: implementatieplan

Status: **afgerond** (stappen 1–7; groen op Linux en macOS) · basis: DEVELOPMENT_ROADMAP Fase 2, TECHNICAL_ARCHITECTURE v1.0 (§2–§4, §8, §9),
TEST_STRATEGY v1.0. Toolchain: Swift 6.0.3 (Linux in de cloudsessie; macOS later), geen externe dependencies.

## Uitgangspunten
- **Geen gameplaylogica** in deze fase (geen worpen, gevechten of bord): alleen het fundament waarop dat
  gebouwd wordt. Wat alleen als schema bestaat, wordt zo gerapporteerd.
- **Alle 387 catalogus-ID's** komen als declaratieve records in de packs. Records hebben een
  `status`: `stub` (ID, kind, pack en NL-naam uit de catalogus; kind-specifieke data volgt in de fase
  waarin het systeem gebouwd wordt) of `ready` (volledig schema, EN + NL, strenge validatie).
- **De JSON-packs zijn de bron voor de code**; CONTENT_CATALOG blijft het ontwerpdocument.
  `Tools/catalog_to_packs.py --check` en een Swift-test bewaken dat de ID-sets gelijk blijven.
- Determinisme: eigen RNG-algoritmen (geen `Int.random(in:using:)`, waarvan het algoritme per
  stdlib-versie kan verschillen), canonieke JSON voor hashes.

## Stappen
| Stap | Inhoud | Tests (TEST_STRATEGY) |
|---|---|---|
| 1 | Package `CinderCore` + `CinderExpansion` + `cinder-tool`; **RNG**: SplitMix64, Xoshiro256** (Codable), onbevooroordeelde `nextInt(upperBound:)`, `nextDouble()`, benoemde streams (`RNGStreams`), seedformaat (Crockford base32) en dagelijkse seed (D34) | UT-RNG-01..04, DT-05 (streams), DT-07 (dagseed) |
| 2 | **Basistypen**: `JSONValue` met canonieke serialisatie, SHA-256 (eigen implementatie, testvectoren), `ContentID`, kinds, packs, origin, rarity, `LocKey` | UT-JSON, UT-SHA (testvectoren NIST) |
| 3 | **Contentschema + loading + validatie**: `ContentDefinition` (gemeenschappelijke velden + kind-payloads: die, face, stage, enemy, trait, combo; overige kinds nog generiek), `EffectSpec` met gesloten vocabulaire (TECH §6), `PackLoader`, `ContentDatabase` (per profiel, indexen, contentHash), `ContentValidator` (CV-01..12, 14), `tags.json`, `deprecated.json`, lokalisatie EN/NL; generator `Tools/catalog_to_packs.py` | CV-01..12, CV-14; ID-set = catalogus (387) |
| 4 | **Ruleset + BalanceConfig**: profielen core/expanded/lab, flags, `validate()`; `balance.json` + profiel-overlays met alle waarden uit BALANCING §2, §3, §5 (slots), §7.1, §9, §12, §15; `CapPolicy` (alleen clamp-functies); `BalanceConfig.hash` | UT-CFG-01..03 |
| 5 | **Savegame-schema**: `RunState`, `HeroState`, `DieInstance` (TECH §7.2), `CombatState`-placeholder, `ProfileState` (TECH §7.4), `Settings`, `SaveEnvelope` | SV-01 |
| 6 | **SaveManager + migraties**: atomisch schrijven (`.tmp` → rename, `.bak`), checksum, fallback, quarantaine, "te nieuw"-bescherming, migratieketen (pure functies op JSON), fixtures v1 | SV-02..08, SV-12 |
| 7 | **Integratie**: content laden → run-state aanmaken → opslaan → laden → identiek; `cinder-tool validate`; `Tools/ci.sh`; docs bijwerken | INT-01..03, alle bovenstaande |

## Wat bewust níet in Fase 2 zit
CV-13 (Def-waarschuwing; vereist de slagformule, Fase 4) · SV-09..11 (mid-combat, `activeRunID`-logica;
Fase 4–5) · DT-01..04, DT-06 (replay van acties; Fase 5) · effect-handlers (alleen de vocabulaire) ·
kind-specifieke data voor de stub-records.

## Risico's
| Risico | Maatregel |
|---|---|
| Swift op Linux ≠ macOS (Foundation-verschillen) | alleen basis-Foundation; geen CryptoKit; eigen SHA-256 en canonieke JSON; macOS-run vanaf P2 |
| Stub-records lijken "klaar" | `status`-veld; validator en rapporten tellen stub/ready apart |
| Catalogus en packs lopen uiteen | `catalog_to_packs.py --check` + ID-set-test in `swift test` |
| Getallen in code in plaats van config | alle waarden in `balance.json`; test dat elke BALANCING-sleutel aanwezig is |

## Resultaat (2026-12-02)
| Stap | Commit | Tests | Resultaat |
|---|---|---|---|
| 0 | `9d28d13` | `check_doc_refs.py`, `check_catalog_ids.py` | docs v1.1: O-3 open (SIM-04), O-4 → D39, O-5 → D40 |
| 1 | `92db13a` | UT-RNG-00..04, DT-05, DT-07, golden reeks | ✅ |
| 2 | `1aeee21` | UT-JSON-01..04, UT-SHA-01..02 | ✅ |
| 3 | `219f6ea` | CV-01..12, CV-14, LOAD, 387 ID's | ✅ |
| 4 | `8ca5606` | UT-CFG-01..03, CapPolicy | ✅ |
| 5 | `522d409` | SV-01, RunFactory, canonieke encoding | ✅ |
| 6 | `e022029` | SV-02..08, SV-12 (+ mutatiecontrole op de checksum) | ✅ |
| 7 | (deze commit) | INT-01..03, `Tools/ci.sh` | ✅ 69/69 |

**Na de oplevering, gevonden door de macOS-run:**
| Commit | Probleem | Oplossing |
|---|---|---|
| `c5b02a8` | `String(validating:as:)` bestaat pas vanaf macOS 15; het package mikt op 14. Linux controleert beschikbaarheid niet | stdlib-`UTF8`-decoder; nieuwe fout `invalidUTF8`; extra tests |
| `ef676ea` | Alleen Command Line Tools actief: geen XCTest | `ci.sh` meldt dit en noemt `xcode-select`; Xcode geïnstalleerd |
| (deze commit) | `ci.sh` toonde alleen regels "Executed N tests", zodat de enkele CinderExpansion-test op macOS onzichtbaar bleef | `ci.sh` telt zelf geslaagde/gefaalde tests per target |

**macOS-run:** macOS 26 (arm64), Xcode, Swift 6.4.2, commit `3d232c2` → build groen, 69/69 tests (68 CinderCore + 1 CinderExpansion), contenthashes
`895bc435…` (core), `79757b94…` (expanded), `5421609b…` (lab) identiek aan Linux.

**Afwijkingen van het ontwerp** (verwerkt in TECH v1.1): getallen uit de Ruleset naar BalanceConfig;
loc per pack als JSON; 64-bitwaarden als hex-strings in saves; `moveItem` i.p.v. `replaceItemAt`
(niet beschikbaar op Linux); `structure.startingDice` als nieuwe balanssleutel.
