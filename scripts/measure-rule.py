#!/usr/bin/env python3
"""measure-rule.py <alerts-log>: does a process rule actually improve outcomes? Measure it instead of assuming it.
Example rule: "the reviewer writes a checklist before the build" (a pre-plan). This compares the share of rounds whose
FIRST review came back PASS from every reviewer, for rounds that had the pre-plan and rounds that did not.
It expects two kinds of log line (adapt the two patterns to your own alert log):
  ... <round> at <sha>: <reviewer> VERDICT: PASS; <reviewer> VERDICT: HOLD ...   (one review summary per round)
  ... pre-plan for <round> added ...                                              (the rule ran for that round)"""
import re, sys, collections
summ = re.compile(r'(\S+) at [0-9a-f]{7,}: (.*VERDICT.*)$'); plan = re.compile(r'pre-plan for (\S+) added')
first, planned = {}, set()
for line in open(sys.argv[1], errors='replace'):
    m = plan.search(line)
    if m: planned.add(m.group(1)); continue
    m = summ.search(line)
    if m and m.group(1) not in first:
        v = re.findall(r'VERDICT: (\w+)', m.group(2))
        if v: first[m.group(1)] = all(x == 'PASS' for x in v)
c = collections.defaultdict(lambda: [0, 0])
for n, ok in first.items():
    k = 'with the rule' if n in planned else 'without the rule'; c[k][0] += 1; c[k][1] += ok
for k, (t, p) in sorted(c.items()):
    print(f'{k:17s} rounds={t:4d}  first review all PASS={p:4d}  ({p / t:.0%})')
print('Different slices differ in difficulty: treat a small gap as "no evidence either way", and test the rule head to head before keeping or dropping it.')
