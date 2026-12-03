#!/usr/bin/env python3
"""Exact expected damage per combat round under the Dobbelslag rules (BALANCING.md §2).

Enumerates every roll of n standard d6 combat dice for the attacker, chooses the best
Slagrite (max raw round damage before defence), then applies per strike:
  hit chance, crit (natural max face OR crit rate), crit damage, flat Defense with a 25% floor.
Echo: the expected number of echo strikes per round is (speed - 1.0), clamped to [0, 1],
using the highest die without rite multiplier.

This is an ANALYTICAL tool (status "B" in BALANCING.md). It is not a simulation and it
ignores shields, lifesteal, regen, statuses, relic triggers and sudden death.

--rounding (C-4, F4-3): every strike is rounded half away from zero, with a minimum of 1 for a die value >= 1,
like the StrikeResolver (BALANCING §3.2). Use this variant to compare with the engine.

usage:
  round_ev.py ATK DICE DEF_TARGET [--crit 0.05] [--critdmg 1.5] [--hit 0.95] [--speed 1.0] [--norites] [--rounding]
"""
import argparse, itertools, collections, math

MULT = {'loose': 1.0, 'pair': 1.3, 'small_straight': 1.5, 'two_pair': 1.5, 'triple': 1.8,
        'large_straight': 2.0, 'full_house': 2.2, 'four': 2.6, 'crown_straight': 2.8, 'five': 3.5}

def candidates(r):
    """Yield (rite, scoring indices)."""
    idx = collections.defaultdict(list)
    for i, v in enumerate(r):
        idx[v].append(i)
    yield 'loose', []
    for v, ids in idx.items():
        for k, n in (('pair', 2), ('triple', 3), ('four', 4), ('five', 5)):
            if len(ids) >= n:
                yield k, ids[:n]
    pairs = [v for v in idx if len(idx[v]) >= 2]
    for a, b in itertools.combinations(pairs, 2):
        yield 'two_pair', idx[a][:2] + idx[b][:2]
    for a in idx:
        for b in idx:
            if a != b and len(idx[a]) >= 3 and len(idx[b]) >= 2:
                yield 'full_house', idx[a][:3] + idx[b][:2]
    for n, k in ((3, 'small_straight'), (4, 'large_straight'), (5, 'crown_straight')):
        for lo in range(0, 10 - n + 1):
            if all(x in idx for x in range(lo, lo + n)):
                yield k, [idx[x][0] for x in range(lo, lo + n)]

def round_half_away(x):
    return math.floor(x + 0.5) if x >= 0 else -math.floor(-x + 0.5)

def strike_ev(raw, natural, a, value=1):
    crit_p = 1.0 if natural else min(a.crit, 0.75)
    hit = 1.0 if natural else a.hit
    def after_def(x):
        d = max(0.25 * x, x - a.deff)
        if a.rounding:
            d = round_half_away(d)
            if value >= 1:
                d = max(d, 1)
        return d
    return hit * (crit_p * after_def(raw * min(a.critdmg, 3.0)) + (1 - crit_p) * after_def(raw))

def main():
    p = argparse.ArgumentParser()
    p.add_argument('atk', type=float); p.add_argument('dice', type=int); p.add_argument('deff', type=float)
    p.add_argument('--crit', type=float, default=0.05); p.add_argument('--critdmg', type=float, default=1.5)
    p.add_argument('--hit', type=float, default=0.95); p.add_argument('--speed', type=float, default=1.0)
    p.add_argument('--norites', action='store_true')
    p.add_argument('--rounding', action='store_true', help='round every strike like the engine (C-4)')
    a = p.parse_args()
    total, n = 0.0, 0
    for r in itertools.product(range(1, 7), repeat=a.dice):
        best_raw, best = -1, None
        for k, sc in (candidates(r) if not a.norites else [('loose', [])]):
            m = [MULT[k] if i in sc else 1.0 for i in range(len(r))]
            raw = sum(a.atk * v / 3.5 * mi for v, mi in zip(r, m))
            if raw > best_raw:
                best_raw, best = raw, m
        dmg = sum(strike_ev(a.atk * v / 3.5 * mi, v == 6, a, v) for v, mi in zip(r, best))
        echo_p = min(max(a.speed - 1.0, 0.0), 1.0)
        dmg += echo_p * strike_ev(a.atk * max(r) / 3.5, False, a, max(r))
        total += dmg; n += 1
    print(f"E[round damage] = {total / n:.2f}   (ATK {a.atk}, {a.dice} dice, target Def {a.deff}, "
          f"crit {a.crit}, critdmg {a.critdmg}, hit {a.hit}, speed {a.speed}{', no rites' if a.norites else ''}{', rounded' if a.rounding else ''})")

if __name__ == '__main__':
    main()
