# Varianten voor G6: schaduwgevecht en herstel (F5-143)

Meting van 2026-12-13 op `c680f2b` (baasbalans van F5-141), met de bot `greedy` op de 10.000 releaseseeds van Grafvelden. **Geen balanswaarde gewijzigd**: alle varianten bestaan alleen in het geheugen van de meettool (`../runs-2026-12-13-greedy/fightstats_main.swift.txt`). De keuze ligt bij de gebruiker.

> **Besluit (F5-144, 2026-12-13):** de gebruiker koos optie (C), Schaduwwacht × 1,2 en de Poort heelt 20 %. Die waarden staan sinds F5-144 in `balance.json`.

## Vraag

G6 (BALANCING §1) vraagt 20–35 % runwinst in Stage 1 voor een nieuw profiel. Na F5-141 haalt `greedy` 10,9 %. De grootste doodsoorzaak is het schaduwgevecht (4.350 van de 8.913 nederlagen). Welke balanswaarden brengen de runwinst in G6, zonder G4 (7–12 rondes tegen de baas) kwijt te raken?

## Methode

- Dezelfde meettool als F5-139, nu met varianten van `scaling.shadow` (statMult, defAdd, dice), van de plaatsing van schaduwen (`caps.shadowsOnBoardMax`, `structure.shadowsFromFloor`) en van het herstel tussen gevechten (`combat.gateHealPct`, `hero.potionCharges` en `potionCapacity`).
- Elke variant: 10.000 volledige runs, dezelfde seeds. De basis reproduceert de run van F5-141 exact (1.087 overwinningen, 2.785 keer de baas bereikt, 4.350 doden door het schaduwgevecht).
- Tabellen met `g6var_table.py.txt` (95 %-interval van Wilson).

## Varianten

| Naam | Wijziging (nu) |
|---|---|
| base | geen (Schaduwwacht ×1,5, Def +1, 3 stenen; max 4 schaduwen op het bord vanaf verdieping 5; Poort heelt 10 %; 2 drankjes) |
| m13, m12, m10 | Schaduwwacht `statMult` 1,3 / 1,2 / 1,0 (HP en ATK samen) |
| d0 | Schaduwwacht Def +0 |
| k2 | Schaduwwacht met 2 stenen |
| b2 | hoogstens 2 schaduwen op het bord |
| f7 | schaduwen pas vanaf verdieping 7 |
| g20, g25, g30 | de Poort heelt 20 / 25 / 30 % van max HP |
| p3 | 3 drankjes (lading en capaciteit) |
| m13g20 enz. | combinaties van het bovenstaande |

## 1. Alleen het schaduwgevecht

| Variant | Runwinst [95 %] | Baas bereikt | Baaswinst | Baasrondes | Dood: schaduw | Dood: normaal/duel | Dood: baas | Schaduwgevechten | Winst schaduw | Winst schaduw, HP < 50 % |
|---|---|---|---|---|---|---|---|---|---|---|
| base | **10,9 %** [10,3; 11,5] | 2785 | 39,0 % | 7,39 | 4350 | 2865 | 1698 | 12337 | 64,7 % | 37,3 % |
| m13 | **13,4 %** [12,7; 14,1] | 3677 | 36,4 % | 7,38 | 3259 | 3064 | 2339 | 13846 | 76,5 % | 50,5 % |
| m12 | **15,5 %** [14,8; 16,2] | 4190 | 37,0 % | 7,42 | 2676 | 3134 | 2641 | 14553 | 81,6 % | 57,0 % |
| m10 | **17,8 %** [17,0; 18,5] | 5134 | 34,6 % | 7,40 | 1672 | 3194 | 3358 | 15785 | 89,4 % | 70,7 % |
| d0 | **11,1 %** [10,5; 11,7] | 2909 | 38,1 % | 7,40 | 4200 | 2891 | 1801 | 12605 | 66,7 % | 39,2 % |
| k2 | **15,1 %** [14,4; 15,8] | 4074 | 36,9 % | 7,39 | 2799 | 3127 | 2569 | 14354 | 80,5 % | 57,4 % |
| b2 | **13,4 %** [12,8; 14,1] | 3519 | 38,1 % | 7,38 | 3326 | 3155 | 2178 | 9274 | 64,1 % | 35,9 % |
| f7 | **13,0 %** [12,3; 13,7] | 3753 | 34,6 % | 7,34 | 2661 | 3586 | 2454 | 7683 | 65,4 % | 36,7 % |

- Een zwakkere Schaduwwacht helpt, maar zelfs op ×1,0 (een gewone vijand van de Stage) komt de runwinst niet boven 17,8 %. Het schaduwgevecht alleen brengt G6 niet binnen bereik.
- Def +0 doet bijna niets (11,1 %). 2 stenen (k2) werkt ongeveer als ×1,2 (15,1 %).
- Minder schaduwen (b2, f7) helpen weinig: de held landt minder vaak op een schaduw, maar de gevechten die overblijven zijn even zwaar, en de held verliest de beloningen van de schaduw.
- Hoe meer helden de baas halen, hoe lager de baaswinst (zwakkere helden komen erbij). De baasrondes blijven rond 7,4: G4 blijft gehaald.

## 2. Herstel tussen gevechten

