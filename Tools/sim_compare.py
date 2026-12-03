#!/usr/bin/env python3
"""Compares the measured round damage of `cinder-tool simulate-batch` (SIM-02, F4-87) with the exact analytic
expectation of round_ev.py --rounding (BALANCING §13), per scenario, with the parameters the engine used.

Reads <dir>/sim02_round_damage.csv, writes <dir>/sim02_compare.csv and replaces the section
"## Vergelijking met round_ev.py" in <dir>/report.md. Exit code 1 if a scenario deviates more than the tolerance.

Expected value per round = E[normal strikes] (best rite per roll, or no rites for a side without rites)
                         + Echo rate × E[Echo strike] (highest die, rite mult 1, no natural crit; BALANCING §3.4).
Rites: the CORE patterns of round_ev.candidates with the multipliers read from the content (checked against
round_ev.MULT), plus for the expanded/lab profile the expansion rites of the content (`allEven`/`allOdd`: all dice,
at least n; `ofAKind` 6) — round_ev.py itself only knows the CORE table.
The Echo rate is the one of the measurement window: floor(rounds × (Speed − 1)) / rounds with the accumulator from 0
(F4-27), which equals round_ev.py's (Speed − 1) when rounds × (Speed − 1) is a whole number (20 × 0.15 = 3).

usage: sim_compare.py DIR [--tolerance 0.02] [--rounds 20]
"""
import argparse, csv, itertools, json, math, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import round_ev  # noqa: E402  (same directory)


class Args:
    def __init__(self, row):
        self.deff = float(row['def']); self.crit = float(row['crit']); self.critdmg = float(row['critdmg'])
        self.hit = float(row['hit']); self.rounding = True


PACKS = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Packages', 'CinderCore', 'Sources', 'CinderCore',
                     'Content', 'Packs')


def rite_table(profile):
    """{id: (pattern, mult)} of the ready combat rites of the profile, from the content packs."""
    packs = ['core'] + (['expansion'] if profile in ('expanded', 'lab') else [])
    table = {}
    for pack in packs:
        for r in json.load(open(os.path.join(PACKS, pack, 'combo.json'))):
            if r.get('status') == 'ready' and r['combo']['context'] == 'combat':
                table[r['id']] = (r['combo']['pattern'], r['combo'].get('scoring'), r['balance']['mult'])
    for k, m in round_ev.MULT.items():
        if table.get('combo.' + k, (None, None, m))[2] != m:
            sys.exit(f"round_ev.MULT[{k}] = {m} differs from the content ({table['combo.' + k][2]})")
    return table


def candidates(r, table):
    yield from round_ev.candidates(r)
    for rid, (pattern, scoring, _) in table.items():
        t, n = pattern['type'], pattern.get('n', 0)
        if t == 'allEven' and len(r) >= n and all(v % 2 == 0 for v in r) \
                or t == 'allOdd' and len(r) >= n and all(v % 2 == 1 for v in r):
            yield rid, list(range(len(r)))
        elif t == 'ofAKind' and n == 6 and len(r) >= 6:
            for v in set(r):
                ids = [i for i, x in enumerate(r) if x == v]
                if len(ids) >= 6:
                    yield rid, ids[:6]


def expected(row, rounds):
    a = Args(row)
    atk, n, rites = float(row['atk']), int(row['dice']), row['rites'] == '1'
    table = rite_table(row['profile'])
    mult = {k: m for k, m in round_ev.MULT.items()}
    mult.update({rid: m for rid, (_, _, m) in table.items()})
    normal = echo = 0.0
    count = 0
    for r in itertools.product(range(1, 7), repeat=n):
        best_raw, best = -1, None
        for k, sc in (candidates(r, table) if rites else [('loose', [])]):
            m = [mult[k] if i in sc else 1.0 for i in range(len(r))]
            raw = sum(atk * v / 3.5 * mi for v, mi in zip(r, m))
            if raw > best_raw:
                best_raw, best = raw, m
        normal += sum(round_ev.strike_ev(atk * v / 3.5 * mi, v == 6, a, v) for v, mi in zip(r, best))
        echo += round_ev.strike_ev(atk * max(r) / 3.5, False, a, max(r))
        count += 1
    speed = float(row['speed'])
    rate = math.floor(rounds * max(speed - 1.0, 0.0) + 1e-9) / rounds
    return normal / count, rate, echo / count


