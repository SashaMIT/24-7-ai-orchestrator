#!/usr/bin/env python3
"""repeat-findings.py <reviews-glob> [days=7] [min=4]: which review findings keep coming back?
Takes each finding's title line (High/Medium/Low) from review reports changed in the last N days and counts word
pairs that recur across different reports. A pair seen in >= min reports is a candidate for a deterministic check
(a guard, lint rule, test or script), so a reviewer no longer has to catch it by judgment every time.
Example: python3 repeat-findings.py "$OFFICE/reviews/*.txt" 7 4"""
import glob, os, re, sys, time, collections
pat = sys.argv[1]; days = float(sys.argv[2]) if len(sys.argv) > 2 else 7; least = int(sys.argv[3]) if len(sys.argv) > 3 else 4
stop = set('the a an of to in on for and or is are be by with at as it its this that from not no into than when only one two all any '
           'verdict pass hold does do block blocks merge merges follow-up untouched code test tests green but even though still would has have '
           'every new unit fails fail passes run runs line lines file files so if then which while because also same high medium low changed '
           'security non-security finding fix'.split())
files = [f for f in glob.glob(pat) if time.time() - os.path.getmtime(f) < days * 86400]
pairs, where = collections.Counter(), collections.defaultdict(set)
for f in files:
    seen = set()
    for line in open(f, errors='replace'):
        if not re.search(r'\b(High|Medium|Low)\b', line) or len(line) > 600: continue
        t = re.sub(r'\[[^\]]*\]\([^)]*\)|`[^`]*`|\*\*|[^A-Za-z0-9/ _.-]', ' ', line).lower()
        w = [x for x in re.findall(r'[a-z][a-z0-9_./-]{2,}', t) if x not in stop]
        for p in zip(w, w[1:]):
            if p not in seen: seen.add(p); pairs[p] += 1; where[p].add(os.path.basename(f))
print(f'{len(files)} review reports in the last {days:g} days; word pairs seen in {least}+ reports:')
for p, n in pairs.most_common(60):
    if n < least: break
    print(f'{n:3d}  {" ".join(p):40s}  e.g. {", ".join(sorted(where[p])[:3])}')
