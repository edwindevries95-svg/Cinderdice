# Baasvarianten voor O-16 (issue #18, F5-139)

Meting van 2026-12-13 op `d11c4e1`, met de bot `greedy`. **Geen balanswaarde gewijzigd**: alle varianten bestaan alleen in het geheugen of in een kopie van de packs buiten de repo. De keuze ligt bij de gebruiker.

> **Besluit (F5-141, 2026-12-13):** de gebruiker koos optie (A), ATK × 0,7 en HP × 16. Die waarden staan sinds F5-141 in `balance.json`; de meting met echte runs staat in `../runs-2026-12-13-o16/`.

## Vraag

G4 vraagt een baasgevecht van 7–12 rondes dat krap winbaar is. Met echte builds (F5-137) duurt de Bleke Tollenaar 3,23 rondes en wint de held 22,2 %. Welke combinatie van baas-HP, baas-ATK en de drankjesregel van de Tollenaar brengt het gevecht in G4?

## Methode

- **Dezelfde runs tot de baas.** De 10.000 releaseseeds van Grafvelden met `greedy` geven 2.785 runs die de baas halen. Alleen die seeds worden opnieuw gespeeld (`fightstats --seeds`). De baasschaling geldt pas in het baasgevecht, dus de run tot de baas is in elke variant gelijk. Controle: de basisvariant met `--seeds` geeft exact dezelfde 2.785 baasgevechten als de volledige meting.
- **Baas-HP en baas-ATK:** `--boss-hp` en `--boss-atk` vervangen `scaling.boss.hpMultiplier` (nu 8,0) en `atkMultiplier` (nu 1,2, D21) met `BalanceConfig.with`.
- **Drankjes:** `potionHealMult` van `boss.pale_toll` (nu 0,5, F4-70) is aangepast in een kopie van de packs buiten de repo (`--packs`).
- **Tool en analyse:** `fightstats_main.swift.txt` (scratchtool, niet in het pakket) en `bossvar_table.py.txt`.
- **Kolommen:**
  - *1 ronde*: aandeel gevechten dat in ronde 1 eindigt.
  - *7–12 rondes*: aandeel gevechten binnen G4.
  - *HP-verlies bij winst*: HP aan het begin min HP aan het einde, als deel van max HP, alleen bij winst.
  - *drankjes gedronken*: gemiddeld per baasgevecht.
- **Runwinst** = heldwinst × 27,85 % (het deel dat de baas haalt).

## Resultaten

n = 2.785 baasgevechten per variant.

| Variant | rondes gem | mediaan | 1 ronde | 7–12 rondes | heldwinst [95 %] | rondes bij winst | HP-verlies bij winst | drankjes gedronken |
|---|---|---|---|---|---|---|---|---|
| basis (HP ×8, ATK ×1,2, drankje ×0,5) | 3.23 | 3 | 15.1 % | 3.4 % | 22.2 % [20.7; 23.7] | 4.12 | 34.4 % | 0.96 |
| ATK ×1,0 | 3.86 | 4 | 9.3 % | 8.0 % | 34.6 % [32.8; 36.4] | 4.48 | 29.5 % | 1.08 |
| ATK ×1,0, HP ×10 | 4.17 | 4 | 9.3 % | 12.3 % | 26.9 % [25.3; 28.6] | 5.16 | 31.5 % | 1.18 |
| ATK ×0,9, HP ×10 | 4.66 | 4 | 7.3 % | 17.4 % | 34.4 % [32.7; 36.2] | 5.47 | 28.1 % | 1.20 |
| ATK ×0,9, HP ×12 | 4.98 | 5 | 7.3 % | 22.1 % | 27.6 % [25.9; 29.3] | 6.23 | 28.5 % | 1.28 |
| ATK ×0,8, HP ×12 | 5.63 | 5 | 5.5 % | 29.5 % | 37.7 % [35.9; 39.5] | 6.64 | 25.0 % | 1.26 |
| ATK ×0,8, HP ×14 | 5.99 | 6 | 5.5 % | 33.8 % | 31.6 % [29.9; 33.3] | 7.37 | 26.5 % | 1.32 |
| ATK ×0,7, HP ×14 | 6.92 | 6 | 3.9 % | 43.0 % | 42.8 % [40.9; 44.6] | 8.00 | 20.6 % | 1.31 |
| **ATK ×0,7, HP ×16** | **7.39** | **7** | 3.9 % | 46.9 % | **39.0 % [37.2; 40.9]** | 8.84 | 20.7 % | 1.36 |
| **ATK ×0,65, HP ×15** | **7.71** | **7** | 3.4 % | 49.1 % | **47.0 % [45.2; 48.9]** | 8.76 | 17.4 % | 1.28 |
| **ATK ×0,6, HP ×16** | **8.54** | **8** | 2.6 % | 53.0 % | **50.9 % [49.1; 52.8]** | 9.51 | 12.7 % | 1.25 |
| drankje ×0,75 | 3.41 | 3 | 15.1 % | 4.7 % | 24.7 % [23.2; 26.4] | 4.18 | 32.8 % | 1.00 |
| drankje ×1,0 (geen halvering) | 3.56 | 4 | 15.1 % | 5.9 % | 27.5 % [25.8; 29.2] | 4.27 | 31.1 % | 1.01 |
| drankje ×0,75, ATK ×1,0, HP ×10 | 4.44 | 4 | 9.3 % | 15.0 % | 29.8 % [28.1; 31.5] | 5.26 | 30.5 % | 1.20 |
| drankje ×0,75, ATK ×0,9, HP ×12 | 5.30 | 5 | 7.3 % | 26.5 % | 31.7 % [30.0; 33.4] | 6.33 | 28.2 % | 1.29 |
| drankje ×0,75, ATK ×0,8, HP ×12 | 5.96 | 6 | 5.5 % | 34.2 % | 41.1 % [39.3; 43.0] | 6.77 | 23.8 % | 1.28 |
| drankje ×0,75, ATK ×0,8, HP ×14 | 6.38 | 6 | 5.5 % | 39.1 % | 34.6 % [32.9; 36.4] | 7.55 | 25.1 % | 1.34 |