def main():
    p = argparse.ArgumentParser()
    p.add_argument('dir'); p.add_argument('--tolerance', type=float, default=0.02); p.add_argument('--rounds', type=int, default=20)
    a = p.parse_args()
    rows = list(csv.DictReader(open(os.path.join(a.dir, 'sim02_round_damage.csv'))))
    out, lines, failed = [], [], []
    lines += ["## Vergelijking met round_ev.py", "",
              f"`Tools/sim_compare.py`: exacte verwachting van `round_ev.py --rounding` met de parameters die de engine gebruikte "
              f"(tabel hierboven) en de rite-tabel van het profiel uit de content (CORE-rites van `round_ev.py`, bij `expanded` ook "
              f"`combo.even_row`/`combo.odd_row`, ×1,6, die `round_ev.py` niet kent), tolerantie ±{100 * a.tolerance:.0f} % per scenario (PHASE4_PLAN stap 10). Verwachting per ronde = "
              f"gewone slagen (beste rite per worp; zonder rites voor een kant zonder rites) + Echo-frequentie × Echo-slag; de "
              f"Echo-frequentie is die van het meetvenster ({a.rounds} rondes, accumulator vanaf 0).", "",
              "| ID | gemeten rondeschade | verwacht (round_ev) | afwijking | verwachting binnen het 95 %-interval | gewone slagen gemeten / verwacht | afwijking gewone slagen | Echo per ronde gemeten / verwacht | oordeel |",
              "|---|---|---|---|---|---|---|---|---|"]
    for row in rows:
        en, rate, ee = expected(row, a.rounds)
        exp = en + rate * ee
        meas, hw = float(row['round_mean']), float(row['round_hw'])
        dev = (meas - exp) / exp
        ndev = (float(row['normal_mean']) - en) / en
        inside = abs(meas - exp) <= hw
        ok = abs(dev) <= a.tolerance
        if not ok:
            failed.append(row['id'])
        lines.append(f"| {row['id']} | {meas:.2f} ± {hw:.2f} | {exp:.2f} | {100 * dev:+.2f} % | {'ja' if inside else 'nee'} | "
                     f"{float(row['normal_mean']):.2f} / {en:.2f} | {100 * ndev:+.2f} % | {float(row['echo_per_round_mean']):.2f} / {rate * ee:.2f} | "
                     f"{'✅ binnen ±' + format(100 * a.tolerance, '.0f') + ' %' if ok else '❌ buiten de tolerantie'} |")
        out.append({'id': row['id'], 'measured': f"{meas:.6f}", 'hw': f"{hw:.6f}", 'expected': f"{exp:.6f}", 'deviation': f"{dev:.6f}",
                    'expected_normal': f"{en:.6f}", 'expected_echo_rate': f"{rate:.6f}", 'expected_echo_strike': f"{ee:.6f}",
                    'inside_ci': int(inside), 'ok': int(ok)})
    lines += ["", f"Resultaat: {len(rows) - len(failed)} van {len(rows)} scenario's binnen ±{100 * a.tolerance:.0f} %"
              + (f"; buiten de tolerantie: {', '.join(failed)}." if failed else "."), ""]
    with open(os.path.join(a.dir, 'sim02_compare.csv'), 'w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(out[0].keys()), lineterminator='\n'); w.writeheader(); w.writerows(out)
    report = os.path.join(a.dir, 'report.md')
    text = open(report).read()
    marker = "## Vergelijking met round_ev.py"
    if marker in text:
        start = text.index(marker)
        nxt = text.find("\n## ", start + len(marker))
        text = text[:start] + (text[nxt + 1:] if nxt >= 0 else "")
    text = text.rstrip('\n') + "\n\n" + "\n".join(lines)
    open(report, 'w').write(text)
    print("\n".join(lines[-2:]))
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main()
