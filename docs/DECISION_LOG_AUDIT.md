# DECISION_LOG — volledige audit (voorstel)

Status: **verwerkt in DECISION_LOG v1.28** (2026-12-04, akkoord van de gebruiker; zie §6) · audit 2026-12-03 · getoetst: [DECISION_LOG.md](../DECISION_LOG.md) v1.27 (commit `8b32d7c`).
Er is niets gewijzigd aan DECISION_LOG, code, content of balanswaarden. Dit rapport beslist geen open punt.

Indeling van elke bevinding (zoals [PHASE4_AUDIT](PHASE4_AUDIT.md)):
- **Fout:** het log zegt iets wat aantoonbaar niet klopt of ontbreekt.
- **Risico:** kan tot een verkeerde lezing of een vergeten besluit leiden.
- **Verbetering:** niet nodig voor juistheid, wel voor leesbaarheid en onderhoud.

---

## 1. Samenvatting

Inhoudelijk is het log in orde: geen dubbele nummers, alle getallen in de besluiten kloppen met `balance.json`, alle
genoemde testfuncties bestaan en de open GitHub-issues komen overeen met de open punten. De problemen zitten in
**volledigheid en structuur**:

1. **Zes gebruikersbesluiten ontbreken.** O-8 t/m O-13 (stap 9) staan nergens in het log, terwijl F4-74..F4-76, de code
   en TECH ernaar verwijzen. Dat is in strijd met "dit is de **enige bron**".
2. **Vijftig F4-besluiten staan in de verkeerde sectie.** F4-47..F4-87 staan onder §6 (V, validatievragen) in plaats
   van in §3.2.
3. **Van F4-47..F4-68 is de bevestiging niet vastgelegd.** Er staat "ter bevestiging voorgelegd", maar de uitkomst
   ontbreekt.
4. **Een paar rijen zijn verouderd** na latere besluiten (O-3 na stap 10, C-07, F4-65, D21/V-03).

Alle bevindingen zijn op te lossen met documentwijzigingen. Geen ervan vraagt een code- of balanswijziging.

---

## 2. Wat gecontroleerd is

| Controle | Methode | Uitkomst |
|---|---|---|
| Nummering D, A, T, O, V, F3, F4, M, C | script over alle tabelrijen | geen dubbele nummers; enig gat: **O-8..O-13** |
| Verwijzingen in alle docs, Swift-code en Tools | regex over `*.md`, `docs/*.md`, `Packages/**/*.swift`, `Tools/*.py` (zonder `docs/history`) | alles bestaat behalve **O-9, O-10, O-11, O-12** (11 plekken) |
| Testnamen in de besluiten (`test_…`) | gezocht als `func` in de testbronnen | alle aanwezig |
| Test-ID's (UT-, DT-, SV-, SIM- …) | tegen TEST_STRATEGY | alle aanwezig (UT-CMB-07 valt onder het bereik UT-CMB-01..12) |
| Getallen in besluiten | tegen `balance.json` / `balance.expanded.json` | consistent: vijand-crit 0/×1,5 (D20, F4-25), baas-crit 0,05, baas ×8 HP / ×1,2 ATK (D21), drankje 30 % (F4-66), drempel 0,4 (F4-33), sudden death 12/20/0,15 (O-3), multCap 6 (core) / 8 (expanded) (D16), `echoPerRound` 1 (F4-83), `lastWakePerRun` 1, `recursionDepth` 1, bakens max 10 (D30), schaduwen max 5 (C-05) |
| Open punten ↔ GitHub | REST API | O-3 ↔ #7, O-6(e) ↔ #8, O-6(g) ↔ #9, O-16 ↔ #18, O-17 ↔ #19 open; O-7 (#10), O-15 (#11), O-6(a)–(f) (#17) gesloten. #12 (meerprocesrisico) heeft geen O-nummer, zie DL-11 |
| Verouderde statussen | lezen van elke rij tegen latere besluiten | zie DL-04, DL-05, DL-07, DL-08 |
| Andere docs over gesloten punten | grep op O-4, O-5, O-6(a–f), O-7, O-14, O-15 | docs in orde; codecommentaren noemen het O-nummer in plaats van het besluit (DL-12) |

