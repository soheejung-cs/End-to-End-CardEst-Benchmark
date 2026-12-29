#!/usr/bin/env python3
"""사용법: check.py [DB 이름] [질의 하나의 제한 시간(초)]   (기본값: statsceb 300)
떠 있는 서버에서 질의 146개를 한 번씩 돌려 COUNT(*) 결과를 정답 행 수(queries/truth.tsv)와 비교한다."""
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
        # csql 을 끊어도 서버의 질의는 계속 돌므로 따로 끊는다
        subprocess.run(['cubrid', 'killtran', '--kill-program-name', 'csql', '--force', db], stdout=subprocess.DEVNULL)
        verdict = 'TIMEOUT'
    total[verdict] = total.get(verdict, 0) + 1
    print('%s\t%s\t%.2f s' % (query, verdict, time.time() - start), flush=True)
print(total)
