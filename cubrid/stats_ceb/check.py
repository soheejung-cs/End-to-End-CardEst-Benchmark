#!/usr/bin/env python3
"""check.py [database name] [seconds a query may take]   (default: statsceb 300)
Runs the 146 queries once on a started server and compares each COUNT(*) with the true cardinality of the workload (queries/truth.tsv)."""
import os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
db = sys.argv[1] if len(sys.argv) > 1 else 'statsceb'
limit = int(sys.argv[2]) if len(sys.argv) > 2 else 300
total = {}
for line in open(HERE + '/queries/truth.tsv'):
    query, want = line.split()
    start = time.time()
    try:
        out = subprocess.run(['csql', '-u', 'dba', '-t', '-N', '-i', '%s/queries/%s.sql' % (HERE, query), db], stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, universal_newlines=True, timeout=limit).stdout
        found = re.search(r'^\s*(\d+)\s*$', out, re.M)
        verdict = 'OK' if found and found.group(1) == want else 'WRONG' if found else 'ERROR'
    except subprocess.TimeoutExpired:
        # the server goes on with the query of a client that was killed
        subprocess.run(['cubrid', 'killtran', '--kill-program-name', 'csql', '--force', db], stdout=subprocess.DEVNULL)
        verdict = 'TIMEOUT'
    total[verdict] = total.get(verdict, 0) + 1
    print('%s\t%s\t%.2f s' % (query, verdict, time.time() - start), flush=True)
print(total)