| Variant | Runwinst [95 %] | Baas bereikt | Baaswinst | Baasrondes | Dood: schaduw | Dood: normaal/duel | Dood: baas | Schaduwgevechten | Winst schaduw | Winst schaduw, HP < 50 % |
|---|---|---|---|---|---|---|---|---|---|---|
| base | **10,9 %** [10,3; 11,5] | 2785 | 39,0 % | 7,39 | 4350 | 2865 | 1698 | 12337 | 64,7 % | 37,3 % |
| g20 | **17,1 %** [16,4; 17,9] | 4071 | 42,0 % | 7,77 | 3951 | 1978 | 2361 | 14909 | 73,5 % | 37,3 % |
| g25 | **19,4 %** [18,6; 20,2] | 4527 | 42,9 % | 7,89 | 3815 | 1658 | 2586 | 15779 | 75,8 % | 35,4 % |
| g30 | **21,7 %** [20,9; 22,5] | 4890 | 44,3 % | 8,03 | 3627 | 1483 | 2724 | 16422 | 77,9 % | 36,5 % |
| p3 | **13,0 %** [12,3; 13,7] | 3057 | 42,5 % | 7,74 | 4402 | 2541 | 1758 | 13177 | 66,6 % | 39,5 % |

- De genezing bij de Poort is de sterkste enkele knop: 20 % geeft 17,1 %, 30 % geeft 21,7 % (binnen G6).
- Meer Poort-genezing verlaagt vooral de doden in normale gevechten en duels, en laat de held met meer HP bij de baas aankomen (bij de start van het baasgevecht gemiddeld 90,5 % van max HP met 30 %, tegen 70,2 % nu; baaswinst 42–44 %, 7,8–8,0 rondes).
- De winst tegen een schaduw die de held onder 50 % HP treft, blijft rond 36 %: herstel lost het "landen op een schaduw met weinig HP" niet op.
- Een derde drankje helpt weinig (13,0 %).

## 3. Combinaties

| Variant | Runwinst [95 %] | Baas bereikt | Baaswinst | Baasrondes | Dood: schaduw | Dood: normaal/duel | Dood: baas | Schaduwgevechten | Winst schaduw | Winst schaduw, HP < 50 % |
|---|---|---|---|---|---|---|---|---|---|---|
| base | **10,9 %** [10,3; 11,5] | 2785 | 39,0 % | 7,39 | 4350 | 2865 | 1698 | 12337 | 64,7 % | 37,3 % |
| m13g20 | **21,0 %** [20,2; 21,8] | 5188 | 40,5 % | 7,83 | 2722 | 2090 | 3088 | 16519 | 83,5 % | 50,2 % |
| m12g20 | **22,9 %** [22,1; 23,7] | 5729 | 40,0 % | 7,87 | 2148 | 2123 | 3440 | 17269 | 87,6 % | 56,6 % |
| k2g20 | **22,4 %** [21,6; 23,2] | 5530 | 40,5 % | 7,87 | 2305 | 2165 | 3291 | 17006 | 86,4 % | 56,4 % |
| m12g30 | **27,5 %** [26,6; 28,3] | 6627 | 41,4 % | 8,14 | 1817 | 1556 | 3881 | 18865 | 90,4 % | 53,2 % |

- Een iets zwakkere Schaduwwacht samen met meer Poort-genezing brengt de runwinst in G6 met kleine stappen: ×1,3 en 20 % geeft 21,0 %, ×1,2 en 20 % geeft 22,9 %, 2 stenen en 20 % geeft 22,4 %, ×1,2 en 30 % geeft 27,5 %.
- Met ×1,2 en 20 % begint het baasgevecht gemiddeld op 84,4 % van max HP.
- In alle combinaties blijft G4 gehaald (7,8–8,1 baasrondes) en wordt de baas de grootste doodsoorzaak. Dat past bij een run waarin de baas de laatste en zwaarste horde is.

## Stage 2 en 3 (1.000 runs elk, nieuwe held)

| Variant | Verdronken Abdij: baas bereikt / overwinningen | Sterrenkrater: baas bereikt / overwinningen |
|---|---|---|
| base | 9 / 0 | 0 / 0 |
| g30 | 21 / 0 | 1 / 0 |
| m12g20 | 22 / 0 | 0 / 0 |
| m13g20 | 19 / 0 | 0 / 0 |

Een nieuwe held maakt in Stage 2–3 nog steeds geen kans; dat blijft een vraag voor Fase 7 (BALANS_ANALYSE.md).

## Opties

| Optie | Wijziging | Runwinst greedy | Baaswinst / rondes |
|---|---|---|---|
| (A) | Poort heelt 30 % | 21,7 % | 44,3 % / 8,03 |
| (B) | Schaduwwacht ×1,3 en Poort 20 % | 21,0 % | 40,5 % / 7,83 |
| **(C) aanbevolen** | **Schaduwwacht ×1,2 en Poort 20 %** | **22,9 %** | 40,0 % / 7,87 |
| (D) | Schaduwwacht ×1,2 en Poort 30 % | 27,5 % | 41,4 % / 8,14 |
| (E) | niets wijzigen; G6 opnieuw meten na Fase 6 (meer content en builds) | 10,9 % | 39,0 % / 7,39 |

**Aanbeveling (C).** Twee kleine stappen, elk op een eigen probleem: de Schaduwwacht (de grootste doodsoorzaak, niet te vermijden) en het herstel tussen gevechten. `greedy` is een ondergrens; een echte speler kiest beter, dus een uitkomst aan de onderkant van G6 laat ruimte. (A) met één knop bereikt bijna hetzelfde, maar laat het schaduwgevecht de grootste doodsoorzaak.

**Gevolgen van een wijziging** (zoals bij F5-141): de balanshash verandert, dus lopende runs melden een balanswijziging bij het laden; de golden-bestanden moeten opnieuw gemaakt worden (`scaling.shadow` raakt het schaduwgevecht van DT-12 en INT-05, `gateHealPct` het vervolg van `run_v2`); tests die de huidige waarden vastleggen, moeten met toestemming mee.