---

## 3. Bevindingen, gerangschikt op ernst

| # | Ernst | Soort | Bevinding | Voorstel |
|---|---|---|---|---|
| DL-01 | **Hoog** | Fout | **O-8 t/m O-13 ontbreken in §4.** Het zijn gebruikersbesluiten uit stap 9: O-8 scope (INT-05 en EX als aparte deelstap vóór het bevriezen), O-9 statistieken en afsluiting, O-10 mislukte opslag, O-11 keuze opnieuw maken (geen write-ahead), O-12 gewijzigde content en balans (waarschuwing, nooit stilzwijgend afwijken), O-13 gevechtslog niet opslaan. F4-74/75/76/79, `CombatFinish.swift`, `CombatSession.swift`, `ExploitTests.swift` en TECH §9 verwijzen ernaar. De uitwerking staat wel in F4-74..F4-76 en F4-78/79; alleen de besluiten zelf ontbreken. | Zes rijen toevoegen als **gesloten** punten, in de woorden van jouw besluit (stap 9) met een verwijzing naar het F4-besluit dat ze uitvoert (zie §4). Geen nieuwe inhoud. |
| DL-02 | Middel | Risico | **F4-47..F4-87 staan in §6 (V)**, na de V-tabel, niet in §3.2. Wie "§3.2 Fase 4-besluiten" leest, ziet alleen F4-1..F4-46. | De vier blokken (savegame v2, StatModifierStack, EffectResolver, StrikeResolver, EnemyFactory, CombatEngine en later) verplaatsen naar §3.2, onder F4-46. Alleen verplaatsen, geen tekstwijziging. Andere docs verwijzen naar nummers, niet naar de sectie, dus geen kapotte links (controleren met `check_doc_refs.py`). |
| DL-03 | Middel | Risico | **Bevestiging niet vastgelegd voor F4-47..F4-68.** Bij F4-38..F4-46 staat "zonder bezwaar aanvaard (stap 2)". Bij F4-49..F4-52, F4-53..F4-57, F4-58..F4-60, F4-61..F4-63 en F4-64..F4-68 staat alleen "ter bevestiging voorgelegd in het rapport van stap n"; bij F4-47/48 niets. Delen van F4-64..F4-67 zijn later expliciet bevestigd (F4-82..F4-86, v1.25). In deze sessie kon ik voor de eerdere stappen geen bevestiging terugvinden. | **Vraag aan jou:** zijn deze besluiten aanvaard (bijvoorbeeld doordat je akkoord gaf op de volgende stap)? Zo ja, dan zet ik bij elk blok "aanvaard (stap n+1)", zoals bij F4-38..F4-46. Zo nee, dan zeg je welke je opnieuw wilt bekijken. |
| DL-04 | Middel | Fout (verouderd) | **O-3-rij** zegt nog "SIM-04 … daarna volgen rapport en aanbeveling en de definitieve keuze". Sinds stap 10 (F4-87 c) is SIM-04 voorlopig gemeten en volgt het definitieve besluit pas na de runs van Fase 5. F4-11 zegt nog "O-3 blijft open (SIM-04)". | Statuszin bijwerken: voorlopige meting gedaan (BALANCING §3.8), definitief na de runs van Fase 5 (F4-87 c). Geen wijziging van het voorlopige besluit. |
| DL-05 | Middel | Risico | **De V-tabel heeft geen status**, terwijl V-03, V-04 en V-05 nu gemeten zijn: V-05 gehaald, V-03 niet (O-16), V-04 voorlopig (O-3). D21 zegt "geldt; V-03" zonder O-16. | Kolom "Stand" toevoegen aan §6 (open / voorlopig gemeten / gehaald / niet gehaald → O-n) en bij D21 "zie O-16" vermelden. D21 zelf blijft gelden tot O-16 beslist is. |
| DL-06 | Laag | Fout | **Titel "Decision Log v1.5"**, terwijl de laatste versie v1.27 is. | Titel naar v1.27 (of de versie van de wijziging). |
| DL-07 | Laag | Fout (verouderd) | **C-07** zegt "O-4 (open)", maar O-4 is gesloten → D39. | "O-4 → D39 (gesloten)". |
| DL-08 | Laag | Fout (verouderd) | **F4-65** zegt "`onLowHP`: zie O-7"; O-7 is gesloten → F4-81. | "`onLowHP`: zie F4-81". |
| DL-09 | Laag | Verbetering | **De wijzigingshistorie (§7) staat niet op volgorde:** v0.2, v0.3, v1.7–v1.10, dan v1.27 → v1.11, dan v1.6 → v1.0. De kopregel herhaalt daarnaast de hele historie in één zin. | §7 aflopend sorteren (nieuwste boven, zoals TEST_STRATEGY); de kopregel inkorten tot "Datum, versie, zie §7". Rijen zelf ongewijzigd: historische regels blijven zoals ze toen waren. |
| DL-10 | Laag | Verbetering | **Typologie.** De kop noemt "vijf soorten" (D, A, O, T, V); F3, F4, M en C staan er niet in. F3 en F4 staan onder §3 "Aannames", terwijl veel F4-rijen gebruikersbesluiten zijn ("Besluit (gebruiker)"). De notatie wisselt ook: `Dxx` zonder streepje, `O-n`/`V-nn` met streepje. D38 staat na D40, en D9 zegt "gesloten" waar D2/D4/D15 "vervangen door" zeggen. | Tabel van soorten uitbreiden met F3/F4 (fasebesluit: lezing van de docs voor de code, of gebruikersbesluit; wijzigen = nieuw besluit plus test) en M/C (historische analyse v1.0). D38 vóór D39 zetten; D9 "vervangen door D17". Nummers niet wijzigen. |
| DL-11 | Laag | Risico | **Het meerprocesrisico** (F4-75, "bekend risico, niet opgelost") heeft GitHub-issue #12, maar het log noemt dat issue niet, en het risico heeft geen eigen nummer. | In F4-75 "(GitHub-issue 12)" toevoegen. Een apart open punt is volgens mij niet nodig: het is een geaccepteerd risico, geen ontwerpvraag. **Jouw keuze** of je er een O-nummer voor wilt. |
| DL-12 | Laag | Verbetering | **Codecommentaren** verwijzen naar gesloten punten (O-14 in `BossRules`, `CombatFinish`, `ContentValidator`, `RunContentCheck`; O-7 in `CombatEngine`; O-15 in `GoldenRecords`) in plaats van naar het besluit (F4-77, F4-81, O-15 → (a)). De inhoud klopt, de verwijzing is minder precies. | Alleen commentaar aanpassen (geen gedrag). Omdat het productiebestanden zijn, pas ik dit alleen aan met jouw akkoord; anders laten zoals het is. |
| DL-13 | Info | Verbetering | **T6** ("rekenen met `Double` en één vaste afronding per slag") is aangescherpt door F4-35 (R-2: opgeslagen gevechtswaarden in duizendsten, geen libm) maar verwijst er niet naar. **T8** (`xcodebuild test` voor de app) geldt pas vanaf de app in Fase 5. | Bij T6 "aangescherpt door F4-35 (R-2, R-3)"; bij T8 "vanaf Fase 5 (app)". |

