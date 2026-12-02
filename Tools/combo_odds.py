#!/usr/bin/env python3
"""Enumerates every roll of n standard d6 combat dice, picks the best Slagrite
(max sum of value x mult, mult only on scoring dice; see BALANCING.md §2.2) and
prints the expected damage factor and rite distribution. Usage: combo_odds.py [n ...]"""
import itertools, collections, sys
M = {'loose':1.0,'pair':1.3,'small_straight':1.5,'two_pair':1.5,'triple':1.8,'large_straight':2.0,
     'full_house':2.2,'four':2.6,'crown_straight':2.8,'five':3.5}
def candidates(r):
    c = collections.Counter(r); out = [('loose', [])]
    for v in c:
        for k, n in (('pair',2),('triple',3),('four',4),('five',5)):
            if c[v] >= n: out.append((k, [v]*n))
    pairs = [v for v in c if c[v] >= 2]
    for a, b in itertools.combinations(pairs, 2): out.append(('two_pair', [a,a,b,b]))
    for a in c:
        for b in c:
            if a != b and c[a] >= 3 and c[b] >= 2: out.append(('full_house', [a]*3 + [b]*2))
    s = set(r)
    for n, k in ((3,'small_straight'),(4,'large_straight'),(5,'crown_straight')):
        for lo in range(0, 10 - n + 1):
            if all(x in s for x in range(lo, lo + n)): out.append((k, list(range(lo, lo + n))))
    return out
for n in [int(a) for a in sys.argv[1:]] or [3, 4, 5]:
    freq, tot = collections.Counter(), 0.0
    for r in itertools.product(range(1, 7), repeat=n):
        dmg, k = max((sum(r) + sum(sc) * (M[k] - 1), k) for k, sc in candidates(r))
        freq[k] += 1; tot += dmg
    N = 6 ** n
    print(f"{n} dice: E[sum value*mult]={tot/N:.2f} factor x{tot/N/(3.5*n):.3f}")
    print("   ", {k: f"{v/N*100:.1f}%" for k, v in freq.most_common()})
