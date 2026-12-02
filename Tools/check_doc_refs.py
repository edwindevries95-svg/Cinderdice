#!/usr/bin/env python3
"""Checks cross-document section references (DOC §n.m) and that every test ID used is defined in TEST_STRATEGY.md.
Run from the repository root. Exit code 1 on any problem."""
import re,glob,collections
docs={'GAME_DESIGN':'GAME_DESIGN.md','CATALOG':'CONTENT_CATALOG.md','CONTENT_CATALOG':'CONTENT_CATALOG.md','BALANCING':'BALANCING.md','TECH':'TECHNICAL_ARCHITECTURE.md','TECHNICAL_ARCHITECTURE':'TECHNICAL_ARCHITECTURE.md','DEVELOPMENT_ROADMAP':'DEVELOPMENT_ROADMAP.md','DECISION_LOG':'DECISION_LOG.md','TEST_STRATEGY':'TEST_STRATEGY.md'}
heads={}
for k,f in docs.items():
    hs=set()
    for l in open(f):
        m=re.match(r'#+ (\d+(?:\.\d+)*)\.?\s',l)
        if m: hs.add(m.group(1))
    heads[k]=hs
bad=0
for f in ['GAME_DESIGN.md','CONTENT_CATALOG.md','BALANCING.md','TECHNICAL_ARCHITECTURE.md','DEVELOPMENT_ROADMAP.md','DECISION_LOG.md','TEST_STRATEGY.md']:
    for i,l in enumerate(open(f),1):
        for m in re.finditer(r'\b(GAME_DESIGN|CONTENT_CATALOG|CATALOG|BALANCING|TECHNICAL_ARCHITECTURE|TECH|DEVELOPMENT_ROADMAP|DECISION_LOG|TEST_STRATEGY)\]?(?:\([^)]*\))? ?§ ?(\d+(?:\.\d+)*)((?:[/,] ?(?:§ ?)?\d+(?:\.\d+)*)*)',l):
            refs=[m.group(2)]+re.findall(r'\d+(?:\.\d+)*',m.group(3))
            for r in refs:
                if r not in heads[m.group(1)]:
                    print(f"{f}:{i}: {m.group(1)} §{r} missing"); bad+=1
print('bad',bad)
# test ids
defined=set()
for l in open('TEST_STRATEGY.md'):
    if l.startswith('| '):
        c='|'.join(l.split('|')[1:3])
        for a,b,c2 in re.findall(r'([A-Z]+(?:-[A-Z]+)?)-(\d+)(?:\.\.(\d+))?',c):
            for n in range(int(b),int(c2 or b)+1): defined.add(f"{a}-{n:02d}")
        defined |= set(re.findall(r'[A-Z]+(?:-[A-Z]+)?-xx',c))
used=collections.defaultdict(set)
for f in glob.glob('*.md'):
    for a,b,c2 in re.findall(r'\b(CV|UT-[A-Z]+|SV|PT|DT|EX|REG|SIM|PLAY|UX|PF)-(\d+)(?:\.\.(\d+))?',open(f).read()):
        for n in range(int(b),int(c2 or b)+1): used[f"{a}-{n:02d}"].add(f)
print('undefined test ids:',sorted(k for k in used if k not in defined))
undef=sorted(k for k in used if k not in defined)
raise SystemExit(1 if (bad or undef) else 0)