---

## 4. Voorstel voor de ontbrekende rijen O-8 t/m O-13 (DL-01)

Tekst ontleend aan jouw besluit bij stap 9. Status overal "gesloten (gebruikersbesluit stap 9)".

| # | Vraag | Besluit | Uitgevoerd in |
|---|---|---|---|
| O-8 | Scope van stap 9 | INT-05 en EX-01/02/05/06/07/09/10 als laatste afzonderlijke deelstap vóór het bevriezen van savegame v2, gescheiden van de opslagcode | F4-79, F4-80 |
| O-9 | Statistieken en afsluiting | `RunStatistics` bijwerken binnen de regelstappen; minimale `finish` na controle van de runfasen; winst, verlies en vluchten onderscheiden; vluchten is nooit winst; nooit dubbel; overgang naar de volgende fase en het opruimen van `CombatState` atomisch; beloningen en bord in Fase 5 | F4-76 (en F4-77) |
| O-10 | Mislukte opslag | de vastgelegde stap blijft in het geheugen; de fout wordt expliciet gemeld en nooit als succes; de volgende opslag schrijft de volledige toestand | F4-75 |
| O-11 | Keuze opnieuw maken na een crash | geen write-ahead-veld; wel documenteren dat een keuze opnieuw gemaakt kan worden als de app tussen keuze en geslaagde opslag wordt afgesloten | F4-75 |
| O-12 | Gewijzigde content en balans | bestaand beleid plus een duidelijke waarschuwing bij laden; ontbrekende contentreferenties, ongeldige baasfasen en incompatibele gegevens leiden nooit stilzwijgend tot een afwijkend gevecht | F4-74 |
| O-13 | Gevechtslog | de eventlog wordt niet permanent opgeslagen, zolang hij geen invloed heeft op gameplay, statistieken of hervatbaarheid | F4-34 (alleen bewaarpunten; de eventlog is geen saveveld). Het besluit zelf staat nergens anders |

