#!/usr/bin/env python3
"""Enumerates every roll of n standard d6 combat dice, picks the best Slagrite and prints the expected
damage factor and rite distribution (core Slagrites, BALANCING.md §2.2).

Best rite = highest round damage (sum of value x mult on the scoring dice + value of the other dice),
then the highest rank (GAME_DESIGN §5.5), then the lowest ID (F3-5). The ComboDetector in CinderCore
uses the same rule; its tests compare against the --json output (Tests/.../Fixtures/combo_odds.json).

Usage: combo_odds.py [--json] [n ...]   (default n = 3 4 5)"""
import itertools, collections, sys, json

# id: (mult, rank) from Packs/core/combo.json
RITES = {'loose': (1.0, 0), 'pair': (1.3, 1), 'small_straight': (1.5, 2), 'two_pair': (1.5, 3), 'triple': (1.8, 4),
         'large_straight': (2.0, 5), 'full_house': (2.2, 6), 'four': (2.6, 7), 'crown_straight': (2.8, 8), 'five': (3.5, 9)}

def candidates(r):
    c = collections.Counter(r); out = [('loose', [])]
    for v in c:
        for k, n in (('pair', 2), ('triple', 3), ('four', 4), ('five', 5)):
            if c[v] >= n: out.append((k, [v] * n))
    pairs = [v for v in c if c[v] >= 2]
    for a, b in itertools.combinations(pairs, 2): out.append(('two_pair', [a, a, b, b]))
    for a in c:
        for b in c:
            if a != b and c[a] >= 3 and c[b] >= 2: out.append(('full_house', [a] * 3 + [b] * 2))
    s = set(r)
    for n, k in ((3, 'small_straight'), (4, 'large_straight'), (5, 'crown_straight')):
        for lo in range(0, 10 - n + 1):
            if all(x in s for x in range(lo, lo + n)): out.append((k, list(range(lo, lo + n))))
    return out

def best(r):
    scored = [(round(sum(r) + sum(sc) * (RITES[k][0] - 1), 9), RITES[k][1], k) for k, sc in candidates(r)]
    scored.sort(key=lambda t: t[2])                       # lowest ID first, so max() keeps it on a full tie
    return max(scored, key=lambda t: (t[0], t[1]))

def table(n):
    freq, tot = collections.Counter(), 0.0
    for r in itertools.product(range(1, 7), repeat=n):
        dmg, _, k = best(r)
        freq[k] += 1; tot += dmg
    return freq, tot

args = sys.argv[1:]
as_json = '--json' in args
ns = [int(a) for a in args if a != '--json'] or [3, 4, 5]
out = {}
for n in ns:
    freq, tot = table(n)
    N = 6 ** n
    if as_json:
        out[str(n)] = {"rolls": N, "expectedDamage": round(tot / N, 9),
                       "counts": {f"combo.{k}": v for k, v in sorted(freq.items())}}
    else:
        print(f"{n} dice: E[sum value*mult]={tot/N:.2f} factor x{tot/N/(3.5*n):.3f}")
        print("   ", {k: f"{v/N*100:.1f}%" for k, v in freq.most_common()})
if as_json:
    print(json.dumps(out, indent=2, sort_keys=True))