Vetgedrukt: de drie varianten met een gemiddelde van minstens 7 rondes.

## Conclusies

- **Baas-ATK is de sterkste knop.** Lagere ATK verlengt het gevecht en verhoogt de winstkans tegelijk. Hogere HP verlengt het gevecht maar verlaagt de winstkans (bij gelijke ATK kost HP + 2 ongeveer 4–8 procentpunt heldwinst).
- **De drankjesregel alleen helpt weinig.** Zonder halvering duurt het gevecht 3,56 rondes (basis 3,23). In combinatie met ATK en HP voegt × 0,75 ongeveer 0,3–0,4 rondes en 3–4 procentpunt winst toe.
- **De vroege dood blijft.** Bij ATK × 1,2 eindigt 15 % van de baasgevechten in ronde 1. Dat zakt naar 3–4 % bij ATK × 0,65–0,7. Dit is de "spreiding van de baasschade" uit O-16 (rites en natuurlijke crits).
- **G4 met gemiddeld 7–12 rondes** wordt pas gehaald vanaf ongeveer ATK × 0,7 met HP × 16. Ook dan valt maar ongeveer de helft van de gevechten in 7–12 rondes; de rest eindigt eerder (vooral nederlagen) of duurt langer.
- **"Krap winbaar"** is niet in G4 gedefinieerd als percentage. Met echte builds ligt de heldwinst in de G4-varianten tussen 39 % en 51 %. Runwinst wordt dan 10,9–14,2 % (nu 6,2 %); G6 hangt daarnaast af van het schaduwgevecht.

## Opties voor O-16 (keuze bij de gebruiker)

- **(A) ATK × 0,7, HP × 16.** Gemiddeld 7,39 rondes (mediaan 7), 39,0 % heldwinst, runwinst ≈ 10,9 %. Het krapste gevecht dat G4 haalt. **Aanbeveling.**
- **(B) ATK × 0,65, HP × 15.** Gemiddeld 7,71 rondes, 47,0 % heldwinst, runwinst ≈ 13,1 %. Iets langer en duidelijk makkelijker.
- **(C) ATK × 0,6, HP × 16.** Gemiddeld 8,54 rondes, 50,9 % heldwinst, HP-verlies bij winst maar 12,7 %. Midden in G4, maar het gevecht kost bij winst weinig HP en is dus niet krap.
- **(D) G4 herzien** (O-16 optie (b)): bijvoorbeeld een kortere doelduur (5–10 rondes). Dan past ook ATK × 0,8 met HP × 12 (5,63 rondes, 37,7 %).
- **(E) Nog niets wijzigen** en eerst het schaduwgevecht bekijken. Dat is de grootste doodsoorzaak voor de baas.

De drankjesregel (× 0,5) kan in alle opties blijven: hij verandert weinig, en hij geeft de Tollenaar zijn eigen karakter.

## Gevolgen van een besluit (nog niet uitgevoerd)

- `scaling.boss.hpMultiplier` en `atkMultiplier` gelden voor **elke** baas: ook de bazen van Stage 2–3. Die hebben elk een eigen `stageBase`, dus hun rondes en winstkansen veranderen mee. Een besluit vraagt een nieuwe meting van Stage 2–3.
- D21, BALANCING §13 en O-16 moeten mee. Golden-bestanden met een baasgevecht (bijvoorbeeld DT-12 en het golden vervolg van `run_v2.json`) veranderen waarschijnlijk; welke precies, blijkt uit `make-golden`. Ze worden alleen opnieuw gemaakt met toestemming; de vastgepinde fixtures zelf blijven gelijk.
- Daarna opnieuw `simulate-runs --bot greedy` (10.000 runs) voor G4, G6 en de schaduwvraag.