---

## 5. Wat ik van jou nodig heb

1. **Akkoord op de documentwijzigingen** DL-01, DL-02, DL-04 t/m DL-10 en DL-13 (alleen DECISION_LOG; geen code,
   content of balans).
2. **DL-03:** zijn F4-47..F4-68 aanvaard?
3. **DL-11:** het meerprocesrisico alleen koppelen aan issue #12, of een eigen O-nummer?
4. **DL-12:** de codecommentaren aanpassen of laten?

Na akkoord verwerk ik alles in één versie van DECISION_LOG, draai ik `check_doc_refs.py` en de volledige CI, en
commit ik. Daarna begint de voorbereiding van Fase 5.

---

## 6. Verwerking (v1.28, 2026-12-04)

Akkoord van de gebruiker op DL-01, DL-02, DL-04 t/m DL-10, DL-12 en DL-13, met deze afspraken:

| # | Uitvoering |
|---|---|
| DL-01 | O-8 t/m O-13 hersteld. De besluitkolom citeert letterlijk het gebruikersbesluit van stap 9; vraag, opties en aanbeveling komen uit het voorstel waarop dat besluit antwoordde. Geen nieuwe interpretatie. |
| DL-02 | F4-47..F4-87 verplaatst naar §3.2. Script-controle: alle besluitrijen gelijk aan v1.27, behalve F4-11, F4-65 en F4-75 (DL-04, DL-08, DL-11). |
| DL-03 | Per besluit nagegaan in het sessielog. **Geen** van F4-47..F4-63 en F4-68 heeft een expliciet akkoord: het "ja"/"akkoord" beantwoordde telkens de vraag of de volgende stap mocht beginnen. F4-64..F4-67 zijn **deels** aanvaard (de delen die als F4-81..F4-86 en na commit `7448535` expliciet bevestigd zijn). Status per besluit in een tabel boven F4-47; openstaand: GitHub-issue 21 (prio hoog). |
| DL-11 | F4-75 verwijst naar GitHub-issue 12; geen nieuw O-nummer. |
| DL-12 | Negen commentaarregels in zes bestanden: O-14 → F4-77, O-7 → F4-81. O-15 heeft geen F4-besluit; daar staat nu "O-15, decided: option a". **Niet gewijzigd:** drie meldingsteksten met "O-14" (`CombatFinish`, `ContentValidator`, `RunContentCheck`). Dat is uitvoer en geen commentaar, dus gedrag; GitHub-issue 22. **Later opgelost** (commit `227f395`, issue 22 gesloten): de drie meldingen verwijzen nu naar F4-77. |
| Referenties | Alle D/A/T/O/V/F3/F4-verwijzingen in docs, Swift-code en Tools bestaan nu (O-9..O-12 waren de enige ontbrekende). PHASE4_PLAN noemde op twee plekken "F4-n in DECISION_LOG §3.1"; dat is §3.2 geworden. |

**Aanvullende bevinding** (buiten de opdracht, niet gewijzigd): bij F4-38..F4-46 staat "zonder bezwaar aanvaard (stap 2)". Volgens de
regel van DL-03 is dat geen expliciet akkoord. Voorgelegd in GitHub-issue 21.
